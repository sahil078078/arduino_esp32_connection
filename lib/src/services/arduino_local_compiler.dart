import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/arduino_workbench_model.dart';
import 'arduino_library_store.dart';

enum ArduinoCompilerStatus { ready, setupRequired, unsupported }

class ArduinoLocalCompilerException implements Exception {
  final String message;
  final String log;

  const ArduinoLocalCompilerException(this.message, {this.log = ''});

  @override
  String toString() => message;
}

class ArduinoLocalBuild {
  final String log;
  final String? intelHex;
  final Map<int, Uint8List> flashSegments;
  final Uint8List? firmwareArchive;

  const ArduinoLocalBuild({
    required this.log,
    this.intelHex,
    this.flashSegments = const {},
    this.firmwareArchive,
  });
}

class ArduinoLocalCompiler {
  static const _channel = MethodChannel(
    'app.arduino.esp32.controller.com/local_compiler',
  );
  static const _maxRequestBytes = 36 * 1024 * 1024;
  static const _unsupportedMessage =
      'The on-device toolchain requires 64-bit Android 8 or newer.';
  static const _setupMessage = 'Set up the compiler in Code tools.';

  bool _running = false;

  Future<bool> exportFirmware(String sketch, Uint8List archive) async {
    try {
      return await _channel.invokeMethod<bool>('exportFirmware', {
            'name': '$sketch.zip',
            'archive': archive,
          }) ??
          false;
    } on PlatformException catch (error) {
      throw ArduinoLocalCompilerException(
        error.message ?? 'Could not save the firmware ZIP.',
      );
    }
  }

  Future<ArduinoCompilerStatus> status({String? fqbn}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return ArduinoCompilerStatus.unsupported;
    }
    if (fqbn != null) _checkBoard(fqbn);
    try {
      return switch (await _channel.invokeMethod<String>('status', {
        'fqbn': fqbn,
      })) {
        'ready' => ArduinoCompilerStatus.ready,
        'setupRequired' => ArduinoCompilerStatus.setupRequired,
        _ => ArduinoCompilerStatus.unsupported,
      };
    } on MissingPluginException {
      return ArduinoCompilerStatus.unsupported;
    }
  }

  Future<String> prepare({required String fqbn}) async {
    _checkBoard(fqbn);
    final state = await status(fqbn: fqbn);
    if (state == ArduinoCompilerStatus.unsupported) {
      throw const ArduinoLocalCompilerException(_unsupportedMessage);
    }
    if (state == ArduinoCompilerStatus.ready) return 'Compiler is ready.';
    final result = await _run('prepare', fqbn, {});
    return result['log'] as String? ?? '';
  }

  Future<ArduinoLocalBuild> verify(
    ArduinoSketch sketch,
    String fqbn, {
    ArduinoLibraryStore? libraryStore,
    Map<String, String> options = const {},
  }) async {
    _checkBoard(fqbn);
    switch (await status(fqbn: fqbn)) {
      case ArduinoCompilerStatus.ready:
        break;
      case ArduinoCompilerStatus.setupRequired:
        throw const ArduinoLocalCompilerException(_setupMessage);
      case ArduinoCompilerStatus.unsupported:
        throw const ArduinoLocalCompilerException(_unsupportedMessage);
    }
    if (!ArduinoSketch.validName(sketch.name) ||
        !sketch.files.containsKey(sketch.mainFile) ||
        sketch.files.length > 40 ||
        !sketch.files.keys.every(ArduinoSketch.validFile)) {
      throw const ArduinoLocalCompilerException(
        'Choose a valid sketch with no more than 40 source files.',
      );
    }
    final result = await _run('verify', fqbn, {
      'options': options,
      ...sketch.toJson(),
      'libraries': await libraryStore?.buildArchives() ?? [],
    });
    final log = result['log'] as String? ?? '';
    final hex = result['hex'] as String?;
    final segments = <int, Uint8List>{};
    Uint8List? archive;
    try {
      if (result['archive'] case final String bytes) {
        archive = base64Decode(bytes);
        if (archive.isEmpty) {
          throw const FormatException('Missing firmware ZIP.');
        }
      } else if (hex != null) {
        if (!fqbn.startsWith('arduino:avr:') || !hex.startsWith(':')) {
          throw const FormatException('Missing AVR firmware.');
        }
      } else {
        final entries = result['segments'] as JsonObject;
        const requiredAddresses = {0x8000, 0xe000, 0x10000};
        const bootloaderAddresses = {0, 0x1000, 0x2000};
        for (final MapEntry(:key, :value) in entries.entries) {
          final address = int.parse(key);
          if ((!requiredAddresses.contains(address) &&
                  !bootloaderAddresses.contains(address)) ||
              value is! String) {
            throw const FormatException('Unexpected ESP32 flash address.');
          }
          final data = base64Decode(value);
          if (data.isEmpty) throw const FormatException('Empty flash segment.');
          segments[address] = data;
        }
        if (segments.length != 4 ||
            !requiredAddresses.every(segments.containsKey)) {
          throw const FormatException('Missing ESP32 flash segments.');
        }
      }
    } on FormatException catch (error) {
      throw ArduinoLocalCompilerException(error.message, log: log);
    } on TypeError {
      throw ArduinoLocalCompilerException(
        'The compiler returned incomplete firmware.',
        log: log,
      );
    }
    return ArduinoLocalBuild(
      log: log,
      intelHex: hex,
      flashSegments: Map.unmodifiable(segments),
      firmwareArchive: archive,
    );
  }

  void _checkBoard(String fqbn) {
    if (!RegExp(
      r'^[a-zA-Z0-9_-]+:[a-zA-Z0-9_-]+:[a-zA-Z0-9_-]+$',
    ).hasMatch(fqbn)) {
      throw const ArduinoLocalCompilerException(
        'Select a supported board model.',
      );
    }
  }

  Future<JsonObject> _run(String stage, String fqbn, JsonObject data) async {
    if (_running) {
      throw const ArduinoLocalCompilerException(
        'A local compiler operation is already running.',
      );
    }
    _running = true;
    try {
      final request = utf8.encode(
        jsonEncode({'stage': stage, 'fqbn': fqbn, ...data}),
      );
      if (request.length > _maxRequestBytes) {
        throw const ArduinoLocalCompilerException(
          'The sketch and libraries exceed the local build size limit.',
        );
      }
      final bytes = await _channel.invokeMethod<Uint8List>('run', {
        'stage': stage,
        'fqbn': fqbn,
        'request': request,
      });
      if (bytes == null) {
        throw const ArduinoLocalCompilerException(
          'The compiler did not return a result.',
        );
      }
      final result = jsonDecode(utf8.decode(bytes)) as JsonObject;
      if (result['error'] case final String error) {
        throw ArduinoLocalCompilerException(
          error,
          log: result['log'] as String? ?? '',
        );
      }
      return result;
    } on PlatformException catch (error) {
      throw ArduinoLocalCompilerException(
        error.message ?? 'The on-device compiler could not start.',
        log: error.details is String ? error.details as String : '',
      );
    } on FormatException {
      throw const ArduinoLocalCompilerException(
        'The compiler returned an invalid result.',
      );
    } on TypeError {
      throw const ArduinoLocalCompilerException(
        'The compiler returned an invalid result.',
      );
    } finally {
      _running = false;
    }
  }
}
