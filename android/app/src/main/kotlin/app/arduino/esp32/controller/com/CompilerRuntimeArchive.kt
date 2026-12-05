package app.arduino.esp32.controller.com

import org.apache.commons.compress.archivers.tar.TarArchiveInputStream
import java.io.File
import java.io.IOException
import java.nio.file.Files
import java.nio.file.LinkOption.NOFOLLOW_LINKS
import java.nio.file.Path
import java.nio.file.StandardOpenOption.CREATE_NEW
import java.nio.file.StandardOpenOption.WRITE
import java.nio.file.attribute.PosixFileAttributeView
import java.nio.file.attribute.PosixFilePermissions
import java.util.zip.GZIPInputStream

/** Extracts the checksum-verified Ubuntu archive into a fresh staging directory. */
internal object CompilerRuntimeArchive {
    private const val MAX_ENTRIES = 50_000
    private const val MAX_EXPANDED_BYTES = 512L * 1024 * 1024

    fun unpack(archive: File, directory: Path, checkActive: () -> Unit) {
        val root = directory.toAbsolutePath().normalize()
        val directories = mutableMapOf<Path, Int>()
        val hardLinks = mutableMapOf<Path, Path>()
        val symlinks = mutableMapOf<Path, String>()
        val destinations = mutableSetOf<Path>()
        val buffer = ByteArray(64 * 1024)
        var bytes = 0L
        var entries = 0

        fun countBytes(count: Long) {
            if (count < 0 || count > MAX_EXPANDED_BYTES - bytes) {
                throw IOException("The unpacked compiler runtime is too large.")
            }
            bytes += count
        }

        TarArchiveInputStream(GZIPInputStream(archive.inputStream().buffered())).use { tar ->
            while (true) {
                checkActive()
                val entry = tar.nextEntry ?: break
                if (++entries > MAX_ENTRIES) throw IOException("The compiler runtime contains too many files.")
                val path = resolve(root, entry.name)
                if (path == root && entry.isDirectory) continue
                if (path == root || !destinations.add(path)) {
                    throw IOException("Duplicate or invalid archive entry: ${entry.name}")
                }
                Files.createDirectories(path.parent)
                when {
                    entry.isDirectory -> {
                        Files.createDirectories(path)
                        directories[path] = entry.mode
                    }
                    entry.isLink -> hardLinks[path] = resolve(root, entry.linkName)
                    entry.isSymbolicLink -> symlinks[path] = entry.linkName
                    entry.isFile && tar.canReadEntryData(entry) -> {
                        countBytes(entry.size)
                        Files.newOutputStream(path, CREATE_NEW, WRITE).use { output ->
                            while (true) {
                                checkActive()
                                val size = tar.read(buffer)
                                if (size < 0) break
                                output.write(buffer, 0, size)
                            }
                        }
                        setMode(path, entry.mode)
                    }
                    else -> throw IOException("Unsupported compiler archive entry: ${entry.name}")
                }
            }
        }

        // Android app storage may deny link(2). Give every hard-linked name its own copy.
        while (hardLinks.isNotEmpty()) {
            val before = hardLinks.size
            val iterator = hardLinks.iterator()
            while (iterator.hasNext()) {
                checkActive()
                val (path, source) = iterator.next()
                if (!Files.isRegularFile(source, NOFOLLOW_LINKS)) continue
                countBytes(Files.size(source))
                Files.copy(source, path)
                Files.getFileAttributeView(source, PosixFileAttributeView::class.java)
                    ?.readAttributes()?.permissions()?.let { Files.setPosixFilePermissions(path, it) }
                iterator.remove()
            }
            if (hardLinks.size == before) {
                throw IOException("Missing hard-link target in compiler archive: ${root.relativize(hardLinks.values.first())}")
            }
        }

        // Guest symlinks may be absolute. Create them only after all archive data is written.
        for ((path, target) in symlinks) {
            checkActive()
            Files.createSymbolicLink(path, root.fileSystem.getPath(target))
        }
        for ((path, mode) in directories.entries.sortedByDescending { it.key.nameCount }) {
            checkActive()
            setMode(path, mode)
        }
    }

    private fun resolve(root: Path, name: String): Path {
        val relative = root.fileSystem.getPath(name)
        val path = root.resolve(relative).normalize()
        if (relative.isAbsolute || !path.startsWith(root)) {
            throw IOException("Invalid path in compiler archive: $name")
        }
        return path
    }

    private fun setMode(path: Path, mode: Int) {
        val view = Files.getFileAttributeView(path, PosixFileAttributeView::class.java) ?: return
        val permissions = "rwxrwxrwx".mapIndexed { index, permission ->
            if ((mode and (1 shl (8 - index))) == 0) '-' else permission
        }.joinToString("")
        view.setPermissions(PosixFilePermissions.fromString(permissions))
    }
}
