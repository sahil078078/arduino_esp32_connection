import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/bluetooth_device_model.dart';
import '../models/bluetooth_message.dart';

abstract class BluetoothService {
  Stream<List<BluetoothDeviceModel>> get devicesStream;
  Stream<BluetoothMessage> get messageStream;
  Stream<String> get speechResultStream;
  Stream<String> get speechStatusStream;
  Stream<bool> get bluetoothStateStream;
  List<BluetoothDeviceModel> get discoveredDevices;
  bool get isScanning;
  bool get isConnected;
  bool get isConnecting;
  BluetoothDeviceModel? get connectedDevice;
  String? get lastError => null;

  Future<bool> isBluetoothEnabled();
  Future<bool> requestEnableBluetooth();
  Future<void> startScan();
  Future<void> stopScan();
  Future<bool> connect(BluetoothDeviceModel device, {String? pin});
  Future<void> disconnect();
  Future<bool> sendText(String text, {String newline = '\n'});
  Future<bool> sendChar(String char);
  Future<bool> sendPwm(int pin, int value);
  Future<bool> startSpeechRecognition();
  Future<void> stopSpeechRecognition();
  Future<bool> startGoogleVoiceDialog();
}

class DefaultBluetoothService implements BluetoothService {
  static const MethodChannel _channel = MethodChannel(
    'app.arduino.esp32.controller.com/bluetooth',
  );

  final StreamController<List<BluetoothDeviceModel>> _devicesController =
      StreamController<List<BluetoothDeviceModel>>.broadcast();
  final StreamController<BluetoothMessage> _messageController =
      StreamController<BluetoothMessage>.broadcast();
  final StreamController<String> _speechResultController =
      StreamController<String>.broadcast();
  final StreamController<String> _speechStatusController =
      StreamController<String>.broadcast();
  final StreamController<bool> _bluetoothStateController =
      StreamController<bool>.broadcast();

  bool _isScanning = false;
  int _scanRequest = 0;
  String? _lastError;

  @override
  String? get lastError => _lastError;
  bool _isConnected = false;
  bool _isConnecting = false;
  int _connectRequest = 0;
  BluetoothDeviceModel? _connectedDevice;

  final List<BluetoothDeviceModel> _discoveredDevices = [];
  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  DefaultBluetoothService() {
    if (_isAndroid) {
      _initAndroidChannel();
    }
  }

  void _initAndroidChannel() {
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'onDeviceDiscovered':
          if (call.arguments is Map) {
            final map = Map<String, dynamic>.from(call.arguments as Map);
            _addDiscoveredDevice(map);
          }
          break;
        case 'onDiscoveryFinished':
          if (!_isScanning) break;
          _isScanning = false;
          if (call.arguments case final String error) _showError(error);
          _devicesController.add(List.unmodifiable(_discoveredDevices));
          break;
        case 'onDataReceived':
          final text = call.arguments as String? ?? '';
          _messageController.add(
            BluetoothMessage(content: text.trimRight(), isTx: false),
          );
          break;
        case 'onConnectionStateChanged':
          if (call.arguments is Map) {
            final map = Map<String, dynamic>.from(call.arguments as Map);
            final connected = map['connected'] as bool? ?? false;
            _isConnected = connected;
            if (!connected) {
              _connectedDevice = null;
              final error = map['error'] as String?;
              if (error != null) {
                _connectRequest++;
                _showError(error);
              }
            }
          }
          break;
        case 'onSpeechResult':
          final text = call.arguments as String? ?? '';
          _speechResultController.add(text);
          break;
        case 'onSpeechPartial':
          final text = call.arguments as String? ?? '';
          _speechResultController.add(text);
          break;
        case 'onSpeechStatus':
          final status = call.arguments as String? ?? 'IDLE';
          _speechStatusController.add(status);
          break;
        case 'onSpeechError':
          final err = call.arguments as String? ?? 'Speech Error';
          _messageController.add(
            BluetoothMessage(content: 'Voice: $err', isTx: false),
          );
          _speechStatusController.add('IDLE');
          break;
        case 'onBluetoothStateChanged':
          final isEnabled = call.arguments as bool? ?? false;
          _bluetoothStateController.add(isEnabled);
          if (isEnabled) {
            unawaited(_loadBondedDevices());
          } else {
            _scanRequest++;
            _connectRequest++;
            _isScanning = false;
            _isConnected = false;
            _connectedDevice = null;
            _messageController.add(
              BluetoothMessage(
                content: 'Bluetooth was turned OFF on this phone.',
                isTx: false,
              ),
            );
          }
          break;
      }
    });

    _loadBondedDevices();
  }

  Future<void> _loadBondedDevices() async {
    try {
      final list = await _channel.invokeMethod<List>('getBondedDevices');
      if (list != null) {
        for (final item in list) {
          if (item is Map) {
            final map = Map<String, dynamic>.from(item);
            _addDiscoveredDevice(map);
          }
        }
      }
    } catch (e) {
      debugPrint('Error loading bonded devices: $e');
    }
  }

  void _addDiscoveredDevice(Map<String, dynamic> map) {
    final addr = map['address'] as String? ?? '';
    if (addr.isEmpty) return;
    final name = map['name'] as String? ?? 'Arduino BT';
    final isPaired = map['isPaired'] as bool? ?? false;
    final rssi = map['rssi'] as int? ?? -60;

    final index = _discoveredDevices.indexWhere((d) => d.address == addr);
    final model = BluetoothDeviceModel(
      name: name,
      address: addr,
      isPaired: isPaired,
      preferBle: map['preferBle'] as bool? ?? false,
      rssi: rssi,
      requiresPin: !isPaired,
      defaultPin: '1234',
    );

    if (index >= 0) {
      _discoveredDevices[index] = model;
    } else {
      _discoveredDevices.add(model);
    }
    _devicesController.add(List.unmodifiable(_discoveredDevices));
  }

  @override
  Stream<List<BluetoothDeviceModel>> get devicesStream =>
      _devicesController.stream;

  @override
  Stream<BluetoothMessage> get messageStream => _messageController.stream;

  @override
  Stream<String> get speechResultStream => _speechResultController.stream;

  @override
  Stream<String> get speechStatusStream => _speechStatusController.stream;

  @override
  Stream<bool> get bluetoothStateStream => _bluetoothStateController.stream;

  @override
  List<BluetoothDeviceModel> get discoveredDevices =>
      List.unmodifiable(_discoveredDevices);

  @override
  bool get isScanning => _isScanning;

  @override
  bool get isConnected => _isConnected;

  @override
  bool get isConnecting => _isConnecting;

  @override
  BluetoothDeviceModel? get connectedDevice => _connectedDevice;

  @override
  Future<bool> isBluetoothEnabled() async {
    if (_isAndroid) {
      try {
        final isEnabled =
            await _channel.invokeMethod<bool>('isBluetoothEnabled') ?? false;
        return isEnabled;
      } catch (e) {
        debugPrint('isBluetoothEnabled error: $e');
        return false;
      }
    }
    return true; // For desktop preview/tests
  }

  void _showError(String message) {
    _lastError = message;
    _messageController.add(BluetoothMessage(content: message, isTx: false));
  }

  String _errorMessage(Object error, String fallback) =>
      error is PlatformException ? error.message ?? fallback : fallback;

  Future<void> _ensurePermission({required bool discovery}) async {
    final granted = await _channel.invokeMethod<bool>('requestPermissions', {
      'discovery': discovery,
    });
    if (granted != true) {
      throw PlatformException(
        code: 'PERMISSION_DENIED',
        message: discovery
            ? 'Allow Nearby devices (or Location on older Android versions) in app settings, then try Scan again.'
            : 'Allow Nearby devices in Android app settings, then try connecting again.',
      );
    }
  }

  Future<bool> _enableAdapter() async {
    final enabled =
        await _channel.invokeMethod<bool>('requestEnableBluetooth') ?? false;
    _bluetoothStateController.add(enabled);
    if (enabled) await _loadBondedDevices();
    return enabled;
  }

  @override
  Future<bool> requestEnableBluetooth() async {
    _lastError = null;
    if (!_isAndroid) return true;
    try {
      await _ensurePermission(discovery: false);
      return await _enableAdapter();
    } catch (error) {
      _showError(_errorMessage(error, 'Could not turn on phone Bluetooth.'));
      return false;
    }
  }

  @override
  Future<void> startScan() async {
    if (_isScanning || _isConnecting) return;
    final request = ++_scanRequest;
    _lastError = null;
    _isScanning = true;

    if (!_isAndroid) {
      _isScanning = false;
      _devicesController.add(List.unmodifiable(_discoveredDevices));
      return;
    }

    try {
      await _ensurePermission(discovery: true);
      if (request != _scanRequest) return;
      if (!await isBluetoothEnabled()) {
        if (request != _scanRequest) return;
        if (!await _enableAdapter()) {
          if (request != _scanRequest) return;
          _isScanning = false;
          _showError('Turn on phone Bluetooth, then tap Scan again.');
          return;
        }
      }
      if (request != _scanRequest) return;
      _discoveredDevices.clear();
      if (_connectedDevice case final connected?) {
        _discoveredDevices.add(connected);
      }
      _devicesController.add(List.unmodifiable(_discoveredDevices));
      await _loadBondedDevices();
      if (request == _scanRequest) {
        final started = await _channel.invokeMethod<bool>('startDiscovery');
        if (started != true) {
          throw StateError('Bluetooth scan could not start.');
        }
      }
    } catch (error) {
      if (request != _scanRequest) return;
      _isScanning = false;
      _showError(
        _errorMessage(error, 'Bluetooth scan could not start. Try again.'),
      );
    }
  }

  @override
  Future<void> stopScan() async {
    _scanRequest++;
    _isScanning = false;
    if (_isAndroid) {
      try {
        await _channel.invokeMethod('stopDiscovery');
      } catch (error) {
        debugPrint('Stop discovery error: $error');
      }
    }
  }

  @override
  Future<bool> connect(BluetoothDeviceModel device, {String? pin}) async {
    if (_isConnecting) return false;
    final request = ++_connectRequest;
    _lastError = null;
    _isConnecting = true;
    try {
      var paired = device.isPaired;
      var usesBle = device.preferBle;
      if (_isAndroid) {
        if (_isScanning) await stopScan();
        await _ensurePermission(discovery: false);
        if (request != _connectRequest) return false;
        if (!await isBluetoothEnabled() && !await _enableAdapter()) {
          if (request != _connectRequest) return false;
          _showError('Turn on phone Bluetooth before connecting.');
          return false;
        }
        if (request != _connectRequest) return false;
        final connected = await _channel.invokeMethod<Object>('connect', {
          'address': device.address,
          'pin': pin,
          if (device.preferBle) 'preferBle': true,
        });
        if (request != _connectRequest) return false;
        if (connected is Map) {
          usesBle = connected['transport'] == 'ble';
          paired = connected['isPaired'] as bool? ?? paired;
        } else if (connected != true) {
          _showError(
            'Could not connect to ${device.name}. Check the module and try again.',
          );
          return false;
        }
      } else {
        await Future.delayed(const Duration(milliseconds: 300));
      }

      if (request != _connectRequest) return false;
      _isConnected = true;
      _connectedDevice = device.copyWith(
        isConnected: true,
        isPaired: paired,
        preferBle: usesBle,
      );
      _addDiscoveredDevice({
        'address': device.address,
        'name': device.name,
        'isPaired': paired,
        'preferBle': usesBle,
        'rssi': device.rssi,
      });
      _messageController.add(
        BluetoothMessage(
          content:
              'Connected to ${device.name} via ${usesBle ? 'BLE UART' : 'Classic SPP'}.',
          isTx: false,
        ),
      );
      return true;
    } catch (error) {
      if (request == _connectRequest &&
          (error is! PlatformException || error.code != 'CONNECT_CANCELLED')) {
        _showError(
          _errorMessage(
            error,
            'Could not connect to ${device.name}. Try again.',
          ),
        );
      }
      return false;
    } finally {
      _isConnecting = false;
    }
  }

  @override
  Future<void> disconnect() async {
    if (!_isConnected && !_isConnecting) return;
    _connectRequest++;
    final name = _connectedDevice?.name;
    if (_isAndroid) {
      try {
        await _channel.invokeMethod('disconnect');
      } catch (error) {
        _showError(
          _errorMessage(error, 'Could not close the Bluetooth connection.'),
        );
        return;
      }
    }
    _isConnected = false;
    _connectedDevice = null;
    if (name != null) {
      _messageController.add(
        BluetoothMessage(content: 'Disconnected from $name.', isTx: false),
      );
    }
  }

  @override
  Future<bool> sendText(String text, {String newline = '\n'}) async {
    if (!_isConnected) {
      _messageController.add(
        BluetoothMessage(
          content: 'Error: Cannot send - Bluetooth is not connected.',
          isTx: false,
        ),
      );
      return false;
    }

    final payload = '$text$newline';

    if (_isAndroid) {
      try {
        await _channel.invokeMethod('sendData', {'data': payload});
      } catch (e) {
        _messageController.add(
          BluetoothMessage(content: 'Send Failed: $e', isTx: false),
        );
        return false;
      }
    }

    _messageController.add(
      BluetoothMessage(content: payload.trimRight(), isTx: true, isChar: false),
    );

    return true;
  }

  @override
  Future<bool> sendChar(String char) async {
    if (!_isConnected) {
      _messageController.add(
        BluetoothMessage(
          content: 'Error: Cannot send - Bluetooth is not connected.',
          isTx: false,
        ),
      );
      return false;
    }

    final toSend = char.isNotEmpty ? char.substring(0, 1) : '';
    if (toSend.isEmpty) return false;

    if (_isAndroid) {
      try {
        await _channel.invokeMethod('sendData', {'data': toSend});
      } catch (e) {
        _messageController.add(
          BluetoothMessage(content: 'Send Failed: $e', isTx: false),
        );
        return false;
      }
    }

    _messageController.add(
      BluetoothMessage(content: toSend, isTx: true, isChar: true),
    );

    return true;
  }

  @override
  Future<bool> sendPwm(int pin, int value) async {
    if (!_isConnected) return false;

    final clampedVal = value.clamp(0, 255);
    final cmd = 'PWM:$pin:$clampedVal\n';

    if (_isAndroid) {
      try {
        await _channel.invokeMethod('sendData', {'data': cmd});
      } catch (e) {
        _messageController.add(
          BluetoothMessage(content: 'PWM Send Failed: $e', isTx: false),
        );
        return false;
      }
    }

    _messageController.add(
      BluetoothMessage(content: cmd.trim(), isTx: true, isChar: false),
    );

    return true;
  }

  @override
  Future<bool> startSpeechRecognition() async {
    if (_isAndroid) {
      try {
        final ok =
            await _channel.invokeMethod<bool>('startSpeechRecognition') ??
            false;
        return ok;
      } catch (e) {
        _messageController.add(
          BluetoothMessage(content: 'Voice Recognition Error: $e', isTx: false),
        );
        return false;
      }
    } else {
      _speechStatusController.add('LISTENING');
      return true;
    }
  }

  @override
  Future<void> stopSpeechRecognition() async {
    if (_isAndroid) {
      try {
        await _channel.invokeMethod('stopSpeechRecognition');
      } catch (e) {
        debugPrint('Stop speech error: $e');
      }
    }
    _speechStatusController.add('IDLE');
  }

  @override
  Future<bool> startGoogleVoiceDialog() async {
    if (_isAndroid) {
      try {
        final ok =
            await _channel.invokeMethod<bool>('startGoogleVoiceDialog') ??
            false;
        return ok;
      } catch (e) {
        _messageController.add(
          BluetoothMessage(content: 'Google Voice Error: $e', isTx: false),
        );
        return false;
      }
    } else {
      _speechResultController.add('light on');
      return true;
    }
  }
}
