enum BoardType {
  arduinoUno,
  esp32DevKitV1,
  esp32S3,
  arduinoNano,
  arduinoMega,
  arduino32u4,
  arduinoNanoEvery,
  arduinoUnoR4,
  esp32C3,
  esp32C6,
  esp32S2,
  manual,
}

class MicrocontrollerBoard {
  final BoardType type;
  final String id;
  final String name;
  final String shortName;
  final String chipFamily;
  final String logicVoltage;
  final String clockSpeed;
  final String description;
  final String badgeText;

  // Default Pin Configuration
  final int defaultBuiltinLedPin;
  final int defaultPwmPin;
  final List<int> defaultRelayPins; // [Relay 1, Relay 2, Relay 3, Relay 4]
  final List<int> defaultRgbPins; // [Red, Green, Blue]
  final int? builtinRgbPin;

  // Capabilities
  final List<int> pwmPins;
  final List<int> adcPins;
  final List<int> dacPins;
  final List<int> touchPins;
  final List<int> availableGpioPins;
  final Map<int, String> pinDescriptions;
  final List<int> inputOnlyPins;
  final List<int> reservedPins;

  bool canOutput(int pin) =>
      availableGpioPins.contains(pin) &&
      !inputOnlyPins.contains(pin) &&
      !reservedPins.contains(pin);

  List<int> get outputPins => availableGpioPins.where(canOutput).toList();
  List<int> get outputPwmPins => pwmPins.where(canOutput).toList();

  String pinLabel(int pin) {
    if (type.name.startsWith('arduino')) {
      final analog = adcPins.indexOf(pin);
      return analog >= 0 ? 'A$analog ? D$pin' : 'D$pin';
    }
    return 'GPIO $pin';
  }

  final bool hasClassicBt;
  final bool hasBle;
  final bool hasDac;
  final bool hasTouch;
  final String bluetoothTypeDescription;

  const MicrocontrollerBoard({
    required this.type,
    required this.id,
    required this.name,
    required this.shortName,
    required this.chipFamily,
    required this.logicVoltage,
    required this.clockSpeed,
    required this.description,
    required this.badgeText,
    required this.defaultBuiltinLedPin,
    required this.defaultPwmPin,
    required this.defaultRelayPins,
    required this.defaultRgbPins,
    this.builtinRgbPin,
    required this.pwmPins,
    required this.adcPins,
    required this.dacPins,
    required this.touchPins,
    required this.availableGpioPins,
    required this.pinDescriptions,
    this.inputOnlyPins = const [],
    this.reservedPins = const [],
    required this.hasClassicBt,
    required this.hasBle,
    required this.hasDac,
    required this.hasTouch,
    required this.bluetoothTypeDescription,
  });

  static const MicrocontrollerBoard arduinoUno = MicrocontrollerBoard(
    type: BoardType.arduinoUno,
    id: 'arduino_uno',
    name: 'Arduino Uno R3',
    shortName: 'Arduino Uno',
    chipFamily: 'ATmega328P (8-bit AVR)',
    logicVoltage: '5V Logic',
    clockSpeed: '16 MHz',
    description:
        'Classic Arduino with 14 digital I/O pins, 6 PWM pins, and 6 analog ADC inputs.',
    badgeText: 'UNO R3',
    defaultBuiltinLedPin: 13,
    defaultPwmPin: 9,
    defaultRelayPins: [7, 8, 4, 12],
    defaultRgbPins: [9, 10, 11],
    pwmPins: [3, 5, 6, 9, 10, 11],
    adcPins: [14, 15, 16, 17, 18, 19], // A0=14 to A5=19
    dacPins: [], // No true DAC on Arduino Uno
    touchPins: [], // No capacitive touch
    availableGpioPins: [
      0,
      1,
      2,
      3,
      4,
      5,
      6,
      7,
      8,
      9,
      10,
      11,
      12,
      13,
      14,
      15,
      16,
      17,
      18,
      19,
    ],
    pinDescriptions: {
      0: 'UART RX',
      1: 'UART TX',
      2: 'Digital I/O (BT RX from HC-05 TX)',
      3: 'PWM ~Pin 3 (BT TX to HC-05 RX)',
      4: 'Digital I/O / Relay 3',
      5: 'PWM ~Pin 5',
      6: 'PWM ~Pin 6',
      7: 'Digital I/O / Relay 1 (D7)',
      8: 'Digital I/O / Relay 2 (D8)',
      9: 'PWM ~Pin 9 (Default PWM)',
      10: 'PWM ~Pin 10 / SPI SS',
      11: 'PWM ~Pin 11 / SPI MOSI',
      12: 'Digital I/O / Relay 4 (D12)',
      13: 'Built-in LED (Pin 13) / SPI SCK',
      14: 'Analog In A0 / Digital 14',
      15: 'Analog In A1 / Digital 15',
      16: 'Analog In A2 / Digital 16',
      17: 'Analog In A3 / Digital 17',
      18: 'Analog In A4 (I2C SDA) / Digital 18',
      19: 'Analog In A5 (I2C SCL) / Digital 19',
    },
    hasClassicBt: false,
    hasBle: false,
    hasDac: false,
    hasTouch: false,
    bluetoothTypeDescription:
        'External HC-05 / HC-06 Bluetooth Module (via SoftwareSerial)',
  );

  static const MicrocontrollerBoard esp32DevKitV1 = MicrocontrollerBoard(
    type: BoardType.esp32DevKitV1,
    id: 'esp32_devkit_v1',
    name: 'ESP32 DevKit V1 (30/36 Pin)',
    shortName: 'ESP32 DevKit V1',
    chipFamily: 'ESP-WROOM-32 (Tensilica Xtensa Dual-Core LX6)',
    logicVoltage: '3.3V Logic',
    clockSpeed: '240 MHz',
    description:
        'Powerful dual-core MCU with built-in Classic Bluetooth SPP, BLE, 2x True 8-bit DACs, 10 capacitive touch pins, and 16 LEDC PWM channels.',
    badgeText: 'ESP32 V1',
    defaultBuiltinLedPin: 2,
    defaultPwmPin: 16,
    defaultRelayPins: [18, 19, 21, 22],
    defaultRgbPins: [25, 26, 27],
    pwmPins: [
      2,
      4,
      5,
      12,
      13,
      14,
      15,
      16,
      17,
      18,
      19,
      21,
      22,
      23,
      25,
      26,
      27,
      32,
      33,
    ],
    adcPins: [
      32,
      33,
      34,
      35,
      36,
      39,
      0,
      2,
      4,
      12,
      13,
      14,
      15,
      25,
      26,
      27,
    ], // 12-bit ADC (0-4095)
    dacPins: [25, 26], // DAC1 (GPIO 25), DAC2 (GPIO 26) - 8-bit True Analog
    touchPins: [4, 0, 2, 15, 13, 12, 14, 27, 33, 32], // T0 - T9
    inputOnlyPins: [34, 35, 36, 39],
    availableGpioPins: [
      0,
      1,
      2,
      3,
      4,
      5,
      12,
      13,
      14,
      15,
      16,
      17,
      18,
      19,
      21,
      22,
      23,
      25,
      26,
      27,
      32,
      33,
      34,
      35,
      36,
      39,
    ],
    pinDescriptions: {
      0: 'Boot strapping / Touch T1 / ADC2',
      1: 'UART0 TX',
      3: 'UART0 RX',
      2: 'Built-in Blue LED / Touch T2 / ADC2_CH2',
      4: 'Touch T0 / ADC2_CH0 / PWM',
      5: 'PWM / VSPI CS',
      12: 'Touch T5 / ADC2_CH5 / PWM',
      13: 'Touch T4 / ADC2_CH4 / PWM',
      14: 'Touch T6 / ADC2_CH6 / PWM',
      15: 'Touch T3 / ADC2_CH3 / PWM',
      16: 'PWM / UART2 RX',
      17: 'PWM / UART2 TX',
      18: 'Relay 1 (Default GPIO 18) / VSPI SCK',
      19: 'Relay 2 (Default GPIO 19) / VSPI MISO',
      21: 'Relay 3 (Default GPIO 21) / I2C SDA',
      22: 'Relay 4 (Default GPIO 22) / I2C SCL',
      23: 'PWM / VSPI MOSI',
      25: 'DAC 1 (True 8-bit Analog Output) / ADC2_CH8',
      26: 'DAC 2 (True 8-bit Analog Output) / ADC2_CH9',
      27: 'Touch T7 / ADC2_CH7 / PWM',
      32: 'Touch T9 / ADC1_CH4 (Input/Output)',
      33: 'Touch T8 / ADC1_CH5 (Input/Output)',
      34: 'ADC1_CH6 (Input Only, No Pullup)',
      35: 'ADC1_CH7 (Input Only, No Pullup)',
      36: 'ADC1_CH0 (Sensor VP, Input Only)',
      39: 'ADC1_CH3 (Sensor VN, Input Only)',
    },
    hasClassicBt: true,
    hasBle: true,
    hasDac: true,
    hasTouch: true,
    bluetoothTypeDescription:
        'Native On-Chip Bluetooth Serial (Classic SPP BluetoothSerial.h)',
  );

  static const MicrocontrollerBoard esp32S3 = MicrocontrollerBoard(
    type: BoardType.esp32S3,
    id: 'esp32_s3',
    name: 'ESP32-S3 DevKitC-1',
    shortName: 'ESP32-S3',
    chipFamily: 'ESP32-S3 (Xtensa Dual-Core LX7 with Vector Instructions)',
    logicVoltage: '3.3V Logic',
    clockSpeed: '240 MHz',
    description:
        'High-performance AI/Vector MCU with 44 GPIOs, USB-OTG, BLE 5.0, 14 Touch channels, and up to 20 ADC channels.',
    badgeText: 'ESP32-S3',
    defaultBuiltinLedPin: 48, // WS2812 RGB LED on GPIO 48
    defaultPwmPin: 18,
    defaultRelayPins: [4, 5, 6, 7],
    defaultRgbPins: [15, 16, 17],
    builtinRgbPin: 48,
    pwmPins: [
      1,
      2,
      3,
      4,
      5,
      6,
      7,
      8,
      9,
      10,
      11,
      12,
      13,
      14,
      15,
      16,
      17,
      18,
      19,
      20,
      21,
      38,
      39,
      40,
      41,
      42,
      47,
      48,
    ],
    adcPins: [
      1,
      2,
      3,
      4,
      5,
      6,
      7,
      8,
      9,
      10,
      11,
      12,
      13,
      14,
      15,
      16,
      17,
      18,
      19,
      20,
    ],
    dacPins: [], // Hardware DAC removed on S3
    touchPins: [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14], // Touch 1 - 14
    availableGpioPins: [
      0,
      1,
      2,
      3,
      4,
      5,
      6,
      7,
      8,
      9,
      10,
      11,
      12,
      13,
      14,
      15,
      16,
      17,
      18,
      19,
      20,
      21,
      35,
      36,
      37,
      38,
      39,
      40,
      41,
      42,
      43,
      44,
      45,
      46,
      47,
      48,
    ],
    inputOnlyPins: [46],
    reservedPins: [19, 20, 35, 36, 37],
    pinDescriptions: {
      1: 'Touch 1 / ADC1_CH0',
      2: 'Touch 2 / ADC1_CH1',
      3: 'Touch 3 / ADC1_CH2',
      4: 'Relay 1 (Default GPIO 4) / Touch 4 / ADC1_CH3',
      5: 'Relay 2 (Default GPIO 5) / Touch 5 / ADC1_CH4',
      6: 'Relay 3 (Default GPIO 6) / Touch 6 / ADC1_CH5',
      7: 'Relay 4 (Default GPIO 7) / Touch 7 / ADC1_CH6',
      8: 'Touch 8 / ADC1_CH7',
      9: 'Touch 9 / ADC1_CH8',
      10: 'Touch 10 / ADC1_CH9',
      11: 'Touch 11 / ADC2_CH0',
      12: 'Touch 12 / ADC2_CH1',
      13: 'Touch 13 / ADC2_CH2',
      14: 'Touch 14 / ADC2_CH3',
      18: 'Default PWM / ADC2',
      19: 'Native USB D?',
      20: 'Native USB D+',
      35: 'May be attached to octal flash or PSRAM',
      36: 'May be attached to octal flash or PSRAM',
      37: 'May be attached to octal flash or PSRAM',
      43: 'UART0 TX',
      44: 'UART0 RX',
      45: 'Boot strapping pin',
      46: 'Boot strapping pin / input only',
      21: 'PWM / GPIO 21',
      38: 'PWM / SPI / JTAG',
      47: 'PWM / GPIO 47',
      48: 'Built-in WS2812 RGB LED (GPIO 48)',
    },
    hasClassicBt: false,
    hasBle: true,
    hasDac: false,
    hasTouch: true,
    bluetoothTypeDescription:
        'Native BLE 5.0 (Bluetooth Low Energy) / USB Serial',
  );

  static List<int> _pins(int first, int last) =>
      List.generate(last - first + 1, (index) => first + index);

  static MicrocontrollerBoard _profile({
    required BoardType type,
    String? id,
    required String name,
    required String badge,
    required String chip,
    required String voltage,
    required String clock,
    required List<int> pins,
    required List<int> pwm,
    required List<int> adc,
    List<int> dac = const [],
    List<int> touch = const [],
    List<int> inputs = const [],
    List<int> reserved = const [],
    Map<int, String> notes = const {},
    bool ble = false,
    int led = 13,
    int? pixel,
    List<int> relays = const [7, 8, 4, 12],
    List<int> rgb = const [9, 10, 11],
  }) => MicrocontrollerBoard(
    type: type,
    id: id ?? type.name,
    name: name,
    shortName: badge,
    chipFamily: chip,
    logicVoltage: voltage,
    clockSpeed: clock,
    description: 'GPIO and peripheral capabilities for $name.',
    badgeText: badge,
    defaultBuiltinLedPin: led,
    defaultPwmPin: rgb.first,
    defaultRelayPins: relays,
    defaultRgbPins: rgb,
    builtinRgbPin: pixel,
    pwmPins: pwm,
    adcPins: adc,
    dacPins: dac,
    touchPins: touch,
    availableGpioPins: pins,
    inputOnlyPins: inputs,
    reservedPins: reserved,
    pinDescriptions: notes,
    hasClassicBt: false,
    hasBle: ble,
    hasDac: dac.isNotEmpty,
    hasTouch: touch.isNotEmpty,
    bluetoothTypeDescription: ble
        ? 'Bluetooth LE UART with compatible firmware'
        : 'External Bluetooth serial module',
  );

  static final arduinoNano = _profile(
    type: BoardType.arduinoNano,
    name: 'Arduino Nano (Classic)',
    badge: 'NANO',
    chip: 'ATmega328P',
    voltage: '5V logic',
    clock: '16 MHz',
    pins: _pins(0, 21),
    pwm: arduinoUno.pwmPins,
    adc: _pins(14, 21),
    inputs: [20, 21],
    notes: {
      0: 'UART RX',
      1: 'UART TX',
      20: 'A6 analog input only',
      21: 'A7 analog input only',
    },
  );

  static final arduinoMega = _profile(
    type: BoardType.arduinoMega,
    name: 'Arduino Mega 2560',
    badge: 'MEGA 2560',
    chip: 'ATmega2560',
    voltage: '5V logic',
    clock: '16 MHz',
    pins: _pins(0, 69),
    pwm: [..._pins(2, 13), 44, 45, 46],
    adc: _pins(54, 69),
    notes: {
      0: 'UART0 RX',
      1: 'UART0 TX',
      20: 'I?C SDA',
      21: 'I?C SCL',
      50: 'SPI MISO',
      51: 'SPI MOSI',
      52: 'SPI SCK',
      53: 'SPI SS',
    },
  );

  static final arduino32u4 = _profile(
    type: BoardType.arduino32u4,
    name: 'Arduino Leonardo / Micro',
    badge: '32U4',
    chip: 'ATmega32U4',
    voltage: '5V logic',
    clock: '16 MHz',
    pins: _pins(0, 23),
    pwm: [3, 5, 6, 9, 10, 11, 13],
    adc: _pins(18, 29),
    notes: {
      0: 'UART RX',
      1: 'UART TX',
      2: 'I?C SDA',
      3: 'I?C SCL',
      24: 'A6 ? physical D4',
      25: 'A7 ? physical D6',
      26: 'A8 ? physical D8',
      27: 'A9 ? physical D9',
      28: 'A10 ? physical D10',
      29: 'A11 ? physical D12',
    },
  );

  static final arduinoNanoEvery = _profile(
    type: BoardType.arduinoNanoEvery,
    name: 'Arduino Nano Every',
    badge: 'NANO EVERY',
    chip: 'ATmega4809',
    voltage: '5V logic',
    clock: '20 MHz',
    pins: _pins(0, 21),
    pwm: [3, 5, 6, 9, 10],
    adc: _pins(14, 21),
    rgb: [9, 10, 6],
    notes: {0: 'UART RX', 1: 'UART TX'},
  );

  static final arduinoUnoR4 = _profile(
    type: BoardType.arduinoUnoR4,
    name: 'Arduino UNO R4 Minima / WiFi',
    badge: 'UNO R4',
    chip: 'Renesas RA4M1',
    voltage: '5V logic',
    clock: '48 MHz',
    pins: _pins(0, 19),
    pwm: arduinoUno.pwmPins,
    adc: _pins(14, 19),
    dac: [14],
    notes: {
      0: 'UART RX',
      1: 'UART TX',
      14: 'A0 / 12-bit DAC',
      18: 'I?C SDA',
      19: 'I?C SCL',
    },
  );

  static final esp32C3 = _profile(
    type: BoardType.esp32C3,
    name: 'ESP32-C3-DevKitM-1',
    badge: 'ESP32-C3',
    chip: 'ESP32-C3 (RISC-V)',
    voltage: '3.3V logic',
    clock: '160 MHz',
    pins: [..._pins(0, 10), 18, 19, 20, 21],
    pwm: [..._pins(0, 10), 20, 21],
    adc: _pins(0, 5),
    reserved: [18, 19],
    ble: true,
    led: 8,
    pixel: 8,
    relays: [3, 4, 5, 6],
    rgb: [0, 1, 7],
    notes: {
      2: 'Boot strapping / ADC',
      8: 'RGB LED / boot strapping',
      9: 'BOOT button / strapping',
      18: 'Native USB D?',
      19: 'Native USB D+',
      20: 'UART RX',
      21: 'UART TX',
    },
  );

  static final esp32C6 = _profile(
    type: BoardType.esp32C6,
    name: 'ESP32-C6-DevKitC-1',
    badge: 'ESP32-C6',
    chip: 'ESP32-C6 (RISC-V)',
    voltage: '3.3V logic',
    clock: '160 MHz',
    pins: _pins(0, 23),
    pwm: [..._pins(0, 11), ..._pins(14, 23)],
    adc: _pins(0, 6),
    reserved: [12, 13],
    ble: true,
    led: 8,
    pixel: 8,
    relays: [0, 1, 2, 3],
    rgb: [18, 19, 20],
    notes: {
      8: 'RGB LED / boot strapping',
      9: 'BOOT button / strapping',
      12: 'Native USB D?',
      13: 'Native USB D+',
      15: 'Boot strapping',
      16: 'UART TX',
      17: 'UART RX',
    },
  );

  static final esp32S2 = _profile(
    type: BoardType.esp32S2,
    name: 'ESP32-S2-Saola-1',
    badge: 'ESP32-S2',
    chip: 'ESP32-S2 (Xtensa LX7)',
    voltage: '3.3V logic',
    clock: '240 MHz',
    pins: [..._pins(0, 21), ..._pins(33, 46)],
    pwm: [..._pins(0, 18), 21, ..._pins(33, 45)],
    adc: _pins(1, 20),
    dac: [17, 18],
    touch: _pins(1, 14),
    inputs: [46],
    reserved: [19, 20],
    led: 18,
    pixel: 18,
    relays: [4, 5, 6, 7],
    rgb: [15, 16, 17],
    notes: {
      0: 'BOOT button / strapping',
      18: 'RGB LED / DAC2',
      19: 'Native USB D?',
      20: 'Native USB D+',
      45: 'Boot strapping',
      46: 'Input only / boot strapping',
    },
  );

  static final List<MicrocontrollerBoard> allBoards = List.unmodifiable([
    arduinoUno,
    arduinoNano,
    arduinoMega,
    arduino32u4,
    arduinoNanoEvery,
    arduinoUnoR4,
    esp32DevKitV1,
    esp32S2,
    esp32S3,
    esp32C3,
    esp32C6,
  ]);

  factory MicrocontrollerBoard.manual(
    String name, {
    required List<int> outputs,
    required List<int> pwm,
    required List<int> adc,
    required List<int> dac,
    required List<int> touch,
    required List<int> inputOnly,
  }) {
    final title = name.trim();
    final pins = {
      ...outputs,
      ...pwm,
      ...adc,
      ...dac,
      ...touch,
      ...inputOnly,
    }.toList()..sort();
    final writable = outputs.toSet();
    if (title.isEmpty ||
        title.length > 60 ||
        outputs.isEmpty ||
        pins.any((pin) => pin < 0 || pin > 255) ||
        inputOnly.any(writable.contains) ||
        !pwm.every(writable.contains) ||
        !dac.every(writable.contains)) {
      throw const FormatException(
        'Enter valid pin numbers. PWM and DAC pins must also be listed as outputs.',
      );
    }
    final colorPins = pwm.isNotEmpty ? pwm : outputs;
    return _profile(
      type: BoardType.manual,
      id: 'manual:${title.toLowerCase()}',
      name: title,
      badge: 'MANUAL',
      chip: 'User-defined GPIO',
      voltage: 'See the board pinout',
      clock: 'Board specific',
      pins: pins,
      pwm: pwm,
      adc: adc,
      dac: dac,
      touch: touch,
      inputs: pins.where((pin) => !writable.contains(pin)).toList(),
      led: outputs.first,
      relays: List.generate(4, (index) => outputs[index % outputs.length]),
      rgb: List.generate(3, (index) => colorPins[index % colorPins.length]),
    );
  }

  factory MicrocontrollerBoard.manualFromJson(Map data) {
    List<int> pins(String key) => (data[key] as List).cast<int>();
    return MicrocontrollerBoard.manual(
      data['name'] as String,
      outputs: pins('outputs'),
      pwm: pins('pwm'),
      adc: pins('adc'),
      dac: pins('dac'),
      touch: pins('touch'),
      inputOnly: pins('inputs'),
    );
  }

  Map<String, Object> manualToJson() => {
    'name': name,
    'outputs': outputPins,
    'pwm': pwmPins,
    'adc': adcPins,
    'dac': dacPins,
    'touch': touchPins,
    'inputs': inputOnlyPins,
  };

  static MicrocontrollerBoard? forFqbn(String fqbn) => switch (fqbn) {
    'arduino:avr:uno' || 'arduino:avr:unomini' => arduinoUno,
    'arduino:avr:nano' => arduinoNano,
    'arduino:avr:mega' => arduinoMega,
    'arduino:avr:leonardo' || 'arduino:avr:micro' => arduino32u4,
    'arduino:megaavr:nona4809' => arduinoNanoEvery,
    'arduino:renesas_uno:minima' ||
    'arduino:renesas_uno:unor4wifi' => arduinoUnoR4,
    'esp32:esp32:esp32' || 'esp32:esp32:esp32doit-devkit-v1' => esp32DevKitV1,
    'esp32:esp32:esp32s2' => esp32S2,
    'esp32:esp32:esp32s3' => esp32S3,
    'esp32:esp32:esp32c3' => esp32C3,
    'esp32:esp32:esp32c6' => esp32C6,
    _ => null,
  };

  static MicrocontrollerBoard getById(String id) {
    return allBoards.firstWhere((b) => b.id == id, orElse: () => esp32DevKitV1);
  }

  static MicrocontrollerBoard getByType(BoardType type) {
    return allBoards.firstWhere(
      (b) => b.type == type,
      orElse: () => esp32DevKitV1,
    );
  }
}

class BoardPinConfig {
  final int builtinLedPin;
  final int relay1Pin;
  final int relay2Pin;
  final int relay3Pin;
  final int relay4Pin;
  final int pwmPin;
  final int rgbRedPin;
  final int rgbGreenPin;
  final int rgbBluePin;
  final bool isCommonAnode;
  final bool isRgbBuiltin;

  const BoardPinConfig({
    required this.builtinLedPin,
    required this.relay1Pin,
    required this.relay2Pin,
    required this.relay3Pin,
    required this.relay4Pin,
    required this.pwmPin,
    this.rgbRedPin = 4,
    this.rgbGreenPin = 5,
    this.rgbBluePin = 6,
    this.isCommonAnode = false,
    this.isRgbBuiltin = false,
  });

  factory BoardPinConfig.fromBoard(MicrocontrollerBoard board) {
    return BoardPinConfig(
      builtinLedPin: board.defaultBuiltinLedPin,
      relay1Pin: board.defaultRelayPins[0],
      relay2Pin: board.defaultRelayPins[1],
      relay3Pin: board.defaultRelayPins[2],
      relay4Pin: board.defaultRelayPins[3],
      pwmPin: board.defaultPwmPin,
      rgbRedPin: board.defaultRgbPins[0],
      rgbGreenPin: board.defaultRgbPins[1],
      rgbBluePin: board.defaultRgbPins[2],
      isCommonAnode: false,
      isRgbBuiltin: board.builtinRgbPin != null,
    );
  }

  BoardPinConfig copyWith({
    int? builtinLedPin,
    int? relay1Pin,
    int? relay2Pin,
    int? relay3Pin,
    int? relay4Pin,
    int? pwmPin,
    int? rgbRedPin,
    int? rgbGreenPin,
    int? rgbBluePin,
    bool? isCommonAnode,
    bool? isRgbBuiltin,
  }) {
    return BoardPinConfig(
      builtinLedPin: builtinLedPin ?? this.builtinLedPin,
      relay1Pin: relay1Pin ?? this.relay1Pin,
      relay2Pin: relay2Pin ?? this.relay2Pin,
      relay3Pin: relay3Pin ?? this.relay3Pin,
      relay4Pin: relay4Pin ?? this.relay4Pin,
      pwmPin: pwmPin ?? this.pwmPin,
      rgbRedPin: rgbRedPin ?? this.rgbRedPin,
      rgbGreenPin: rgbGreenPin ?? this.rgbGreenPin,
      rgbBluePin: rgbBluePin ?? this.rgbBluePin,
      isCommonAnode: isCommonAnode ?? this.isCommonAnode,
      isRgbBuiltin: isRgbBuiltin ?? this.isRgbBuiltin,
    );
  }

  BoardPinConfig validate(MicrocontrollerBoard board) {
    final defaults = BoardPinConfig.fromBoard(board);
    int output(int pin, int fallback) => board.canOutput(pin) ? pin : fallback;
    int pwm(int pin, int fallback) =>
        board.canOutput(pin) && board.pwmPins.contains(pin) ? pin : fallback;
    return copyWith(
      builtinLedPin: output(builtinLedPin, defaults.builtinLedPin),
      relay1Pin: output(relay1Pin, defaults.relay1Pin),
      relay2Pin: output(relay2Pin, defaults.relay2Pin),
      relay3Pin: output(relay3Pin, defaults.relay3Pin),
      relay4Pin: output(relay4Pin, defaults.relay4Pin),
      pwmPin: pwm(pwmPin, defaults.pwmPin),
      rgbRedPin: pwm(rgbRedPin, defaults.rgbRedPin),
      rgbGreenPin: pwm(rgbGreenPin, defaults.rgbGreenPin),
      rgbBluePin: pwm(rgbBluePin, defaults.rgbBluePin),
      isRgbBuiltin: isRgbBuiltin && board.builtinRgbPin != null,
    );
  }

  Map<String, Object> toJson() => {
    'led': builtinLedPin,
    'relay1': relay1Pin,
    'relay2': relay2Pin,
    'relay3': relay3Pin,
    'relay4': relay4Pin,
    'pwm': pwmPin,
    'red': rgbRedPin,
    'green': rgbGreenPin,
    'blue': rgbBluePin,
    'anode': isCommonAnode,
    'builtinRgb': isRgbBuiltin,
  };

  factory BoardPinConfig.fromJson(MicrocontrollerBoard board, Map values) {
    int? pin(String key) => values[key] is int ? values[key] as int : null;
    bool? flag(String key) => values[key] is bool ? values[key] as bool : null;
    return BoardPinConfig.fromBoard(board)
        .copyWith(
          builtinLedPin: pin('led'),
          relay1Pin: pin('relay1'),
          relay2Pin: pin('relay2'),
          relay3Pin: pin('relay3'),
          relay4Pin: pin('relay4'),
          pwmPin: pin('pwm'),
          rgbRedPin: pin('red'),
          rgbGreenPin: pin('green'),
          rgbBluePin: pin('blue'),
          isCommonAnode: flag('anode'),
          isRgbBuiltin: flag('builtinRgb'),
        )
        .validate(board);
  }

  List<int> get allRelayPins => [relay1Pin, relay2Pin, relay3Pin, relay4Pin];
}
