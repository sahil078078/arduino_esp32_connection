package app.arduino.esp32.controller.com

import java.io.IOException

/** STK500v2 serial bootloader used by the Arduino Mega 2560. */
internal class MegaBootloader(private val serial: FirmwareSerial, private val checkConnected: () -> Unit) {
    private val reader = FirmwareReader(serial, checkConnected)
    private var sequence = 0

    fun upload(pages: List<AvrPage>, progress: (Double) -> Unit) {
        serial.baud(115200)
        serial.dtr(false)
        serial.rts(false)
        Thread.sleep(120)
        reader.purge()
        serial.dtr(true)
        serial.rts(true)
        Thread.sleep(80)
        var connected = false
        for (attempt in 0 until 5) {
            try {
                val reply = exchange(byteArrayOf(0x01), 180)
                if (reply.size >= 3) {
                    connected = true
                    break
                }
            } catch (_: IOException) {
                checkConnected()
                reader.purge()
            }
        }
        if (!connected) throw IOException("Mega 2560 bootloader did not respond. Press RESET and retry.")
        val signature = ByteArray(3) { index ->
            val reply = exchange(byteArrayOf(0x1b, 4, 0x30, 0, index.toByte(), 0))
            if (reply.size != 4 || reply[3] != 0.toByte()) throw IOException("Could not read the Mega signature.")
            reply[2]
        }
        if (!signature.contentEquals(byteArrayOf(0x1e, 0x98.toByte(), 0x01))) {
            throw IOException("This USB device did not identify as an ATmega2560.")
        }
        exchange(byteArrayOf(0x10, 200.toByte(), 100, 25, 32, 0, 0x53, 3, 0xac.toByte(), 0x53, 0, 0))
        for ((index, page) in pages.withIndex()) {
            load(page.address)
            exchange(byteArrayOf(0x13, 1, 0, 0xc1.toByte(), 10, 0x40, 0x4c, 0x20, 0xff.toByte(), 0xff.toByte()) + page.data)
            progress(0.75 * (index + 1) / pages.size)
        }
        for ((index, page) in pages.withIndex()) {
            load(page.address)
            val reply = exchange(byteArrayOf(0x14, 1, 0, 0x20))
            if (reply.size != 259 || reply.last() != 0.toByte() ||
                !reply.copyOfRange(2, 258).contentEquals(page.data)
            ) {
                throw IOException("Mega read-back differs at flash address 0x${page.address.toString(16)}.")
            }
            progress(0.75 + 0.24 * (index + 1) / pages.size)
        }
        exchange(byteArrayOf(0x11, 1, 1))
        progress(1.0)
    }

    private fun load(byteAddress: Int) {
        val words = byteAddress ushr 1
        exchange(byteArrayOf(0x06, 0x80.toByte(), (words ushr 16).toByte(), (words ushr 8).toByte(), words.toByte()))
    }

    private fun exchange(body: ByteArray, timeout: Long = 1500): ByteArray {
        checkConnected()
        sequence = (sequence + 1) and 0xff
        val frame = byteArrayOf(0x1b, sequence.toByte(), (body.size ushr 8).toByte(), body.size.toByte(), 0x0e) + body
        serial.write(frame + frame.fold(0) { sum, b -> sum xor b.u8() }.toByte())
        val deadline = bootloaderDeadline(timeout)
        while (reader.next(deadline) != 0x1b) { /* Discard any boot chatter. */ }
        val replySequence = reader.next(deadline)
        val high = reader.next(deadline)
        val low = reader.next(deadline)
        val length = (high shl 8) or low
        if (reader.next(deadline) != 0x0e || replySequence != sequence || length !in 2..512) {
            throw IOException("The Mega sent an invalid STK500v2 frame.")
        }
        val data = ByteArray(length) { reader.next(deadline).toByte() }
        val checksum = data.fold(0x1b xor replySequence xor high xor low xor 0x0e) { sum, b -> sum xor b.u8() }
        if (checksum != reader.next(deadline) || data[0] != body[0] || data[1] != 0.toByte()) {
            throw IOException("The Mega bootloader rejected the flash command.")
        }
        return data
    }

    private fun Byte.u8() = toInt() and 0xff
}
