import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/constant.dart';
import '../theme/app_colors.dart';
import '../helper/app_text_style.dart';
import 'custom_rich_text.dart';

class CustomFormField extends StatelessWidget {
  final String? initialValue;
  final String? label;
  final List<TextInputFormatter>? inputFormatters;
  final TextEditingController? controller;
  final String? Function(String?)? validator;
  final int? maxLength;
  final int? maxLines;
  final TextInputType? keyboardType;
  final String? hintText;
  final bool readOnly;
  final void Function()? onTap;
  final ValueChanged<String>? onSubmit;
  final TextInputAction? textInputAction;
  final Widget? prefix, suffix;
  final bool obscureText;
  final bool isRequiredMark;
  final Color? fillColor;
  final Color borderColor;
  final TextStyle? titleStyle, style;
  final bool isUnderlineBorder;
  final FocusNode? focusNode;
  final TextAlign textAlign;
  final void Function(String)? onChanged;
  final EdgeInsets? contentPadding;
  final BoxConstraints? constraints;
  final bool? enabled;
  const CustomFormField({
    super.key,
    this.focusNode,
    this.label,
    this.titleStyle,
    this.style,
    this.initialValue,
    this.inputFormatters,
    this.controller,
    this.validator,
    this.maxLength,
    this.maxLines = 1,
    this.keyboardType,
    this.hintText,
    this.readOnly = false,
    this.onTap,
    this.onSubmit,
    this.textInputAction,
    this.prefix,
    this.suffix,
    this.obscureText = false,
    this.isRequiredMark = false,
    this.fillColor,
    this.isUnderlineBorder = false,
    this.borderColor = const Color(0xff8f4c38),
    this.textAlign = TextAlign.start,
    this.onChanged,
    this.contentPadding,
    this.constraints,
    this.enabled,
  });

  OutlineInputBorder _border({
    Color color = const Color(0xff6B7280),
    double width = 1.0,
  }) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(6.0),
      borderSide: BorderSide(color: color, width: width),
    );
  }

  InputBorder _underlineBorder({
    Color color = const Color(0xff6B7280),
    double width = 1.0,
  }) => const UnderlineInputBorder();

  @override
  Widget build(BuildContext context) {
    final palette = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: CustomRichText(
              text1: "$label",
              text2: isRequiredMark ? "*" : null,
              style:
                  titleStyle ??
                  AppTextStyle.medium.copyWith(
                    fontSize: 13,
                    color: palette.primaryText,
                  ),
              style2: AppTextStyle.medium.copyWith(
                fontSize: 15,
                color: palette.errorRed,
              ),
            ),
          ),
        TextFormField(
          enabled: enabled,
          focusNode: focusNode,
          initialValue: initialValue,
          controller: controller,
          cursorColor: Constants.instance.primary,
          validator: validator,
          maxLength: maxLength,
          maxLines: maxLines,
          textAlign: textAlign,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          textInputAction: textInputAction ?? TextInputAction.next,
          readOnly: readOnly,
          onTap: onTap,
          onFieldSubmitted: onSubmit,
          obscureText: obscureText,
          onChanged: onChanged,
          style:
              style ??
              AppTextStyle.medium.copyWith(
                fontSize: 13,
                color: palette.primaryText,
              ),
          decoration: InputDecoration(
            fillColor: fillColor ?? palette.cardBackground,
            filled: fillColor != null,
            prefixIcon: prefix,
            suffixIcon: suffix == null ? null : Center(child: suffix),
            suffixIconConstraints: const BoxConstraints(
              maxWidth: 40,
              maxHeight: 40,
            ),
            prefixIconColor: Constants.instance.primary,
            counterText: "",
            contentPadding:
                contentPadding ??
                const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
            isDense: true,
            constraints:
                constraints ??
                const BoxConstraints(maxHeight: 300, minHeight: 40),
            hintText: hintText,
            hintMaxLines: 1,
            hintStyle: AppTextStyle.regular.copyWith(
              color: palette.secondaryText,
              fontSize: 12,
            ),
            border: isUnderlineBorder
                ? _underlineBorder(width: 0.75, color: palette.secondaryText)
                : _border(width: 0.75, color: palette.secondaryText),
            focusedBorder: isUnderlineBorder
                ? _underlineBorder(color: borderColor, width: 1)
                : _border(color: borderColor, width: 1),
            disabledBorder: isUnderlineBorder
                ? _underlineBorder(width: 0.5, color: palette.border)
                : _border(width: 0.5, color: palette.border),
            enabledBorder: isUnderlineBorder
                ? _underlineBorder(width: 0.75, color: palette.secondaryText)
                : _border(width: 0.75, color: palette.secondaryText),
            errorBorder: isUnderlineBorder
                ? _underlineBorder(width: 0.45, color: palette.errorRed)
                : _border(width: 0.45, color: palette.errorRed),
            focusedErrorBorder: isUnderlineBorder
                ? _underlineBorder(width: 0.75, color: palette.errorRed)
                : _border(width: 0.75, color: palette.errorRed),
            errorMaxLines: 3,
            errorStyle: AppTextStyle.regular.copyWith(
              fontSize: 12,
              color: palette.errorRed,
            ),
          ),
        ),
      ],
    );
  }
}
