package app.arduino.esp32.controller.com

import java.io.IOException

private const val PAGE_SIZE = 128
private const val GET_SYNC = 0x30
private const val ENTER_PROGRAM_MODE = 0x50
private const val LEAVE_PROGRAM_MODE = 0x51
private const val LOAD_ADDRESS = 0x55
private const val PROGRAM_PAGE = 0x64
private const val READ_PAGE = 0x74
private const val READ_SIGNATURE = 0x75
private const val END_PACKET = 0x20
private const val IN_SYNC = 0x14
private const val OK = 0x10
private const val FLASH_MEMORY = 0x46

internal data class AvrPage(val address: Int, val data: ByteArray)

internal fun parseAvrHex(hex: String, limit: Int, pageSize: Int = PAGE_SIZE): List<AvrPage> {
    require(hex.length <= 1024 * 1024) { "The AVR HEX file is too large." }
    val pages = sortedMapOf<Int, ByteArray>()
    val written = BooleanArray(limit)
    var offset = 0L
    var finished = false
    for ((index, text) in hex.lineSequence().withIndex()) {
        val line = text.trim()
        if (line.isEmpty()) continue
        val invalid = "Invalid Intel HEX at line ${index + 1}."
        require(!finished && line.startsWith(':') && line.length in 11..521 && line.length % 2 == 1) { invalid }
        val fields = IntArray((line.length - 1) / 2) {
            val start = it * 2 + 1
            val high = line[start].digitToIntOrNull(16)
            val low = line[start + 1].digitToIntOrNull(16)
            require(high != null && low != null) { invalid }
            (high shl 4) or low
        }
        val count = fields[0]
        val address = (fields[1] shl 8) or fields[2]
        require(fields.size == count + 5 && (fields.sum() and 0xff) == 0) { invalid }
        when (fields[3]) {
            0 -> {
                val start = offset + address
                require(start + count <= limit) { "Firmware exceeds the Arduino sketch flash region." }
                for (i in 0 until count) {
                    val position = start.toInt() + i
                    val page = position / pageSize * pageSize
                    val record = pages.getOrPut(page) { ByteArray(pageSize) { 0xff.toByte() } }
                    val value = fields[4 + i].toByte()
                    require(!written[position] || record[position % pageSize] == value) { invalid }
                    record[position % pageSize] = value
                    written[position] = true
                }
            }
            1 -> {
                require(count == 0 && address == 0) { invalid }
                finished = true
            }
            2, 4 -> {
                require(count == 2 && address == 0) { invalid }
                val upper = ((fields[4] shl 8) or fields[5]).toLong()
                offset = upper shl (if (fields[3] == 2) 4 else 16)
            }
            3, 5 -> require(count == 4 && address == 0) { invalid }
            else -> throw IllegalArgumentException(invalid)
        }
    }
    require(finished && written[0] && written[1]) { "The AVR HEX file is incomplete or has no reset vector." }
    return pages.entries.map { AvrPage(it.key, it.value) }
}

/**
 * Arduino's ATmega328P bootloader speaks STK500v1 over the USB serial bridge.
 * https://github.com/avrdudes/avrdude/blob/main/src/arduino.c
 */
internal class AvrBootloader(private val serial: FirmwareSerial, private val checkConnected: () -> Unit) {
    private val reader = FirmwareReader(serial, checkConnected)

    fun upload(pages: List<AvrPage>, nano: Boolean, progress: (Double) -> Unit) {
        val baudRates = if (nano) listOf(115200, 57600) else listOf(115200)
        if (!baudRates.any(::sync)) {
            throw IOException("Arduino bootloader didn't respond. Press RESET and retry Upload.")
        }
        val signature = command(byteArrayOf(READ_SIGNATURE.toByte()), 3)
        if (!signature.contentEquals(byteArrayOf(0x1e, 0x95.toByte(), 0x0f))) {
            throw IOException("This USB device did not identify as an ATmega328P Arduino.")
        }
        command(byteArrayOf(ENTER_PROGRAM_MODE.toByte()))
        for ((index, page) in pages.withIndex()) {
            loadAddress(page.address)
            command(byteArrayOf(PROGRAM_PAGE.toByte(), 0, PAGE_SIZE.toByte(), FLASH_MEMORY.toByte()) + page.data)
            progress(0.75 * (index + 1) / pages.size)
        }
        for ((index, page) in pages.withIndex()) {
            loadAddress(page.address)
            val reply = command(byteArrayOf(READ_PAGE.toByte(), 0, PAGE_SIZE.toByte(), FLASH_MEMORY.toByte()), PAGE_SIZE)
            if (!page.data.contentEquals(reply)) {
                throw IOException("Arduino read-back differs at flash address 0x${page.address.toString(16)}.")
            }
            progress(0.75 + 0.24 * (index + 1) / pages.size)
        }
        command(byteArrayOf(LEAVE_PROGRAM_MODE.toByte()))
        progress(1.0)
    }

    private fun sync(baud: Int): Boolean {
        checkConnected()
        serial.baud(baud)
        serial.dtr(false)
        serial.rts(false)
        Thread.sleep(100)
        reader.purge()
        serial.dtr(true)
        serial.rts(true)
        Thread.sleep(35)
        repeat(4) {
            try {
                command(byteArrayOf(GET_SYNC.toByte()), timeoutMs = 120)
                return true
            } catch (_: IOException) {
                checkConnected()
                reader.purge()
            }
        }
        return false
    }

    private fun loadAddress(byteAddress: Int) {
        val wordAddress = byteAddress / 2
        command(byteArrayOf(LOAD_ADDRESS.toByte(), wordAddress.toByte(), (wordAddress ushr 8).toByte()))
    }

    private fun command(payload: ByteArray, size: Int = 0, timeoutMs: Long = 1000): ByteArray {
        checkConnected()
        serial.write(payload + END_PACKET.toByte())
        val deadline = bootloaderDeadline(timeoutMs)
        if (reader.next(deadline) != IN_SYNC) throw IOException("Arduino bootloader is out of sync.")
        val reply = ByteArray(size) { reader.next(deadline).toByte() }
        if (reader.next(deadline) != OK) throw IOException("Arduino bootloader rejected the flash command.")
        return reply
    }
}
