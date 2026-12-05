import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/arduino_workbench_model.dart';

class ArduinoSketchStore {
  final String _fileName;
  Future<void> _pending = Future<void>.value();

  ArduinoSketchStore([this._fileName = 'workbench-sketches.json']);

  Future<File> _file() async {
    final directory = await getApplicationSupportDirectory();
    await directory.create(recursive: true);
    return File('${directory.path}${Platform.pathSeparator}$_fileName');
  }

  Future<JsonObject?> load() async {
    if (kIsWeb) return null;
    final file = await _file();
    if (!await file.exists()) return null;
    return jsonDecode(await file.readAsString()) as JsonObject;
  }

  Future<void> save(JsonObject data) {
    if (kIsWeb) return Future<void>.value();
    final payload = jsonEncode(data);
    final write = _pending.then((_) async {
      final file = await _file();
      final next = File('${file.path}.tmp');
      await next.writeAsString(payload, flush: true);
      await next.rename(file.path);
    });
    _pending = write.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return write;
  }
}
