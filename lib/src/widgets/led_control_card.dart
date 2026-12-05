import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

class LedControlCard extends StatelessWidget {
  final bool isConnected;
  final bool isBuiltinLedOn;
  final ValueChanged<bool> onToggleBuiltin;
  final Map<String, bool> channelStates;
  final ValueChanged<String> onToggleChannel;
  final int builtinLedPin;
  final String boardName;
  final VoidCallback? onConfigurePins;

  const LedControlCard({
    super.key,
    required this.isConnected,
    required this.isBuiltinLedOn,
    required this.onToggleBuiltin,
    required this.channelStates,
    required this.onToggleChannel,
    this.builtinLedPin = 13,
    this.boardName = 'Board',
    this.onConfigurePins,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.of(context).cardBackground,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isBuiltinLedOn
              ? AppColors.primaryOrange.withAlpha(90)
              : AppColors.of(context).border,
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: isBuiltinLedOn
                            ? AppColors.of(context).lightOrange
                            : AppColors.of(context).surfaceMuted,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.lightbulb_rounded,
                        size: 20,
                        color: isBuiltinLedOn
                            ? AppColors.primaryOrange
                            : AppColors.of(context).secondaryText,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'LED & Relay Control',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.of(context).primaryText,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            'Transmits "1" (ON) and "0" (OFF)',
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
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (onConfigurePins != null)
                    IconButton(
                      icon: const Icon(
                        Icons.settings_suggest_rounded,
                        size: 20,
                      ),
                      tooltip: 'Configure Pins',
                      color: AppColors.primaryOrange,
                      onPressed: onConfigurePins,
                    ),
                  Transform.scale(
                    scale: 0.9,
                    child: Switch(
                      value: isBuiltinLedOn,
                      activeColor: Colors.white,
                      activeTrackColor: AppColors.primaryOrange,
                      inactiveThumbColor: AppColors.of(context).secondaryText,
                      inactiveTrackColor: AppColors.of(context).border,
                      onChanged: isConnected ? onToggleBuiltin : null,
                    ),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 14),
          Divider(color: AppColors.of(context).border, height: 1),
          const SizedBox(height: 14),

          // Primary Built-in LED Card
          InkWell(
            onTap: isConnected ? () => onToggleBuiltin(!isBuiltinLedOn) : null,
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: isBuiltinLedOn
                    ? AppColors.of(context).lightOrange.withAlpha(160)
                    : AppColors.of(context).surfaceMuted,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isBuiltinLedOn
                      ? AppColors.primaryOrange
                      : AppColors.of(context).border,
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    isBuiltinLedOn
                        ? Icons.lightbulb_rounded
                        : Icons.lightbulb_outline_rounded,
                    size: 28,
                    color: isBuiltinLedOn
                        ? AppColors.primaryOrange
                        : AppColors.of(context).secondaryText,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$boardName Built-in LED (GPIO $builtinLedPin)',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppColors.of(context).primaryText,
                          ),
                        ),
                        Text(
                          isBuiltinLedOn
                              ? 'Status: HIGH [Char "1" Sent]'
                              : 'Status: LOW [Char "0" Sent]',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: isBuiltinLedOn
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: isBuiltinLedOn
                                ? AppColors.primaryOrange
                                : AppColors.of(context).secondaryText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: isBuiltinLedOn
                          ? AppColors.primaryOrange
                          : AppColors.of(context).cardBackground,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      isBuiltinLedOn ? 'ON' : 'OFF',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isBuiltinLedOn
                            ? Colors.white
                            : AppColors.of(context).secondaryText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // Multi-Channel Control Grid
          Text(
            'Multi-Channel Hardware Outputs',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.of(context).secondaryText,
            ),
          ),
          const SizedBox(height: 8),

          LayoutBuilder(
            builder: (context, constraints) {
              const spacing = 8.0;
              final minTileWidth = MediaQuery.textScalerOf(context).scale(120);
              final twoColumns =
                  constraints.maxWidth >= 2 * minTileWidth + spacing;
              final tileWidth = twoColumns
                  ? (constraints.maxWidth - spacing) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: channelStates.entries.map((entry) {
                  final isChannelOn = entry.value;
                  final channelTitle = entry.key;

                  return SizedBox(
                    width: tileWidth,
                    child: InkWell(
                      onTap: isConnected
                          ? () => onToggleChannel(channelTitle)
                          : null,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isChannelOn
                              ? AppColors.of(context).lightOrange
                              : AppColors.of(context).cardBackground,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isChannelOn
                                ? AppColors.primaryOrange
                                : AppColors.of(context).border,
                            width: 1,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              channelTitle.contains('Relay')
                                  ? Icons.power_rounded
                                  : Icons.circle,
                              size: 14,
                              color: isChannelOn
                                  ? AppColors.primaryOrange
                                  : AppColors.of(context).secondaryText,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    channelTitle,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.of(context).primaryText,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    isChannelOn
                                        ? 'Active (ON)'
                                        : 'Inactive (OFF)',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: isChannelOn
                                          ? AppColors.primaryOrange
                                          : AppColors.of(context).secondaryText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}
