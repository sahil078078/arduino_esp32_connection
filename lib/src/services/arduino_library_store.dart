import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/arduino_workbench_model.dart';

class ArduinoWorkbenchException implements Exception {
  final String message;
  final String log;

  const ArduinoWorkbenchException(this.message, {this.log = ''});

  @override
  String toString() => message;
}

class ArduinoInstalledLibrary {
  final String filename;
  final String name;
  final String? version;
  final List<String> headers;
  final List<String> dependencies;
  final String? folder;
  final int expandedSize;
  final String? problem;

  const ArduinoInstalledLibrary({
    required this.filename,
    required this.name,
    this.version,
    this.headers = const [],
    this.dependencies = const [],
    this.folder,
    this.expandedSize = 0,
    this.problem,
  });
}

class ArduinoLibraryStore {
  static const zipSizeLimit = 16 * 1024 * 1024;
  static const _totalSizeLimit = 24 * 1024 * 1024;
  static const _expandedSizeLimit = 128 * 1024 * 1024;
  static const _archiveLimit = 32;
  static final _invalidName = RegExp(r'[<>:"/\\|?*\x00-\x1f\x7f]');
  static final _reservedName = RegExp(
    r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$',
    caseSensitive: false,
  );

  final Directory? _directory;
  Future<void> _pending = Future<void>.value();
  final _catalog = <String, ArduinoInstalledLibrary>{};

  ArduinoLibraryStore({Directory? directory}) : _directory = directory;

  Future<Directory> _folder() async {
    final directory =
        _directory ??
        Directory(
          '${(await getApplicationSupportDirectory()).path}'
          '${Platform.pathSeparator}workbench-libraries',
        );
    return directory.create(recursive: true);
  }

  bool _validName(String name) =>
      name.length <= 160 &&
      name.length > 4 &&
      name == name.trim() &&
      name.toLowerCase().endsWith('.zip') &&
      !_invalidName.hasMatch(name) &&
      !_reservedName.hasMatch(name.split('.').first);

  String _name(File file) => file.path.split(Platform.pathSeparator).last;

  Future<List<File>> _archives(Directory folder) async {
    final archives = await folder
        .list(followLinks: false)
        .where((entry) => entry is File && _validName(_name(entry)))
        .cast<File>()
        .toList();
    return archives..sort((a, b) => _name(a).compareTo(_name(b)));
  }

  Future<T> _run<T>(Future<T> Function() action) {
    final result = _pending.then((_) => action());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  static void _checkArchive(String name, List<int> bytes) {
    if (bytes.length > zipSizeLimit) {
      throw ArduinoWorkbenchException('$name exceeds the 16 MB ZIP limit.');
    }
    if (bytes.length < 22 ||
        bytes[0] != 0x50 ||
        bytes[1] != 0x4B ||
        bytes[2] != 0x03 ||
        bytes[3] != 0x04) {
      throw ArduinoWorkbenchException('$name is not a non-empty ZIP file.');
    }
  }

  void _checkTotal(int count, int bytes) {
    if (count > _archiveLimit || bytes > _totalSizeLimit) {
      throw const ArduinoWorkbenchException(
        'Imported libraries are limited to 32 ZIP files and 24 MB total. Remove an archive to make room.',
      );
    }
  }

  Future<List<String>> list() => _run(() async {
    if (kIsWeb) return [];
    return (await _archives(await _folder())).map(_name).toList();
  });

  Future<List<ArduinoInstalledLibrary>> installed() => _run(() async {
    if (kIsWeb) return [];
    final libraries = <ArduinoInstalledLibrary>[];
    for (final file in await _archives(await _folder())) {
      final library = await _inspectFile(file);
      final duplicate =
          library.problem == null &&
          libraries.any(
            (item) => item.problem == null && _sameLibrary(library, item),
          );
      libraries.add(
        duplicate
            ? ArduinoInstalledLibrary(
                filename: library.filename,
                name: library.name,
                problem:
                    'Another ZIP already installs this library. Remove one copy.',
              )
            : library,
      );
    }
    return libraries;
  });

  bool _sameLibrary(
    ArduinoInstalledLibrary library,
    ArduinoInstalledLibrary other,
  ) =>
      library.name.toLowerCase() == other.name.toLowerCase() ||
      (library.folder != null && library.folder == other.folder);

  Future<ArduinoInstalledLibrary> _inspectFile(File file) async {
    final name = _name(file);
    final cached = _catalog[name];
    if (cached != null) return cached;
    try {
      if (await file.length() > zipSizeLimit) {
        throw ArduinoWorkbenchException('$name exceeds the 16 MB ZIP limit.');
      }
      return _catalog[name] = await compute(_inspectZip, (
        name,
        await file.readAsBytes(),
      ));
    } on ArduinoWorkbenchException catch (error) {
      return ArduinoInstalledLibrary(
        filename: name,
        name: name,
        problem: error.message,
      );
    }
  }

  Future<ArduinoInstalledLibrary> importZip(
    String name,
    List<int> bytes,
  ) => _run(() async {
    if (kIsWeb) {
      throw const ArduinoWorkbenchException('Import ZIPs in the mobile app.');
    }
    if (!_validName(name)) {
      throw const ArduinoWorkbenchException(
        'Choose an Arduino library .zip file with a valid file name.',
      );
    }
    final library = await compute(_inspectZip, (
      name,
      Uint8List.fromList(bytes),
    ));
    final folder = await _folder();
    final archives = await _archives(folder);
    if (archives.any(
      (file) => _name(file).toLowerCase() == name.toLowerCase(),
    )) {
      throw ArduinoWorkbenchException(
        '$name is already saved. Remove it before importing a replacement.',
      );
    }
    var size = bytes.length;
    var expanded = library.expandedSize;
    for (final file in archives) {
      size += await file.length();
      final installed = await _inspectFile(file);
      if (installed.problem != null) continue;
      if (_sameLibrary(library, installed)) {
        throw ArduinoWorkbenchException(
          '${installed.name} is already installed. Remove it before installing a replacement.',
        );
      }
      expanded += installed.expandedSize;
    }
    _checkTotal(archives.length + 1, size);
    if (expanded > _expandedSizeLimit) {
      throw const ArduinoWorkbenchException(
        'The installed libraries would exceed 128 MB after unpacking.',
      );
    }
    final destination = '${folder.path}${Platform.pathSeparator}$name';
    final temporary = await folder.createTemp('import-');
    try {
      final file = File(
        '${temporary.path}${Platform.pathSeparator}library.zip',
      );
      await file.writeAsBytes(bytes, flush: true);
      await file.rename(destination);
    } finally {
      if (await temporary.exists()) {
        final partial = File(
          '${temporary.path}${Platform.pathSeparator}library.zip',
        );
        if (await partial.exists()) await partial.delete();
        await temporary.delete();
      }
    }
    return _catalog[name] = library;
  });

  Future<void> remove(String name) => _run(() async {
    if (!_validName(name) || kIsWeb) return;
    final folder = await _folder();
    final file = File('${folder.path}${Platform.pathSeparator}$name');
    if (await file.exists()) await file.delete();
    _catalog.remove(name);
  });

  Future<List<JsonObject>> buildArchives() => _run(() async {
    if (kIsWeb) return [];
    final archives = await _archives(await _folder());
    final result = <JsonObject>[];
    final libraries = <ArduinoInstalledLibrary>[];
    var size = 0;
    var expanded = 0;
    for (final file in archives) {
      final length = await file.length();
      final name = _name(file);
      if (length > zipSizeLimit) {
        throw ArduinoWorkbenchException('$name exceeds the 16 MB ZIP limit.');
      }
      _checkTotal(archives.length, size + length);
      final library = await _inspectFile(file);
      if (library.problem != null) {
        throw ArduinoWorkbenchException(
          'Replace or remove $name in Library Manager. ${library.problem}',
        );
      }
      if (libraries.any((other) => _sameLibrary(library, other))) {
        throw ArduinoWorkbenchException(
          'Remove the duplicate $name in Library Manager before verifying.',
        );
      }
      libraries.add(library);
      expanded += library.expandedSize;
      if (expanded > _expandedSizeLimit) {
        throw const ArduinoWorkbenchException(
          'The installed libraries exceed 128 MB after unpacking.',
        );
      }
      final bytes = await file.readAsBytes();
      _checkArchive(name, bytes);
      size += bytes.length;
      _checkTotal(archives.length, size);
      result.add({'name': name, 'zip': base64Encode(bytes)});
    }
    return result;
  });

  static ArduinoInstalledLibrary _inspectZip((String, Uint8List) input) {
    final (filename, bytes) = input;
    _checkArchive(filename, bytes);
    try {
      final zip = ZipDirectory()..read(InputMemoryStream(bytes), verify: true);
      if (zip.fileHeaders.length > 15000) {
        throw const ArduinoWorkbenchException(
          'This library ZIP contains too many files.',
        );
      }
      final files = <String, ZipFile>{};
      final paths = <String>{};
      var expanded = 0;
      for (final entry in zip.fileHeaders) {
        final file = entry.file!;
        final raw = entry.filename;
        final mode = (entry.externalFileAttributes >> 16) & 0xf000;
        final segments = raw
            .split('/')
            .where((part) => part.isNotEmpty && part != '.')
            .toList();
        if (segments.isEmpty ||
            raw.startsWith('/') ||
            segments.contains('..') ||
            raw.contains(RegExp(r'[:\\\x00]')) ||
            !const {0, 0x8000, 0x4000}.contains(mode)) {
          throw const ArduinoWorkbenchException(
            'The ZIP contains an unsafe path or link.',
          );
        }
        if (raw.endsWith('/') ||
            mode == 0x4000 ||
            segments.first == '__MACOSX' ||
            segments.last == '.DS_Store') {
          continue;
        }
        if (file.flags & 1 != 0 ||
            !const {
              CompressionType.none,
              CompressionType.deflate,
              CompressionType.bzip2,
              CompressionType.lzma,
            }.contains(file.compressionMethod)) {
          throw const ArduinoWorkbenchException(
            'Choose a library ZIP with supported compression and no password.',
          );
        }
        final path = segments.join('/');
        if (!paths.add(path.toLowerCase())) {
          throw const ArduinoWorkbenchException(
            'The ZIP contains duplicate source paths.',
          );
        }
        expanded += file.uncompressedSize;
        if (expanded > _expandedSizeLimit) {
          throw const ArduinoWorkbenchException(
            'The library ZIP exceeds 128 MB after unpacking.',
          );
        }
        files[path] = file;
      }

      bool isHeader(String path) =>
          path.endsWith('.h') || path.endsWith('.hpp');
      List<String> shallowRoots(Iterable<String> candidates) {
        final sorted = candidates.toList()
          ..sort((a, b) => a.split('/').length.compareTo(b.split('/').length));
        if (sorted.isEmpty) return [];
        final depth = sorted.first.split('/').length;
        return sorted
            .takeWhile((path) => path.split('/').length == depth)
            .map((path) => path.substring(0, path.lastIndexOf('/') + 1))
            .toList();
      }

      var roots = shallowRoots(
        files.keys.where(
          (path) => path.split('/').last == 'library.properties',
        ),
      ).toSet();
      if (roots.isEmpty) {
        roots = shallowRoots(files.keys.where(isHeader))
            .map(
              (root) => (root == 'src/' || root.endsWith('/src/'))
                  ? root.substring(0, root.length - 4)
                  : root,
            )
            .toSet();
      }
      if (roots.length != 1) {
        throw const ArduinoWorkbenchException(
          'Choose a ZIP containing a single Arduino library with C or C++ headers.',
        );
      }
      final root = roots.single;
      final installedFiles = {
        for (final entry in files.entries)
          if (entry.key.startsWith(root))
            entry.key.substring(root.length): entry.value,
      };
      final properties = <String, String>{};
      for (final entry in installedFiles.entries) {
        final file = entry.value
          ..verify = true
          ..throwOnError = true;
        if (entry.key != 'library.properties') {
          file.decompress(_DiscardZipOutput());
          continue;
        }
        if (file.uncompressedSize > 64 * 1024) {
          throw const ArduinoWorkbenchException(
            'The library.properties file is too large.',
          );
        }
        for (final line in const LineSplitter().convert(
          utf8.decode(file.getStream().toUint8List(), allowMalformed: true),
        )) {
          final equal = line.indexOf('=');
          if (equal > 0 && !line.trimLeft().startsWith('#')) {
            properties[line.substring(0, equal).trim()] = line
                .substring(equal + 1)
                .trim();
          }
        }
      }
      final includeRoot =
          installedFiles.keys.any((path) => path.startsWith('src/'))
          ? 'src/'
          : '';
      final available =
          installedFiles.keys
              .where((path) => path.startsWith(includeRoot) && isHeader(path))
              .map((path) => path.substring(includeRoot.length))
              .where(RegExp(r'^[a-zA-Z0-9_+. /-]+$').hasMatch)
              .where((path) => includeRoot.isNotEmpty || !path.contains('/'))
              .toList()
            ..sort();
      if (available.isEmpty) {
        throw const ArduinoWorkbenchException(
          'This library ZIP does not contain an Arduino header in its library folder or src/.',
        );
      }
      final preferred = (properties['includes'] ?? '')
          .split(',')
          .map((name) => name.trim())
          .where(available.contains)
          .toSet();
      final topLevel = available
          .where((header) => !header.contains('/'))
          .toList();
      final declaredName = properties['name'];
      final folder = root.isEmpty
          ? null
          : root
                .split('/')
                .reversed
                .skip(1)
                .first
                .replaceAll(RegExp(r'[^a-zA-Z0-9_.-]'), '_')
                .toLowerCase();
      return ArduinoInstalledLibrary(
        filename: filename,
        name: declaredName == null || declaredName.isEmpty
            ? filename.substring(0, filename.length - 4)
            : declaredName,
        version: properties['version'],
        folder: folder,
        headers: List.unmodifiable(
          preferred.isNotEmpty
              ? preferred
              : topLevel.isNotEmpty
              ? topLevel
              : available,
        ),
        dependencies: List.unmodifiable(
          (properties['depends'] ?? '')
              .split(RegExp(r',(?![^()]*\))'))
              .map((name) => name.trim())
              .where((name) => name.isNotEmpty),
        ),
        expandedSize: expanded,
      );
    } on ArduinoWorkbenchException {
      rethrow;
    } on Exception {
      throw const ArduinoWorkbenchException(
        'The ZIP is damaged or uses an unsupported format.',
      );
    }
  }
}

class _DiscardZipOutput extends OutputStream {
  _DiscardZipOutput() : super(byteOrder: ByteOrder.littleEndian);

  @override
  int length = 0;

  @override
  void clear() => length = 0;

  @override
  void flush() {}

  @override
  void writeByte(int value) => length++;

  @override
  void writeBytes(List<int> bytes, {int? length}) =>
      this.length += length ?? bytes.length;

  @override
  void writeStream(InputStream stream) => length += stream.length;

  @override
  Uint8List subset(int start, [int? end]) =>
      throw UnsupportedError('ZIP validation discards expanded file contents.');
}
