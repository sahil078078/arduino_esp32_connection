import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/arduino_usb_service.dart';
import '../commons/btn/custom_back_btn.dart';
import '../commons/btn/custom_btn.dart';
import '../commons/custom_drop_down_btn.dart';
import '../models/arduino_workbench_model.dart';
import '../models/board_model.dart';
import '../providers/bluetooth_provider.dart';
import '../services/arduino_local_compiler.dart';
import '../theme/app_colors.dart';
import '../widgets/arduino_board_picker.dart';

typedef ArduinoUsbScan = ({
  List<ArduinoUsbDevice> devices,
  bool scanning,
  String? error,
});
typedef ArduinoUsbTarget = ({
  ArduinoBoard? board,
  String? deviceId,
  int baud,
  bool oldNano,
});
typedef ArduinoSketchSelection = ({
  List<String> sketches,
  String sketch,
  List<String> files,
  String file,
});

enum ArduinoSketchAction {
  selectSketch,
  newSketch,
  deleteSketch,
  selectFile,
  addFile,
  deleteFile,
  copyFile,
  examples,
}

class ArduinoCodeToolsScreen extends StatefulWidget {
  final ValueListenable<ArduinoUsbScan> scan;
  final bool usbSupported;
  final Future<void> Function() refreshUsb;
  final ArduinoUsbTarget Function() target;
  final ValueChanged<ArduinoUsbTarget> onTargetChanged;
  final Future<void> Function(ArduinoUsbDevice device, int baud) openSerial;
  final ArduinoLocalCompiler compiler;
  final ArduinoSketchSelection Function() selection;
  final Future<void> Function(ArduinoSketchAction, String?) onSketchAction;
  final Future<void> Function() openLibraries;
  final String buildMessage;
  final String buildLog;

  const ArduinoCodeToolsScreen({
    super.key,
    required this.scan,
    required this.usbSupported,
    required this.refreshUsb,
    required this.target,
    required this.onTargetChanged,
    required this.openSerial,
    required this.compiler,
    required this.selection,
    required this.onSketchAction,
    required this.openLibraries,
    required this.buildMessage,
    required this.buildLog,
  });

  @override
  State<ArduinoCodeToolsScreen> createState() => _ArduinoCodeToolsScreenState();
}

class _ArduinoCodeToolsScreenState extends State<ArduinoCodeToolsScreen>
    with WidgetsBindingObserver {
  late ArduinoUsbTarget _target = widget.target();
  ArduinoCompilerStatus? _compilerStatus;
  String? _compilerMessage;
  bool _preparing = false;
  int _statusRequest = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refreshCompiler());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_preparing) {
      unawaited(_refreshCompiler());
    }
  }

  Future<void> _refreshCompiler() async {
    final request = ++_statusRequest;
    try {
      final status = await widget.compiler.status(fqbn: _target.board?.fqbn);
      if (mounted && request == _statusRequest) {
        setState(() => _compilerStatus = status);
      }
    } catch (error) {
      if (mounted && request == _statusRequest) {
        setState(() => _compilerMessage = '$error');
      }
    }
  }

  void _changeTarget(ArduinoUsbTarget target) {
    final boardChanged = _target.board?.fqbn != target.board?.fqbn;
    setState(() {
      _target = target;
      if (boardChanged) {
        _compilerStatus = null;
        _compilerMessage = null;
      }
    });
    widget.onTargetChanged(target);
    if (boardChanged) unawaited(_refreshCompiler());
  }

  Future<void> _prepareCompiler() async {
    final board = _target.board;
    if (board == null || _preparing) return;
    setState(() {
      _preparing = true;
      _compilerMessage = null;
    });
    try {
      await widget.compiler.prepare(fqbn: board.fqbn);
      if (mounted) {
        setState(() => _compilerMessage = '${board.name} compiler is ready.');
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _compilerMessage =
              error is ArduinoLocalCompilerException && error.log.isNotEmpty
              ? '${error.message}\n${error.log}'
              : '$error';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _preparing = false);
        await _refreshCompiler();
      }
    }
  }

  Future<void> _sketchAction(
    ArduinoSketchAction action, [
    String? argument,
  ]) async {
    await widget.onSketchAction(action, argument);
    if (!mounted) return;
    final selected = widget.target();
    if (selected == _target) {
      setState(() {});
    } else {
      setState(() {
        _target = selected;
        _compilerStatus = null;
        _compilerMessage = null;
      });
      await _refreshCompiler();
    }
  }

  Widget _section(String title, List<Widget> children) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          for (final child in children) ...[const SizedBox(height: 12), child],
        ],
      ),
    ),
  );

  Widget _button(
    String label,
    VoidCallback? action, {
    bool primary = false,
    bool loading = false,
  }) => CustomBtn(
    text: label,
    onTap: action,
    isLoading: loading,
    height: 42,
    radius: 9,
    borderWidth: 1,
    bgColor: primary
        ? AppColors.primaryOrange
        : AppColors.of(context).cardBackground,
    borderColor: primary
        ? AppColors.primaryOrange
        : AppColors.of(context).border,
    style: Theme.of(context).textTheme.labelLarge?.copyWith(
      color: primary ? Colors.white : AppColors.of(context).primaryText,
    ),
  );

  Future<void> _pickBoard() async {
    final chosen = await ArduinoBoardPicker.show(context, _target.board);
    if (!mounted || chosen == null || identical(chosen, _target.board)) return;
    _changeTarget((
      board: chosen,
      deviceId: _target.deviceId,
      baud: arduinoDefaultBaud(chosen.fqbn),
      oldNano: _target.oldNano,
    ));
  }

  Widget _boardOption(ArduinoBoard board, MapEntry<String, JsonObject> menu) {
    final choices = Map<String, String>.from(menu.value['choices'] as Map);
    return CustomDropdownBtn<String>(
      label: menu.value['label'] as String,
      value: board.options[menu.key] ?? '',
      isExpanded: true,
      items: [
        const DropdownMenuItem(value: '', child: Text('Board default')),
        for (final choice in choices.entries)
          DropdownMenuItem(value: choice.key, child: Text(choice.value)),
      ],
      onChanged: _preparing
          ? null
          : (value) {
              if (value == null) return;
              final options = {...board.options};
              if (value.isEmpty) {
                options.remove(menu.key);
              } else {
                options[menu.key] = value;
              }
              _changeTarget((
                board: board.withOptions(options),
                deviceId: _target.deviceId,
                baud: _target.baud,
                oldNano: menu.key == 'cpu' ? false : _target.oldNano,
              ));
            },
    );
  }

  Widget _boardSection() => ValueListenableBuilder<ArduinoUsbScan>(
    valueListenable: widget.scan,
    builder: (context, scan, child) {
      final devices = scan.devices;
      final selected = _target.deviceId == null && devices.length == 1
          ? devices.single
          : devices
                .where((device) => device.id == _target.deviceId)
                .firstOrNull;
      return _section('Board & USB', [
        _button(
          _target.board?.name ?? 'Choose a board',
          _preparing ? null : _pickBoard,
        ),
        if (_target.board case final board?) ...[
          Text(
            board.supportsUsb
                ? 'Direct USB upload available'
                : 'Compile and save a firmware ZIP for this board',
          ),
          if (MicrocontrollerBoard.forFqbn(board.fqbn) case final profile?)
            if (context.watch<BluetoothProvider?>() case final controller?)
              if (profile.type != controller.selectedBoard.type)
                _button(
                  'Use ${profile.shortName} GPIO profile',
                  () => controller.setBoard(profile.type),
                ),
          if (board.menus.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Board options'),
              children: [
                for (final menu in board.menus.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _boardOption(board, menu),
                  ),
              ],
            ),
        ],
        if (_target.board?.fqbn == 'arduino:avr:nano' &&
            _target.board?.menus.containsKey('cpu') != true)
          CustomDropdownBtn<bool>(
            label: 'Nano bootloader',
            value: _target.oldNano,
            isExpanded: true,
            items: const [
              DropdownMenuItem(value: false, child: Text('ATmega328P')),
              DropdownMenuItem(
                value: true,
                child: Text('ATmega328P (Old Bootloader)'),
              ),
            ],
            onChanged: (oldNano) {
              if (oldNano != null) {
                _changeTarget((
                  board: _target.board,
                  deviceId: _target.deviceId,
                  baud: _target.baud,
                  oldNano: oldNano,
                ));
              }
            },
          ),
        CustomDropdownBtn<String>(
          label: 'USB device',
          hintText: scan.scanning
              ? 'Detecting devices…'
              : devices.isEmpty
              ? 'No USB device detected'
              : 'Choose a USB port',
          value: selected?.id,
          isExpanded: true,
          items: [
            for (final device in devices)
              DropdownMenuItem(
                value: device.id,
                child: Text(device.name, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: devices.isEmpty
              ? null
              : (id) => _changeTarget((
                  board: _target.board,
                  deviceId: id,
                  baud: _target.baud,
                  oldNano: _target.oldNano,
                )),
        ),
        if (!widget.usbSupported)
          const Text('Direct USB requires Android with USB OTG support.')
        else if (scan.error != null)
          Text(
            scan.error!,
            style: TextStyle(color: AppColors.of(context).errorRed),
          )
        else if (devices.isEmpty && !scan.scanning)
          const Text(
            'Plug in your board with a USB data cable and enable OTG if your phone requires it.',
          ),
        CustomDropdownBtn<int>(
          label: 'Serial baud rate',
          value: _target.baud,
          isExpanded: true,
          items: [
            for (final rate in arduinoBaudRates)
              DropdownMenuItem(value: rate, child: Text('$rate baud')),
          ],
          onChanged: (baud) {
            if (baud != null) {
              _changeTarget((
                board: _target.board,
                deviceId: _target.deviceId,
                baud: baud,
                oldNano: _target.oldNano,
              ));
            }
          },
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _button(
              'Refresh USB',
              widget.usbSupported && !scan.scanning ? widget.refreshUsb : null,
              loading: scan.scanning,
            ),
            _button(
              'Serial Monitor',
              selected == null
                  ? null
                  : () => widget.openSerial(selected, _target.baud),
            ),
          ],
        ),
      ]);
    },
  );

  Widget _compilerSection() {
    final status = _compilerStatus;
    final description = switch (status) {
      ArduinoCompilerStatus.ready =>
        _target.board == null
            ? 'Select a board to check its compiler.'
            : _target.board!.supportsUsb
            ? 'Ready to verify and upload over USB.'
            : 'Ready to verify and save firmware.',
      ArduinoCompilerStatus.setupRequired =>
        'Download the selected board toolchain once. Then verify and upload offline.',
      ArduinoCompilerStatus.unsupported =>
        'On-device builds require 64-bit Android 8 or newer.',
      null => 'Checking the on-device compiler?',
    };
    return _section('On-device compiler', [
      Text(
        _preparing
            ? 'Installing the ${_target.board!.name} toolchain. Keep the app open while the download finishes.'
            : description,
      ),
      if (_compilerMessage != null)
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 140),
          child: SingleChildScrollView(
            child: SelectableText(_compilerMessage!),
          ),
        ),
      if (status == ArduinoCompilerStatus.setupRequired)
        _button(
          'Set up compiler',
          _target.board == null || _preparing ? null : _prepareCompiler,
          primary: true,
          loading: _preparing,
        ),
    ]);
  }

  Widget _sketchSection() {
    final selection = widget.selection();
    return _section('Sketch & files', [
      CustomDropdownBtn<String>(
        label: 'Sketch',
        value: selection.sketch,
        isExpanded: true,
        items: [
          for (final name in selection.sketches)
            DropdownMenuItem(
              value: name,
              child: Text(name, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (name) =>
            _sketchAction(ArduinoSketchAction.selectSketch, name),
      ),
      CustomDropdownBtn<String>(
        label: 'Source file',
        value: selection.file,
        isExpanded: true,
        items: [
          for (final file in selection.files)
            DropdownMenuItem(
              value: file,
              child: Text(file, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (file) =>
            _sketchAction(ArduinoSketchAction.selectFile, file),
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _button(
            'New sketch',
            () => _sketchAction(ArduinoSketchAction.newSketch),
          ),
          _button(
            'Examples',
            () => _sketchAction(ArduinoSketchAction.examples),
          ),
          _button(
            'Add file',
            selection.files.length >= 40
                ? null
                : () => _sketchAction(ArduinoSketchAction.addFile),
          ),
          _button(
            'Copy source',
            () => _sketchAction(ArduinoSketchAction.copyFile),
          ),
          if (selection.file != '${selection.sketch}.ino')
            _button(
              'Delete file',
              () => _sketchAction(ArduinoSketchAction.deleteFile),
            ),
          _button(
            'Delete sketch',
            () => _sketchAction(ArduinoSketchAction.deleteSketch),
          ),
        ],
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: CustomBackBtn(onTap: () => Navigator.of(context).maybePop()),
      title: const Text('Code tools'),
    ),
    body: SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 24),
            children: [
              _boardSection(),
              const SizedBox(height: 12),
              _compilerSection(),
              const SizedBox(height: 12),
              _sketchSection(),
              const SizedBox(height: 12),
              _button('Libraries', widget.openLibraries),
              if (widget.buildMessage.isNotEmpty ||
                  widget.buildLog.isNotEmpty) ...[
                const SizedBox(height: 12),
                _section('Build output', [
                  if (widget.buildMessage.isNotEmpty) Text(widget.buildMessage),
                  if (widget.buildLog.isNotEmpty)
                    SelectableText(widget.buildLog),
                ]),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
