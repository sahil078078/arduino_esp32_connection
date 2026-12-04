package app.arduino.esp32.controller.com

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.hardware.usb.UsbManager
import android.os.Handler
import android.os.Looper
import androidx.core.content.ContextCompat
import com.hoho.android.usbserial.driver.CdcAcmSerialDriver
import com.hoho.android.usbserial.driver.UsbSerialPort
import com.hoho.android.usbserial.driver.UsbSerialProber
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.UUID
import java.util.concurrent.Executors

internal class UsbSerialChannel(private val context: Context, messenger: BinaryMessenger) :
    EventChannel.StreamHandler {
    private companion object {
        const val CHANNEL = "app.arduino.esp32.controller.com/usb_serial"
        const val ESPRESSIF_VENDOR_ID = 0x303a
        const val IO_TIMEOUT_MS = 200
        const val WRITE_TIMEOUT_MS = 2000
    }

    private class PortChoice(val port: UsbSerialPort, val name: String) {
        val device = port.driver.device
        val id = "${device.deviceName}:${port.portNumber}"

        fun toMap() = mapOf(
            "id" to id,
            "name" to name,
            "vendorId" to device.vendorId,
            "productId" to device.productId,
            "portIndex" to port.portNumber,
        )
    }

    private class FirmwareInput(val fqbn: String, val hex: String?, val segments: Map<Int, ByteArray>)

    private class OpenRequest(
        val choice: PortChoice,
        val baud: Int,
        val result: MethodChannel.Result,
        val firmware: FirmwareInput?,
    ) {
        var permissionIntent: PendingIntent? = null
        var timeout: Runnable? = null
        @Volatile var cancelled = false
        @Volatile var writeVerified = false
    }

    private class Session(val choice: PortChoice) {
        @Volatile var active = true
    }

    private val methods = MethodChannel(messenger, CHANNEL)
    private val events = EventChannel(messenger, "$CHANNEL/events")
    private val main = Handler(Looper.getMainLooper())
    private val executor = Executors.newSingleThreadExecutor()
    private val manager = context.getSystemService(Context.USB_SERVICE) as? UsbManager
    private val supported = manager != null &&
        context.packageManager.hasSystemFeature(PackageManager.FEATURE_USB_HOST)
    private val permissionAction = "$CHANNEL.permission.${UUID.randomUUID()}"
    private var eventSink: EventChannel.EventSink? = null
    private var pending: OpenRequest? = null
    private var session: Session? = null
    private var opening = false
    private var permissionRequestCode = 0

    private val receiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                permissionAction -> onPermissionResult(intent.getIntExtra("requestCode", -1))
                UsbManager.ACTION_USB_DEVICE_ATTACHED -> emit("devices")
                UsbManager.ACTION_USB_DEVICE_DETACHED -> {
                    val devices = manager?.deviceList.orEmpty()
                    pending?.let { request ->
                        if (!request.writeVerified && request.choice.device.deviceName !in devices) {
                            failOpen(request, "DETACHED", "The USB device was unplugged.")
                        }
                    }
                    val attached = session?.choice?.device?.deviceName
                    if (attached != null && attached !in devices) closeSession()
                    emit("devices")
                }
            }
        }
    }

    init {
        if (supported) {
            ContextCompat.registerReceiver(context, receiver, IntentFilter(permissionAction).apply {
                addAction(UsbManager.ACTION_USB_DEVICE_ATTACHED)
                addAction(UsbManager.ACTION_USB_DEVICE_DETACHED)
            }, ContextCompat.RECEIVER_NOT_EXPORTED)
        }
        methods.setMethodCallHandler(::onMethodCall)
        events.setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        eventSink = sink
    }

    override fun onCancel(arguments: Any?) {
        eventSink = null
        pending?.let {
            if (!opening || it.firmware == null) failOpen(it, "CANCELLED", "USB connection was cancelled.")
        }
        closeSession()
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        try {
            when (call.method) {
                "isSupported" -> result.success(supported)
                "devices" -> result.success(choices().map(PortChoice::toMap))
                "connect" -> connect(call.argument("id"), call.argument("baud"), result)
                "uploadFirmware" -> {
                    val fqbn = call.argument<String>("fqbn")
                        ?: throw IllegalArgumentException("Select a supported board before uploading.")
                    val firmware = FirmwareInput(fqbn, call.argument("hex"), call.argument<Map<Int, ByteArray>>("segments").orEmpty())
                    connect(call.argument("id"), 115200, result, firmware)
                }
                "write" -> write(call.argument<ByteArray>("data"), result)
                "disconnect" -> {
                    if (opening && pending?.firmware != null) {
                        result.error("BUSY", "Firmware upload is in progress.", null)
                    } else {
                        pending?.let { failOpen(it, "CANCELLED", "USB connection was cancelled.") }
                        closeSession()
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            result.error("USB_ERROR", error.message ?: "Could not access USB serial.", null)
        }
    }

    private fun choices(): List<PortChoice> {
        val usb = manager ?: return emptyList()
        if (!supported) return emptyList()
        return UsbSerialProber.getDefaultProber().findAllDrivers(usb).flatMap { driver ->
            val device = driver.device
            val name = device.productName?.takeIf { it.isNotBlank() }
                ?: "USB serial ${device.vendorId.toString(16).padStart(4, '0')}:${device.productId.toString(16).padStart(4, '0')}"
            driver.ports.map { port ->
                val label = if (driver.ports.size == 1) name else "$name (${port.portNumber + 1})"
                PortChoice(port, label)
            }
        }.sortedWith(compareBy(PortChoice::name, PortChoice::id))
    }

    private fun connect(id: String?, baud: Int?, result: MethodChannel.Result, firmware: FirmwareInput? = null) {
        val usb = manager
        if (usb == null || !supported) {
            result.error("UNSUPPORTED", "USB host mode is unavailable on this device.", null)
            return
        }
        if (id.isNullOrBlank() || baud == null || baud <= 0) {
            result.error("INVALID_ARGUMENT", "Select a USB port and a valid baud rate.", null)
            return
        }
        if (session != null || pending != null || opening) {
            result.error("BUSY", "Close the USB Serial Monitor or wait for the current USB operation.", null)
            return
        }
        val choice = choices().firstOrNull { it.id == id }
        if (choice == null) {
            result.error("DETACHED", "The selected USB port is no longer available.", null)
            return
        }

        val request = OpenRequest(choice, baud, result, firmware)
        pending = request
        try {
            if (usb.hasPermission(choice.device)) {
                open(request, usb)
                return
            }
            val requestCode = ++permissionRequestCode
            val permission = PendingIntent.getBroadcast(
                context,
                requestCode,
                Intent(permissionAction).setPackage(context.packageName).putExtra("requestCode", requestCode),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_ONE_SHOT,
            )
            request.permissionIntent = permission
            val timeout = Runnable {
                failOpen(request, "TIMEOUT", "The USB permission request timed out. Try connecting again.")
            }
            request.timeout = timeout
            main.postDelayed(timeout, 120_000)
            usb.requestPermission(choice.device, permission)
        } catch (error: Exception) {
            failOpen(request, "USB_ERROR", error.message ?: "Android could not request USB permission.")
        }
    }

    private fun onPermissionResult(requestCode: Int) {
        val usb = manager ?: return
        val request = pending ?: return
        if (request.permissionIntent == null || requestCode != permissionRequestCode) return
        clearPermission(request)
        try {
            // Check the actual device grant. An immutable callback needs no extras from Android.
            if (usb.hasPermission(request.choice.device)) open(request, usb)
            else failOpen(request, "PERMISSION_DENIED", "Allow USB access in the Android prompt to connect.")
        } catch (error: Exception) {
            failOpen(request, "USB_ERROR", error.message ?: "Could not confirm USB permission.")
        }
    }

    private fun clearPermission(request: OpenRequest) {
        request.permissionIntent?.cancel()
        request.permissionIntent = null
        request.timeout?.let(main::removeCallbacks)
        request.timeout = null
    }

    private fun failOpen(request: OpenRequest, code: String, message: String) {
        if (pending !== request) return
        pending = null
        request.cancelled = true
        clearPermission(request)
        request.result.error(code, message, null)
    }

    private fun open(request: OpenRequest, usb: UsbManager) {
        opening = true
        executor.execute {
            if (request.firmware != null) {
                uploadFirmware(request, usb, request.firmware)
                return@execute
            }
            val port = request.choice.port
            try {
                val connection = usb.openDevice(request.choice.device)
                    ?: throw IOException("Could not open the USB device.")
                try {
                    port.open(connection)
                    port.setParameters(request.baud, 8, UsbSerialPort.STOPBITS_1, UsbSerialPort.PARITY_NONE)
                    if (port.driver is CdcAcmSerialDriver &&
                        request.choice.device.vendorId != ESPRESSIF_VENDOR_ID &&
                        UsbSerialPort.ControlLine.DTR in port.supportedControlLines
                    ) {
                        port.dtr = true
                    }
                } catch (error: Exception) {
                    if (port.isOpen) runCatching { port.close() } else connection.close()
                    throw error
                }
            } catch (error: Exception) {
                main.post {
                    opening = false
                    failOpen(request, "OPEN_FAILED", error.message ?: "Could not configure the USB serial port.")
                }
                return@execute
            }
            main.post {
                opening = false
                if (pending !== request) {
                    runCatching { port.close() }
                    return@post
                }
                pending = null
                val opened = Session(request.choice)
                session = opened
                emit("connection", true)
                request.result.success(null)
                startReader(opened)
            }
        }
    }

    private fun uploadFirmware(request: OpenRequest, usb: UsbManager, firmware: FirmwareInput) {
        val failure = try {
            val image = UsbFirmware.parse(firmware.fqbn, firmware.hex, firmware.segments)
            val checkConnected = {
                if (request.cancelled) throw IOException("USB firmware upload was interrupted.")
            }
            checkConnected()
            val connection = usb.openDevice(request.choice.device)
                ?: throw IOException("Could not open the USB device for firmware upload.")
            val port = request.choice.port
            try {
                port.open(connection)
                val nativeEspUsb = request.choice.device.vendorId == ESPRESSIF_VENDOR_ID
                var lastPercent = -1
                image.upload(UsbFirmwareSerial(port), nativeEspUsb, checkConnected) { progress ->
                    if (progress >= 1) request.writeVerified = true
                    val percent = (progress * 100).toInt()
                    if (percent != lastPercent) {
                        lastPercent = percent
                        main.post { if (pending === request) emit("uploadProgress", progress) }
                    }
                }
            } finally {
                if (port.isOpen) runCatching { port.close() } else connection.close()
            }
            null
        } catch (error: Exception) {
            error
        }
        main.post {
            opening = false
            if (pending !== request) return@post
            if (failure != null) {
                val code = if (failure is IllegalArgumentException) "INVALID_FIRMWARE" else "UPLOAD_FAILED"
                failOpen(request, code, failure.message ?: "USB firmware upload failed.")
            } else {
                pending = null
                request.result.success(null)
            }
        }
    }

    private fun startReader(opened: Session) {
        Thread({
            val buffer = ByteArray(4096)
            try {
                while (opened.active) {
                    val count = opened.choice.port.read(buffer, IO_TIMEOUT_MS)
                    if (count > 0) {
                        val data = buffer.copyOf(count)
                        main.post { if (session === opened) emit("data", data) }
                    }
                }
            } catch (_: Exception) {
                main.post { if (session === opened) closeSession() }
            }
        }, "Arduino USB serial reader").start()
    }

    private fun write(data: ByteArray?, result: MethodChannel.Result) {
        val opened = session
        if (opened == null || data == null) {
            result.error("NOT_CONNECTED", "Open the USB serial port before sending data.", null)
            return
        }
        executor.execute {
            try {
                if (!opened.active) throw IOException("The USB serial port was closed.")
                opened.choice.port.write(data, WRITE_TIMEOUT_MS)
                main.post { result.success(null) }
            } catch (error: Exception) {
                main.post {
                    result.error("WRITE_FAILED", error.message ?: "Could not send serial data.", null)
                }
            }
        }
    }

    private fun closeSession() {
        val opened = session ?: return
        session = null
        opened.active = false
        executor.execute { runCatching { opened.choice.port.close() } }
        emit("connection", false)
    }

    private fun emit(type: String, data: Any? = null) {
        eventSink?.success(mapOf("type" to type, "data" to data))
    }

    fun dispose() {
        methods.setMethodCallHandler(null)
        events.setStreamHandler(null)
        eventSink = null
        if (supported) context.unregisterReceiver(receiver)
        pending?.let { failOpen(it, "CANCELLED", "USB connection was cancelled.") }
        closeSession()
        executor.shutdown()
    }
}

private class UsbFirmwareSerial(private val port: UsbSerialPort) : FirmwareSerial {
    private val controlLines = port.supportedControlLines

    override fun baud(rate: Int) = port.setParameters(rate, 8, UsbSerialPort.STOPBITS_1, UsbSerialPort.PARITY_NONE)

    override fun dtr(active: Boolean) {
        if (UsbSerialPort.ControlLine.DTR in controlLines) port.dtr = active
    }

    override fun rts(active: Boolean) {
        if (UsbSerialPort.ControlLine.RTS in controlLines) port.rts = active
    }

    override fun purgeInput() {
        try {
            port.purgeHwBuffers(false, true)
        } catch (_: UnsupportedOperationException) {
            val discard = ByteArray(512)
            repeat(3) { if (port.read(discard, 10) == 0) return }
        }
    }

    override fun write(data: ByteArray) = port.write(data, 2000)

    override fun read(buffer: ByteArray, timeoutMs: Int): Int = port.read(buffer, timeoutMs)
}
