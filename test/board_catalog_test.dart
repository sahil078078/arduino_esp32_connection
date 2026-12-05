import 'package:arduino_control_app/src/models/arduino_workbench_model.dart';
import 'package:arduino_control_app/src/models/board_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'vendor board options preserve the supported upload mechanism',
    () async {
      final boards = await ArduinoBoard.catalog;
      ArduinoBoard find(String fqbn) =>
          boards.singleWhere((board) => board.fqbn == fqbn);

      expect(boards.length, greaterThan(300));
      expect(
        boards.map((board) => board.fqbn).toSet(),
        hasLength(boards.length),
      );
      expect(find('esp32:esp32:esp32c6').supportsUsb, isTrue);
      expect(find('esp32:esp32:nano_nora').supportsUsb, isFalse);
      expect(find('arduino:renesas_uno:unor4wifi').supportsUsb, isFalse);
      final mega = find('arduino:avr:mega');
      expect(mega.supportsUsb, isTrue);
      expect(mega.withOptions({'cpu': 'atmega1280'}).supportsUsb, isFalse);
      expect(mega.withOptions({'cpu': 'bad-variant'}).options, isEmpty);
    },
  );

  test('board picker lists Arduino and common ESP32 targets', () async {
    final catalog = await ArduinoBoard.catalog;
    final visible = ArduinoBoard.searchPicker(catalog, '');
    expect(visible.length, lessThan(60));
    final ids = visible.map((board) => board.fqbn);
    expect(
      ids,
      containsAll([
        'arduino:avr:uno',
        'arduino:avr:nano',
        'arduino:avr:mega',
        'arduino:renesas_uno:unor4wifi',
        'esp32:esp32:nano_nora',
        'esp32:esp32:esp32doit-devkit-v1',
        'esp32:esp32:esp32cam',
        'esp32:esp32:esp32c6',
      ]),
    );
    expect(ArduinoBoard.searchPicker(catalog, 'olimex'), isEmpty);
    expect(catalog.any((board) => board.name.contains('OLIMEX')), isTrue);
  });

  test(
    'board search ranks matches and accepts common spelling variants',
    () async {
      final catalog = await ArduinoBoard.catalog;
      const queries = {
        'uno r3': 'arduino:avr:uno',
        'arduino mega 2560': 'arduino:avr:mega',
        ' Arduino:AVR:Nano ': 'arduino:avr:nano',
        'esp 32 c-3': 'esp32:esp32:esp32c3',
        'esp32s3 dev module': 'esp32:esp32:esp32s3',
        'v1  doit': 'esp32:esp32:esp32doit-devkit-v1',
        'esp32 cam': 'esp32:esp32:esp32cam',
        'yun': 'arduino:avr:yun',
      };
      for (final entry in queries.entries) {
        final results = ArduinoBoard.searchPicker(catalog, entry.key);
        expect(results.first.fqbn, entry.value, reason: entry.key);
      }
    },
  );

  test('GPIO constraints enforce the role capabilities of each profile', () {
    final classic = MicrocontrollerBoard.esp32DevKitV1;
    final pins = BoardPinConfig.fromBoard(
      classic,
    ).copyWith(relay2Pin: 34, pwmPin: 36, rgbRedPin: 34).validate(classic);
    expect(pins.relay2Pin, classic.defaultRelayPins[1]);
    expect(pins.pwmPin, classic.defaultPwmPin);
    expect(pins.rgbRedPin, classic.defaultRgbPins.first);
    expect(classic.adcPins, contains(34));
    expect(classic.outputPins, isNot(contains(34)));
    expect(MicrocontrollerBoard.esp32S3.outputPins, isNot(contains(19)));
    expect(MicrocontrollerBoard.arduinoNano.outputPins, isNot(contains(20)));
  });

  test('custom GPIO profiles retain declared input-only pins on reload', () {
    final spec = MicrocontrollerBoard.manual(
      'Custom sensor board',
      outputs: [2, 3, 4, 5],
      pwm: [2, 3, 4],
      adc: [12],
      dac: [],
      touch: [],
      inputOnly: [12],
    );
    final restored = MicrocontrollerBoard.manualFromJson(spec.manualToJson());
    expect(restored.id, spec.id);
    expect(restored.outputPins, [2, 3, 4, 5]);
    expect(restored.outputPwmPins, [2, 3, 4]);
    expect(restored.canOutput(12), isFalse);
  });
}
