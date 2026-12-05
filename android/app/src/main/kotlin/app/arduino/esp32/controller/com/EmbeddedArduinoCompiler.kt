package app.arduino.esp32.controller.com

import android.content.Context
import android.net.ConnectivityManager
import android.os.Build
import android.os.SystemClock
import io.flutter.FlutterInjector
import java.io.File
import java.io.IOException
import java.io.RandomAccessFile
import java.net.URL
import java.nio.file.Files
import java.security.MessageDigest
import java.util.UUID
import java.util.concurrent.TimeUnit
import javax.net.ssl.HttpsURLConnection
import org.json.JSONObject

/** Runs the board compiler inside an app-private Linux filesystem. */
internal class EmbeddedArduinoCompiler(private val context: Context) {
    companion object {
        const val MAX_REQUEST_BYTES = 36 * 1024 * 1024
        private const val MAX_REPLY_BYTES = 24 * 1024 * 1024
        private const val MAX_BASE_BYTES = 64L * 1024 * 1024
        private const val BASE_RELEASE = "24.04.5"
        private const val RUNNER_ASSET = "assets/toolchain/arduino_local_compiler.py"
        private const val CATALOG_ASSET = "assets/toolchain/boards.json"
    }

    class Failure(message: String, val log: String = "") : IOException(message)

    private data class BaseArchive(val architecture: String, val sha256: String)

    private val base = when (System.getProperty("os.arch")) {
        "aarch64", "arm64" -> BaseArchive("arm64", "a91d5a93010193712d346d761372b7c9db6dfcf093893161c64ca107f05914f2")
        "x86_64", "amd64" -> BaseArchive("amd64", "e77b6f10c2590cef872b33ee9f635a0e3fd1f57fb074c0e52b5c7f56147a0c86")
        else -> null
    }
    private val nativeLibs = File(context.applicationInfo.nativeLibraryDir)
    private val proot = File(nativeLibs, "libproot.so")
    private val loader = File(nativeLibs, "libproot-loader.so")
    private val loader32 = File(nativeLibs, "libproot-loader32.so")
    private val directory = File(context.noBackupFilesDir, "arduino-compiler-v1")
    private val root = File(directory, "ubuntu")
    private val home = File(root, "root/.arduino-workbench")
    private val runtimeReady = File(root, ".compiler-runtime-ready")
    private val boardCores by lazy {
        val catalog = context.assets.open(assetKey(CATALOG_ASSET)).bufferedReader().use { JSONObject(it.readText()) }
        val boards = catalog.getJSONArray("boards")
        (0 until boards.length()).associate { index ->
            val fqbn = boards.getJSONObject(index).getString("fqbn")
            fqbn to fqbn.substringBeforeLast(':').replace(':', '-')
        }
    }

    private fun assetKey(path: String) = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(path)

    fun supportsBoard(fqbn: String) = fqbn in boardCores

    fun status(fqbn: String?): String {
        if (Build.VERSION.SDK_INT < 26 || base == null || !proot.canExecute() || !loader.canExecute()) {
            return "unsupported"
        }
        if (fqbn == null) return "ready"
        val core = boardCores[fqbn] ?: return "unsupported"
        return if (runtimeReady.isFile && File(home, "arduino-cli").isFile &&
            File(home, "ready/$core").isFile) "ready" else "setupRequired"
    }

    fun run(stage: String, fqbn: String, request: ByteArray, timeoutMs: Long): ByteArray {
        if (status(fqbn) == "unsupported") {
            throw Failure("The on-device compiler requires 64-bit Android 8 or newer.")
        }
        if (stage == "verify" && status(fqbn) != "ready") {
            throw Failure("Set up the compiler in Code tools.")
        }
        if (!directory.isDirectory && !directory.mkdirs()) throw Failure("Could not create compiler storage.")
        val deadline = SystemClock.elapsedRealtime() + timeoutMs
        RandomAccessFile(File(directory, "compiler.lock"), "rw").channel.use { channel ->
            val lock = try {
                channel.tryLock()
            } catch (_: java.nio.channels.OverlappingFileLockException) {
                null
            } ?: throw Failure("The compiler is already running.")
            lock.use {
                if (stage == "prepare") prepareRuntime(deadline)
                return runWorker(request, deadline)
            }
        }
    }

    private fun prepareRuntime(deadline: Long) {
        if (runtimeReady.isFile) {
            configureDns()
            return
        }
        if (!File(root, "usr/bin/env").isFile) installBase(deadline)
        configureDns()
        val workLog = File(directory, "runtime.log")
        try {
            guest(listOf("/usr/bin/dpkg", "--configure", "-a"), workLog, deadline, "Could not resume compiler setup.")
            guest(
                listOf("/usr/bin/apt-get", "update", "-o", "Acquire::Retries=2"),
                workLog, deadline, "Could not download the compiler runtime index.",
            )
            guest(
                listOf("/usr/bin/apt-get", "-y", "--no-install-recommends", "install", "python3", "ca-certificates"),
                workLog, deadline, "Could not install the compiler runtime.",
            )
            guest(
                listOf("/usr/bin/python3", "--version"),
                workLog, deadline, "Could not start the compiler runtime on this device.",
            )
            runtimeReady.writeText(BASE_RELEASE)
        } finally {
            workLog.delete()
        }
    }

    private fun installBase(deadline: Long) {
        val archive = File(directory, "base.tar.gz")
        val profile = requireNotNull(base)
        if (!archive.isFile || sha256(archive) != profile.sha256) {
            download(profile, archive, deadline)
        }
        val staging = File(directory, "ubuntu.pending")
        removeTree(staging)
        if (!staging.mkdir()) throw Failure("Could not open compiler staging storage.")
        try {
            try {
                CompilerRuntimeArchive.unpack(archive, staging.toPath()) {
                    if (Thread.currentThread().isInterrupted || SystemClock.elapsedRealtime() >= deadline) {
                        throw Failure("Compiler installation timed out.")
                    }
                }
            } catch (error: Failure) {
                throw error
            } catch (error: IOException) {
                throw Failure("Could not unpack the compiler runtime.", error.message.orEmpty())
            }
            if (!File(staging, "usr/bin/env").isFile) throw Failure("The compiler runtime archive is incomplete.")
            removeTree(root)
            if (!staging.renameTo(root)) throw Failure("Could not activate the compiler runtime.")
            archive.delete()
        } finally {
            removeTree(staging)
        }
    }

    private fun download(profile: BaseArchive, destination: File, deadline: Long) {
        val archive = "ubuntu-base-$BASE_RELEASE-base-${profile.architecture}.tar.gz"
        val address = "https://cdimage.ubuntu.com/ubuntu-base/releases/24.04/release/$archive"
        val partial = File(directory, "base.tar.gz.part")
        val connection = URL(address).openConnection() as HttpsURLConnection
        try {
            connection.connectTimeout = 30_000
            connection.readTimeout = 45_000
            if (connection.responseCode != HttpsURLConnection.HTTP_OK) {
                throw Failure("Could not download the compiler runtime. Check internet access and try again.")
            }
            val digest = MessageDigest.getInstance("SHA-256")
            connection.inputStream.use { input ->
                partial.outputStream().use { output ->
                    val buffer = ByteArray(64 * 1024)
                    var size = 0L
                    while (true) {
                        if (Thread.currentThread().isInterrupted || SystemClock.elapsedRealtime() >= deadline) {
                            throw Failure("Compiler installation timed out.")
                        }
                        val count = input.read(buffer)
                        if (count < 0) break
                        size += count
                        if (size > MAX_BASE_BYTES) throw Failure("The compiler runtime download is too large.")
                        digest.update(buffer, 0, count)
                        output.write(buffer, 0, count)
                    }
                }
            }
            if (digest.digest().toHex() != profile.sha256) throw Failure("The compiler runtime download failed its checksum.")
            if (destination.exists() && !destination.delete() || !partial.renameTo(destination)) {
                throw Failure("Could not cache the compiler runtime download.")
            }
        } finally {
            connection.disconnect()
            partial.delete()
        }
    }

    private fun configureDns() {
        val connectivity = context.getSystemService(ConnectivityManager::class.java)
        val network = connectivity?.activeNetwork ?: return
        val servers = connectivity.getLinkProperties(network)?.dnsServers.orEmpty()
        if (servers.isNotEmpty()) {
            val resolv = File(root, "etc/resolv.conf")
            if (Files.isSymbolicLink(resolv.toPath())) Files.delete(resolv.toPath())
            resolv.writeText(servers.joinToString("\n", postfix = "\n") { "nameserver ${it.hostAddress}" })
        }
    }

    private fun runWorker(request: ByteArray, deadline: Long): ByteArray {
        val name = UUID.randomUUID().toString()
        val workspace = File(root, "tmp/arduino-$name")
        if (!workspace.mkdirs()) throw Failure("Could not create a build workspace.")
        try {
            File(workspace, "request.json").writeBytes(request)
            for ((asset, filename) in listOf(RUNNER_ASSET to "compiler.py", CATALOG_ASSET to "boards.json")) {
                context.assets.open(assetKey(asset)).use { source ->
                    File(workspace, filename).outputStream().use { source.copyTo(it) }
                }
            }
            val guestPath = "/tmp/${workspace.name}"
            guest(
                listOf("/usr/bin/python3", "$guestPath/compiler.py", "$guestPath/request.json", "$guestPath/result.json"),
                File(workspace, "worker.log"), deadline, "Could not run the on-device compiler.",
            )
            val result = File(workspace, "result.json")
            if (!result.isFile || result.length() !in 1L..MAX_REPLY_BYTES.toLong()) {
                throw Failure("The compiler did not return a valid result.")
            }
            return result.readBytes()
        } finally {
            removeTree(workspace)
        }
    }

    private fun guest(arguments: List<String>, log: File, deadline: Long, error: String) {
        val command = mutableListOf(
            proot.path, "--kill-on-exit", "--link2symlink", "-L", "-0", "-r", root.canonicalPath, "-w", "/root",
            "-b", "/proc", "-b", "/dev/null", "-b", "/dev/zero", "-b", "/dev/urandom", "-b", "/dev/random",
            "-b", "/proc/self/fd:/dev/fd",
            "/usr/bin/env", "-i",
            "HOME=/root", "PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin",
            "LC_ALL=C.UTF-8", "DEBIAN_FRONTEND=noninteractive", "TMPDIR=/tmp",
        )
        command.addAll(arguments)
        val builder = ProcessBuilder(command)
        builder.directory(directory)
        val links = File(root.canonicalFile, ".l2s")
        if (!links.isDirectory && !links.mkdir()) throw Failure("Could not create compiler runtime storage.")
        builder.environment().apply {
            clear()
            put("ANDROID_ROOT", "/system")
            put("ANDROID_DATA", "/data")
            put("PATH", "/system/bin")
            put("PROOT_TMP_DIR", directory.path)
            put("PROOT_LOADER", loader.path)
            put("PROOT_L2S_DIR", links.path)
            if (loader32.isFile) put("PROOT_LOADER_32", loader32.path)
        }
        execute(builder, log, deadline, error)
    }

    private fun execute(builder: ProcessBuilder, log: File, deadline: Long, error: String) {
        val remaining = deadline - SystemClock.elapsedRealtime()
        if (remaining <= 0) throw Failure("The on-device compiler timed out.")
        val process = builder.redirectErrorStream(true).redirectOutput(log).start()
        try {
            process.outputStream.close()
            if (!process.waitFor(remaining, TimeUnit.MILLISECONDS)) {
                throw Failure("The on-device compiler timed out.", tail(log))
            }
            if (process.exitValue() != 0) throw Failure(error, tail(log))
        } finally {
            if (process.isAlive) process.destroyForcibly()
        }
    }

    private fun tail(file: File): String = RandomAccessFile(file, "r").use {
        val size = minOf(it.length(), 48_000).toInt()
        it.seek(it.length() - size)
        ByteArray(size).also(it::readFully).toString(Charsets.UTF_8).trim()
    }

    private fun removeTree(file: File) {
        val path = file.toPath()
        if (!Files.exists(path, java.nio.file.LinkOption.NOFOLLOW_LINKS)) return
        Files.walk(path).use { paths ->
            paths.sorted(Comparator.reverseOrder()).forEach { Files.delete(it) }
        }
    }

    private fun sha256(file: File): String {
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val bytes = ByteArray(64 * 1024)
            while (true) {
                val count = input.read(bytes)
                if (count < 0) break
                digest.update(bytes, 0, count)
            }
        }
        return digest.digest().toHex()
    }

    private fun ByteArray.toHex() = joinToString("") { "%02x".format(it) }
}
