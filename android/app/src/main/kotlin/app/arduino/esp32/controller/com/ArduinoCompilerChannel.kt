package app.arduino.esp32.controller.com

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.UUID

internal class ArduinoCompilerChannel(private val activity: Activity, messenger: BinaryMessenger) {
    companion object {
        private const val CHANNEL = "app.arduino.esp32.controller.com/local_compiler"
        private const val TERMUX = TermuxInstaller.PACKAGE_NAME
        private const val RUN_COMMAND = "$TERMUX.RUN_COMMAND"
        private const val PERMISSION = "$TERMUX.permission.RUN_COMMAND"
        private const val PERMISSION_REQUEST = 24817
        private const val RESULT_TOKEN = "$CHANNEL.result_token"
        private val localUrl = Regex("http://127\\.0\\.0\\.1:[0-9]{1,5}/[a-f0-9]{64}")
        private val pendingResults = mutableMapOf<String, (Bundle?) -> Unit>()

        fun dispatchResult(intent: Intent) {
            val token = intent.getStringExtra(RESULT_TOKEN) ?: return
            pendingResults.remove(token)?.invoke(intent.getBundleExtra("result"))
        }
    }

    private val channel = MethodChannel(messenger, CHANNEL)
    private val installer = TermuxInstaller(activity)
    private val main = Handler(Looper.getMainLooper())
    private var permissionResult: MethodChannel.Result? = null
    private var cancelRun: (() -> Unit)? = null

    init {
        channel.setMethodCallHandler(::handle)
    }

    private fun environment(): String {
        if (Build.SUPPORTED_ABIS.none { it == "arm64-v8a" || it == "x86_64" } || Build.VERSION.SDK_INT < 26) {
            return "unsupported"
        }
        if (!installer.isInstalled()) return "termuxMissing"
        return if (hasPermission()) "available" else "permissionRequired"
    }

    private fun hasPermission(): Boolean =
        ContextCompat.checkSelfPermission(activity, PERMISSION) == PackageManager.PERMISSION_GRANTED

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "environment" -> result.success(environment())
            "installTermux" -> when (environment()) {
                "termuxMissing" -> installer.install(result)
                "unsupported" -> result.error("UNSUPPORTED", "The compiler requires 64-bit Android 8 or newer.", null)
                else -> result.success(true)
            }
            "openTermux" -> result.success(openTermux())
            "requestPermission" -> {
                when (environment()) {
                    "available" -> result.success(true)
                    "permissionRequired" -> {
                        if (permissionResult != null) {
                            result.error("BUSY", "A Termux permission request is already open.", null)
                            return
                        }
                        permissionResult = result
                        ActivityCompat.requestPermissions(activity, arrayOf(PERMISSION), PERMISSION_REQUEST)
                    }
                    else -> result.success(false)
                }
            }
            "run" -> run(call, result)
            else -> result.notImplemented()
        }
    }

    private fun openTermux(): Boolean {
        val intent = activity.packageManager.getLaunchIntentForPackage(TERMUX) ?: return false
        return try {
            activity.startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int) = installer.onActivityResult(requestCode, resultCode)

    fun onRequestPermissionsResult(requestCode: Int) {
        if (requestCode != PERMISSION_REQUEST) return
        permissionResult?.success(hasPermission())
        permissionResult = null
    }

    private fun run(call: MethodCall, result: MethodChannel.Result) {
        if (environment() != "available") {
            result.error("TERMUX_UNAVAILABLE", "Set up Termux permissions first.", null)
            return
        }
        if (cancelRun != null) {
            result.error("BUSY", "The on-device compiler is already running.", null)
            return
        }
        val stage = call.argument<String>("stage")
        val url = call.argument<String>("url")
        val script = call.argument<String>("script")
        val timeoutMs = call.argument<Int>("timeoutMs")?.toLong()
        if (stage == null || stage !in setOf("probe", "prepare", "verify") || url == null || !localUrl.matches(url) ||
            script.isNullOrBlank() || script.length > 60000 || timeoutMs == null || timeoutMs !in 1..2_400_000
        ) {
            result.error("INVALID_ARGUMENT", "The compiler request is invalid.", null)
            return
        }

        val token = UUID.randomUUID().toString()
        val callbackIntent = Intent(activity, ArduinoCompilerResultReceiver::class.java)
            .putExtra(RESULT_TOKEN, token)
        val flags = PendingIntent.FLAG_ONE_SHOT or
            (if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0)
        val callback = PendingIntent.getBroadcast(activity, token.hashCode(), callbackIntent, flags)
        val timeout = Runnable {
            pendingResults.remove(token)
            callback.cancel()
            cancelRun = null
            result.error("TIMEOUT", "The local toolchain timed out. Reopen Termux if it is still busy.", null)
        }
        pendingResults[token] = { output ->
            main.removeCallbacks(timeout)
            cancelRun = null
            result.success(mapOf(
                "stdout" to output?.getString("stdout"),
                "stderr" to output?.getString("stderr"),
                "error" to if (output == null) "Termux returned no compiler result." else output.getString("errmsg"),
            ))
        }
        cancelRun = {
            main.removeCallbacks(timeout)
            pendingResults.remove(token)
            callback.cancel()
            result.error("CANCELLED", "The local toolchain operation was closed.", null)
        }
        main.postDelayed(timeout, timeoutMs)

        val seconds = (timeoutMs / 1000).toString()
        val intent = Intent(RUN_COMMAND)
            .setComponent(ComponentName(TERMUX, "$TERMUX.app.RunCommandService"))
            .putExtra("${RUN_COMMAND}_PATH", "/data/data/com.termux/files/usr/bin/timeout")
            .putExtra("${RUN_COMMAND}_ARGUMENTS", arrayOf(
                "--kill-after=5s", "${seconds}s", "bash", "--noprofile", "--norc", "-s", "--", stage, url,
            ))
            .putExtra("${RUN_COMMAND}_STDIN", script)
            .putExtra("${RUN_COMMAND}_BACKGROUND", true)
            .putExtra("${RUN_COMMAND}_COMMAND_LABEL", "Arduino local compiler")
            .putExtra("${RUN_COMMAND}_PENDING_INTENT", callback)
        try {
            ContextCompat.startForegroundService(activity, intent)
        } catch (error: Exception) {
            main.removeCallbacks(timeout)
            pendingResults.remove(token)
            callback.cancel()
            cancelRun = null
            result.error("TERMUX_START_FAILED", error.message ?: "Could not start the local compiler.", null)
        }
    }

    fun dispose() {
        installer.dispose()
        channel.setMethodCallHandler(null)
        permissionResult?.success(false)
        permissionResult = null
        cancelRun?.invoke()
        cancelRun = null
    }
}

class ArduinoCompilerResultReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        ArduinoCompilerChannel.dispatchResult(intent)
    }
}
