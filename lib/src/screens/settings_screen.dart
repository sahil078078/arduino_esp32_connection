import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../dialogs/board_pinout_sheet.dart';
import '../dialogs/board_selection_dialog.dart';
import '../dialogs/pin_configuration_dialog.dart';
import '../providers/bluetooth_provider.dart';
import '../commons/btn/custom_btn.dart';
import '../commons/custom_drop_down_btn.dart';
import '../commons/custom_switch_tile.dart';
import '../constants/developer_profile.dart';
import '../helper/app_text_style.dart';
import '../helper/app_toasting.dart';
import '../theme/app_colors.dart';
import '../theme/appearance_controller.dart';
import 'developer_info_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appearance = context.watch<AppearanceController?>();
    return Consumer<BluetoothProvider>(
      builder: (context, bt, child) {
        return Scaffold(
          backgroundColor: AppColors.of(context).appBackground,
          appBar: AppBar(
            backgroundColor: AppColors.of(context).cardBackground,
            elevation: 0,
            scrolledUnderElevation: 1,
            surfaceTintColor: Colors.transparent,
            bottom: PreferredSize(
              preferredSize: Size.fromHeight(1),
              child: Divider(color: AppColors.of(context).border, height: 1),
            ),
            title: Text(
              'Settings',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.of(context).primaryText,
                letterSpacing: -0.2,
              ),
            ),
          ),
          body: LayoutBuilder(
            builder: (context, constraints) => ListView(
              padding: EdgeInsets.symmetric(
                horizontal: ((constraints.maxWidth - 680) / 2).clamp(
                  16.0,
                  double.infinity,
                ),
                vertical: 16,
              ),
              children: [
                if (appearance != null) ...[
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: CustomDropdownBtn<ThemeMode>(
                        label: 'Appearance',
                        isExpanded: true,
                        value: appearance.mode,
                        items: const [
                          DropdownMenuItem(
                            value: ThemeMode.system,
                            child: Text('System default'),
                          ),
                          DropdownMenuItem(
                            value: ThemeMode.light,
                            child: Text('Light'),
                          ),
                          DropdownMenuItem(
                            value: ThemeMode.dark,
                            child: Text('Dark'),
                          ),
                        ],
                        onChanged: (mode) {
                          if (mode != null) appearance.setMode(mode);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                const _DeveloperProfileTile(),

                const SizedBox(height: 20),
                Text(
                  'Microcontroller Board & GPIO Pins',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.of(context).primaryText,
                  ),
                ),
                const SizedBox(height: 10),

                Container(
                  decoration: BoxDecoration(
                    color: AppColors.of(context).cardBackground,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.of(context).border,
                      width: 1,
                    ),
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.primaryOrange.withAlpha(20),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.developer_board_rounded,
                            color: AppColors.primaryOrange,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          bt.selectedBoard.name,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.of(context).primaryText,
                          ),
                        ),
                        subtitle: Text(
                          '${bt.selectedBoard.chipFamily} • Tap to switch board',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.of(context).secondaryText,
                          ),
                        ),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.of(context).lightOrange,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            bt.selectedBoard.badgeText,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primaryOrange,
                            ),
                          ),
                        ),
                        onTap: () => BoardSelectionDialog.show(context),
                      ),
                      Divider(color: AppColors.of(context).border, height: 1),
                      _buildSettingsTile(
                        context,
                        icon: Icons.tune_rounded,
                        iconColor: AppColors.primaryOrange,
                        title: 'Configure GPIO & Relay Pins',
                        subtitle:
                            'LED: GPIO ${bt.builtinLedPin} • Relays: ${bt.relay1Pin}, ${bt.relay2Pin}, ${bt.relay3Pin}, ${bt.relay4Pin}',
                        onTap: () => PinConfigurationDialog.show(context),
                      ),
                      Divider(color: AppColors.of(context).border, height: 1),
                      _buildSettingsTile(
                        context,
                        icon: Icons.memory_rounded,
                        iconColor: const Color(0xFF0284C7),
                        title: 'View Board Pinout & Capabilities',
                        subtitle:
                            'PWM, ADC (12-bit), DAC (8-bit), and Touch pinout map',
                        onTap: () => BoardPinoutSheet.show(context),
                      ),
                      Divider(color: AppColors.of(context).border, height: 1),
                      ListTile(
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.of(context).surfaceMuted,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            Icons.restart_alt_rounded,
                            color: AppColors.of(context).secondaryText,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          'Reset Pins to Board Defaults',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.of(context).primaryText,
                          ),
                        ),
                        subtitle: Text(
                          'Restore factory pin mapping for ${bt.selectedBoard.shortName}',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.of(context).secondaryText,
                          ),
                        ),
                        onTap: () {
                          bt.resetPinsToDefault();
                          AppToasting.showSuccessToast(
                            'Pins restored to ${bt.selectedBoard.shortName} defaults!',
                          );
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                Text(
                  'Terminal & Console',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.of(context).primaryText,
                  ),
                ),
                const SizedBox(height: 10),

                Container(
                  decoration: BoxDecoration(
                    color: AppColors.of(context).cardBackground,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.of(context).border,
                      width: 1,
                    ),
                  ),
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: CustomSwitchTile(
                          value: bt.autoScroll,
                          onChanged: (_) => bt.toggleAutoScroll(),
                          title: 'Terminal Auto-Scroll',
                          subTitle: 'Automatically scroll to newest messages',
                        ),
                      ),
                      Divider(color: AppColors.of(context).border, height: 1),
                      ListTile(
                        leading: const Icon(
                          Icons.delete_sweep_outlined,
                          color: AppColors.primaryOrange,
                        ),
                        title: Text(
                          'Clear Terminal Logs',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.of(context).primaryText,
                          ),
                        ),
                        subtitle: Text(
                          '${bt.messages.length} messages currently buffered',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.of(context).secondaryText,
                          ),
                        ),
                        onTap: () {
                          bt.clearLogs();
                          AppToasting.showSuccessToast(
                            'Terminal logs cleared!',
                          );
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 20),

                Text(
                  'About Application',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.of(context).primaryText,
                  ),
                ),
                const SizedBox(height: 10),

                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.of(context).cardBackground,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.of(context).border,
                      width: 1,
                    ),
                  ),
                  child: const Column(
                    children: [
                      _InfoRow(
                        label: 'App Name',
                        value: 'Arduino/Esp32 Controller',
                      ),
                      SizedBox(height: 8),
                      _InfoRow(
                        label: 'Package ID',
                        value: 'app.arduino.esp32.controller.com',
                      ),
                      SizedBox(height: 8),
                      _InfoRow(label: 'Version', value: '1.0.0 (Release)'),
                      SizedBox(height: 8),
                      _InfoRow(
                        label: 'Connectivity',
                        value: 'USB, Wi-Fi and Bluetooth',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildSettingsTile(
    BuildContext context, {
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: iconColor.withAlpha(20),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: iconColor, size: 20),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppColors.of(context).primaryText,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          fontSize: 11,
          color: AppColors.of(context).secondaryText,
        ),
      ),
      trailing: Icon(
        Icons.arrow_forward_ios_rounded,
        size: 13,
        color: AppColors.of(context).secondaryText,
      ),
      onTap: onTap,
    );
  }
}

class _DeveloperProfileTile extends StatelessWidget {
  const _DeveloperProfileTile();

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.of(context).subtleOrange,
              AppColors.of(context).cardBackground,
            ],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const DeveloperAvatar(size: 54),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          DeveloperProfile.name,
                          style: AppTextStyle.bold.copyWith(fontSize: 17),
                        ),
                        Text(
                          DeveloperProfile.role,
                          style: AppTextStyle.regular.copyWith(
                            fontSize: 12,
                            color: AppColors.of(context).secondaryText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              CustomBtn(
                text: 'View profile',
                height: 44,
                radius: 10,
                bgColor: AppColors.of(context).cardBackground,
                borderColor: AppColors.of(context).divider,
                borderWidth: 1,
                style: AppTextStyle.semiBold.copyWith(
                  fontSize: 13,
                  color: AppColors.of(context).primaryText,
                ),
                suffix: const Icon(
                  Icons.arrow_forward_rounded,
                  size: 17,
                  color: AppColors.primaryOrange,
                ),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const DeveloperInfoScreen(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: AppColors.of(context).secondaryText,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.of(context).primaryText,
            ),
          ),
        ),
      ],
    );
  }
}
