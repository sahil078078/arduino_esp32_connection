import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/board_model.dart';
import '../providers/bluetooth_provider.dart';
import '../commons/btn/custom_btn.dart';
import '../commons/custom_drop_down_btn.dart';
import '../theme/app_colors.dart';

class SensorsDacCard extends StatefulWidget {
  final bool isConnected;

  const SensorsDacCard({super.key, required this.isConnected});

  @override
  State<SensorsDacCard> createState() => _SensorsDacCardState();
}

class _SensorsDacCardState extends State<SensorsDacCard> {
  int _selectedAdcPin = 14; // Default A0
  int _selectedTouchPin = 4; // Default T0

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bt = Provider.of<BluetoothProvider>(context, listen: false);
    if (bt.availableAdcPins.isNotEmpty &&
        !bt.availableAdcPins.contains(_selectedAdcPin)) {
      _selectedAdcPin = bt.availableAdcPins.first;
    }
    if (bt.availableTouchPins.isNotEmpty &&
        !bt.availableTouchPins.contains(_selectedTouchPin)) {
      _selectedTouchPin = bt.availableTouchPins.first;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bt = context.watch<BluetoothProvider>();
    final board = bt.selectedBoard;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.of(context).cardBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.of(context).border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Icon & Title
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.of(context).lightOrange,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.sensors_rounded,
                        size: 20,
                        color: AppColors.primaryOrange,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'DAC, ADC & Touch Sensors',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.of(context).primaryText,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            'Hardware analog & capacitive touch controls',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.of(context).secondaryText,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.of(context).surfaceMuted,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.of(context).border),
                ),
                child: Text(
                  board.badgeText,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: AppColors.of(context).secondaryText,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),
          Divider(color: AppColors.of(context).border, height: 1),
          const SizedBox(height: 14),

          // 1. DAC Section (True 8-bit Analog Output - ESP32 Only)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Icon(Icons.waves, size: 16, color: AppColors.primaryOrange),
                    SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'DAC True Analog Output',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.of(context).primaryText,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (board.hasDac) ...[
                CustomDropdownBtn<int>(
                  value: bt.dacPin,
                  btnDecoration: BoxDecoration(
                    color: AppColors.of(context).surfaceMuted,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.of(context).border),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  icon: const Icon(
                    Icons.arrow_drop_down,
                    color: AppColors.primaryOrange,
                    size: 18,
                  ),
                  items: board.dacPins.map((p) {
                    return DropdownMenuItem<int>(
                      value: p,
                      child: Text(
                        'DAC Pin $p',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.of(context).primaryText,
                        ),
                      ),
                    );
                  }).toList(),
                  onChanged: (p) {
                    if (p != null) bt.setDacPin(p);
                  },
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),

          if (board.hasDac) ...[
            Text(
              '8-bit true analog voltage on GPIO ${bt.dacPin} (0V to 3.3V):',
              style: TextStyle(
                fontSize: 11,
                color: AppColors.of(context).secondaryText,
              ),
            ),
            const SizedBox(height: 8),

            // Voltage & Value readout
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${bt.dacVoltage.toStringAsFixed(2)} V',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryOrange,
                  ),
                ),
                Text(
                  'Value: ${bt.dacValue} / 255',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.of(context).secondaryText,
                  ),
                ),
              ],
            ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: AppColors.primaryOrange,
                thumbColor: AppColors.primaryOrange,
                inactiveTrackColor: AppColors.of(context).border,
                trackHeight: 4,
              ),
              child: Slider(
                value: bt.dacValue.toDouble(),
                min: 0,
                max: 255,
                onChanged: widget.isConnected
                    ? (val) => bt.setDacValue(val.round())
                    : null,
              ),
            ),
          ] else ...[
            Container(
              margin: const EdgeInsets.symmetric(vertical: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.of(context).surfaceMuted,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline,
                    size: 16,
                    color: AppColors.of(context).secondaryText,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'True DAC is hardware-supported on ESP32 DevKit V1 (GPIO 25 & 26). Use PWM for analog emulation on ${board.shortName}.',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.of(context).secondaryText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 12),
          Divider(color: AppColors.of(context).border, height: 1),
          const SizedBox(height: 12),

          // 2. Capacitive Touch Sensors (ESP32 & ESP32-S3)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Row(
                  children: [
                    Icon(
                      Icons.touch_app_outlined,
                      size: 16,
                      color: AppColors.primaryOrange,
                    ),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Capacitive Touch Input',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.of(context).primaryText,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              if (board.hasTouch && board.touchPins.isNotEmpty) ...[
                CustomBtn(
                  onTap: widget.isConnected
                      ? () => bt.requestTouchRead(_selectedTouchPin)
                      : null,
                  text: 'Read Touch',
                  prefix: const Icon(
                    Icons.sensors,
                    size: 12,
                    color: Colors.white,
                  ),
                  bgColor: AppColors.primaryOrange,
                  borderColor: AppColors.primaryOrange,
                  radius: 6,
                  height: 30,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),

          if (board.hasTouch && board.touchPins.isNotEmpty) ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: board.touchPins.take(8).map((pin) {
                final isSelected = pin == _selectedTouchPin;
                return ChoiceChip(
                  label: Text('GPIO $pin'),
                  selected: isSelected,
                  selectedColor: AppColors.of(context).lightOrange,
                  labelStyle: TextStyle(
                    fontSize: 11,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected
                        ? AppColors.primaryOrange
                        : AppColors.of(context).primaryText,
                  ),
                  side: BorderSide(
                    color: isSelected
                        ? AppColors.primaryOrange
                        : AppColors.of(context).border,
                  ),
                  onSelected: (sel) {
                    if (sel) setState(() => _selectedTouchPin = pin);
                  },
                );
              }).toList(),
            ),
          ] else ...[
            Text(
              'Touch sensors not supported on Arduino Uno (Supported on ESP32 & ESP32-S3).',
              style: TextStyle(
                fontSize: 11,
                color: AppColors.of(context).secondaryText,
              ),
            ),
          ],

          const SizedBox(height: 12),
          Divider(color: AppColors.of(context).border, height: 1),
          const SizedBox(height: 12),

          // 3. ADC Sensor Inputs
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Row(
                  children: [
                    Icon(
                      Icons.analytics_outlined,
                      size: 16,
                      color: AppColors.primaryOrange,
                    ),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'ADC Analog Sensor Reader',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.of(context).primaryText,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              CustomBtn(
                onTap: widget.isConnected
                    ? () => bt.requestAdcRead(_selectedAdcPin)
                    : null,
                text: 'Read ADC',
                prefix: const Icon(
                  Icons.refresh_rounded,
                  size: 12,
                  color: Colors.white,
                ),
                bgColor: AppColors.primaryOrange,
                borderColor: AppColors.primaryOrange,
                radius: 6,
                height: 30,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),

          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: board.adcPins.take(6).map((pin) {
              final isSelected = pin == _selectedAdcPin;
              final label = board.type == BoardType.arduinoUno
                  ? 'A${pin - 14}'
                  : 'GPIO $pin';
              return ChoiceChip(
                label: Text(label),
                selected: isSelected,
                selectedColor: AppColors.of(context).lightOrange,
                labelStyle: TextStyle(
                  fontSize: 11,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected
                      ? AppColors.primaryOrange
                      : AppColors.of(context).primaryText,
                ),
                side: BorderSide(
                  color: isSelected
                      ? AppColors.primaryOrange
                      : AppColors.of(context).border,
                ),
                onSelected: (sel) {
                  if (sel) setState(() => _selectedAdcPin = pin);
                },
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
