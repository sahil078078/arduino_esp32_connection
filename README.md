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

1. Open **Code → Code tools → On-device compiler** and tap **Download & install Termux**. The app downloads the official F-Droid release. Follow Android’s permission and installation prompts.
2. Tap **Copy command & open Termux**. When its terminal prompt appears, paste the copied command and press Enter once. This enables Termux to accept requests from apps you grant permission to.
3. Return to **Code tools**, choose your board, and tap **Set up compiler**. Allow **Run commands in Termux environment** when Android asks. If you previously denied this permission, enable it in Android's app permissions for Arduino & ESP32 Controller.
4. Wait for the selected board's compiler package to install. Once setup is complete, **Verify** builds sketches locally using the installed toolchain. Repeat **Set up compiler** when switching to a board family whose compiler package is missing.

### Verify and upload over USB OTG

1. Connect the board directly to the Android phone with an OTG adapter and a USB data cable. Enable OTG in the phone's settings if required.
2. In **Code tools**, select the board model and detected **USB device**. Use **Refresh USB** to rescan. The port can appear under its adapter name, such as CH340 or CP210x. For an Arduino Nano, select its ATmega328P bootloader variant.
3. Return to the editor and tap **Verify** to compile. **Code tools → Build output** shows compiler diagnostics. Tap **Upload**, confirm the board and USB port, and grant the Android USB permission to flash.
4. For ESP32 boards that fail to enter download mode automatically, hold **BOOT**, tap and release **EN/RESET**, then release **BOOT**. In **Code tools**, select the USB device again if Android lists a new port, then retry **Upload**.

Direct upload supports the Arduino Uno, ATmega328P Nano, ESP32 DevKit V1, and ESP32-S3 DevKitC-1 profiles. ESP32 uploads use the standard Arduino flash layout and require an unencrypted flash without secure boot. USB bridge and upload logic can be exercised with automated tests. Flashing a specific board and cable still requires a physical Android device for end-to-end verification.

Open **Code tools → Serial Monitor** to read data or send commands. Set **Serial baud rate** to the value in `Serial.begin()` and tap **Open port**. The monitor supports LF, CR, CRLF, and no line ending. The uploader uses the board's bootloader baud rate.

### Libraries from your file manager

Open **Code tools → Libraries → Import ZIP from Files** and select an Arduino library ZIP up to 16 MB. Library Manager checks the archive and shows the installed name, version, and available headers. Expand the library and tap **Add #include** to insert the header in the current sketch. Verify automatically uses installed libraries. Import any required dependency ZIPs through the same screen.

## 📄 License
This project is open-source under the MIT License.
