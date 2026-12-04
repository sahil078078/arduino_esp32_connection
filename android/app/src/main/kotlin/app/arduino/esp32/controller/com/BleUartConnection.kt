package app.arduino.esp32.controller.com

import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothProfile
import android.bluetooth.BluetoothStatusCodes
import android.content.Context
import android.os.Build
import android.os.Handler
import java.nio.ByteBuffer
import java.nio.CharBuffer
import java.nio.charset.CodingErrorAction
import java.util.ArrayDeque
import java.util.UUID

/** A BLE serial link using the UART service in Espressif's Arduino BLE example. */
internal class BleUartConnection(
    private val context: Context,
    private val main: Handler,
    private val onReady: () -> Unit,
    private val onText: (String) -> Unit,
    private val onError: (String) -> Unit,
) : BluetoothGattCallback() {
    companion object {
        val SERVICE: UUID = UUID.fromString("6e400001-b5a3-f393-e0a9-e50e24dcca9e")
        private val RX = UUID.fromString("6e400002-b5a3-f393-e0a9-e50e24dcca9e")
        private val TX = UUID.fromString("6e400003-b5a3-f393-e0a9-e50e24dcca9e")
        private val CCCD = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
        private const val CHUNK_SIZE = 20 // The default ATT payload without an MTU exchange.
    }

    private class Write(val data: ByteArray, val done: (Boolean) -> Unit, var offset: Int = 0)

    private var gatt: BluetoothGatt? = null
    private var rx: BluetoothGattCharacteristic? = null
    private var ready = false
    private val writes = ArrayDeque<Write>()
    private val connectTimeout = Runnable { fail("BLE serial setup timed out. Keep the board nearby and try again.") }
    private val writeTimeout = Runnable { fail("The board stopped responding to BLE writes. Reconnect to try again.") }
    private val decoder = Charsets.UTF_8.newDecoder()
        .onMalformedInput(CodingErrorAction.REPLACE)
        .onUnmappableCharacter(CodingErrorAction.REPLACE)
    private var remaining = ByteArray(0)

    fun connect(device: BluetoothDevice) {
        gatt = runCatching { device.connectGatt(context, false, this, BluetoothDevice.TRANSPORT_LE) }.getOrNull()
        if (gatt == null) fail("Could not start BLE connection. Check Nearby devices access and try again.")
        else main.postDelayed(connectTimeout, 20_000)
    }

    fun close() {
        main.removeCallbacks(connectTimeout)
        main.removeCallbacks(writeTimeout)
        ready = false
        val current = gatt
        gatt = null
        runCatching { current?.disconnect() }
        runCatching { current?.close() }
        while (writes.isNotEmpty()) writes.removeFirst().done(false)
    }

    private fun fail(message: String) {
        close()
        onError(message)
    }

    override fun onConnectionStateChange(client: BluetoothGatt, status: Int, newState: Int) {
        main.post {
            if (gatt !== client) return@post
            if (status == BluetoothGatt.GATT_SUCCESS && newState == BluetoothProfile.STATE_CONNECTED) {
                if (!runCatching { client.discoverServices() }.getOrDefault(false)) {
                    fail("Could not discover the board's BLE services. Try reconnecting.")
                }
            } else if (status != BluetoothGatt.GATT_SUCCESS || newState == BluetoothProfile.STATE_DISCONNECTED) {
                fail("The BLE link disconnected. Check that the board is powered and available, then reconnect.")
            }
        }
    }

    override fun onServicesDiscovered(client: BluetoothGatt, status: Int) {
        main.post {
            if (gatt !== client) return@post
            if (status != BluetoothGatt.GATT_SUCCESS) {
                fail("BLE service discovery failed. Try reconnecting to the board.")
                return@post
            }
            val service = client.getService(SERVICE)
            val input = service?.getCharacteristic(RX)
            val output = service?.getCharacteristic(TX)
            val descriptor = output?.getDescriptor(CCCD)
            if (input == null || output == null || descriptor == null ||
                input.properties and (BluetoothGattCharacteristic.PROPERTY_WRITE or
                    BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE) == 0
            ) {
                fail("This BLE device has no supported UART service. On ESP32, run a BLE UART sketch and scan again.")
                return@post
            }
            val subscription = when {
                output.properties and BluetoothGattCharacteristic.PROPERTY_NOTIFY != 0 ->
                    BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                output.properties and BluetoothGattCharacteristic.PROPERTY_INDICATE != 0 ->
                    BluetoothGattDescriptor.ENABLE_INDICATION_VALUE
                else -> null
            }
            if (subscription == null || !subscribe(client, output, descriptor, subscription)) {
                fail("Could not subscribe to the board's BLE serial output. Try reconnecting.")
                return@post
            }
            rx = input
        }
    }

    @Suppress("DEPRECATION")
    private fun subscribe(
        client: BluetoothGatt, output: BluetoothGattCharacteristic, descriptor: BluetoothGattDescriptor, data: ByteArray,
    ): Boolean = runCatching {
        client.setCharacteristicNotification(output, true) &&
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                client.writeDescriptor(descriptor, data) == BluetoothStatusCodes.SUCCESS
            } else {
                descriptor.value = data
                client.writeDescriptor(descriptor)
            }
    }.getOrDefault(false)

    override fun onDescriptorWrite(client: BluetoothGatt, descriptor: BluetoothGattDescriptor, status: Int) {
        main.post {
            if (gatt !== client || ready || descriptor.uuid != CCCD || descriptor.characteristic.uuid != TX) return@post
            if (status != BluetoothGatt.GATT_SUCCESS) {
                fail("The board rejected BLE serial notifications. Try reconnecting.")
                return@post
            }
            main.removeCallbacks(connectTimeout)
            ready = true
            onReady()
        }
    }

    fun send(data: ByteArray, done: (Boolean) -> Unit) {
        if (!ready || writes.size >= 16) {
            done(false)
            return
        }
        if (data.isEmpty()) {
            done(true)
            return
        }
        writes.addLast(Write(data, done))
        if (writes.size == 1) writeNext()
    }

    @Suppress("DEPRECATION")
    private fun writeNext() {
        val write = writes.peekFirst() ?: return
        val client = gatt ?: return
        val characteristic = rx ?: return
        val end = minOf(write.offset + CHUNK_SIZE, write.data.size)
        val chunk = write.data.copyOfRange(write.offset, end)
        val writeType = if (characteristic.properties and BluetoothGattCharacteristic.PROPERTY_WRITE != 0) {
            BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
        } else {
            BluetoothGattCharacteristic.WRITE_TYPE_NO_RESPONSE
        }
        val started = runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                client.writeCharacteristic(characteristic, chunk, writeType) == BluetoothStatusCodes.SUCCESS
            } else {
                characteristic.writeType = writeType
                characteristic.value = chunk
                client.writeCharacteristic(characteristic)
            }
        }.getOrDefault(false)
        if (!started) {
            fail("Could not send data over BLE. Reconnect to try again.")
            return
        }
        write.offset = end
        main.postDelayed(writeTimeout, 8_000)
    }

    override fun onCharacteristicWrite(client: BluetoothGatt, characteristic: BluetoothGattCharacteristic, status: Int) {
        main.post {
            if (gatt !== client || characteristic.uuid != RX) return@post
            val write = writes.peekFirst() ?: return@post
            main.removeCallbacks(writeTimeout)
            if (status != BluetoothGatt.GATT_SUCCESS) {
                fail("The board rejected a BLE write. Reconnect to try again.")
                return@post
            }
            if (write.offset == write.data.size) writes.removeFirst().done(true)
            writeNext()
        }
    }

    @Deprecated("Called by Android before API 33")
    @Suppress("DEPRECATION")
    override fun onCharacteristicChanged(client: BluetoothGatt, characteristic: BluetoothGattCharacteristic) {
        characteristic.value?.let { onCharacteristicChanged(client, characteristic, it.copyOf()) }
    }

    override fun onCharacteristicChanged(client: BluetoothGatt, characteristic: BluetoothGattCharacteristic, value: ByteArray) {
        if (characteristic.uuid != TX) return
        main.post {
            if (gatt !== client || !ready) return@post
            val input = ByteBuffer.wrap(remaining + value)
            val output = CharBuffer.allocate(input.remaining())
            decoder.decode(input, output, false)
            remaining = ByteArray(input.remaining()).also { input.get(it) }
            output.flip()
            if (output.hasRemaining()) onText(output.toString())
        }
    }
}
