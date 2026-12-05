package app.arduino.esp32.controller.com

import android.app.Activity
import android.content.Intent
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

internal class ArduinoCompilerChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val compiler = EmbeddedArduinoCompiler(activity.applicationContext)
    private val channel = MethodChannel(messenger, "app.arduino.esp32.controller.com/local_compiler")
    private val main = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()
    private var pending: MethodChannel.Result? = null
    private var pendingExport: Pair<ByteArray, MethodChannel.Result>? = null
    private val exportRequest = 24821

    init {
        channel.setMethodCallHandler(::handle)
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> result.success(compiler.status(call.argument<String>("fqbn")))
            "run" -> run(call, result)
            "exportFirmware" -> exportFirmware(call, result)
            else -> result.notImplemented()
        }
    }

    private fun exportFirmware(call: MethodCall, result: MethodChannel.Result) {
        val name = call.argument<String>("name")
        val data = call.argument<ByteArray>("archive")
        if (pendingExport != null || name == null || !Regex("[A-Za-z0-9_][A-Za-z0-9_-]{0,62}\\.zip").matches(name) ||
            data == null || data.size !in 1..(16 * 1024 * 1024)
        ) {
            result.error("FIRMWARE_EXPORT", "Could not start the firmware export.", null)
            return
        }
        pendingExport = data to result
        try {
            activity.startActivityForResult(
                Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                    type = "application/zip"
                    addCategory(Intent.CATEGORY_OPENABLE)
                    putExtra(Intent.EXTRA_TITLE, name)
                },
                exportRequest,
            )
        } catch (_: Exception) {
            pendingExport = null
            result.error("FIRMWARE_EXPORT", "Android could not open a save location.", null)
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, intent: Intent?) {
        if (requestCode != exportRequest) return
        val (data, result) = pendingExport ?: return
        pendingExport = null
        val uri = intent?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(false)
            return
        }
        executor.execute {
            val outcome = runCatching {
                requireNotNull(activity.contentResolver.openOutputStream(uri, "wt")).use { it.write(data) }
            }
            main.post {
                outcome.fold(
                    onSuccess = { result.success(true) },
                    onFailure = { result.error("FIRMWARE_EXPORT", "Could not write the firmware ZIP.", null) },
                )
            }
        }
    }

    private fun run(call: MethodCall, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("BUSY", "The on-device compiler is already running.", null)
            return
        }
        val stage = call.argument<String>("stage")
        val fqbn = call.argument<String>("fqbn")
        val request = call.argument<ByteArray>("request")
        if (stage !in setOf("prepare", "verify") || fqbn == null || !compiler.supportsBoard(fqbn) ||
            request == null || request.size !in 1..EmbeddedArduinoCompiler.MAX_REQUEST_BYTES
        ) {
            result.error("INVALID_ARGUMENT", "The compiler request is invalid.", null)
            return
        }
        val operation = requireNotNull(stage)
        val timeoutMs = if (operation == "prepare") 2_400_000L else 720_000L
        pending = result
        executor.execute {
            val outcome = runCatching { compiler.run(operation, fqbn, request, timeoutMs) }
            main.post {
                if (pending !== result) return@post
                pending = null
                outcome.fold(
                    onSuccess = { result.success(it) },
                    onFailure = {
                        result.error(
                            "COMPILER_ERROR",
                            it.message ?: "The on-device compiler could not complete the operation.",
                            (it as? EmbeddedArduinoCompiler.Failure)?.log,
                        )
                    },
                )
            }
        }
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        val operation = pending
        pending = null
        operation?.error("CANCELLED", "The compiler operation was closed.", null)
        pendingExport?.second?.success(false)
        pendingExport = null
        executor.shutdownNow()
    }
}
