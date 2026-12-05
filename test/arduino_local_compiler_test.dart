import 'dart:convert';

import 'package:arduino_control_app/src/models/arduino_workbench_model.dart';
import 'package:arduino_control_app/src/services/arduino_local_compiler.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const bridge = MethodChannel(
    'app.arduino.esp32.controller.com/local_compiler',
  );

  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(bridge, null);
  });

  test(
    'Verify submits the sketch to Android with the selected Nano CPU',
    () async {
      const fqbn = 'arduino:avr:nano';
      const hex = ':00000001FF\n';
      messenger.setMockMethodCallHandler(bridge, (call) async {
        if (call.method == 'status') {
          expect(call.arguments, {'fqbn': fqbn});
          return 'ready';
        }
        expect(call.method, 'run');
        expect(call.arguments['stage'], 'verify');
        expect(call.arguments['fqbn'], fqbn);
        final payload = utf8.decode(call.arguments['request'] as Uint8List);
        expect(jsonDecode(payload), {
          'stage': 'verify',
          'fqbn': fqbn,
          'options': {'cpu': 'atmega328old'},
          'name': 'Blink',
          'files': {'Blink.ino': 'void setup() {}\nvoid loop() {}'},
          'libraries': [],
        });
        return utf8.encode(
          jsonEncode({'log': 'Compiler succeeded.', 'hex': hex}),
        );
      });
      final compiled = await ArduinoLocalCompiler().verify(
        ArduinoSketch.create(
          'Blink',
          source: 'void setup() {}\nvoid loop() {}',
        ),
        fqbn,
        options: {'cpu': 'atmega328old'},
      );
      expect(compiled.log, 'Compiler succeeded.');
      expect(compiled.intelHex, hex);
      expect(compiled.flashSegments, isEmpty);
    },
  );

  test(
    'Compiler setup is requested once per installed board toolchain',
    () async {
      const fqbn = 'arduino:avr:uno';
      var ready = false;
      var installs = 0;
      messenger.setMockMethodCallHandler(bridge, (call) async {
        if (call.method == 'status') return ready ? 'ready' : 'setupRequired';
        expect(call.method, 'run');
        expect(call.arguments['stage'], 'prepare');
        expect(call.arguments['fqbn'], fqbn);
        installs++;
        ready = true;
        return utf8.encode(jsonEncode({'log': 'Compiler installed.'}));
      });
      final compiler = ArduinoLocalCompiler();
      await expectLater(
        compiler.verify(ArduinoSketch.create('Blink'), fqbn),
        throwsA(isA<ArduinoLocalCompilerException>()),
      );
      expect(installs, 0);
      expect(await compiler.prepare(fqbn: fqbn), 'Compiler installed.');
      expect(await compiler.status(fqbn: fqbn), ArduinoCompilerStatus.ready);
      await compiler.prepare(fqbn: fqbn);
      expect(installs, 1);
    },
  );

  test('Native setup errors preserve the compiler log', () async {
    messenger.setMockMethodCallHandler(bridge, (call) async {
      if (call.method == 'status') return 'setupRequired';
      throw PlatformException(
        code: 'COMPILER_ERROR',
        message: 'Could not install the compiler runtime.',
        details: 'Ubuntu package download timed out.',
      );
    });
    await expectLater(
      ArduinoLocalCompiler().prepare(fqbn: 'arduino:avr:uno'),
      throwsA(
        isA<ArduinoLocalCompilerException>()
            .having((error) => error.message, 'message', contains('install'))
            .having((error) => error.log, 'log', contains('package download')),
      ),
    );
  });
}
