import 'package:flutter/material.dart';

import '../commons/btn/custom_btn.dart';
import '../commons/btn/custom_close_btn.dart';
import '../commons/custom_form_field.dart';
import '../helper/app_validator.dart';
import '../models/board_model.dart';

class ManualGpioDialog extends StatefulWidget {
  const ManualGpioDialog({super.key, this.profile});

  final MicrocontrollerBoard? profile;

  static Future<MicrocontrollerBoard?> show(
    BuildContext context, {
    MicrocontrollerBoard? profile,
  }) => showModalBottomSheet<MicrocontrollerBoard>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => ManualGpioDialog(profile: profile),
  );

  @override
  State<ManualGpioDialog> createState() => _ManualGpioDialogState();
}

class _ManualGpioDialogState extends State<ManualGpioDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile?.name);
  late final _fields =
      {
        'Digital outputs': widget.profile?.outputPins ?? [],
        'Input-only pins': widget.profile?.inputOnlyPins ?? [],
        'PWM outputs': widget.profile?.pwmPins ?? [],
        'ADC inputs': widget.profile?.adcPins ?? [],
        'DAC outputs': widget.profile?.dacPins ?? [],
        'Touch inputs': widget.profile?.touchPins ?? [],
      }.map(
        (label, pins) =>
            MapEntry(label, TextEditingController(text: pins.join(', '))),
      );
  String? _error;

  List<int> _pins(String label) {
    final pins = <int>{};
    for (final token in _fields[label]!.text.split(RegExp(r'[,\s]+'))) {
      if (token.isEmpty) continue;
      final pin = int.tryParse(token);
      if (pin == null || pin < 0 || pin > 255) {
        throw FormatException(
          '$label must contain GPIO numbers from 0 to 255.',
        );
      }
      pins.add(pin);
    }
    return pins.toList();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    try {
      final profile = MicrocontrollerBoard.manual(
        _name.text,
        outputs: _pins('Digital outputs'),
        inputOnly: _pins('Input-only pins'),
        pwm: _pins('PWM outputs'),
        adc: _pins('ADC inputs'),
        dac: _pins('DAC outputs'),
        touch: _pins('Touch inputs'),
      );
      Navigator.pop(context, profile);
    } on FormatException catch (error) {
      setState(() => _error = error.message);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: FractionallySizedBox(
      heightFactor: .92,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.all(16),
        child: Form(
          key: _form,
          child: ListView(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Custom GPIO profile',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const CustomCloseBtn(),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Use GPIO numbers from your board’s pinout. Separate them with commas and leave unused functions blank.',
              ),
              const SizedBox(height: 12),
              CustomFormField(
                label: 'Profile name',
                controller: _name,
                readOnly: widget.profile != null,
                maxLength: 60,
                validator: (value) => AppValidator.notEmptyValidator(
                  value,
                  'Enter a profile name.',
                ),
              ),
              for (final field in _fields.entries) ...[
                const SizedBox(height: 12),
                CustomFormField(
                  label: field.key,
                  controller: field.value,
                  validator: field.key == 'Digital outputs'
                      ? (value) => AppValidator.notEmptyValidator(
                          value,
                          'Enter at least one digital output.',
                        )
                      : null,
                ),
              ],
              if (_error case final error?) ...[
                const SizedBox(height: 12),
                Text(
                  error,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ],
              const SizedBox(height: 16),
              CustomBtn(text: 'Save GPIO profile', onTap: _save),
            ],
          ),
        ),
      ),
    ),
  );
}
