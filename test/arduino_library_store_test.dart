import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:arduino_control_app/src/services/arduino_library_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'a saved ZIP survives reopening and is supplied only while imported',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'workbench-libs-',
      );
      addTearDown(() => directory.delete(recursive: true));
      const zip =
          'UEsDBBQAAAAAAHNWhF1mht4zDAAAAAwAAAATAAAAQmxpbmtMaWIv'
          'QmxpbmtMaWIuaCNwcmFnbWEgb25jZVBLAQIUABQAAAAAAHNWhF1mht4z'
          'DAAAAAwAAAATAAAAAAAAAAAAAACAAQAAAABCbGlua0xpYi9CbGlua0xp'
          'Yi5oUEsFBgAAAAABAAEAQQAAAD0AAAAAAA==';
      final store = ArduinoLibraryStore(directory: directory);
      await expectLater(
        store.importZip('invalid.zip', [0, 1, 2]),
        throwsA(isA<ArduinoWorkbenchException>()),
      );
      await store.importZip('BlinkLib.zip', base64Decode(zip));
      final reopened = ArduinoLibraryStore(directory: directory);
      expect(await reopened.list(), ['BlinkLib.zip']);
      expect((await reopened.installed()).single.headers, ['BlinkLib.h']);

      expect(await reopened.buildArchives(), [
        {'name': 'BlinkLib.zip', 'zip': zip},
      ]);
      await reopened.remove('BlinkLib.zip');
      expect(await reopened.buildArchives(), isEmpty);
    },
  );

  test(
    'validates the library before recording its name, version, and headers',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'workbench-library-catalog-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final store = ArduinoLibraryStore(directory: directory);

      List<int> zipOf(Map<String, String> files) {
        final archive = Archive();
        for (final file in files.entries) {
          archive.add(ArchiveFile.string(file.key, file.value));
        }
        return ZipEncoder().encode(archive);
      }

      final valid = zipOf({
        'SensorKit/library.properties':
            'name=Sensor Kit\nversion=2.1.0\nincludes=SensorKit.h\ndepends=Other Library (>=1.0.0)\n',
        'SensorKit/src/SensorKit.h': '#pragma once\n',
        'SensorKit/src/detail/Internal.h': '#pragma once\n',
      });
      final installed = await store.importZip('sensor-release.zip', valid);
      expect(installed.name, 'Sensor Kit');
      expect(installed.version, '2.1.0');
      expect(installed.headers, ['SensorKit.h']);
      expect(installed.dependencies, ['Other Library (>=1.0.0)']);

      await expectLater(
        store.importZip('duplicate.zip', valid),
        throwsA(isA<ArduinoWorkbenchException>()),
      );
      await expectLater(
        store.importZip('unrelated.zip', zipOf({'notes.txt': 'No headers'})),
        throwsA(isA<ArduinoWorkbenchException>()),
      );
      await expectLater(
        store.importZip('unsafe.zip', zipOf({'../Escape.h': 'No'})),
        throwsA(isA<ArduinoWorkbenchException>()),
      );
      expect((await store.installed()).map((item) => item.filename), [
        'sensor-release.zip',
      ]);
    },
  );
}
