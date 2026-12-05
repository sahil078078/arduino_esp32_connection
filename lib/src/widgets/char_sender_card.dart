import 'package:flutter/material.dart';
import '../commons/btn/custom_btn.dart';
import '../theme/app_colors.dart';

class CharSenderCard extends StatefulWidget {
  final bool isConnected;
  final ValueChanged<String> onSendChar;

  const CharSenderCard({
    super.key,
    required this.isConnected,
    required this.onSendChar,
  });

  @override
  State<CharSenderCard> createState() => _CharSenderCardState();
}

class _CharSenderCardState extends State<CharSenderCard> {
  final TextEditingController _singleCharController = TextEditingController();

  final List<String> _quickChars = [
    '0',
    '1',
    'A',
    'B',
    'C',
    'D',
    'X',
    'Y',
    'Z',
  ];
  final List<Map<String, dynamic>> _motionChars = [
    {'char': 'F', 'label': 'Forward', 'icon': Icons.arrow_upward_rounded},
    {'char': 'L', 'label': 'Left', 'icon': Icons.arrow_back_rounded},
    {'char': 'S', 'label': 'Stop', 'icon': Icons.stop_rounded},
    {'char': 'R', 'label': 'Right', 'icon': Icons.arrow_forward_rounded},
    {'char': 'B', 'label': 'Reverse', 'icon': Icons.arrow_downward_rounded},
  ];

  @override
  void dispose() {
    _singleCharController.dispose();
    super.dispose();
  }

  void _submitCustomChar() {
    final text = _singleCharController.text.trim();
    if (text.isNotEmpty) {
      widget.onSendChar(text[0]);
      _singleCharController.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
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
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.of(context).lightOrange,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(
                  Icons.keyboard_outlined,
                  size: 20,
                  color: AppColors.primaryOrange,
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Send Character (1 Byte)',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppColors.of(context).primaryText,
                    ),
                  ),
                  Text(
                    'Instant single ASCII byte transmission',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.of(context).secondaryText,
                    ),
                  ),
                ],
              ),
            ],
          ),

          const SizedBox(height: 14),
          Divider(color: AppColors.of(context).border, height: 1),
          const SizedBox(height: 14),

          // Custom single char input row
          Row(
            children: [
              SizedBox(
                width: 65,
                child: TextField(
                  controller: _singleCharController,
                  maxLength: 1,
                  textAlign: TextAlign.center,
                  enabled: widget.isConnected,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'monospace',
                    color: AppColors.of(context).primaryText,
                  ),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: 'A',
                    hintStyle: TextStyle(
                      color: AppColors.of(context).mutedText,
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    filled: true,
                    fillColor: AppColors.of(context).surfaceMuted,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: AppColors.of(context).border,
                      ),
                    ),
                  ),
                  onSubmitted: (_) => _submitCustomChar(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: CustomBtn(
                  onTap: widget.isConnected ? _submitCustomChar : null,
                  text: 'Send Char',
                  prefix: const Icon(
                    Icons.send_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                  bgColor: AppColors.primaryOrange,
                  borderColor: AppColors.primaryOrange,
                  radius: 10,
                  height: 48,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Quick Character Grid: '0', '1', 'A', 'B', 'C', 'D'
          Text(
            'Quick Character Keys',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.of(context).secondaryText,
            ),
          ),
          const SizedBox(height: 8),

          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _quickChars.map((ch) {
              return InkWell(
                onTap: widget.isConnected ? () => widget.onSendChar(ch) : null,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 44,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.of(context).surfaceMuted,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppColors.of(context).border,
                      width: 1,
                    ),
                  ),
                  child: Text(
                    ch,
                    style: TextStyle(
                      fontSize: 15,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w700,
                      color: AppColors.of(context).primaryText,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 14),

          // Direction / Bot Navigation Keys
          Text(
            'Robot Navigation Keys (F, B, L, R, S)',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.of(context).secondaryText,
            ),
          ),
          const SizedBox(height: 8),

          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: _motionChars.map((m) {
              final String ch = m['char'] as String;
              final String label = m['label'] as String;
              final IconData icon = m['icon'] as IconData;
              final isStop = ch == 'S';

              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: InkWell(
                    onTap: widget.isConnected
                        ? () => widget.onSendChar(ch)
                        : null,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: isStop
                            ? AppColors.of(context).lightRed
                            : AppColors.of(context).surfaceMuted,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isStop
                              ? AppColors.of(context).errorRed.withAlpha(90)
                              : AppColors.of(context).border,
                          width: 1,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            icon,
                            size: 18,
                            color: isStop
                                ? AppColors.of(context).errorRed
                                : AppColors.primaryOrange,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            ch,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'monospace',
                              color: isStop
                                  ? AppColors.of(context).errorRed
                                  : AppColors.of(context).primaryText,
                            ),
                          ),
                          Text(
                            label,
                            style: TextStyle(
                              fontSize: 9,
                              color: AppColors.of(context).secondaryText,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
