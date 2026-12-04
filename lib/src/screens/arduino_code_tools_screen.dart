import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/arduino_usb_service.dart';
import '../commons/btn/custom_back_btn.dart';
import '../commons/btn/custom_btn.dart';
import '../commons/custom_drop_down_btn.dart';
import '../models/arduino_workbench_model.dart';
import '../services/arduino_local_compiler.dart';
import '../theme/app_colors.dart';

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
  bool _installingTermux = false;
  bool _checkingTermux = false;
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
    if (state == AppLifecycleState.resumed &&
        !_preparing &&
        !_installingTermux) {
      unawaited(_refreshCompiler());
    }
  }

  Future<void> _installTermux() async {
    if (_installingTermux || _checkingTermux) return;
    setState(() {
      _installingTermux = true;
      _compilerMessage = null;
    });
    try {
      final installed = await widget.compiler.installTermux();
      await _refreshCompiler();
      if (mounted && _compilerStatus == ArduinoCompilerStatus.termuxMissing) {
        setState(() {
          _compilerMessage = installed
              ? 'Android reported a completed install. Tap Check again to refresh.'
              : 'Installation is incomplete. If you installed Termux separately, tap Check again.';
        });
      }
    } catch (error) {
      if (mounted) setState(() => _compilerMessage = '$error');
    } finally {
      if (mounted) setState(() => _installingTermux = false);
    }
  }

  Future<void> _checkTermux() async {
    setState(() {
      _checkingTermux = true;
      _compilerMessage = null;
    });
    await _refreshCompiler();
    if (mounted) setState(() => _checkingTermux = false);
  }

  Future<void> _openTermuxWithSetupCommand() async {
    try {
      await Clipboard.setData(
        const ClipboardData(text: ArduinoLocalCompiler.termuxSetupCommand),
      );
      if (!mounted) return;
      setState(
        () => _compilerMessage =
            'When the Termux prompt appears, long-press, tap Paste, and press Enter. Then return here.',
      );
      if (!await widget.compiler.openTermux() && mounted) {
        setState(
          () => _compilerMessage =
              'Open Termux from your app list and paste the copied command.',
        );
      }
    } catch (error) {
      if (mounted) setState(() => _compilerMessage = '$error');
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
    final boardChanged = _target.board != target.board;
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
    bgColor: primary ? AppColors.primaryOrange : AppColors.cardBackground,
    borderColor: primary ? AppColors.primaryOrange : AppColors.border,
    style: Theme.of(context).textTheme.labelLarge?.copyWith(
      color: primary ? Colors.white : AppColors.primaryText,
    ),
  );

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
        CustomDropdownBtn<ArduinoBoard>(
          label: 'Board model',
          hintText: 'Choose your board',
          value: _target.board,
          isExpanded: true,
          items: [
            for (final board in ArduinoBoard.usbProfiles)
              DropdownMenuItem(value: board, child: Text(board.name)),
          ],
          onChanged: _preparing
              ? null
              : (board) {
                  if (board == null) return;
                  _changeTarget((
                    board: board,
                    deviceId: _target.deviceId,
                    baud: arduinoDefaultBaud(board.fqbn),
                    oldNano: _target.oldNano,
                  ));
                },
        ),
        if (_target.board?.fqbn == 'arduino:avr:nano')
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
          Text(scan.error!, style: const TextStyle(color: AppColors.errorRed))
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
    final termuxInstalled =
        status == ArduinoCompilerStatus.ready ||
        status == ArduinoCompilerStatus.permissionRequired ||
        status == ArduinoCompilerStatus.setupRequired;
    final description = switch (status) {
      ArduinoCompilerStatus.ready =>
        _target.board == null
            ? 'Select a board to check its compiler.'
            : 'Ready to verify on this phone.',
      ArduinoCompilerStatus.termuxMissing =>
        'Download Termux here. Android will ask you to confirm the installation.',
      ArduinoCompilerStatus.permissionRequired =>
        'Open Termux and run the copied setup command once. Then return here and tap Set up compiler.',
      ArduinoCompilerStatus.setupRequired =>
        'Install the toolchain for the selected board. The first download requires internet and storage space.',
      ArduinoCompilerStatus.unsupported =>
        'On-device builds require a supported 64-bit Android device.',
      null => 'Checking the on-device compiler…',
    };
    return _section('On-device compiler', [
      if (termuxInstalled)
        Row(
          children: [
            const Icon(
              Icons.check_circle_outline,
              color: AppColors.primaryOrange,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Termux already installed',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          ],
        ),
      Text(
        _installingTermux
            ? 'Waiting for Android or downloading Termux (109 MiB)…'
            : _preparing
            ? 'Preparing ${_target.board!.name} on this phone…'
            : description,
      ),
      if (_compilerMessage != null)
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 140),
          child: SingleChildScrollView(
            child: SelectableText(_compilerMessage!),
          ),
        ),
      if (status == ArduinoCompilerStatus.termuxMissing)
        _button(
          'Download & install Termux',
          _installingTermux || _checkingTermux ? null : _installTermux,
          primary: true,
          loading: _installingTermux,
        ),
      if (status == ArduinoCompilerStatus.termuxMissing)
        _button(
          'Already installed? Check again',
          _installingTermux || _checkingTermux ? null : _checkTermux,
          loading: _checkingTermux,
        ),
      if (status == ArduinoCompilerStatus.permissionRequired ||
          status == ArduinoCompilerStatus.setupRequired)
        _button(
          'Copy command & open Termux',
          _preparing ? null : _openTermuxWithSetupCommand,
        ),
      if (status == ArduinoCompilerStatus.permissionRequired ||
          status == ArduinoCompilerStatus.setupRequired)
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
