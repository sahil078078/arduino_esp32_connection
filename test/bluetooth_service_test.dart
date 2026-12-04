import 'dart:async';

import 'package:arduino_control_app/src/models/bluetooth_device_model.dart';
import 'package:arduino_control_app/src/services/bluetooth_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('app.arduino.esp32.controller.com/bluetooth');
  final device = BluetoothDeviceModel(
    name: 'HC-05',
    address: 'AB:CD:EF:01:23:45',
    isPaired: true,
  );

  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.android);
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    channel.setMethodCallHandler(null);
  });

  test('scan waits for permission and can retry after denial', () async {
    final grant = Completer<bool>();
    var authorized = false;
    var starts = 0;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      switch (call.method) {
        case 'requestPermissions':
          expect(call.arguments, {'discovery': true});
          return authorized ? true : grant.future;
        case 'startDiscovery':
          starts++;
          return true;
        case 'getBondedDevices':
          return <Object>[];
        case 'isBluetoothEnabled':
          return true;
        default:
          fail('Unexpected method: ${call.method}');
      }
    });
    final service = DefaultBluetoothService();
    final scanning = service.startScan();
    expect(service.isScanning, isTrue);
    expect(starts, 0);
    grant.complete(false);
    await scanning;
    expect(service.isScanning, isFalse);
    expect(service.lastError, contains('Nearby devices'));
    expect(starts, 0);

    authorized = true;
    await service.startScan();
    expect(starts, 1);
    expect(service.lastError, isNull);
  });

  test(
    'paired connect requests connect permission only and reports native errors',
    () async {
      var failConnection = true;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        switch (call.method) {
          case 'getBondedDevices':
            return <Object>[];
          case 'isBluetoothEnabled':
            return true;
          case 'requestPermissions':
            expect(call.arguments, {'discovery': false});
            return true;
          case 'connect':
            expect(call.arguments, {'address': device.address, 'pin': null});
            if (failConnection) {
              throw PlatformException(
                code: 'CONNECT_FAILED',
                message: 'Could not open the module serial connection.',
              );
            }
            return true;
          default:
            fail('Unexpected method: ${call.method}');
        }
      });
      final service = DefaultBluetoothService();
      final attempt = service.connect(device);
      expect(service.isConnecting, isTrue);
      expect(await attempt, isFalse);
      expect(service.isConnecting, isFalse);
      expect(service.lastError, 'Could not open the module serial connection.');

      failConnection = false;
      expect(await service.connect(device), isTrue);
      expect(service.connectedDevice?.address, device.address);
      expect(service.lastError, isNull);
    },
  );

  test(
    'BLE UART uses its transport without marking an unbonded board paired',
    () async {
      final ble = BluetoothDeviceModel(
        name: 'ESP32-S3 UART',
        address: device.address,
        preferBle: true,
      );
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        switch (call.method) {
          case 'getBondedDevices':
            return <Object>[];
          case 'requestPermissions':
          case 'isBluetoothEnabled':
            return true;
          case 'connect':
            expect(call.arguments, {
              'address': ble.address,
              'pin': null,
              'preferBle': true,
            });
            return {'transport': 'ble', 'isPaired': false};
          case 'sendData':
            expect(call.arguments, {'data': 'B'});
            return true;
          default:
            fail('Unexpected method: ${call.method}');
        }
      });
      final service = DefaultBluetoothService();
      expect(await service.connect(ble), isTrue);
      expect(service.connectedDevice?.preferBle, isTrue);
      expect(service.connectedDevice?.isPaired, isFalse);
      expect(await service.sendChar('B'), isTrue);
    },
  );
}
