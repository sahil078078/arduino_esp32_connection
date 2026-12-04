import 'board_model.dart';

typedef JsonObject = Map<String, dynamic>;

List<JsonObject> jsonObjects(dynamic value) =>
    (value as List<dynamic>? ?? const []).whereType<JsonObject>().toList();

class ArduinoBoard {
  final String name;
  final String fqbn;

  const ArduinoBoard({required this.name, required this.fqbn});

  static final usbProfiles = List<ArduinoBoard>.unmodifiable([
    ArduinoBoard(
      name: MicrocontrollerBoard.arduinoUno.shortName,
      fqbn: 'arduino:avr:uno',
    ),
    const ArduinoBoard(name: 'Arduino Nano', fqbn: 'arduino:avr:nano'),
    ArduinoBoard(
      name: MicrocontrollerBoard.esp32DevKitV1.shortName,
      fqbn: 'esp32:esp32:esp32doit-devkit-v1',
    ),
    ArduinoBoard(
      name: MicrocontrollerBoard.esp32S3.shortName,
      fqbn: 'esp32:esp32:esp32s3',
    ),
  ]);

  factory ArduinoBoard.fromJson(JsonObject data) =>
      ArduinoBoard(name: data['name'] as String, fqbn: data['fqbn'] as String);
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
