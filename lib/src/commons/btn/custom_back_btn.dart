import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';

class CustomBackBtn<T> extends StatelessWidget {
  const CustomBackBtn({
    super.key,
    this.onTap,
    this.result,
    this.iconColor,
    this.bgColor,
  });
  final GestureTapCallback? onTap;
  final T? result;
  final Color? iconColor;
  final Color? bgColor;

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Center(
      child: InkWell(
        onTap: onTap, //?? () => backScreen(result: result),
        borderRadius: BorderRadius.circular(10),
        child: Ink(
          width: 30,
          height: 30,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            color: bgColor ?? palette.cardBackground,
          ),
          child: Center(
            child: Icon(
              Icons.arrow_back_ios_new_rounded,
              color: iconColor ?? palette.primaryText,
              size: 15,
            ),
          ),
        ),
      ),
    );
  }
}
