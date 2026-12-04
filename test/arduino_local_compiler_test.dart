import 'dart:convert';
import 'dart:io';

import 'package:arduino_control_app/src/models/arduino_workbench_model.dart';
import 'package:arduino_control_app/src/services/arduino_local_compiler.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _LocalHttpClient extends HttpOverrides {}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const bridge = MethodChannel(
    'app.arduino.esp32.controller.com/local_compiler',
  );

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    messenger.setMockMessageHandler('flutter/assets', (request) async {
      const codec = StringCodec();
      if (codec.decodeMessage(request) !=
          'assets/toolchain/arduino_local_compiler.py') {
        return null;
      }
      return codec.encodeMessage(
        '# Fixture supplied by the mocked Termux worker.',
      );
    });
  });
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMessageHandler('flutter/assets', null);
    messenger.setMockMethodCallHandler(bridge, null);
  });

  test(
    'Verify keeps the sketch on loopback and uses the selected Nano CPU',
    () async {
      const hex = ':00000001FF\n';
      final client = _LocalHttpClient().createHttpClient(null);
      addTearDown(() => client.close(force: true));
      messenger.setMockMethodCallHandler(bridge, (call) async {
        if (call.method == 'environment') return 'available';
        expect(call.method, 'run');
        expect(call.arguments['stage'], 'verify');
        final address = Uri.parse(call.arguments['url'] as String);
        expect(address.host, '127.0.0.1');
        expect(address.pathSegments.single, hasLength(64));

        final unrelated = await client.getUrl(
          address.replace(path: '/request'),
        );
        expect((await unrelated.close()).statusCode, HttpStatus.notFound);
        final request = await client.getUrl(Uri.parse('$address/request'));
        final payload = await utf8.decoder.bind(await request.close()).join();
        expect(jsonDecode(payload), {
          'stage': 'verify',
          'fqbn': 'arduino:avr:nano',
          'options': {'cpu': 'atmega328old'},
          'name': 'Blink',
          'files': {'Blink.ino': 'void setup() {}\nvoid loop() {}'},
          'libraries': [],
        });

        final result = await client.postUrl(Uri.parse('$address/result'));
        final data = utf8.encode(
          jsonEncode({'log': 'Compiler succeeded.', 'hex': hex}),
        );
        result.contentLength = data.length;
        result.add(data);
        expect((await result.close()).statusCode, HttpStatus.noContent);
        return <String, Object?>{};
      });

      final compiled = await ArduinoLocalCompiler().verify(
        ArduinoSketch.create(
          'Blink',
          source: 'void setup() {}\nvoid loop() {}',
        ),
        'arduino:avr:nano',
        options: {'cpu': 'atmega328old'},
      );
      expect(compiled.log, 'Compiler succeeded.');
      expect(compiled.intelHex, hex);
      expect(compiled.flashSegments, isEmpty);
    },
  );

  test('Verify reports missing permission without launching setup', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(bridge, (call) async {
      calls.add(call.method);
      return 'permissionRequired';
    });
    final compiler = ArduinoLocalCompiler();
    await expectLater(
      compiler.verify(ArduinoSketch.create('Blink'), 'arduino:avr:uno'),
      throwsA(isA<ArduinoLocalCompilerException>()),
    );
    expect(calls, ['environment']);
  });
}
