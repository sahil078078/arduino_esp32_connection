import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/arduino_workbench_model.dart';
import 'arduino_library_store.dart';

enum ArduinoCompilerStatus {
  ready,
  termuxMissing,
  permissionRequired,
  setupRequired,
  unsupported,
}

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

  const ArduinoLocalBuild({
    required this.log,
    this.intelHex,
    this.flashSegments = const {},
  });
}

class ArduinoLocalCompiler {
  static const termuxSetupCommand =
      'mkdir -p ~/.termux && touch ~/.termux/termux.properties && '
      "sed -i '/^[[:space:]]*allow-external-apps[[:space:]]*=/d' "
      '~/.termux/termux.properties && '
      "printf '\\nallow-external-apps=true\\n' >> ~/.termux/termux.properties && "
      'termux-reload-settings';

  static const _channel = MethodChannel(
    'app.arduino.esp32.controller.com/local_compiler',
  );
  static const _runnerAsset = 'assets/toolchain/arduino_local_compiler.py';
  static const _maxRequestBytes = 36 * 1024 * 1024;
  static const _maxResponseBytes = 24 * 1024 * 1024;
  static const _unsupportedMessage =
      'The on-device toolchain requires 64-bit Android 8 or newer.';
  static const _setupMessage =
      'Prepare the compiler for this board in Code tools.';
  static const _termuxMissingMessage =
      'Open Code tools to download Termux and set up the on-device compiler.';
  static const _permissionMessage =
      'Allow this app to run commands in Termux in Android settings.';

  bool _running = false;

  Future<bool> installTermux() => _termuxAction('installTermux');

  Future<bool> openTermux() => _termuxAction('openTermux');

  Future<bool> _termuxAction(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } on PlatformException catch (error) {
      throw ArduinoLocalCompilerException(
        error.message ?? 'Could not start Termux setup.',
      );
    } on MissingPluginException {
      throw const ArduinoLocalCompilerException(_unsupportedMessage);
    }
  }

  Future<ArduinoCompilerStatus> _environment() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return ArduinoCompilerStatus.unsupported;
    }
    try {
      return switch (await _channel.invokeMethod<String>('environment')) {
        'available' => ArduinoCompilerStatus.ready,
        'termuxMissing' => ArduinoCompilerStatus.termuxMissing,
        'permissionRequired' => ArduinoCompilerStatus.permissionRequired,
        _ => ArduinoCompilerStatus.unsupported,
      };
    } on MissingPluginException {
      return ArduinoCompilerStatus.unsupported;
    }
  }

  Future<ArduinoCompilerStatus> status({String? fqbn}) async {
    final environment = await _environment();
    if (environment != ArduinoCompilerStatus.ready || fqbn == null) {
      return environment;
    }
    _checkBoard(fqbn);
    try {
      final response = await _run('probe', {'fqbn': fqbn});
      return response['ready'] == true
          ? ArduinoCompilerStatus.ready
          : ArduinoCompilerStatus.setupRequired;
    } on ArduinoLocalCompilerException {
      return ArduinoCompilerStatus.setupRequired;
    }
  }

  Future<String> prepare({required String fqbn}) async {
    _checkBoard(fqbn);
    final environment = await _environment();
    if (environment == ArduinoCompilerStatus.permissionRequired) {
      final granted = await _channel.invokeMethod<bool>('requestPermission');
      if (granted != true) {
        throw const ArduinoLocalCompilerException(_permissionMessage);
      }
    } else {
      _checkEnvironment(environment);
    }
    final result = await _run('prepare', {'fqbn': fqbn});
    return result['log'] as String? ?? '';
  }

  Future<ArduinoLocalBuild> verify(
    ArduinoSketch sketch,
    String fqbn, {
    ArduinoLibraryStore? libraryStore,
    Map<String, String> options = const {},
  }) async {
    _checkBoard(fqbn);
    _checkEnvironment(await _environment());
    if (!ArduinoSketch.validName(sketch.name) ||
        !sketch.files.containsKey(sketch.mainFile) ||
        sketch.files.length > 40 ||
        !sketch.files.keys.every(ArduinoSketch.validFile)) {
      throw const ArduinoLocalCompilerException(
        'Choose a valid sketch with no more than 40 source files.',
      );
    }
    final result = await _run('verify', {
      'fqbn': fqbn,
      'options': options,
      ...sketch.toJson(),
      'libraries': await libraryStore?.buildArchives() ?? [],
    });
    final log = result['log'] as String? ?? '';
    final hex = result['hex'] as String?;
    final segments = <int, Uint8List>{};
    try {
      if (fqbn.startsWith('arduino:avr:')) {
        if (hex == null || hex.isEmpty || !hex.startsWith(':')) {
          throw const FormatException('Missing AVR firmware.');
        }
      } else {
        final entries = result['segments'] as JsonObject;
        final addresses = {
          fqbn.endsWith(':esp32s3') ? 0 : 0x1000,
          0x8000,
          0xe000,
          0x10000,
        };
        for (final MapEntry(:key, :value) in entries.entries) {
          final address = int.parse(key);
          if (!addresses.remove(address) || value is! String) {
            throw const FormatException('Unexpected ESP32 flash address.');
          }
          final data = base64Decode(value);
          if (data.isEmpty) throw const FormatException('Empty flash segment.');
          segments[address] = data;
        }
        if (addresses.isNotEmpty) {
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
    );
  }

  void _checkBoard(String fqbn) {
    if (!ArduinoBoard.usbProfiles.any((board) => board.fqbn == fqbn)) {
      throw const ArduinoLocalCompilerException(
        'Select a supported board model.',
      );
    }
  }

  void _checkEnvironment(ArduinoCompilerStatus state) {
    switch (state) {
      case ArduinoCompilerStatus.ready:
        return;
      case ArduinoCompilerStatus.termuxMissing:
        throw const ArduinoLocalCompilerException(_termuxMissingMessage);
      case ArduinoCompilerStatus.permissionRequired:
        throw const ArduinoLocalCompilerException(_permissionMessage);
      case ArduinoCompilerStatus.setupRequired:
        throw const ArduinoLocalCompilerException(_setupMessage);
      case ArduinoCompilerStatus.unsupported:
        throw const ArduinoLocalCompilerException(_unsupportedMessage);
    }
  }

  Future<JsonObject> _run(String stage, JsonObject requestData) async {
    if (_running) {
      throw const ArduinoLocalCompilerException(
        'A local compiler operation is already running.',
      );
    }
    _running = true;
    HttpServer? server;
    try {
      final runner = await rootBundle.loadString(_runnerAsset);
      final request = utf8.encode(jsonEncode({'stage': stage, ...requestData}));
      if (request.length > _maxRequestBytes) {
        throw const ArduinoLocalCompilerException(
          'The sketch and libraries exceed the local build size limit.',
        );
      }
      final random = Random.secure();
      final token = List.generate(
        32,
        (_) => random.nextInt(256),
      ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final address = 'http://127.0.0.1:${server.port}/$token';
      JsonObject? reply;
      server.listen((incoming) async {
        final response = incoming.response;
        response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
        try {
          if (incoming.uri.path == '/$token/request' &&
              incoming.method == 'GET') {
            response.headers.contentType = ContentType.json;
            response.contentLength = request.length;
            response.add(request);
          } else if (incoming.uri.path == '/$token/result' &&
              incoming.method == 'POST' &&
              reply == null) {
            if (incoming.contentLength <= 0 ||
                incoming.contentLength > _maxResponseBytes) {
              response.statusCode = HttpStatus.requestEntityTooLarge;
            } else {
              final body = await utf8.decoder
                  .bind(incoming)
                  .join()
                  .timeout(const Duration(seconds: 20));
              reply = jsonDecode(body) as JsonObject;
              response.statusCode = HttpStatus.noContent;
            }
          } else {
            response.statusCode = HttpStatus.notFound;
          }
        } catch (_) {
          response.statusCode = HttpStatus.badRequest;
        } finally {
          await response.close();
        }
      });
      final timeout = switch (stage) {
        'prepare' => const Duration(minutes: 40),
        'verify' => const Duration(minutes: 12),
        _ => const Duration(seconds: 35),
      };
      final process = await _channel
          .invokeMapMethod<String, Object?>('run', {
            'stage': stage,
            'url': address,
            'script': '$_bootstrap\n$runner\nARDUINO_WORKBENCH_PYTHON\n',
            'timeoutMs': timeout.inMilliseconds,
          })
          .timeout(timeout + const Duration(seconds: 5));
      final result = reply;
      final details = [process?['stdout'], process?['stderr']]
          .whereType<String>()
          .where((value) => value.trim().isNotEmpty)
          .join('\n');
      if (result == null) {
        final rawFailure = (process?['error'] as String?)?.trim();
        final failure = rawFailure == null || rawFailure.isEmpty
            ? null
            : rawFailure;
        final needsExternalAccess =
            failure?.contains('allow-external-apps') == true;
        throw ArduinoLocalCompilerException(
          needsExternalAccess
              ? 'Run the setup command in Termux, then prepare this board again.'
              : failure ??
                    (stage == 'verify'
                        ? _setupMessage
                        : 'The on-device toolchain could not start.'),
          log: details,
        );
      }
      if (result['error'] case final String error) {
        throw ArduinoLocalCompilerException(
          error,
          log: result['log'] as String? ?? details,
        );
      }
      return result;
    } on TimeoutException {
      throw const ArduinoLocalCompilerException(
        'The local toolchain timed out. Keep the app open and try again.',
      );
    } on PlatformException catch (error) {
      throw ArduinoLocalCompilerException(
        error.message ?? 'The local toolchain could not start.',
      );
    } finally {
      if (server != null) await server.close(force: true);
      _running = false;
    }
  }

  static const _bootstrap = r'''
set -euo pipefail
stage=$1
url=$2
distro=arduino-workbench-debian
if [[ "$stage" == prepare ]]; then
  if ! command -v proot-distro >/dev/null; then
    pkg install -y proot-distro
  fi
  if ! proot-distro login "$distro" -- /usr/bin/true >/dev/null 2>&1; then
    if proot-distro install --help 2>&1 | grep -q -- --override-alias; then
      proot-distro install --override-alias "$distro" debian
    else
      proot-distro install debian:bookworm --name "$distro"
    fi
  fi
  proot-distro login "$distro" -- /bin/bash -c '
    set -e
    if ! command -v python3 >/dev/null || ! test -r /etc/ssl/certs/ca-certificates.crt; then
      export DEBIAN_FRONTEND=noninteractive
      apt-get update
      apt-get install -y --no-install-recommends python3 ca-certificates
    fi
  '
fi
exec proot-distro login "$distro" -- /usr/bin/python3 - "$url" <<'ARDUINO_WORKBENCH_PYTHON'
''';
}
