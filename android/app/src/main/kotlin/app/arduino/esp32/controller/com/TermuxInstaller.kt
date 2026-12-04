package app.arduino.esp32.controller.com

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.net.URL
import java.security.MessageDigest
import java.util.concurrent.Executors
import javax.net.ssl.HttpsURLConnection

internal class TermuxInstaller(private val activity: Activity) {
    companion object {
        const val PACKAGE_NAME = "com.termux"
        private const val SETTING_REQUEST = 24818
        private const val INSTALL_REQUEST = 24819
        // The suggested F-Droid release, verified against the official APK.
        private const val APK_URL = "https://f-droid.org/repo/com.termux_1002.apk"
        private const val APK_SIZE = 113880067L
        private const val APK_SHA256 = "e6265a57eb5ca363808488e3b01955958bed93bc0c8a0d281849b363b11027ec"
    }

    private val executor = Executors.newSingleThreadExecutor()
    private var pending: MethodChannel.Result? = null
    private val apk get() = File(activity.cacheDir, "termux-installer/Termux.apk")

    @Suppress("DEPRECATION")
    fun isInstalled(): Boolean = try {
        activity.packageManager.getPackageInfo(PACKAGE_NAME, 0)
        true
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }

    private fun finishIfInstalled(): Boolean {
        if (!isInstalled()) return false
        val result = pending
        pending = null
        apk.delete()
        result?.success(true)
        return true
    }

    fun install(result: MethodChannel.Result) {
        if (pending != null) {
            result.error("BUSY", "Termux installation is already open.", null)
            return
        }
        pending = result
        if (finishIfInstalled()) return
        if (activity.packageManager.canRequestPackageInstalls()) {
            download()
            return
        }
        try {
            activity.startActivityForResult(
                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:${activity.packageName}")),
                SETTING_REQUEST,
            )
        } catch (_: ActivityNotFoundException) {
            fail("Android could not open the app installation setting.")
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int) {
        if (pending == null) return
        when (requestCode) {
            SETTING_REQUEST -> {
                if (finishIfInstalled()) return
                if (activity.packageManager.canRequestPackageInstalls()) download()
                else fail("Allow this app to install the Termux APK in Android's installation setting.")
            }
            INSTALL_REQUEST -> {
                if (finishIfInstalled()) return
                val result = pending
                pending = null
                // Keep a verified download if Android cancelled or package visibility has not updated yet.
                result?.success(resultCode == Activity.RESULT_OK)
            }
        }
    }

    private fun download() {
        executor.execute {
            try {
                val apk = apk
                val directory = requireNotNull(apk.parentFile)
                if (!directory.isDirectory && !directory.mkdirs()) {
                    throw IOException("Could not prepare space for the Termux download.")
                }
                if (!matchesRelease(apk)) downloadRelease(apk)
                activity.runOnUiThread {
                    if (pending != null && !finishIfInstalled()) openInstaller(apk)
                }
            } catch (error: Exception) {
                activity.runOnUiThread {
                    fail(error.message ?: "Could not download the Termux APK.")
                }
            }
        }
    }

    private fun downloadRelease(apk: File) {
        val temporary = File(apk.parentFile, "Termux.apk.part")
        val connection = URL(APK_URL).openConnection() as HttpsURLConnection
        try {
            connection.connectTimeout = 25_000
            connection.readTimeout = 30_000
            if (connection.responseCode != HttpsURLConnection.HTTP_OK) {
                throw IOException("F-Droid could not provide the Termux APK. Try again.")
            }
            connection.inputStream.use { input ->
                temporary.outputStream().use { output ->
                    val buffer = ByteArray(64 * 1024)
                    var total = 0L
                    while (true) {
                        if (Thread.currentThread().isInterrupted) throw IOException("The download was cancelled.")
                        val count = input.read(buffer)
                        if (count < 0) break
                        total += count
                        if (total > APK_SIZE) throw IOException("The Termux APK does not match the expected release.")
                        output.write(buffer, 0, count)
                    }
                }
            }
            if (!matchesRelease(temporary)) {
                throw IOException("Termux download did not pass its integrity check. Try again.")
            }
            if (apk.exists()) apk.delete()
            if (!temporary.renameTo(apk)) throw IOException("Could not save the downloaded Termux APK.")
        } finally {
            connection.disconnect()
            temporary.delete()
        }
    }

    private fun matchesRelease(file: File): Boolean {
        if (file.length() != APK_SIZE) return false
        val digest = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val count = input.read(buffer)
                if (count < 0) break
                digest.update(buffer, 0, count)
            }
        }
        return digest.digest().joinToString("") { "%02x".format(it) } == APK_SHA256
    }

    @Suppress("DEPRECATION")
    private fun openInstaller(apk: File) {
        try {
            val uri = FileProvider.getUriForFile(activity, "${activity.packageName}.compiler-installer", apk)
            activity.startActivityForResult(
                Intent(Intent.ACTION_INSTALL_PACKAGE, uri)
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    .putExtra(Intent.EXTRA_RETURN_RESULT, true),
                INSTALL_REQUEST,
            )
        } catch (_: Exception) {
            fail("Android's package installer could not open Termux.")
        }
    }

    private fun fail(message: String) {
        val result = pending
        pending = null
        result?.error("TERMUX_INSTALL", message, null)
    }

    fun dispose() {
        fail("Termux setup was closed.")
        executor.shutdownNow()
    }
}

class CompilerInstallerFileProvider : FileProvider()
