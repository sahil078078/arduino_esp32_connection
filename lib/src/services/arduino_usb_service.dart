import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class ArduinoUsbDevice {
  const ArduinoUsbDevice({
    required this.id,
    required this.name,
    required this.vendorId,
    required this.productId,
    required this.portIndex,
  });

  final String id;
  final String name;
  final int vendorId;
  final int productId;
  final int portIndex;

  factory ArduinoUsbDevice.fromMap(Map<Object?, Object?> map) =>
      ArduinoUsbDevice(
        id: map['id'] as String,
        name: map['name'] as String,
        vendorId: map['vendorId'] as int,
        productId: map['productId'] as int,
        portIndex: map['portIndex'] as int,
      );
}

class ArduinoUsbService {
  static const _channelName = 'app.arduino.esp32.controller.com/usb_serial';
  static const _methods = MethodChannel(_channelName);
  static const _events = EventChannel('$_channelName/events');

  final _deviceChanges = StreamController<void>.broadcast();
  final _connectionChanges = StreamController<bool>.broadcast();
  final _incoming = StreamController<String>.broadcast();
  final _uploadProgress = StreamController<double>.broadcast();
  StreamSubscription<dynamic>? _eventSubscription;
  ByteConversionSink? _decoder;
  Future<bool>? _support;
  bool _disposed = false;

  Stream<void> get deviceChanges => _deviceChanges.stream;
  Stream<bool> get connectionChanges => _connectionChanges.stream;
  Stream<String> get incoming => _incoming.stream;
  Stream<double> get uploadProgress => _uploadProgress.stream;

  Future<bool> isSupported() => _support ??= _start();

  Future<bool> _start() async {
    if (_disposed ||
        kIsWeb ||
        defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    try {
      final supported = await _methods.invokeMethod<bool>('isSupported');
      if (_disposed || supported != true) return false;
      _eventSubscription = _events.receiveBroadcastStream().listen(_onEvent);
      return true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  void _onEvent(Object? event) {
    if (_disposed || event is! Map) return;
    final data = event['data'];
    switch (event['type']) {
      case 'devices':
        _deviceChanges.add(null);
      case 'connection' when data is bool:
        if (!data) {
          _decoder?.close();
          _decoder = null;
        }
        _connectionChanges.add(data);
      case 'data' when data is Uint8List:
        final decoder = _decoder ??= const Utf8Decoder(
          allowMalformed: true,
        ).startChunkedConversion(_SerialTextSink(_incoming));
        decoder.add(data);
      case 'uploadProgress' when data is double:
        _uploadProgress.add(data);
    }
  }

  Future<List<ArduinoUsbDevice>> devices() async {
    if (_disposed || !await isSupported()) return [];
    final ports = await _methods.invokeListMethod<Map<Object?, Object?>>(
      'devices',
    );
    return ports?.map(ArduinoUsbDevice.fromMap).toList() ?? [];
  }

  Future<void> connect(ArduinoUsbDevice device, int baud) async {
    await _requireSupport();
    await _methods.invokeMethod<void>('connect', {
      'id': device.id,
      'baud': baud,
    });
  }

  Future<void> write(String text) async {
    await _requireSupport();
    await _methods.invokeMethod<void>('write', {'data': utf8.encode(text)});
  }

  Future<void> uploadFirmware(
    ArduinoUsbDevice device, {
    required String fqbn,
    String? intelHex,
    Map<int, Uint8List> flashSegments = const {},
  }) async {
    await _requireSupport();
    await _methods.invokeMethod<void>('uploadFirmware', {
      'id': device.id,
      'fqbn': fqbn,
      'hex': intelHex,
      'segments': flashSegments,
    });
  }

  Future<void> _requireSupport() async {
    if (!await isSupported() || _disposed) {
      throw PlatformException(
        code: 'UNSUPPORTED',
        message: 'USB serial requires an Android device with USB OTG support.',
      );
    }
  }

  Future<void> disconnect() async {
    if (_disposed || _eventSubscription == null) return;
    await _methods.invokeMethod<void>('disconnect');
  }

  void dispose() {
    if (_disposed) return;
    if (_eventSubscription != null) {
      unawaited(disconnect().catchError((Object _) {}));
    }
    _disposed = true;
    unawaited(_eventSubscription?.cancel());
    _decoder?.close();
    unawaited(_incoming.close());
    unawaited(_uploadProgress.close());
    unawaited(_connectionChanges.close());
    unawaited(_deviceChanges.close());
  }
}

class _SerialTextSink implements Sink<String> {
  const _SerialTextSink(this.controller);

  final StreamController<String> controller;

  @override
  void add(String data) => controller.add(data);

  @override
  void close() {}
}
