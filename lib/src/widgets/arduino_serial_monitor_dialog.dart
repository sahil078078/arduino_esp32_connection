import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/arduino_usb_service.dart';
import '../commons/btn/custom_btn.dart';
import '../commons/btn/custom_icon_btn.dart';
import '../commons/custom_drop_down_btn.dart';
import '../commons/custom_form_field.dart';
import '../models/arduino_workbench_model.dart';
import '../theme/app_colors.dart';
import 'workbench_dialog.dart';

class ArduinoSerialMonitorDialog extends StatefulWidget {
  final ArduinoUsbService usb;
  final ArduinoUsbDevice device;
  final int initialBaud;

  const ArduinoSerialMonitorDialog({
    super.key,
    required this.usb,
    required this.device,
    required this.initialBaud,
  });

  @override
  State<ArduinoSerialMonitorDialog> createState() =>
      _ArduinoSerialMonitorDialogState();
}

class _ArduinoSerialMonitorDialogState
    extends State<ArduinoSerialMonitorDialog> {
  static const _endings = {
    '': 'No ending',
    '\n': 'LF',
    '\r': 'CR',
    '\r\n': 'CRLF',
  };
  static const _maxTranscript = 48000;
  final _input = TextEditingController();
  final _scroll = ScrollController();
  late var _baud = widget.initialBaud;
  var _ending = '\n';
  var _output = '';
  var _message = '';
  var _busy = false;
  var _sending = false;
  var _connected = false;
  var _lostWhileOpening = false;
  StreamSubscription<String>? _serialInput;
  StreamSubscription<bool>? _connection;

  @override
  void dispose() {
    _stopReading();
    if (_connected || _busy) {
      unawaited(widget.usb.disconnect().catchError((Object _) {}));
    }
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String _errorText(Object error) =>
      error is PlatformException ? error.message ?? error.code : '$error';

  void _stopReading() {
    unawaited(_serialInput?.cancel());
    unawaited(_connection?.cancel());
    _serialInput = null;
    _connection = null;
  }

  void _append(String text) {
    if (!mounted || text.isEmpty) return;
    final follow = !_scroll.hasClients || _scroll.position.extentAfter < 32;
    final combined = _output + text;
    setState(
      () => _output = combined.length > _maxTranscript
          ? combined.substring(combined.length - _maxTranscript)
          : combined,
    );
    if (follow) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients) {
          _scroll.jumpTo(_scroll.position.maxScrollExtent);
        }
      });
    }
  }

  Future<void> _togglePort() async {
    if (_busy || _sending) return;
    final opening = !_connected;
    setState(() {
      _busy = true;
      _message = '';
      if (opening) _output = '';
    });
    try {
      if (opening) {
        _lostWhileOpening = false;
        _serialInput = widget.usb.incoming.listen(
          _append,
          onError: (Object error) {
            if (mounted) setState(() => _message = _errorText(error));
          },
        );
        _connection = widget.usb.connectionChanges.listen((connected) {
          if (!mounted || connected) return;
          if (!_connected) _lostWhileOpening = true;
          if (_connected && _busy) return;
          _stopReading();
          setState(() {
            _connected = false;
            _message = 'USB disconnected. Reconnect the board to continue.';
          });
        });
        await widget.usb.connect(widget.device, _baud);
        if (!mounted) {
          await widget.usb.disconnect();
          return;
        }
        if (!_lostWhileOpening) setState(() => _connected = true);
      } else {
        await widget.usb.disconnect();
        _stopReading();
        if (mounted) setState(() => _connected = false);
      }
    } catch (error) {
      if (opening) _stopReading();
      if (mounted) setState(() => _message = _errorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final message = _input.text;
    final data = message + _ending;
    if (!_connected || _busy || _sending || data.isEmpty) return;
    setState(() => _sending = true);
    try {
      await widget.usb.write(data);
      if (!mounted || !_connected) return;
      if (_input.text == message) _input.clear();
      _append('\nTX ? $message\n');
    } catch (error) {
      if (mounted) setState(() => _message = _errorText(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return WorkbenchDialog(
      title: 'USB Serial Monitor',
      tall: true,
      busy: _busy,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxHeight < 275;
          final content = _buildContent(compact: compact);
          return compact ? SingleChildScrollView(child: content) : content;
        },
      ),
    );
  }

  Widget _buildContent({required bool compact}) {
    final connected = _connected;
    final transcript = Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: const Color(0xFF161E2C),
      ),
      child: SingleChildScrollView(
        controller: _scroll,
        child: SelectableText(
          _output.isEmpty ? 'Serial output appears here.' : _output,
          style: const TextStyle(fontSize: 12, color: Color(0xFFE1E9F5)),
        ),
      ),
    );
    return Column(
      mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${widget.device.name} · ${connected ? 'Open' : 'Closed'}'),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: CustomDropdownBtn<int>(
                value: _baud,
                isExpanded: true,
                items: [
                  for (final rate in arduinoBaudRates)
                    DropdownMenuItem(value: rate, child: Text('$rate baud')),
                ],
                onChanged: connected || _busy
                    ? null
                    : (rate) {
                        if (rate == null) return;
                        setState(() => _baud = rate);
                      },
              ),
            ),
            const SizedBox(width: 8),
            CustomBtn(
              onTap: _busy || _sending ? null : _togglePort,
              text: connected ? 'Close port' : 'Open port',
            ),
          ],
        ),
        if (_busy) const LinearProgressIndicator(),
        if (_message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(_message, maxLines: 3, overflow: TextOverflow.ellipsis),
          ),
        const SizedBox(height: 8),
        if (compact)
          SizedBox(height: 110, child: transcript)
        else
          Expanded(child: transcript),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: CustomFormField(
                controller: _input,
                hintText: 'Type a message',
                enabled: connected,
                maxLength: 4094,
                textInputAction: TextInputAction.send,
                onSubmit: (_) => _send(),
              ),
            ),
            const SizedBox(width: 8),
            CustomBtn(
              onTap: connected && !_sending && !_busy ? _send : null,
              text: 'Send',
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: CustomDropdownBtn<String>(
                value: _ending,
                isExpanded: true,
                items: [
                  for (final ending in _endings.entries)
                    DropdownMenuItem(
                      value: ending.key,
                      child: Text(ending.value),
                    ),
                ],
                onChanged: (ending) {
                  if (ending != null) setState(() => _ending = ending);
                },
              ),
            ),
            Tooltip(
              message: 'Copy serial output',
              child: CustomIconBtn(
                svg: Icon(
                  Icons.copy_outlined,
                  size: 20,
                  color: AppColors.of(context).primaryText,
                ),
                onTap: _output.isEmpty
                    ? null
                    : () => Clipboard.setData(ClipboardData(text: _output)),
              ),
            ),
            Tooltip(
              message: 'Clear serial output',
              child: CustomIconBtn(
                svg: const Icon(Icons.delete_outline, size: 20),
                onTap: _output.isEmpty
                    ? null
                    : () => setState(() => _output = ''),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
