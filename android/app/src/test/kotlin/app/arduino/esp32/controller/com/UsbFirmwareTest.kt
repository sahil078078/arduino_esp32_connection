package app.arduino.esp32.controller.com

import java.io.ByteArrayOutputStream
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.security.MessageDigest
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Test

class UsbFirmwareTest {
    @Test
    fun avrRejectsCorruptHexAndAddressesReservedForTheBootloader() {
        val pages = parseAvrHex(":0200000000C03E\n:00000001FF", 32256)
        assertEquals(0, pages.single().address)
        assertEquals(0xc0, pages.single().data.u8At(1))
        assertEquals(0xff, pages.single().data.u8At(127))
        assertThrows(IllegalArgumentException::class.java) {
            parseAvrHex(":0200000000C03D\n:00000001FF", 32256)
        }
        assertThrows(IllegalArgumentException::class.java) {
            parseAvrHex(":027e0000000080\n:00000001FF", 32256)
        }
    }

    @Test
    fun avrWritesByWordAddressAndReadsBackEveryPage() {
        val seen = mutableMapOf<Int, ByteArray>()
        var address = -1
        var verified = 0
        val serial = FakeSerial { request ->
            val data = when (request.u8At(0)) {
                0x75 -> byteArrayOf(0x1e, 0x95.toByte(), 0x0f)
                0x55 -> {
                    address = (request.u8At(1) or (request.u8At(2) shl 8)) * 2
                    byteArrayOf()
                }
                0x64 -> {
                    seen[address] = request.copyOfRange(4, request.size - 1)
                    byteArrayOf()
                }
                0x74 -> {
                    verified++
                    seen.getValue(address)
                }
                else -> byteArrayOf()
            }
            byteArrayOf(0x14) + data + byteArrayOf(0x10)
        }
        val secondPage = ByteArray(128) { it.toByte() }
        val pages = listOf(AvrPage(0, ByteArray(128)), AvrPage(128, secondPage))
        var progress = 0.0
        AvrBootloader(serial) {}.upload(pages, nano = false) { progress = it }
        assertEquals(2, verified)
        assertArrayEquals(secondPage, seen.getValue(128))
        assertEquals(1.0, progress, 0.0)
    }

    @Test
    fun espWritesOnlyTheImageSegmentsAndVerifiesTheirDigests() {
        val image = EspFlashImage.create(espParts(), s3 = false)
        val saved = mutableMapOf<Int, ByteArrayOutputStream>()
        val verified = mutableListOf<Int>()
        val register = mutableMapOf<Int, Int>()
        var targetAddress = 0
        val serial = FakeSerial { request ->
            val decoded = decodeSlip(request)
            val opcode = decoded.u8At(1)
            val arguments = decoded.copyOfRange(8, decoded.size)
            var value = 0
            val response = when (opcode) {
                0x02 -> {
                    targetAddress = arguments.le32At(12)
                    saved[targetAddress] = ByteArrayOutputStream()
                    byteArrayOf()
                }
                0x03 -> {
                    val data = arguments.copyOfRange(16, arguments.size)
                    val expected = data.fold(0xef) { hash, b -> hash xor (b.toInt() and 0xff) }
                    assertEquals(expected, decoded.le32At(4))
                    saved.getValue(targetAddress).write(data)
                    byteArrayOf()
                }
                0x09 -> {
                    val address = arguments.le32At(0)
                    register[address] = arguments.le32At(4)
                    if (address == 0x3ff42000) {
                        register[address] = 0
                        register[0x3ff42080] = 0x1640ef
                    }
                    byteArrayOf()
                }
                0x0a -> {
                    val address = arguments.le32At(0)
                    value = if (address == 0x40001000) 0x00f01d83 else register[address] ?: 0
                    byteArrayOf()
                }
                0x13 -> {
                    val address = arguments.le32At(0)
                    verified += address
                    val written = saved.getValue(address).toByteArray().copyOf(arguments.le32At(4))
                    MessageDigest.getInstance("MD5").digest(written)
                }
                else -> byteArrayOf()
            }
            responsePacket(opcode, value, response)
        }
        EspBootloader(serial) {}.upload(image, nativeUsb = false) {}
        assertEquals(listOf(0x1000, 0x8000, 0x10000), verified)
        for (segment in image.segments) {
            val data = saved.getValue(segment.address).toByteArray()
            assertArrayEquals(segment.data, data.copyOf(segment.data.size))
        }
    }

    @Test
    fun espDoesNotWriteWhenTheSelectedChipDoesNotMatch() {
        var wrote = false
        val serial = FakeSerial { request ->
            val opcode = decodeSlip(request).u8At(1)
            if (opcode in 0x02..0x04) wrote = true
            responsePacket(opcode, 0, byteArrayOf())
        }
        val image = EspFlashImage.create(espParts(), s3 = false)
        assertThrows(IOException::class.java) {
            EspBootloader(serial) {}.upload(image, nativeUsb = false) {}
        }
        assertFalse(wrote)
    }

    @Test
    fun esp32S3ReadsSecurityInfoAndRefusesAPreviouslySecuredDevice() {
        var wrote = false
        val serial = FakeSerial { request ->
            val opcode = decodeSlip(request).u8At(1)
            if (opcode in 0x02..0x04) wrote = true
            val securityInfo = if (opcode == 0x14) {
                ByteArray(20).apply {
                    this[0] = 1  // Secure boot enabled
                    this[12] = 9  // ESP32-S3
                }
            } else {
                byteArrayOf()
            }
            responsePacket(opcode, 0, securityInfo)
        }
        val image = EspFlashImage.create(espParts(s3 = true), s3 = true)
        val result = assertThrows(IOException::class.java) {
            EspBootloader(serial) {}.upload(image, nativeUsb = true) {}
        }
        assertEquals("This ESP32 uses secure boot or flash encryption and cannot accept this build.", result.message)
        assertFalse(wrote)
    }

    private fun espParts(s3: Boolean = false): Map<Int, ByteArray> {
        val bootloader = ByteArray(26).apply {
            this[0] = 0xe9.toByte()
            this[3] = 0x20
            this[12] = if (s3) 9 else 0
        }
        val partitions = ByteBuffer.allocate(32).order(ByteOrder.LITTLE_ENDIAN).apply {
            putShort(0x50aa.toShort())
            putShort(0)
            putInt(0x10000)
            putInt(0x140000)
        }.array()
        val application = ByteArray(1400).apply {
            bootloader.copyInto(this)
            this[100] = 0xc0.toByte()
            this[200] = 0xdb.toByte()
        }
        return mapOf((if (s3) 0 else 0x1000) to bootloader, 0x8000 to partitions, 0x10000 to application)
    }

    @Test
    fun megaRoundTripsExtendedWordAddresses() {
        val written = mutableMapOf<Int, ByteArray>()
        var address = -1
        val serial = FakeSerial { request ->
            val payload = request.copyOfRange(5, request.lastIndex)
            val command = payload[0]
            val data = when (command.toInt()) {
                0x01 -> byteArrayOf(2, 'A'.code.toByte(), 'V'.code.toByte())
                0x1b -> byteArrayOf(byteArrayOf(0x1e, 0x98.toByte(), 1)[payload.u8At(4)], 0)
                0x06 -> {
                    address = ((payload.u8At(2) shl 16) or (payload.u8At(3) shl 8) or payload.u8At(4)) * 2
                    byteArrayOf()
                }
                0x13 -> {
                    written[address] = payload.copyOfRange(10, payload.size)
                    byteArrayOf()
                }
                0x14 -> written.getValue(address) + 0.toByte()
                else -> byteArrayOf()
            }
            val body = byteArrayOf(command, 0) + data
            val frame = byteArrayOf(0x1b, request[1], (body.size ushr 8).toByte(), body.size.toByte(), 0x0e) + body
            frame + frame.fold(0) { sum, item -> sum xor (item.toInt() and 0xff) }.toByte()
        }
        val page = ByteArray(256) { it.toByte() }
        MegaBootloader(serial) {}.upload(listOf(AvrPage(0x20000, page))) {}
        assertArrayEquals(page, written.getValue(0x20000))
    }

    @Test
    fun espImageUsesBothFirmwareHeadersToSelectTheChip() {
        for (chip in listOf(EspChip.S2, EspChip.C3, EspChip.C6)) {
            val source = espParts(s3 = true)
            val actual = mapOf(
                chip.bootAddress to source.getValue(0).apply { this[12] = chip.imageId.toByte() },
                0x8000 to source.getValue(0x8000),
                0x10000 to source.getValue(0x10000).apply { this[12] = chip.imageId.toByte() },
            )
            assertEquals(chip, EspFlashImage.forSerialUpload(actual).chip)
            actual.getValue(chip.bootAddress)[12] = EspChip.ESP32.imageId.toByte()
            assertThrows(IllegalArgumentException::class.java) { EspFlashImage.forSerialUpload(actual) }
        }
    }

    private class FakeSerial(private val respond: (ByteArray) -> ByteArray) : FirmwareSerial {
        private val pending = ArrayDeque<Byte>()

        override fun baud(rate: Int) = Unit
        override fun dtr(active: Boolean) = Unit
        override fun rts(active: Boolean) = Unit
        override fun purgeInput() = pending.clear()
        override fun write(data: ByteArray) { pending.addAll(respond(data).asList()) }
        override fun read(buffer: ByteArray, timeoutMs: Int): Int {
            val count = minOf(7, buffer.size, pending.size)
            for (index in 0 until count) buffer[index] = pending.removeFirst()
            return count
        }
    }

    private fun decodeSlip(input: ByteArray): ByteArray {
        val result = ByteArrayOutputStream()
        var index = 1
        while (index < input.lastIndex) {
            when (val value = input.u8At(index++)) {
                0xdb -> result.write(if (input.u8At(index++) == 0xdc) 0xc0 else 0xdb)
                else -> result.write(value)
            }
        }
        return result.toByteArray()
    }

    private fun responsePacket(opcode: Int, value: Int, payload: ByteArray): ByteArray {
        val message = ByteBuffer.allocate(12 + payload.size).order(ByteOrder.LITTLE_ENDIAN).apply {
            put(1)
            put(opcode.toByte())
            putShort((payload.size + 4).toShort())
            putInt(value)
            put(payload)
            putInt(0)
        }.array()
        return ByteArrayOutputStream().apply {
            write(0xc0)
            for (byte in message) {
                when (val valueByte = byte.toInt() and 0xff) {
                    0xc0 -> write(byteArrayOf(0xdb.toByte(), 0xdc.toByte()))
                    0xdb -> write(byteArrayOf(0xdb.toByte(), 0xdd.toByte()))
                    else -> write(valueByte)
                }
            }
            write(0xc0)
        }.toByteArray()
    }
}
