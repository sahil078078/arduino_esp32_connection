import 'dart:convert';

import 'package:arduino_control_app/src/services/arduino_usb_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const methodName = 'app.arduino.esp32.controller.com/usb_serial';
  const methods = MethodChannel(methodName);
  const events = MethodChannel('$methodName/events');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(methods, null);
    messenger.setMockMethodCallHandler(events, null);
  });

  test(
    'enumerates, connects and forwards events and UTF-8 serial data',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(events, (_) async => null);
      messenger.setMockMethodCallHandler(methods, (call) async {
        calls.add(call);
        return switch (call.method) {
          'isSupported' => true,
          'devices' => [
            {
              'id': '/dev/bus/usb/001/002:0',
              'name': 'Arduino Uno',
              'vendorId': 0x2341,
              'productId': 0x0043,
              'portIndex': 0,
            },
          ],
          _ => null,
        };
      });

      Future<void> sendEvent(String type, [Object? data]) =>
          messenger.handlePlatformMessage(
            events.name,
            const StandardMethodCodec().encodeSuccessEnvelope({
              'type': type,
              'data': data,
            }),
            (_) {},
          );

      final service = ArduinoUsbService();
      addTearDown(service.dispose);
      final port = (await service.devices()).single;
      expect(port.name, 'Arduino Uno');
      expect(port.vendorId, 0x2341);
      await service.connect(port, 115200);
      expect(calls.last.arguments, {'id': port.id, 'baud': 115200});

      final attached = service.deviceChanges.first;
      await sendEvent('devices');
      await attached;

      final input = service.incoming.first;
      final bytes = utf8.encode('°');
      await sendEvent('data', Uint8List.fromList([bytes.first]));
      await sendEvent('data', Uint8List.fromList([bytes.last]));
      expect(await input, '°');

      await service.write('go\n');
      expect(calls.last.method, 'write');
      expect(calls.last.arguments['data'], isA<Uint8List>());
      expect(calls.last.arguments['data'], utf8.encode('go\n'));

      final disconnected = service.connectionChanges.first;
      await sendEvent('connection', false);
      expect(await disconnected, isFalse);

      const sketch = ':0200000000C03E\n:00000001FF\n';
      await service.uploadFirmware(
        port,
        fqbn: 'arduino:avr:uno',
        intelHex: sketch,
      );
      expect(calls.last.method, 'uploadFirmware');
      expect(calls.last.arguments, {
        'id': port.id,
        'fqbn': 'arduino:avr:uno',
        'hex': sketch,
        'segments': <int, Uint8List>{},
      });
      final progress = service.uploadProgress.first;
      await sendEvent('uploadProgress', 0.65);
      expect(await progress, 0.65);
    },
  );

  test('returns no USB devices on unsupported platforms', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final service = ArduinoUsbService();
    addTearDown(service.dispose);
    expect(await service.isSupported(), isFalse);
    expect(await service.devices(), isEmpty);
  });
}
