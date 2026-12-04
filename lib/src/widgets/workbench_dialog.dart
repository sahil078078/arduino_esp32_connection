import 'package:flutter/material.dart';

import '../commons/btn/custom_close_btn.dart';

class WorkbenchDialog extends StatelessWidget {
  final String title;
  final Widget child;
  final bool busy;
  final bool tall;
  final VoidCallback? onClose;

  const WorkbenchDialog({
    super.key,
    required this.title,
    required this.child,
    this.busy = false,
    this.tall = false,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final heading = Row(
      children: [
        Expanded(
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        if (!busy) CustomCloseBtn(onClose: onClose),
      ],
    );
    return PopScope(
      canPop: !busy,
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: SizedBox(
          width: 520,
          height: tall ? MediaQuery.sizeOf(context).height * .76 : null,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: tall ? MainAxisSize.max : MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                heading,
                const SizedBox(height: 12),
                Flexible(
                  fit: tall ? FlexFit.tight : FlexFit.loose,
                  child: child,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
