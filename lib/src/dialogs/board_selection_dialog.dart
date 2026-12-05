import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../commons/btn/custom_close_btn.dart';
import '../commons/btn/custom_btn.dart';
import '../models/board_model.dart';
import '../providers/bluetooth_provider.dart';
import '../theme/app_colors.dart';
import 'manual_gpio_dialog.dart';

class BoardSelectionDialog extends StatelessWidget {
  const BoardSelectionDialog({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const BoardSelectionDialog(),
  );

  @override
  Widget build(BuildContext context) {
    final bt = context.watch<BluetoothProvider>();
    final profiles = bt.gpioProfiles;
    final palette = AppColors.of(context);
    return FractionallySizedBox(
      heightFactor: .86,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'GPIO profiles',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                const CustomCloseBtn(),
              ],
            ),
            const SizedBox(height: 8),
            const Text('Choose the profile that matches your board’s pinout.'),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.separated(
                itemCount: profiles.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (context, index) {
                  final board = profiles[index];
                  final selected = board.id == bt.selectedBoard.id;
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    selected: selected,
                    selectedTileColor: palette.lightOrange,
                    title: Text(board.name),
                    subtitle: Text(
                      '${board.chipFamily} · ${board.logicVoltage}',
                    ),
                    trailing: Icon(
                      selected ? Icons.check_circle : Icons.chevron_right,
                      size: 20,
                    ),
                    onTap: () {
                      bt.useGpioProfile(board);
                      Navigator.of(context).pop();
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            CustomBtn(
              text: 'Add custom GPIO profile',
              onTap: () async {
                final board = await ManualGpioDialog.show(context);
                if (!context.mounted || board == null) return;
                bt.saveManualProfile(board);
                Navigator.pop(context);
              },
            ),
            if (bt.selectedBoard.type == BoardType.manual) ...[
              const SizedBox(height: 6),
              CustomBtn(
                text: 'Edit selected GPIO profile',
                bgColor: palette.cardBackground,
                style: TextStyle(color: palette.primaryText),
                onTap: () async {
                  final board = await ManualGpioDialog.show(
                    context,
                    profile: bt.selectedBoard,
                  );
                  if (!context.mounted || board == null) return;
                  bt.saveManualProfile(board);
                  Navigator.pop(context);
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
