package app.arduino.esp32.controller.com

internal const val ESP_SECTOR_SIZE = 4096
private const val PARTITIONS_ADDRESS = 0x8000
private const val BOOT_APP_ADDRESS = 0xe000
private const val APP_ADDRESS = 0x10000
private const val MAX_FLASH_SIZE = 16 * 1024 * 1024

internal fun ByteArray.u8At(index: Int): Int = this[index].toInt() and 0xff

internal fun ByteArray.le32At(index: Int): Int =
    u8At(index) or (u8At(index + 1) shl 8) or (u8At(index + 2) shl 16) or (u8At(index + 3) shl 24)

internal data class EspFlashSegment(val address: Int, val data: ByteArray)

internal enum class EspChip(val imageId: Int, val bootAddress: Int, val spiBase: Int) {
    ESP32(0, 0x1000, 0x3ff42000),
    S2(2, 0x1000, 0x3f402000),
    C3(5, 0, 0x60002000),
    S3(9, 0, 0x60002000),
    C6(13, 0, 0x60003000),
}

internal class EspFlashImage private constructor(
    val chip: EspChip,
    val segments: List<EspFlashSegment>,
    val declaredFlashSize: Int,
) {
    companion object {
        fun create(input: Map<Int, ByteArray>, s3: Boolean): EspFlashImage {
            return create(input, if (s3) EspChip.S3 else EspChip.ESP32)
        }

        fun forSerialUpload(input: Map<Int, ByteArray>): EspFlashImage {
            val executable = input[APP_ADDRESS] ?: throw IllegalArgumentException("The ESP32 application image is missing.")
            require(executable.size >= 24) { "The ESP32 application header is incomplete." }
            val imageId = executable.u8At(12) or (executable.u8At(13) shl 8)
            val chip = EspChip.entries.firstOrNull { it.imageId == imageId }
                ?: throw IllegalArgumentException("Direct USB upload is unavailable for this ESP32 chip.")
            return create(input, chip)
        }

        private fun create(input: Map<Int, ByteArray>, chip: EspChip): EspFlashImage {
            val bootAddress = chip.bootAddress
            val expectedChip = chip.imageId
            require(input.size in 1..4 && input.values.all { it.size in 1..MAX_FLASH_SIZE }) {
                "Select the flash images produced by Verify for this ESP32 board."
            }
            val parts = if (input.size == 1 && input.containsKey(0)) {
                val merged = input.getValue(0)
                require(merged.size > APP_ADDRESS) { "The merged ESP32 image has no firmware application." }
                mapOf(
                    bootAddress to merged.copyOfRange(bootAddress, PARTITIONS_ADDRESS),
                    PARTITIONS_ADDRESS to merged.copyOfRange(PARTITIONS_ADDRESS, PARTITIONS_ADDRESS + ESP_SECTOR_SIZE),
                    BOOT_APP_ADDRESS to merged.copyOfRange(BOOT_APP_ADDRESS, APP_ADDRESS),
                    APP_ADDRESS to merged.copyOfRange(APP_ADDRESS, merged.lengthWithoutFlashPadding(APP_ADDRESS)),
                ).filterValues { bytes -> bytes.any { it != 0xff.toByte() } }
            } else {
                input
            }
            val bootloader = parts[bootAddress]
            val application = parts[APP_ADDRESS]
            val partitions = parts[PARTITIONS_ADDRESS]
            require(bootloader != null && application != null && partitions != null) {
                "ESP32 firmware needs the bootloader, partition table, and application from the same build."
            }
            require(imageMatches(bootloader, expectedChip) && imageMatches(application, expectedChip)) {
                "ESP32 firmware headers do not match the selected board. Verify again for this board."
            }
            val sizeCode = bootloader.u8At(3) ushr 4
            require(sizeCode in 0..4) { "This build uses an unsupported ESP32 flash size." }
            val flashSize = 1024 * 1024 shl sizeCode
            require(appPartitionFits(partitions, application.size, flashSize)) {
                "The firmware does not fit its ESP32 application partition."
            }
            val writableEnds = mapOf(
                bootAddress to PARTITIONS_ADDRESS,
                PARTITIONS_ADDRESS to PARTITIONS_ADDRESS + ESP_SECTOR_SIZE,
                BOOT_APP_ADDRESS to APP_ADDRESS,
                APP_ADDRESS to flashSize,
            )
            require(parts.all { (address, data) ->
                val end = writableEnds[address]
                end != null && data.isNotEmpty() && data.size <= end - address
            }) { "ESP32 images contain invalid or overlapping flash addresses." }
            return EspFlashImage(chip, parts.toSortedMap().map { EspFlashSegment(it.key, it.value) }, flashSize)
        }

        private fun ByteArray.lengthWithoutFlashPadding(start: Int): Int {
            var end = size
            while (end > start && this[end - 1] == 0xff.toByte()) end--
            return end
        }

        private fun imageMatches(image: ByteArray, chip: Int): Boolean =
            image.size >= 24 && image.u8At(0) == 0xe9 &&
                (image.u8At(12) or (image.u8At(13) shl 8)) == chip

        private fun appPartitionFits(table: ByteArray, size: Int, flashSize: Int): Boolean {
            if (table.size !in 32..ESP_SECTOR_SIZE) return false
            for (index in 0..table.size - 32 step 32) {
                if (table.u8At(index) != 0xaa || table.u8At(index + 1) != 0x50) break
                if (table.u8At(index + 2) != 0 || table.le32At(index + 4) != APP_ADDRESS) continue
                val partitionSize = table.le32At(index + 8)
                return partitionSize in size..flashSize - APP_ADDRESS
            }
            return false
        }
    }
}
