package app.arduino.esp32.controller.com

import java.io.ByteArrayOutputStream
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest

private const val FLASH_BEGIN = 0x02
private const val FLASH_DATA = 0x03
private const val FLASH_END = 0x04
private const val SYNC = 0x08
private const val WRITE_REG = 0x09
private const val READ_REG = 0x0a
private const val SPI_SET_PARAMS = 0x0b
private const val SPI_ATTACH = 0x0d
private const val SPI_FLASH_MD5 = 0x13
private const val GET_SECURITY_INFO = 0x14
private const val FLASH_BLOCK_SIZE = 1024
private const val SLIP_END = 0xc0
private const val SLIP_ESCAPE = 0xdb

/**
 * https://docs.espressif.com/projects/esptool/en/latest/esp32/advanced-topics/serial-protocol.html
 */
internal class EspBootloader(private val serial: FirmwareSerial, private val checkConnected: () -> Unit) {
    private val reader = FirmwareReader(serial, checkConnected)

    fun upload(image: EspFlashImage, nativeUsb: Boolean, progress: (Double) -> Unit) {
        serial.baud(115200)
        if (!sync(nativeUsb)) {
            throw IOException("ESP32 bootloader didn't respond. Hold BOOT, tap EN/RESET, release BOOT, then retry Upload.")
        }
        checkBoard(image.chip)
        command(SPI_ATTACH, words(0, 0))
        val flashSize = detectFlashSize(image.chip)
        if (flashSize < image.declaredFlashSize) {
            throw IOException("The ESP32 has less flash than the selected build. Use the board's flash size and verify again.")
        }
        command(SPI_SET_PARAMS, words(0, flashSize, 65536, ESP_SECTOR_SIZE, 256, 0xffff))
        val totalSize = image.segments.sumOf { it.data.size }
        var sent = 0
        for ((index, segment) in image.segments.withIndex()) {
            val (address, data) = segment
            val blocks = (data.size + FLASH_BLOCK_SIZE - 1) / FLASH_BLOCK_SIZE
            val eraseSize = (data.size + ESP_SECTOR_SIZE - 1) / ESP_SECTOR_SIZE * ESP_SECTOR_SIZE
            val begin = words(eraseSize, blocks, FLASH_BLOCK_SIZE, address)
            command(FLASH_BEGIN, if (image.chip == EspChip.ESP32) begin else begin + words(0), timeout = 45_000)
            for (step in 0 until blocks) {
                val start = step * FLASH_BLOCK_SIZE
                val count = minOf(FLASH_BLOCK_SIZE, data.size - start)
                val block = ByteArray(FLASH_BLOCK_SIZE) { 0xff.toByte() }
                data.copyInto(block, endIndex = start + count, startIndex = start)
                val checksum = block.fold(0xef) { sum, b -> sum xor (b.toInt() and 0xff) }
                command(FLASH_DATA, words(block.size, step, 0, 0) + block, checksum)
                sent += count
                progress(0.87 * sent / totalSize + 0.12 * index / image.segments.size)
            }
            verifySegment(segment)
            progress(0.87 * sent / totalSize + 0.12 * (index + 1) / image.segments.size)
        }
        progress(1.0)
        // Some native CDC ports detach as soon as the ROM accepts the final reset.
        runCatching {
            if (nativeUsb) {
                writePacket(FLASH_END, words(0), 0)
            } else {
                serial.rts(true)
                Thread.sleep(100)
                serial.rts(false)
            }
        }
    }

    private fun sync(nativeUsb: Boolean): Boolean {
        if (nativeUsb && trySync(1)) return true
        serial.dtr(false)
        if (nativeUsb) {
            serial.rts(false)
            Thread.sleep(100)
            serial.dtr(true)
            Thread.sleep(100)
            serial.rts(true)
            serial.dtr(false)
            Thread.sleep(100)
            serial.rts(false)
        } else {
            serial.rts(true)
            Thread.sleep(100)
            serial.dtr(true)
            serial.rts(false)
            Thread.sleep(50)
            serial.dtr(false)
        }
        return trySync(5)
    }

    private fun trySync(attempts: Int): Boolean {
        val syncFrame = ByteArray(36) { 0x55 }
        byteArrayOf(0x07, 0x07, 0x12, 0x20).copyInto(syncFrame)
        reader.purge()
        repeat(attempts) {
            try {
                command(SYNC, syncFrame, timeout = 200)
                return true
            } catch (_: IOException) {
                checkConnected()
            }
        }
        return false
    }

    private fun checkBoard(chip: EspChip) {
        val protected = if (chip != EspChip.ESP32) {
            val securityInfo = command(GET_SECURITY_INFO).data
            val matches = if (chip == EspChip.S2) {
                securityInfo.size == 12 && readRegister(0x40001000) == 0x000007c6
            } else {
                securityInfo.size >= 16 && securityInfo.le32At(12) == chip.imageId
            }
            if (!matches) throw IOException("The USB device does not match the firmware's ESP32 chip.")
            (securityInfo.le32At(0) and 0x05) != 0 || Integer.bitCount(securityInfo.u8At(4)) % 2 != 0
        } else {
            if (readRegister(0x40001000) != 0x00f01d83) {
                throw IOException("This device did not identify as the selected ESP32.")
            }
            (readRegister(0x3ff5a018) and 0x30) != 0 ||
                Integer.bitCount(readRegister(0x3ff5a000) and (0x7f shl 20)) % 2 != 0
        }
        if (protected) throw IOException("This ESP32 uses secure boot or flash encryption and cannot accept this build.")
    }

    private fun detectFlashSize(chip: EspChip): Int {
        val base = chip.spiBase
        val classic = chip == EspChip.ESP32
        val user = base + if (classic) 0x1c else 0x18
        val user2 = base + if (classic) 0x24 else 0x20
        val misoLen = base + if (classic) 0x2c else 0x28
        val w0 = base + if (classic) 0x80 else 0x58
        val oldUser = readRegister(user)
        val oldUser2 = readRegister(user2)
        val oldMisoLen = readRegister(misoLen)
        val oldW0 = readRegister(w0)
        val sizeExponent: Int
        try {
            writeRegister(user, (1 shl 31) or (1 shl 28))
            writeRegister(user2, (7 shl 28) or 0x9f) // JEDEC read identification opcode
            writeRegister(misoLen, 23)
            writeRegister(w0, 0)
            writeRegister(base, 1 shl 18)
            val deadline = bootloaderDeadline(1200)
            while ((readRegister(base) and (1 shl 18)) != 0) {
                if (System.nanoTime() >= deadline) throw IOException("The ESP32 flash did not identify itself.")
            }
            sizeExponent = (readRegister(w0) ushr 16) and 0xff
        } finally {
            writeRegister(user, oldUser)
            writeRegister(user2, oldUser2)
            writeRegister(misoLen, oldMisoLen)
            writeRegister(w0, oldW0)
        }
        if (sizeExponent !in 19..26) throw IOException("This ESP32 flash chip reports an unsupported size.")
        return 1 shl sizeExponent
    }

    private fun verifySegment(segment: EspFlashSegment) {
        val digest = MessageDigest.getInstance("MD5").digest(segment.data)
        val returned = command(SPI_FLASH_MD5, words(segment.address, segment.data.size, 0, 0), timeout = 30_000).data
        val matches = when (returned.size) {
            16 -> digest.contentEquals(returned)
            32 -> digest.joinToString("") { (it.toInt() and 0xff).toString(16).padStart(2, '0') }
                .equals(returned.toString(Charsets.US_ASCII), ignoreCase = true)
            else -> false
        }
        if (!matches) throw IOException("ESP32 flash verification failed at 0x${segment.address.toString(16)}.")
    }

    private fun readRegister(address: Int): Int = command(READ_REG, words(address)).value

    private fun writeRegister(address: Int, value: Int) {
        command(WRITE_REG, words(address, value, -1, 0))
    }

    private data class Response(val value: Int, val data: ByteArray)

    private fun command(
        opcode: Int,
        payload: ByteArray = byteArrayOf(),
        checksum: Int = 0,
        timeout: Long = 2000,
    ): Response {
        writePacket(opcode, payload, checksum)
        val deadline = bootloaderDeadline(timeout)
        while (System.nanoTime() < deadline) {
            val packet = readPacket(deadline)
            if (packet.size < 12 || packet.u8At(0) != 1 || packet.u8At(1) != opcode) continue
            val size = packet.u8At(2) or (packet.u8At(3) shl 8)
            if (size + 8 != packet.size) continue
            val status = packet.u8At(packet.size - 4)
            if (status != 0) {
                val error = packet.u8At(packet.size - 3)
                throw IOException("ESP32 bootloader rejected command 0x${opcode.toString(16)} (error 0x${error.toString(16)}).")
            }
            return Response(packet.le32At(4), packet.copyOfRange(8, packet.size - 4))
        }
        throw IOException("No ESP32 bootloader response for command 0x${opcode.toString(16)}.")
    }

    private fun writePacket(opcode: Int, payload: ByteArray, checksum: Int) {
        checkConnected()
        val header = byteArrayOf(0, opcode.toByte(), payload.size.toByte(), (payload.size ushr 8).toByte()) + words(checksum)
        val packet = ByteArrayOutputStream(header.size + payload.size + 2)
        packet.write(SLIP_END)
        for (byte in header + payload) {
            when (val value = byte.toInt() and 0xff) {
                SLIP_END -> { packet.write(SLIP_ESCAPE); packet.write(0xdc) }
                SLIP_ESCAPE -> { packet.write(SLIP_ESCAPE); packet.write(0xdd) }
                else -> packet.write(value)
            }
        }
        packet.write(SLIP_END)
        serial.write(packet.toByteArray())
    }

    private fun readPacket(deadline: Long): ByteArray {
        var inFrame = false
        var escaped = false
        val data = ByteArrayOutputStream(48)
        while (true) {
            when (val value = reader.next(deadline)) {
                SLIP_END -> {
                    if (inFrame && data.size() > 0 && !escaped) return data.toByteArray()
                    data.reset()
                    inFrame = true
                    escaped = false
                }
                else -> {
                    if (!inFrame) continue
                    if (escaped) {
                        when (value) {
                            0xdc -> data.write(SLIP_END)
                            0xdd -> data.write(SLIP_ESCAPE)
                            else -> inFrame = false
                        }
                        escaped = false
                    } else if (value == SLIP_ESCAPE) {
                        escaped = true
                    } else {
                        data.write(value)
                    }
                    if (data.size() > 4096) inFrame = false
                }
            }
        }
    }

    private fun words(vararg values: Int): ByteArray =
        ByteBuffer.allocate(values.size * Int.SIZE_BYTES).order(ByteOrder.LITTLE_ENDIAN).apply {
            for (value in values) putInt(value)
        }.array()
}
