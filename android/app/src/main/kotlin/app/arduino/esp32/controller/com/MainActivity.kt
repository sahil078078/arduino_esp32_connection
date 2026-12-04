package app.arduino.esp32.controller.com

import android.app.Activity
import android.Manifest
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothClass
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.bluetooth.le.BluetoothLeScanner
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.io.InputStreamReader
import java.io.OutputStream
import java.util.Locale
import java.util.UUID

class MainActivity : FlutterActivity() {
    private val CHANNEL_NAME = "app.arduino.esp32.controller.com/bluetooth"
    private val SPP_UUID: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")

    private var channel: MethodChannel? = null
    private var usbSerialChannel: UsbSerialChannel? = null
    private var arduinoCompilerChannel: ArduinoCompilerChannel? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    private val bluetoothAdapter: BluetoothAdapter? by lazy {
        val bluetoothManager = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        bluetoothManager?.adapter
    }

    private var discoveryReceiver: BroadcastReceiver? = null
    private var bleScanCallback: ScanCallback? = null
    private var bleScanner: BluetoothLeScanner? = null
    private val classicScanTimeout = Runnable { advanceToBleScan() }
    private val bleScanTimeout = Runnable {
        stopBleScan()
        channel?.invokeMethod("onDiscoveryFinished", null)
    }
    private val discoveredDevices = mutableMapOf<String, Map<String, Any>>()
    private val scannedDevices = mutableMapOf<String, BluetoothDevice>()
    private var bleConnection: BleUartConnection? = null
    private var pendingBleResult: MethodChannel.Result? = null

    private var activeSocket: BluetoothSocket? = null
    private var outputStream: OutputStream? = null
    private var readThread: Thread? = null
    private var pendingConnection: BluetoothConnectionAttempt? = null
    private val pendingBluetoothPermissions = mutableListOf<Pair<Boolean, MethodChannel.Result>>()
    private val REQUEST_BT_PERMISSIONS = 1001

    private class BluetoothConnectionAttempt(val result: MethodChannel.Result) {
        private var socket: BluetoothSocket? = null
        @Volatile var cancelled = false
            private set

        @Synchronized
        fun use(candidate: BluetoothSocket): Boolean {
            if (cancelled) return false
            socket = candidate
            return true
        }

        @Synchronized
        fun cancel() {
            cancelled = true
            try { socket?.close() } catch (_: IOException) {}
            socket = null
        }
    }

    private var speechRecognizer: SpeechRecognizer? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        usbSerialChannel = UsbSerialChannel(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        arduinoCompilerChannel = ArduinoCompilerChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_NAME)
        channel?.setMethodCallHandler { call: MethodCall, result: MethodChannel.Result ->
            when (call.method) {
                "isBluetoothAvailable" -> {
                    result.success(bluetoothAdapter != null)
                }
                "isBluetoothEnabled" -> {
                    result.success(isAdapterEnabled())
                }
                "requestEnableBluetooth" -> {
                    requestEnableBluetooth(result)
                }
                "requestPermissions" -> {
                    requestBluetoothPermissions(call.argument<Boolean>("discovery") == true, result)
                }
                "getBondedDevices" -> {
                    val devices = getBondedDevices()
                    result.success(devices)
                }
                "startDiscovery" -> {
                    startDiscovery(result)
                }
                "stopDiscovery" -> {
                    stopDiscovery()
                    result.success(true)
                }
                "connect" -> {
                    val address = call.argument<String>("address")
                    val pin = call.argument<String>("pin")
                    if (address.isNullOrEmpty()) {
                        result.error("INVALID_ARG", "Device address is required", null)
                    } else {
                        try {
                            connectToDevice(address, pin, call.argument<Boolean>("preferBle") == true, result)
                        } catch (_: SecurityException) {
                            result.error("PERMISSION_DENIED", "Allow Nearby devices in Android to connect.", null)
                        }
                    }
                }
                "disconnect" -> {
                    cancelPendingConnection()
                    disconnectInternal()
                    result.success(true)
                }
                "sendData" -> {
                    val data = call.argument<String>("data") ?: ""
                    sendData(data, result)
                }
                "startSpeechRecognition" -> {
                    startSpeechRecognition(result)
                }
                "stopSpeechRecognition" -> {
                    stopSpeechRecognition(result)
                }
                "startGoogleVoiceDialog" -> {
                    startGoogleVoiceDialog(result)
                }
                else -> {
                    result.notImplemented()
                }
            }
        }

        registerBluetoothStateReceiver()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        stopDiscovery()
        cancelPendingConnection()
        disconnectInternal()
        channel?.setMethodCallHandler(null)
        channel = null
        arduinoCompilerChannel?.dispose()
        arduinoCompilerChannel = null
        usbSerialChannel?.dispose()
        usbSerialChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun bluetoothPermissions(discovery: Boolean): List<String> =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            listOf(Manifest.permission.BLUETOOTH_CONNECT) +
                if (discovery) listOf(Manifest.permission.BLUETOOTH_SCAN) else emptyList()
        } else if (discovery) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                listOf(Manifest.permission.ACCESS_FINE_LOCATION)
            } else {
                listOf(Manifest.permission.ACCESS_COARSE_LOCATION)
            }
        } else {
            emptyList()
        }

    private fun missingBluetoothPermissions(discovery: Boolean) =
        bluetoothPermissions(discovery).filter {
            ContextCompat.checkSelfPermission(this, it) != PackageManager.PERMISSION_GRANTED
        }

    private fun isAdapterEnabled() = runCatching { bluetoothAdapter?.isEnabled == true }.getOrDefault(false)

    private fun requestBluetoothPermissions(discovery: Boolean, result: MethodChannel.Result) {
        val missing = missingBluetoothPermissions(discovery)
        if (missing.isEmpty()) {
            result.success(true)
            return
        }
        pendingBluetoothPermissions.add(discovery to result)
        if (pendingBluetoothPermissions.size == 1) {
            ActivityCompat.requestPermissions(this, missing.toTypedArray(), REQUEST_BT_PERMISSIONS)
        }
    }

    private fun isRelevantBluetoothDevice(dev: BluetoothDevice): Boolean {
        val name = dev.name?.lowercase() ?: ""
        // Always include devices with hardware/controller keywords
        if (name.contains("hc-") || name.contains("hc0") || 
            name.contains("esp") || name.contains("arduino") || 
            name.contains("serial") || name.contains("robot") || 
            name.contains("car") || name.contains("controller") || 
            name.contains("spp") || name.contains("uart") || 
            name.contains("ble") || name.contains("diy")) {
            return true
        }

        // Filter out non-serial devices: headphones, earbuds, car audio, smartwatches, and other phones
        val major = dev.bluetoothClass?.majorDeviceClass
        if (major == BluetoothClass.Device.Major.AUDIO_VIDEO ||
            major == BluetoothClass.Device.Major.WEARABLE ||
            major == BluetoothClass.Device.Major.PHONE) {
            return false
        }
        return true
    }

    private fun bluetoothDeviceInfo(
        device: BluetoothDevice, name: String? = device.name, rssi: Int = -55, advertisesUart: Boolean = false,
    ): Map<String, Any> = mapOf(
        "address" to device.address,
        "name" to (name?.takeIf { it.isNotBlank() } ?: "BT Device (" + device.address.takeLast(5) + ")"),
        "isPaired" to (device.bondState == BluetoothDevice.BOND_BONDED),
        "rssi" to rssi,
        "preferBle" to (advertisesUart || device.type == BluetoothDevice.DEVICE_TYPE_LE),
    )

    private fun getBondedDevices(): List<Map<String, Any>> {
        if (missingBluetoothPermissions(discovery = false).isNotEmpty()) return emptyList()
        return try {
            bluetoothAdapter?.bondedDevices.orEmpty()
                .filter(::isRelevantBluetoothDevice)
                .map { bluetoothDeviceInfo(it) }
        } catch (_: SecurityException) {
            emptyList()
        }
    }

    private fun emitDiscoveredDevice(info: Map<String, Any>) {
        val address = info.getValue("address") as String
        val previous = discoveredDevices[address]
        val device = if (previous?.get("preferBle") == true) info + ("preferBle" to true) else info
        if (device != previous) {
            discoveredDevices[address] = device
            channel?.invokeMethod("onDeviceDiscovered", device)
        }
    }

    private fun startDiscovery(result: MethodChannel.Result) {
        if (missingBluetoothPermissions(discovery = true).isNotEmpty()) {
            result.error("PERMISSION_DENIED", "Allow Bluetooth discovery permission to scan.", null)
            return
        }
        val adapter = bluetoothAdapter
        if (adapter == null || !isAdapterEnabled()) {
            result.error("BLUETOOTH_OFF", "Turn on Bluetooth to scan.", null)
            return
        }
        stopDiscovery()
        discoveredDevices.clear()
        scannedDevices.clear()
        getBondedDevices().forEach(::emitDiscoveredDevice)

        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent) {
                if (discoveryReceiver !== this) return
                if (missingBluetoothPermissions(discovery = true).isNotEmpty()) return
                when (intent.action) {
                    BluetoothDevice.ACTION_FOUND -> {
                        val device = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
                        } else {
                            @Suppress("DEPRECATION")
                            intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE)
                        }
                        val rssi = intent.getShortExtra(BluetoothDevice.EXTRA_RSSI, -55).toInt()
                        if (device != null && isRelevantBluetoothDevice(device)) {
                            scannedDevices[device.address] = device
                            emitDiscoveredDevice(bluetoothDeviceInfo(device, rssi = rssi))
                        }
                    }
                    BluetoothAdapter.ACTION_DISCOVERY_FINISHED -> {
                        if (!adapter.isDiscovering) advanceToBleScan()
                    }
                }
            }
        }
        val classicStarted = runCatching {
            val filter = IntentFilter().apply {
                addAction(BluetoothDevice.ACTION_FOUND)
                addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED)
            }
            ContextCompat.registerReceiver(this, receiver, filter, ContextCompat.RECEIVER_EXPORTED)
            discoveryReceiver = receiver
            adapter.startDiscovery()
        }.getOrDefault(false)
        if (classicStarted) {
            mainHandler.postDelayed(classicScanTimeout, 18_000)
            result.success(true)
            return
        }
        unregisterDiscoveryReceiver()
        if (startBleScan(adapter)) {
            result.success(true)
        } else {
            val message = if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
                "Bluetooth scan could not start. Turn on Location and try again. Paired devices can still connect."
            } else {
                "Bluetooth scan could not start. Try again or pair from Android Bluetooth settings."
            }
            result.error("DISCOVERY_ERROR", message, null)
        }
    }

    private fun advanceToBleScan() {
        stopClassicScan()
        if (bluetoothAdapter?.let(::startBleScan) != true) {
            channel?.invokeMethod("onDiscoveryFinished", null)
        }
    }

    private fun startBleScan(adapter: BluetoothAdapter): Boolean {
        val scanner = runCatching { adapter.bluetoothLeScanner }.getOrNull() ?: return false
        val callback = object : ScanCallback() {
            override fun onScanResult(callbackType: Int, result: ScanResult) {
                mainHandler.post {
                    if (bleScanCallback !== this) return@post
                    if (missingBluetoothPermissions(discovery = true).isNotEmpty()) return@post
                    val device = result.device
                    val advertisement = result.scanRecord
                    val advertisedUart = advertisement?.serviceUuids.orEmpty().any { it.uuid == BleUartConnection.SERVICE }
                    val name = advertisement?.deviceName ?: device.name
                    if (advertisedUart || (!name.isNullOrBlank() && isRelevantBluetoothDevice(device))) {
                        scannedDevices[device.address] = device
                        emitDiscoveredDevice(bluetoothDeviceInfo(device, name, result.rssi, advertisedUart))
                    }
                }
            }

            override fun onScanFailed(errorCode: Int) {
                mainHandler.post {
                    if (bleScanCallback !== this) return@post
                    stopBleScan()
                    channel?.invokeMethod(
                        "onDiscoveryFinished",
                        "BLE scan could not complete. Try scanning again in a few seconds.",
                    )
                }
            }
        }
        bleScanner = scanner
        bleScanCallback = callback
        return try {
            val settings = ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build()
            scanner.startScan(null, settings, callback)
            mainHandler.postDelayed(bleScanTimeout, 10_000)
            true
        } catch (_: Exception) {
            stopBleScan()
            false
        }
    }

    private fun unregisterDiscoveryReceiver() {
        val receiver = discoveryReceiver ?: return
        discoveryReceiver = null
        try { unregisterReceiver(receiver) } catch (_: IllegalArgumentException) {}
    }

    private fun stopBleScan() {
        mainHandler.removeCallbacks(bleScanTimeout)
        val scanner = bleScanner
        val callback = bleScanCallback
        bleScanner = null
        bleScanCallback = null
        if (callback != null) runCatching { scanner?.stopScan(callback) }
    }

    private fun stopClassicScan() {
        mainHandler.removeCallbacks(classicScanTimeout)
        unregisterDiscoveryReceiver()
        try { bluetoothAdapter?.cancelDiscovery() } catch (_: SecurityException) {}
    }

    private fun stopDiscovery() {
        stopClassicScan()
        stopBleScan()
    }

    private fun connectToDevice(address: String, pin: String?, preferBle: Boolean, result: MethodChannel.Result) {
        if (missingBluetoothPermissions(discovery = false).isNotEmpty()) {
            result.error("PERMISSION_DENIED", "Allow Nearby devices in Android to connect.", null)
            return
        }
        val adapter = bluetoothAdapter
        if (adapter == null || !isAdapterEnabled()) {
            result.error("BLUETOOTH_OFF", "Turn on phone Bluetooth before connecting.", null)
            return
        }
        if (!BluetoothAdapter.checkBluetoothAddress(address)) {
            result.error("INVALID_ADDRESS", "Scan again to get a valid Bluetooth device address.", null)
            return
        }
        // Keep the scan result's address type when connecting to a BLE peripheral.
        val device = scannedDevices[address] ?: adapter.getRemoteDevice(address)
        if (pendingConnection != null || pendingBleResult != null) {
            result.error("BUSY", "A Bluetooth connection is already in progress.", null)
            return
        }
        stopDiscovery()
        if (activeSocket != null || bleConnection != null) {
            disconnectInternal()
            channel?.invokeMethod("onConnectionStateChanged", mapOf("connected" to false))
        }
        if (preferBle || device.type == BluetoothDevice.DEVICE_TYPE_LE) {
            connectBle(device, result)
            return
        }
        val attempt = BluetoothConnectionAttempt(result)
        pendingConnection = attempt
        val paired = device.bondState == BluetoothDevice.BOND_BONDED
        val pairingReceiver = if (!paired && !pin.isNullOrBlank()) {
            registerPairingPin(device, pin)
        } else {
            null
        }
        Thread {
            var socket: BluetoothSocket? = null
            var failure: Exception? = null
            try {
                // Secure RFCOMM lets Android present its pairing prompt for a new device.
                val connectionModes = if (paired) listOf(false, true) else listOf(true, false)
                for (secure in connectionModes) {
                    if (attempt.cancelled) break
                    try {
                        socket = openRfcommSocket(device, secure, attempt, if (secure && !paired) 60_000 else 12_000)
                        break
                    } catch (error: Exception) {
                        failure = error
                    }
                }
            } finally {
                mainHandler.post {
                    pairingReceiver?.let {
                        try { unregisterReceiver(it) } catch (_: IllegalArgumentException) {}
                    }
                    if (pendingConnection === attempt) {
                        pendingConnection = null
                        val connectedSocket = socket
                        if (connectedSocket == null) {
                            val bondedNow = runCatching { device.bondState == BluetoothDevice.BOND_BONDED }.getOrDefault(false)
                            val message = if (!paired && !bondedNow) {
                                "Bluetooth pairing did not finish. Pair this module in Android Bluetooth settings, then retry."
                            } else {
                                "Could not open the module's serial connection. Check that it has power, is free to connect, and uses Classic SPP."
                            }
                            attempt.result.error("CONNECT_FAILED", message, failure?.message)
                        } else {
                            adoptConnection(connectedSocket, attempt.result)
                        }
                    } else {
                        try { socket?.close() } catch (_: IOException) {}
                    }
                }
            }
        }.start()
    }

    private fun registerPairingPin(device: BluetoothDevice, pin: String): BroadcastReceiver? {
        val receiver = object : BroadcastReceiver() {
            @Suppress("DEPRECATION")
            override fun onReceive(context: Context, intent: Intent) {
                if (intent.action != BluetoothDevice.ACTION_PAIRING_REQUEST) return
                val requester = intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE)
                if (requester?.address == device.address) {
                    runCatching { requester.setPin(pin.toByteArray(Charsets.UTF_8)) }
                }
            }
        }
        return try {
            ContextCompat.registerReceiver(
                this, receiver, IntentFilter(BluetoothDevice.ACTION_PAIRING_REQUEST),
                ContextCompat.RECEIVER_EXPORTED,
            )
            receiver
        } catch (_: SecurityException) {
            null
        }
    }

    private fun openRfcommSocket(
        device: BluetoothDevice, secure: Boolean, attempt: BluetoothConnectionAttempt, timeoutMs: Long,
    ): BluetoothSocket {
        val socket = if (secure) device.createRfcommSocketToServiceRecord(SPP_UUID)
            else device.createInsecureRfcommSocketToServiceRecord(SPP_UUID)
        val deadline = Runnable { try { socket.close() } catch (_: IOException) {} }
        try {
            if (!attempt.use(socket)) throw IOException("Bluetooth connection was cancelled.")
            mainHandler.postDelayed(deadline, timeoutMs)
            socket.connect()
            return socket
        } catch (error: Exception) {
            try { socket.close() } catch (_: IOException) {}
            throw error
        } finally {
            mainHandler.removeCallbacks(deadline)
        }
    }

    private fun adoptConnection(socket: BluetoothSocket, result: MethodChannel.Result) {
        try {
            val input = InputStreamReader(socket.inputStream, Charsets.UTF_8)
            outputStream = socket.outputStream
            activeSocket = socket
            val isPaired = runCatching { socket.remoteDevice.bondState == BluetoothDevice.BOND_BONDED }.getOrDefault(false)
            result.success(mapOf("transport" to "spp", "isPaired" to isPaired))
            readThread = Thread {
                val buffer = CharArray(1024)
                try {
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break
                        if (count == 0) continue
                        val message = String(buffer, 0, count)
                        mainHandler.post {
                            if (activeSocket === socket) channel?.invokeMethod("onDataReceived", message)
                        }
                    }
                } catch (_: IOException) {
                    // Closing the stream ends the same session as EOF.
                } finally {
                    mainHandler.post {
                        if (activeSocket === socket) {
                            disconnectInternal()
                            channel?.invokeMethod("onConnectionStateChanged", mapOf(
                                "connected" to false, "error" to "Bluetooth connection closed. Tap Connect to retry.",
                            ))
                        }
                    }
                }
            }.apply { start() }
        } catch (error: Exception) {
            try { socket.close() } catch (_: IOException) {}
            result.error("CONNECT_FAILED", "Could not open the Bluetooth serial streams.", error.message)
        }
    }

    private fun connectBle(device: BluetoothDevice, result: MethodChannel.Result) {
        pendingBleResult = result
        val connection = BleUartConnection(
            applicationContext,
            mainHandler,
            onReady = {
                val isPaired = runCatching { device.bondState == BluetoothDevice.BOND_BONDED }.getOrDefault(false)
                pendingBleResult?.success(mapOf("transport" to "ble", "isPaired" to isPaired))
                pendingBleResult = null
            },
            onText = { channel?.invokeMethod("onDataReceived", it) },
            onError = {
                bleConnection = null
                val pending = pendingBleResult
                pendingBleResult = null
                if (pending == null) {
                    channel?.invokeMethod("onConnectionStateChanged", mapOf("connected" to false, "error" to it))
                } else {
                    pending.error("BLE_CONNECT_FAILED", it, null)
                }
            },
        )
        bleConnection = connection
        connection.connect(device)
    }

    private fun cancelPendingConnection() {
        pendingBleResult?.error("CONNECT_CANCELLED", "Bluetooth connection was cancelled.", null)
        pendingBleResult = null
        val attempt = pendingConnection ?: return
        pendingConnection = null
        attempt.cancel()
        attempt.result.error("CONNECT_CANCELLED", "Bluetooth connection was cancelled.", null)
    }

    private fun sendData(data: String, result: MethodChannel.Result) {
        val ble = bleConnection
        if (ble != null) {
            ble.send(data.toByteArray(Charsets.UTF_8)) { sent ->
                if (sent) result.success(true)
                else result.error("SEND_ERROR", "BLE data could not be sent.", null)
            }
            return
        }
        val stream = outputStream
        if (stream == null) {
            result.error("NOT_CONNECTED", "Bluetooth is not connected", null)
            return
        }
        Thread {
            try {
                synchronized(stream) {
                    stream.write(data.toByteArray(Charsets.UTF_8))
                    stream.flush()
                }
                mainHandler.post { result.success(true) }
            } catch (error: Exception) {
                mainHandler.post { result.error("SEND_ERROR", error.message, null) }
            }
        }.start()
    }

    // Voice Command Speech Recognition
    private fun getGoogleRecognitionComponent(): ComponentName? {
        return try {
            ComponentName(
                "com.google.android.googlequicksearchbox",
                "com.google.android.voicesearch.serviceapi.GoogleRecognitionService"
            )
        } catch (_: Exception) {
            null
        }
    }

    private fun startSpeechRecognition(result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.RECORD_AUDIO), 1002)
            result.error("PERMISSION_DENIED", "Microphone permission required for Voice Commands", null)
            return
        }

        mainHandler.post {
            try {
                speechRecognizer?.destroy()
                val googleComp = getGoogleRecognitionComponent()
                speechRecognizer = try {
                    if (googleComp != null) {
                        SpeechRecognizer.createSpeechRecognizer(this, googleComp)
                    } else {
                        SpeechRecognizer.createSpeechRecognizer(this)
                    }
                } catch (_: Exception) {
                    SpeechRecognizer.createSpeechRecognizer(this)
                }

                speechRecognizer?.setRecognitionListener(object : RecognitionListener {
                    override fun onReadyForSpeech(params: Bundle?) {
                        channel?.invokeMethod("onSpeechStatus", "LISTENING")
                    }
                    override fun onBeginningOfSpeech() {}
                    override fun onRmsChanged(rmsdB: Float) {
                        channel?.invokeMethod("onSpeechRms", rmsdB)
                    }
                    override fun onBufferReceived(buffer: ByteArray?) {}
                    override fun onEndOfSpeech() {
                        channel?.invokeMethod("onSpeechStatus", "PROCESSING")
                    }
                    override fun onError(error: Int) {
                        val msg = when (error) {
                            SpeechRecognizer.ERROR_NO_MATCH -> "No voice match found"
                            SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "Speech timeout"
                            SpeechRecognizer.ERROR_AUDIO -> "Audio recording error"
                            SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> "Recognizer busy"
                            else -> "Speech recognition error ($error)"
                        }
                        channel?.invokeMethod("onSpeechError", msg)
                        channel?.invokeMethod("onSpeechStatus", "IDLE")
                    }
                    override fun onResults(results: Bundle?) {
                        val matches = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                        val text = matches?.firstOrNull() ?: ""
                        if (text.isNotBlank()) {
                            channel?.invokeMethod("onSpeechResult", text)
                        }
                        channel?.invokeMethod("onSpeechStatus", "IDLE")
                    }
                    override fun onPartialResults(partialResults: Bundle?) {
                        val matches = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                        val text = matches?.firstOrNull() ?: ""
                        if (text.isNotBlank()) {
                            channel?.invokeMethod("onSpeechPartial", text)
                        }
                    }
                    override fun onEvent(eventType: Int, params: Bundle?) {}
                })

                val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                    putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                    putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, packageName)
                    putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                    putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5)
                    putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, false)
                    // Quick silence detection for short single words like "one", "zero", "on", "off"
                    putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_COMPLETE_SILENCE_LENGTH_MILLIS, 800L)
                    putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_POSSIBLY_COMPLETE_SILENCE_LENGTH_MILLIS, 800L)
                    // Allow ultra-short single-syllable commands (no 2-second minimum block)
                    putExtra(RecognizerIntent.EXTRA_SPEECH_INPUT_MINIMUM_LENGTH_MILLIS, 100L)
                }
                speechRecognizer?.startListening(intent)
                result.success(true)
            } catch (e: Exception) {
                result.error("SPEECH_ERROR", e.message, null)
            }
        }
    }

    private fun stopSpeechRecognition(result: MethodChannel.Result) {
        mainHandler.post {
            try {
                speechRecognizer?.stopListening()
                result.success(true)
            } catch (e: Exception) {
                result.error("SPEECH_ERROR", e.message, null)
            }
        }
    }

    private val REQUEST_SPEECH_INPUT = 1004

    private fun startGoogleVoiceDialog(result: MethodChannel.Result) {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            ActivityCompat.requestPermissions(this, arrayOf(Manifest.permission.RECORD_AUDIO), 1002)
            result.error("PERMISSION_DENIED", "Microphone permission required for Voice Commands", null)
            return
        }

        try {
            val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                putExtra(RecognizerIntent.EXTRA_PROMPT, "Speak command (e.g. 'one', 'zero', 'on', 'off')...")
                putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5)
                putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, false)
            }
            startActivityForResult(intent, REQUEST_SPEECH_INPUT)
            channel?.invokeMethod("onSpeechStatus", "LISTENING")
            result.success(true)
        } catch (e: Exception) {
            result.error("GOOGLE_VOICE_ERROR", e.message, null)
        }
    }

    private val REQUEST_ENABLE_BT = 1003
    private var pendingEnableBtResult: MethodChannel.Result? = null
    private var btStateReceiver: BroadcastReceiver? = null

    private fun requestEnableBluetooth(result: MethodChannel.Result) {
        if (bluetoothAdapter == null) {
            result.error("NO_BT_ADAPTER", "Bluetooth is not supported on this device", null)
            return
        }
        if (missingBluetoothPermissions(discovery = false).isNotEmpty()) {
            result.error("PERMISSION_DENIED", "Allow Nearby devices in Android to use Bluetooth.", null)
            return
        }
        if (isAdapterEnabled()) {
            result.success(true)
            return
        }
        if (pendingEnableBtResult != null) {
            result.error("BUSY", "The Bluetooth enable prompt is already open.", null)
            return
        }
        pendingEnableBtResult = result
        try {
            val enableBtIntent = Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE)
            startActivityForResult(enableBtIntent, REQUEST_ENABLE_BT)
        } catch (e: Exception) {
            pendingEnableBtResult = null
            result.error("ENABLE_ERROR", e.message, null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        arduinoCompilerChannel?.onActivityResult(requestCode, resultCode)
        if (requestCode == REQUEST_ENABLE_BT) {
            val isEnabled = (resultCode == Activity.RESULT_OK) || isAdapterEnabled()
            pendingEnableBtResult?.success(isEnabled)
            pendingEnableBtResult = null
            channel?.invokeMethod("onBluetoothStateChanged", isEnabled)
        } else if (requestCode == REQUEST_SPEECH_INPUT) {
            if (resultCode == Activity.RESULT_OK && data != null) {
                val matches = data.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
                val text = matches?.firstOrNull() ?: ""
                if (text.isNotBlank()) {
                    channel?.invokeMethod("onSpeechResult", text)
                }
            }
            channel?.invokeMethod("onSpeechStatus", "IDLE")
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        arduinoCompilerChannel?.onRequestPermissionsResult(requestCode)
        if (requestCode == REQUEST_BT_PERMISSIONS) {
            val requests = pendingBluetoothPermissions.toList()
            pendingBluetoothPermissions.clear()
            for ((discovery, result) in requests) {
                result.success(missingBluetoothPermissions(discovery).isEmpty())
            }
        }
    }

    private fun registerBluetoothStateReceiver() {
        if (btStateReceiver != null) return
        btStateReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                if (intent?.action == BluetoothAdapter.ACTION_STATE_CHANGED) {
                    val state = intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, BluetoothAdapter.ERROR)
                    val isEnabled = state == BluetoothAdapter.STATE_ON
                    if (state == BluetoothAdapter.STATE_OFF) {
                        stopDiscovery()
                        cancelPendingConnection()
                        disconnectInternal()
                    }
                    if (state == BluetoothAdapter.STATE_ON || state == BluetoothAdapter.STATE_OFF) {
                        channel?.invokeMethod("onBluetoothStateChanged", isEnabled)
                    }
                }
            }
        }
        try {
            val filter = IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED)
            ContextCompat.registerReceiver(this, btStateReceiver, filter, ContextCompat.RECEIVER_EXPORTED)
        } catch (_: Exception) {}
    }

    private fun disconnectInternal() {
        bleConnection?.close()
        bleConnection = null
        val socket = activeSocket
        activeSocket = null
        outputStream = null
        readThread?.interrupt()
        readThread = null
        try { socket?.close() } catch (_: IOException) {}
    }

    override fun onDestroy() {
        stopDiscovery()
        cancelPendingConnection()
        disconnectInternal()
        for ((_, result) in pendingBluetoothPermissions) result.success(false)
        pendingBluetoothPermissions.clear()
        pendingEnableBtResult?.success(false)
        pendingEnableBtResult = null
        try {
            btStateReceiver?.let { unregisterReceiver(it) }
            btStateReceiver = null
        } catch (_: Exception) {}
        try { speechRecognizer?.destroy() } catch (_: Exception) {}
        speechRecognizer = null
        super.onDestroy()
    }
}
