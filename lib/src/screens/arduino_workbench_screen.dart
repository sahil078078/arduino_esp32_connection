import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/arduino_usb_service.dart';
import '../commons/btn/custom_btn.dart';
import '../commons/btn/custom_icon_btn.dart';
import '../commons/custom_form_field.dart';
import '../helper/app_toasting.dart';
import '../helper/app_validator.dart';
import '../models/arduino_workbench_model.dart';
import '../services/arduino_library_store.dart';
import '../services/arduino_local_compiler.dart';
import '../services/arduino_sketch_store.dart';
import '../theme/app_colors.dart';
import '../widgets/arduino_serial_monitor_dialog.dart';
import '../widgets/arduino_sketch_editor.dart';
import '../widgets/workbench_dialog.dart';
import 'arduino_code_screen.dart';
import 'arduino_code_tools_screen.dart';
import 'arduino_libraries_screen.dart';

class ArduinoWorkbenchScreen extends StatefulWidget {
  final ArduinoSketchStore? store;
  final ArduinoLibraryStore? libraryStore;
  final ArduinoUsbService? usbService;
  final ArduinoLocalCompiler? compiler;
  final bool isActive;

  const ArduinoWorkbenchScreen({
    super.key,
    this.store,
    this.libraryStore,
    this.usbService,
    this.compiler,
    this.isActive = true,
  });

  @override
  State<ArduinoWorkbenchScreen> createState() => _ArduinoWorkbenchScreenState();
}

class _ArduinoWorkbenchScreenState extends State<ArduinoWorkbenchScreen>
    with WidgetsBindingObserver {
  final _source = ArduinoCodeController();
  final _editorFocus = FocusNode();
  late final _store = widget.store ?? ArduinoSketchStore();
  late final _libraryStore = widget.libraryStore ?? ArduinoLibraryStore();
  late final _usb = widget.usbService ?? ArduinoUsbService();
  late final _compiler = widget.compiler ?? ArduinoLocalCompiler();
  final _usbScan = ValueNotifier<ArduinoUsbScan>((
    devices: const [],
    scanning: false,
    error: null,
  ));
  final _sketches = {'Sketch': ArduinoSketch.create('Sketch')};
  var _activeSketch = 'Sketch';
  var _activeFile = 'Sketch.ino';
  ArduinoUsbTarget _target = (
    board: null,
    deviceId: null,
    baud: 115200,
    oldNano: false,
  );
  ({
    ArduinoLocalBuild firmware,
    ArduinoSketch sketch,
    String fqbn,
    bool oldNano,
  })?
  _verified;
  StreamSubscription<void>? _usbChanges;
  Timer? _saveTimer;
  String? _working;
  double? _uploadProgress;
  String? _storageError;
  String _status = '';
  String _output = '';
  var _usbRequest = 0;
  var _usbSupported = false;
  var _failed = false;
  var _started = false;
  var _loading = true;
  var _switchingFile = false;

  ArduinoSketch get _sketch => _sketches[_activeSketch]!;
  bool get _busy => _working != null;
  bool get _oldNano =>
      _target.board?.fqbn == 'arduino:avr:nano' &&
      (_target.board?.options['cpu'] == 'atmega328old' ||
          (_target.board?.options['cpu'] == null && _target.oldNano));
  ArduinoUsbDevice? get _device {
    final scan = _usbScan.value;
    if (scan.error != null) return null;
    final devices = scan.devices;
    final selected = _target.deviceId;
    if (selected == null && devices.length == 1) return devices.single;
    return devices.where((device) => device.id == selected).firstOrNull;
  }

  ArduinoLocalBuild? get _currentBuild {
    final build = _verified;
    if (build == null ||
        !identical(build.sketch, _sketch) ||
        build.fqbn != _target.board?.fqbn ||
        build.oldNano != _oldNano) {
      return null;
    }
    return build.firmware;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _source.addListener(_sourceChanged);
    _showFile(_sketch.mainFile);
    _startIfActive();
  }

  @override
  void didUpdateWidget(covariant ArduinoWorkbenchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _startIfActive();
  }

  void _startIfActive() {
    if (_started || !widget.isActive) return;
    _started = true;
    unawaited(_loadSketches());
    unawaited(_startUsb());
  }

  @override
  void dispose() {
    if (_saveTimer?.isActive == true) unawaited(_saveSketches());
    WidgetsBinding.instance.removeObserver(this);
    _source.dispose();
    _editorFocus.dispose();
    unawaited(_usbChanges?.cancel());
    _usbScan.dispose();
    if (widget.usbService == null) _usb.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _usbSupported) {
      unawaited(_scanUsb());
    } else if (_saveTimer?.isActive == true) {
      unawaited(_saveSketches());
    }
  }

  Future<void> _startUsb() async {
    final supported = await _usb.isSupported();
    if (!mounted || !supported) return;
    setState(() => _usbSupported = true);
    _usbChanges = _usb.deviceChanges.listen(
      (_) => unawaited(_scanUsb()),
      onError: (Object _) => unawaited(_scanUsb()),
    );
    await _scanUsb();
  }

  Future<void> _scanUsb() async {
    final request = ++_usbRequest;
    final previous = _usbScan.value.devices;
    _usbScan.value = (devices: previous, scanning: true, error: null);
    try {
      final devices = await _usb.devices();
      if (!mounted || request != _usbRequest) return;
      _usbScan.value = (devices: devices, scanning: false, error: null);
    } catch (error) {
      if (!mounted || request != _usbRequest) return;
      _usbScan.value = (
        devices: const [],
        scanning: false,
        error: _errorMessage(error),
      );
    }
  }

  Future<void> _loadSketches() async {
    try {
      final saved = await _store.load();
      if (!mounted || saved == null) return;
      final documents = {
        for (final sketch in jsonObjects(
          saved['sketches'],
        ).map(ArduinoSketch.fromJson))
          if (ArduinoSketch.validName(sketch.name) &&
              sketch.files.containsKey(sketch.mainFile))
            sketch.name: sketch,
      };
      if (documents.isNotEmpty) {
        _sketches
          ..clear()
          ..addAll(documents);
        final selected = saved['active'];
        _activeSketch = selected is String && documents.containsKey(selected)
            ? selected
            : documents.keys.first;
        final file = saved['file'];
        _showFile(
          file is String && _sketch.files.containsKey(file)
              ? file
              : _sketch.mainFile,
        );
      }
      final fqbn = saved['phone_board'] ?? saved['board'];
      final boards = await ArduinoBoard.catalog;
      if (!mounted) return;
      final restored = boards.where((board) => board.fqbn == fqbn).firstOrNull;
      final settings = saved['board_options'];
      final board = settings is Map
          ? restored?.withOptions({
              for (final entry in settings.entries)
                if (entry.key is String && entry.value is String)
                  entry.key as String: entry.value as String,
            })
          : saved['nano_old_bootloader'] == true &&
                restored?.fqbn == 'arduino:avr:nano'
          ? restored?.withOptions({'cpu': 'atmega328old'})
          : restored;
      final baud = saved['phone_baud'] ?? saved['host_baud'];
      _target = (
        board: board,
        deviceId: null,
        baud: baud is int && arduinoBaudRates.contains(baud)
            ? baud
            : arduinoDefaultBaud(board?.fqbn ?? ''),
        oldNano: saved['nano_old_bootloader'] == true,
      );
    } catch (error) {
      if (mounted) _storageError = 'Could not load sketches: $error';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveSketches() async {
    _saveTimer?.cancel();
    try {
      await _store.save({
        'active': _activeSketch,
        'file': _activeFile,
        'phone_board': _target.board?.fqbn,
        'board_options': _target.board?.options,
        'phone_baud': _target.baud,
        'nano_old_bootloader': _target.oldNano,
        'sketches': _sketches.values.map((sketch) => sketch.toJson()).toList(),
      });
      if (mounted && _storageError != null) {
        setState(() => _storageError = null);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _storageError = 'Could not save sketches: $error');
      }
    }
  }

  void _showFile(String file) {
    _switchingFile = true;
    _activeFile = file;
    _source.value = TextEditingValue(
      text: _sketch.files[file]!,
      selection: const TextSelection.collapsed(offset: 0),
    );
    _switchingFile = false;
  }

  void _sourceChanged() {
    if (_switchingFile || _source.text == _sketch.files[_activeFile]) return;
    final wasVerified = _currentBuild != null;
    _sketches[_activeSketch] = _sketch.withFile(_activeFile, _source.text);
    if (wasVerified) {
      setState(() {
        _verified = null;
        _status = '';
      });
    }
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 450), _saveSketches);
  }

  String _errorMessage(Object error) => error is PlatformException
      ? error.message ?? error.code
      : error.toString();

  void _showError(String message) {
    setState(() {
      _status = message;
      _failed = true;
    });
  }

  Future<void> _run(String label, Future<void> Function() action) async {
    if (_busy) return;
    _editorFocus.unfocus();
    setState(() {
      _working = label;
      _status = '';
      _output = '';
      _failed = false;
    });
    try {
      await action();
    } catch (error) {
      if (!mounted) return;
      _showError(_errorMessage(error));
      if (error is ArduinoLocalCompilerException) {
        setState(() => _output = error.log);
      }
    } finally {
      if (mounted) {
        setState(() {
          _working = null;
          _uploadProgress = null;
        });
      }
    }
  }

  Future<void> _verify() async {
    if (_busy) return;
    final board = _target.board;
    if (board == null) {
      _showError('Select a board in Code tools.');
      return;
    }
    final sketch = _sketch;
    final oldNano = _oldNano;
    _verified = null;
    await _run('Verifying on this phone…', () async {
      final firmware = await _compiler.verify(
        sketch,
        board.fqbn,
        libraryStore: _libraryStore,
        options: board.fqbn == 'arduino:avr:nano'
            ? {
                'cpu':
                    board.options['cpu'] ??
                    (oldNano ? 'atmega328old' : 'atmega328'),
              }
            : board.options,
      );
      if (!mounted) return;
      setState(() {
        _verified = (
          firmware: firmware,
          sketch: sketch,
          fqbn: board.fqbn,
          oldNano: oldNano,
        );
        _output = firmware.log;
        _status = 'Compilation passed.';
      });
    });
  }

  Future<void> _upload() async {
    if (_busy) return;
    final board = _target.board;
    if (board != null && !board.supportsUsb) {
      if (_currentBuild == null) await _verify();
      final archive = _currentBuild?.firmwareArchive;
      if (!mounted || archive == null) return;
      await _run('Saving firmware…', () async {
        final saved = await _compiler.exportFirmware(_activeSketch, archive);
        if (saved && mounted) setState(() => _status = 'Firmware ZIP saved.');
      });
      return;
    }
    final device = _device;
    if (board == null || device == null) {
      _showError(
        board == null
            ? 'Select a board in Code tools.'
            : 'Connect and select a USB device in Code tools.',
      );
      return;
    }

    if (_currentBuild == null) await _verify();
    if (!mounted) return;
    final firmware = _currentBuild;
    if (firmware == null) return;
    if (_device?.id != device.id) {
      _showError('USB device changed. Check the connection in Code tools.');
      return;
    }
    final confirmed = await _confirm(
      'Upload $_activeSketch?',
      'This replaces the firmware on ${board.name} connected through ${device.name}.',
      'Upload',
    );
    if (!mounted || !confirmed || _currentBuild != firmware) return;
    if (_device?.id != device.id) {
      _showError('USB device changed. Check the connection in Code tools.');
      return;
    }
    final compileLog = firmware.log;
    await _run('Uploading over USB…', () async {
      final progress = _usb.uploadProgress.listen((fraction) {
        if (mounted) setState(() => _uploadProgress = fraction);
      });
      try {
        await _usb.uploadFirmware(
          device,
          fqbn: board.fqbn,
          intelHex: firmware.intelHex,
          flashSegments: firmware.flashSegments,
        );
      } finally {
        unawaited(progress.cancel());
      }
      if (!mounted) return;
      setState(() {
        _status = 'Uploaded to ${board.name}.';
        _output = compileLog;
      });
    });
  }

  void _setTarget(ArduinoUsbTarget target) {
    final changed =
        target.board != _target.board || target.oldNano != _target.oldNano;
    setState(() {
      _target = target;
      if (changed) {
        _verified = null;
        _status = '';
        _failed = false;
      }
    });
    unawaited(_saveSketches());
  }

  Future<void> _openTools() async {
    _editorFocus.unfocus();
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ArduinoCodeToolsScreen(
          scan: _usbScan,
          usbSupported: _usbSupported,
          refreshUsb: _scanUsb,
          target: () => _target,
          onTargetChanged: _setTarget,
          openSerial: _openSerial,
          compiler: _compiler,
          selection: () => (
            sketches: _sketches.keys.toList(),
            sketch: _activeSketch,
            files: _sketch.files.keys.toList(),
            file: _activeFile,
          ),
          onSketchAction: _sketchAction,
          openLibraries: _openLibraries,
          buildMessage: _storageError ?? _status,
          buildLog: _output,
        ),
      ),
    );
  }

  Future<void> _openSerial(ArduinoUsbDevice device, int baud) async {
    await showDialog<void>(
      context: context,
      builder: (_) => ArduinoSerialMonitorDialog(
        usb: _usb,
        device: device,
        initialBaud: baud,
      ),
    );
  }

  Future<void> _openLibraries() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ArduinoLibrariesScreen(
          store: _libraryStore,
          onInclude: _addLibraryInclude,
          onChanged: () {
            if (!mounted) return;
            setState(() {
              _verified = null;
              _status = '';
            });
          },
        ),
      ),
    );
  }

  bool _addLibraryInclude(String header) {
    final source = _sketch.files[_sketch.mainFile]!;
    final existing = RegExp(
      '^\\s*#\\s*include\\s*[<"]${RegExp.escape(header)}[>"]',
      multiLine: true,
    );
    if (existing.hasMatch(source)) return false;
    final include = '#include <$header>\n';
    final start = source.startsWith('\ufeff') ? 1 : 0;
    setState(() {
      _sketches[_activeSketch] = _sketch.withFile(
        _sketch.mainFile,
        source.replaceRange(start, start, include),
      );
      _showFile(_sketch.mainFile);
      _verified = null;
      _status = '';
    });
    unawaited(_saveSketches());
    return true;
  }

  Future<bool> _confirm(String title, String message, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => WorkbenchDialog(
          title: title,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(message),
                const SizedBox(height: 12),
                CustomBtn(
                  text: action,
                  onTap: () => Navigator.of(context).pop(true),
                ),
              ],
            ),
          ),
        ),
      ) ??
      false;

  Future<String?> _askForName(
    String title,
    String hint,
    String? Function(String) validate,
  ) async {
    var input = '';
    final form = GlobalKey<FormState>();
    return showDialog<String>(
      context: context,
      builder: (context) {
        void submit() {
          if (form.currentState?.validate() == true) {
            Navigator.of(context).pop(input.trim());
          }
        }

        return WorkbenchDialog(
          title: title,
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CustomFormField(
                  label: 'Name',
                  hintText: hint,
                  validator: (value) =>
                      AppValidator.notEmptyValidator(value, 'Enter a name') ??
                      validate(value!.trim()),
                  onChanged: (value) => input = value,
                  onSubmit: (_) => submit(),
                ),
                const SizedBox(height: 12),
                CustomBtn(text: 'Create', onTap: submit),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openSketch(ArduinoSketch sketch) {
    setState(() {
      _sketches[sketch.name] = sketch;
      _activeSketch = sketch.name;
      _status = '';
      _showFile(sketch.mainFile);
    });
    unawaited(_saveSketches());
  }

  Future<void> _sketchAction(ArduinoSketchAction action, String? name) async {
    switch (action) {
      case ArduinoSketchAction.selectSketch:
        if (name != null && name != _activeSketch) {
          _openSketch(_sketches[name]!);
        }
      case ArduinoSketchAction.newSketch:
        final name = await _askForName('New sketch', 'MySketch', (name) {
          if (!ArduinoSketch.validName(name)) {
            return 'Use letters, numbers, underscores or hyphens.';
          }
          if (_sketches.keys.any(
            (key) => key.toLowerCase() == name.toLowerCase(),
          )) {
            return 'This sketch already exists.';
          }
          return null;
        });
        if (mounted && name != null) _openSketch(ArduinoSketch.create(name));
      case ArduinoSketchAction.deleteSketch:
        final confirmed = await _confirm(
          'Delete $_activeSketch?',
          'This deletes the sketch and its source files.',
          'Delete',
        );
        if (!mounted || !confirmed) return;
        _sketches.remove(_activeSketch);
        _openSketch(
          _sketches.values.firstOrNull ?? ArduinoSketch.create('Sketch'),
        );
      case ArduinoSketchAction.selectFile:
        if (name == null || name == _activeFile) return;
        setState(() => _showFile(name));
        unawaited(_saveSketches());
      case ArduinoSketchAction.addFile:
        final name = await _askForName('Add source file', 'Pins.h', (name) {
          if (!ArduinoSketch.validFile(name)) {
            return 'Use a valid .h, .hpp, .ino, .c, .cpp or .S file name.';
          }
          if (_sketch.files.keys.any(
            (key) => key.toLowerCase() == name.toLowerCase(),
          )) {
            return 'This file already exists.';
          }
          return null;
        });
        if (!mounted || name == null) return;
        setState(() {
          _sketches[_activeSketch] = _sketch.withFile(name, '');
          _showFile(name);
          _status = '';
        });
        unawaited(_saveSketches());
      case ArduinoSketchAction.deleteFile:
        final file = _activeFile;
        if (file == _sketch.mainFile) return;
        final confirmed = await _confirm(
          'Delete $file?',
          'This removes the file from the sketch.',
          'Delete',
        );
        if (mounted && confirmed) _openSketch(_sketch.withoutFile(file));
      case ArduinoSketchAction.copyFile:
        await Clipboard.setData(ClipboardData(text: _source.text));
        if (mounted) AppToasting.showSuccessToast('Source copied');
      case ArduinoSketchAction.examples:
        await _openExamples();
    }
  }

  Future<void> _openExamples() async {
    final example = await Navigator.of(context)
        .push<({String name, String source, String fqbn})>(
          MaterialPageRoute(
            builder: (context) => ArduinoCodeScreen(
              onUseSketch: (name, source, fqbn) => Navigator.of(
                context,
              ).pop((name: name, source: source, fqbn: fqbn)),
            ),
          ),
        );
    if (!mounted || example == null) return;
    var name = example.name;
    for (
      var suffix = 2;
      _sketches.keys.any((key) => key.toLowerCase() == name.toLowerCase());
      suffix++
    ) {
      name = '${example.name}_$suffix';
    }
    final fqbn = example.fqbn == 'esp32:esp32:esp32'
        ? 'esp32:esp32:esp32doit-devkit-v1'
        : example.fqbn;
    final boards = await ArduinoBoard.catalog;
    if (!mounted) return;
    final board = boards.where((board) => board.fqbn == fqbn).firstOrNull;
    if (board != null) {
      _target = (
        board: board,
        deviceId: _target.deviceId,
        baud: arduinoDefaultBaud(board.fqbn),
        oldNano: _target.oldNano,
      );
    }
    _openSketch(ArduinoSketch.create(name, source: example.source));
  }

  Widget _action(String label, IconData icon, VoidCallback action) => Tooltip(
    message: label,
    child: CustomIconBtn(
      width: 44,
      height: 44,
      bgColor: Colors.transparent,
      onTap: _loading || _busy ? null : action,
      svg: Icon(
        icon,
        size: 20,
        color: _loading || _busy
            ? AppColors.of(context).secondaryText
            : AppColors.of(context).primaryText,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (!_started) return const SizedBox.shrink();
    final colors = Theme.of(context).textTheme;
    final status = _working ?? _storageError ?? _status;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_activeFile, maxLines: 1, overflow: TextOverflow.ellipsis),
            if (status.isNotEmpty)
              Text(
                status,
                style: colors.bodySmall?.copyWith(
                  fontSize: 10,
                  color: _failed || _storageError != null
                      ? AppColors.of(context).errorRed
                      : AppColors.of(context).secondaryText,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
        actions: [
          _action('Verify', Icons.check_rounded, _verify),
          _action(
            _target.board?.supportsUsb == false ? 'Save firmware' : 'Upload',
            _target.board?.supportsUsb == false
                ? Icons.save_alt_rounded
                : Icons.upload_rounded,
            _upload,
          ),
          _action('Code tools', Icons.tune_rounded, _openTools),
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(_busy ? 2 : 1),
          child: _busy
              ? LinearProgressIndicator(minHeight: 2, value: _uploadProgress)
              : const Divider(height: 1),
        ),
      ),
      body: SafeArea(
        top: false,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 2),
                child: ArduinoSketchEditor(
                  key: ValueKey((_activeSketch, _activeFile)),
                  controller: _source,
                  focusNode: _editorFocus,
                  readOnly: _busy,
                ),
              ),
      ),
    );
  }
}
