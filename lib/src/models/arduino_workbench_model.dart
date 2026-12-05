import 'dart:convert';

import 'package:flutter/services.dart';

import 'board_model.dart';

typedef JsonObject = Map<String, dynamic>;

List<JsonObject> jsonObjects(dynamic value) =>
    (value as List<dynamic>? ?? const []).whereType<JsonObject>().toList();

class ArduinoBoard {
  final String name;
  final String fqbn;
  final String chip;
  final String upload;
  final String flash;
  final Map<String, JsonObject> menus;
  final Map<String, String> options;

  const ArduinoBoard({
    required this.name,
    required this.fqbn,
    this.chip = '',
    this.upload = 'export',
    this.flash = '',
    this.menus = const {},
    this.options = const {},
  });

  bool get supportsUsb {
    if (upload == 'export' ||
        (upload == 'mega' && options['cpu'] == 'atmega1280') ||
        (fqbn == 'arduino:avr:nano' && options['cpu'] == 'atmega168')) {
      return false;
    }
    final size = options['FlashSize'] ?? flash;
    final megabytes = int.tryParse(RegExp(r'^\d+').stringMatch(size) ?? '');
    return upload != 'esp' || megabytes == null || megabytes <= 16;
  }

  // The compiler catalog also contains older selections and vendor variants.
  static const _esp32PickerBoards = {
    'esp32:esp32:nano_nora',
    'esp32:esp32:esp32',
    'esp32:esp32:esp32doit-devkit-v1',
    'esp32:esp32:esp32cam',
    'esp32:esp32:esp32wrover',
    'esp32:esp32:esp32wroverkit',
    'esp32:esp32:esp32s2',
    'esp32:esp32:esp32s3',
    'esp32:esp32:esp32s3-octal',
    'esp32:esp32:esp32c3',
    'esp32:esp32:esp32c5',
    'esp32:esp32:esp32c6',
    'esp32:esp32:esp32h2',
    'esp32:esp32:esp32p4',
  };

  static const _vendorBoardsInArduinoPackages = {
    'arduino:avr:circuitplay32u4cat',
    'arduino:avr:one',
    'arduino:mbed_rp2040:pico',
  };

  bool get isListedInPicker =>
      _esp32PickerBoards.contains(fqbn) ||
      (fqbn.startsWith('arduino:') &&
          !_vendorBoardsInArduinoPackages.contains(fqbn));

  static const _searchAliases = {
    'arduino:avr:uno': 'Uno R3 Uno Rev3 Uno Rev 3',
    'arduino:avr:nano': 'Classic Nano Old Bootloader',
    'arduino:avr:mega': 'Arduino Mega 2560 Arduino Mega 1280',
    'arduino:renesas_uno:minima': 'Uno R4 RA4M1',
    'arduino:renesas_uno:unor4wifi': 'Uno R4 Wi-Fi RA4M1',
    'arduino:mbed_nano:nano33ble': 'Nano 33 BLE Sense',
    'esp32:esp32:esp32': 'ESP WROOM 32',
    'esp32:esp32:esp32doit-devkit-v1': 'DOIT ESP WROOM 32',
    'esp32:esp32:nano_nora': 'Nano ESP32 NORA-W106',
  };

  static final _searchPunctuation = RegExp(r'[^a-z0-9]+');

  static String _searchKey(String value) => value
      .toLowerCase()
      .replaceAll('ú', 'u')
      .replaceAll(_searchPunctuation, '');

  static List<ArduinoBoard> searchPicker(
    List<ArduinoBoard> boards,
    String query,
  ) {
    final phrase = _searchKey(query);
    final words = query.trim().split(RegExp(r'\s+')).map(_searchKey);
    final matches = <(ArduinoBoard, int)>[];
    for (final board in boards) {
      if (!board.isListedInPicker) continue;
      if (phrase.isEmpty) {
        matches.add((board, board.supportsUsb ? 0 : 1));
        continue;
      }
      final name = _searchKey(board.name);
      final target = _searchKey(board.fqbn);
      final aliases = _searchKey(_searchAliases[board.fqbn] ?? '');
      final cpuChoices = board.menus['cpu']?['choices'] as Map?;
      final details = _searchKey(
        '${board.chip} ${cpuChoices?.keys.join(' ') ?? ''} '
        '${cpuChoices?.values.join(' ') ?? ''}',
      );
      final fields = [name, target, aliases, details];
      if (!words.every((word) => fields.any((field) => field.contains(word)))) {
        continue;
      }
      final rank = switch (phrase) {
        _ when phrase == name || phrase == target => 0,
        _ when name.startsWith(phrase) => 1,
        _ when name.contains(phrase) => 2,
        _ when aliases.contains(phrase) || target.contains(phrase) => 3,
        _ => 4,
      };
      matches.add((board, rank));
    }
    matches.sort((a, b) {
      final byRank = a.$2.compareTo(b.$2);
      if (byRank != 0) return byRank;
      return a.$1.name.toLowerCase().compareTo(b.$1.name.toLowerCase());
    });
    return matches.map((match) => match.$1).toList();
  }

  ArduinoBoard withOptions(Map<String, String> selected) => ArduinoBoard(
    name: name,
    fqbn: fqbn,
    chip: chip,
    upload: upload,
    flash: flash,
    menus: menus,
    options: Map.unmodifiable({
      for (final entry in selected.entries)
        if ((menus[entry.key]?['choices'] as Map?)?.containsKey(entry.value) ==
            true)
          entry.key: entry.value,
    }),
  );

  static final usbProfiles = List<ArduinoBoard>.unmodifiable([
    ArduinoBoard(
      name: MicrocontrollerBoard.arduinoUno.shortName,
      fqbn: 'arduino:avr:uno',
      upload: 'avr',
    ),
    const ArduinoBoard(
      name: 'Arduino Nano',
      fqbn: 'arduino:avr:nano',
      upload: 'avr',
    ),
    ArduinoBoard(
      name: MicrocontrollerBoard.esp32DevKitV1.shortName,
      fqbn: 'esp32:esp32:esp32doit-devkit-v1',
      upload: 'esp',
    ),
    ArduinoBoard(
      name: MicrocontrollerBoard.esp32S3.shortName,
      fqbn: 'esp32:esp32:esp32s3',
      upload: 'esp',
    ),
  ]);

  static List<ArduinoBoard>? _loadedCatalog;

  static Future<List<ArduinoBoard>> get catalog async =>
      _loadedCatalog ??= await _loadCatalog();

  static Future<List<ArduinoBoard>> _loadCatalog() async {
    try {
      final asset = await rootBundle.load('assets/toolchain/boards.json');
      final bytes = asset.buffer.asUint8List(
        asset.offsetInBytes,
        asset.lengthInBytes,
      );
      final data = jsonDecode(utf8.decode(bytes)) as JsonObject;
      return List.unmodifiable(
        jsonObjects(data['boards']).map(ArduinoBoard.fromJson),
      );
    } on Exception {
      return usbProfiles;
    }
  }

  factory ArduinoBoard.fromJson(JsonObject data) => ArduinoBoard(
    name: data['name'] as String,
    fqbn: data['fqbn'] as String,
    chip: data['chip'] as String? ?? '',
    upload: data['upload'] as String? ?? 'export',
    flash: data['flash'] as String? ?? '',
    menus: Map<String, JsonObject>.from(data['menus'] as Map? ?? const {}),
  );
}

const arduinoBaudRates = [
  300,
  1200,
  2400,
  4800,
  9600,
  14400,
  19200,
  28800,
  38400,
  57600,
  74880,
  115200,
  128000,
  230400,
  250000,
  460800,
  500000,
  921600,
  1000000,
  2000000,
];

int arduinoDefaultBaud(String fqbn) =>
    fqbn.startsWith('arduino:avr:') ? 9600 : 115200;

class ArduinoSketch {
  final String name;
  final Map<String, String> files;

  ArduinoSketch(this.name, Map<String, String> files)
    : files = Map.unmodifiable(files);

  factory ArduinoSketch.create(String name, {String? source}) => ArduinoSketch(
    name,
    {'$name.ino': source ?? 'void setup() {\n}\n\nvoid loop() {\n}\n'},
  );

  factory ArduinoSketch.fromJson(JsonObject data) => ArduinoSketch(
    data['name'] as String,
    Map<String, String>.from(data['files'] as Map),
  );

  String get mainFile => '$name.ino';

  JsonObject toJson() => {'name': name, 'files': files};

  ArduinoSketch withFile(String file, String source) =>
      ArduinoSketch(name, {...files, file: source});

  ArduinoSketch withoutFile(String file) =>
      ArduinoSketch(name, {...files}..remove(file));

  static final namePattern = RegExp(r'^[A-Za-z0-9_][A-Za-z0-9_-]{0,62}$');
  static final filePattern = RegExp(
    r'^[A-Za-z0-9_][A-Za-z0-9_.-]{0,62}\.(ino|h|hpp|c|cpp|S)$',
  );
  static final _reservedName = RegExp(
    r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$',
    caseSensitive: false,
  );

  static bool validName(String name) =>
      namePattern.hasMatch(name) && !_reservedName.hasMatch(name);

  static bool validFile(String file) =>
      filePattern.hasMatch(file) &&
      !_reservedName.hasMatch(file.split('.').first);
}
