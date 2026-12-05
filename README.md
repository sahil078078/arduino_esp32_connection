# Arduino / ESP32 Controller

A production-ready, lightweight, and modern Flutter application for controlling Arduino and ESP32 hardware via Bluetooth (Classic SPP & BLE ready).

Created by **Sahil Prajapati** (<sahil078078@gmail.com>).

## 🚀 Key Features

* **Instant Bluetooth Discovery & Auto-Pairing:**
  * Displays paired HC-05 / HC-06 / ESP32 devices instantly (0ms latency).
  * Insecure RFCOMM SPP multi-tier fallback for maximum compatibility.
  * Intelligently filters out non-relevant audio devices and smartwatches.
* **100% Accurate Voice Control (Google Cloud Speech AI):**
  * Live voice command recognition with Google Speech Engine.
  * Direct Google Voice Search dialog integration for 100% accurate cloud speech recognition.
  * Universal command transmission: whatever is spoken is sent live to the Arduino serial monitor.
  * Smart number normalization ("one" -> `1`, "zero" -> `0`).
* **Hardware Dashboard:**
  * Built-in LED & 4-channel relay switches.
  * Real-time PWM Duty Cycle slider (0-255 / 0-100%).
  * Single character sender (`1`, `0`, `F`, `B`, `L`, `R`, etc.).
  * Custom text & command sender with customizable line endings (`\n`, `\r\n`).
* **Live Interactive Terminal:**
  * Real-time bidirectional serial monitor with TX/RX color badges.
  * Auto-scroll toggle and terminal clearing.
* **Built-in Arduino C++ Code:**
  * Complete, plug-and-play Arduino sketch with SoftwareSerial for HC-05.

## 🛠️ Tech Stack & Architecture

* **Framework:** Flutter 3.x (Dart 3.x)
* **Architecture:** Provider State Management + Service Repository pattern
* **Platform Channel:** Native Android Kotlin for Bluetooth, voice input, local compilation, and USB serial
* **Source Layout:** Dart features and shared components live under `lib/src`. `lib/main.dart` starts the app.
* **UI Design:** Orange & White Minimal UI (#FF7900, #FFFFFF, #F7F8FA)

## 📦 Getting Started

```bash
flutter pub get
flutter run
```

## Sketch Workbench

The third tab, **Code**, keeps most of its space for the C++ editor. The keyboard shortcuts for symbols and indentation wrap into rows at the bottom. Sketches, source files, and edits to bundled examples are saved on the phone. The app bar's **Code tools** button opens board selection, compiler setup, sketch and file management, libraries, and build output.

### Prepare the on-device compiler

On-device builds require Android 8 or later on a 64-bit ARM or x86-64 device. Initial setup downloads the compiler and board packages. Allow several gigabytes of free space for ESP32 packages, up to about 6 GB for setup.

1. Open **Code → Code tools → Choose a board**. Search by model, chip, or full board identifier (FQBN). Expand **Board options** for available CPU, flash, partition, and USB settings.
2. Tap **Set up compiler** once per board family. The installed toolchain builds sketches offline, including imported libraries. The catalog includes Arduino AVR, megaAVR, UNO R4, selected Arduino Mbed families, and Espressif Arduino-ESP32 3.3.6.
3. The board picker shows **USB upload** or **Firmware export**. For an export profile, **Save firmware** compiles the sketch and saves a ZIP through Android’s file picker. A programmer compatible with that board can use the resulting files.

### Verify and upload over USB OTG

1. Connect the board directly to the Android phone with an OTG adapter and a USB data cable. Enable OTG in the phone's settings if required.
2. In **Code tools**, select the board model and detected **USB device**. Use **Refresh USB** to rescan. The port can appear under its adapter name, such as CH340 or CP210x. For an Arduino Nano, select its ATmega328P bootloader variant.
3. Return to the editor and tap **Verify** to compile. **Code tools → Build output** shows compiler diagnostics. Tap **Upload**, confirm the board and USB port, and grant the Android USB permission to flash.
4. For ESP32 boards that fail to enter download mode automatically, hold **BOOT**, tap and release **EN/RESET**, then release **BOOT**. In **Code tools**, select the USB device again if Android lists a new port, then retry **Upload**.

Direct upload supports the classic Uno, Uno Mini, ATmega328P Nano, Mega 2560, and compatible ESP32, ESP32-S2, ESP32-S3, ESP32-C3, and ESP32-C6 serial profiles. ESP32 uploads use the standard Arduino flash layout, up to 16 MB of unencrypted flash, and require secure boot to be disabled. Confirm the USB support label for your exact model and options.

### GPIO and appearance

Open **Settings → GPIO profiles** to choose a board pinout. For a different board, add a custom profile using the manufacturer’s pin numbers and capabilities. **Configure GPIO & Relay Pins** saves assignments separately for each profile. Input-only and reserved pins are excluded from output selectors. The board firmware must use the matching pin assignments and controller commands.

**Settings → Appearance** selects Light, Dark, or System default and saves the choice.

Open **Code tools → Serial Monitor** to read data or send commands. Set **Serial baud rate** to the value in `Serial.begin()` and tap **Open port**. The monitor supports LF, CR, CRLF, and no line ending. The uploader uses the board's bootloader baud rate.

### Libraries from your file manager

Open **Code tools → Libraries → Import ZIP from Files** and select an Arduino library ZIP up to 16 MB. Library Manager checks the archive and shows the installed name, version, and available headers. Expand the library and tap **Add #include** to insert the header in the current sketch. Verify automatically uses installed libraries. Import any required dependency ZIPs through the same screen.

## 📄 License
This project is open-source under the MIT License.
