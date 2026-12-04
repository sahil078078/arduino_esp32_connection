package app.arduino.esp32.controller.com

import java.io.IOException
import java.util.concurrent.TimeUnit

internal interface FirmwareSerial {
    fun baud(rate: Int)
    fun dtr(active: Boolean)
    fun rts(active: Boolean)
    fun purgeInput()
    fun write(data: ByteArray)
    fun read(buffer: ByteArray, timeoutMs: Int): Int
}

internal class FirmwareReader(
    private val serial: FirmwareSerial,
    private val checkConnected: () -> Unit,
) {
    private val buffer = ByteArray(512)
    private var index = 0
    private var available = 0

    fun purge() {
        index = 0
        available = 0
        serial.purgeInput()
    }

    fun next(deadline: Long): Int {
        while (index == available) {
            checkConnected()
            val remaining = TimeUnit.NANOSECONDS.toMillis(deadline - System.nanoTime())
            if (remaining <= 0) throw IOException("The board stopped responding to the bootloader.")
            available = serial.read(buffer, minOf(remaining, 200).toInt())
            index = 0
        }
        return buffer[index++].toInt() and 0xff
    }
}

internal fun bootloaderDeadline(timeoutMs: Long): Long =
    System.nanoTime() + TimeUnit.MILLISECONDS.toNanos(timeoutMs)

internal class UsbFirmware private constructor(private val payload: Payload) {
    private sealed interface Payload {
        fun upload(
            serial: FirmwareSerial,
            nativeEspUsb: Boolean,
            checkConnected: () -> Unit,
            progress: (Double) -> Unit,
        )
    }

    private class Avr(private val pages: List<AvrPage>, private val nano: Boolean) : Payload {
        override fun upload(
            serial: FirmwareSerial,
            nativeEspUsb: Boolean,
            checkConnected: () -> Unit,
            progress: (Double) -> Unit,
        ) = AvrBootloader(serial, checkConnected).upload(pages, nano, progress)
    }

    private class Esp(private val image: EspFlashImage) : Payload {
        override fun upload(
            serial: FirmwareSerial,
            nativeEspUsb: Boolean,
            checkConnected: () -> Unit,
            progress: (Double) -> Unit,
        ) = EspBootloader(serial, checkConnected).upload(image, nativeEspUsb, progress)
    }

    fun upload(
        serial: FirmwareSerial,
        nativeEspUsb: Boolean,
        checkConnected: () -> Unit,
        progress: (Double) -> Unit,
    ) = payload.upload(serial, nativeEspUsb, checkConnected, progress)

    companion object {
        fun parse(fqbn: String, hex: String?, segments: Map<Int, ByteArray>): UsbFirmware {
            val target = fqbn.split(':').take(3).joinToString(":")
            return UsbFirmware(when (target) {
                "arduino:avr:uno", "arduino:avr:nano" -> {
                    val nano = target.endsWith(":nano")
                    require(segments.isEmpty() && !hex.isNullOrBlank()) {
                        "Verify an AVR sketch to generate the Arduino Intel HEX firmware."
                    }
                    Avr(parseAvrHex(hex, if (nano) 30720 else 32256), nano)
                }
                "esp32:esp32:esp32", "esp32:esp32:esp32doit-devkit-v1", "esp32:esp32:esp32s3" -> {
                    require(hex == null) { "ESP32 requires its compiled flash images." }
                    Esp(EspFlashImage.create(segments, target.endsWith(":esp32s3")))
                }
                else -> throw IllegalArgumentException("USB upload is unavailable for $fqbn.")
            })
        }
    }
}
