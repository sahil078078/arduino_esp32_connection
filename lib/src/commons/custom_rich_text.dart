import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../helper/app_text_style.dart';

class CustomRichText extends StatelessWidget {
  final String text1;
  final String? text2, text3, text4, text5;
  final TextStyle? style1, style2, style3, style4, style5;
  final TextStyle? style;
  final GestureTapCallback? onTap1, onTap2, onTap3, onTap4, onTap5, onTap;
  final TextAlign textAlign;
  final int? maxLines;
  final Widget? prefix, suffix;
  final double prefixDistance, suffixDistance, splashRadius;
  final CrossAxisAlignment? crossAxisAlignment;
  final EdgeInsetsGeometry? padding;

  const CustomRichText({
    super.key,
    required this.text1,
    this.text2,
    this.text3,
    this.text4,
    this.text5,
    this.style,
    this.style1,
    this.style2,
    this.style3,
    this.style4,
    this.style5,
    this.onTap,
    this.onTap1,
    this.onTap2,
    this.onTap3,
    this.onTap4,
    this.onTap5,
    this.textAlign = TextAlign.start,
    this.maxLines,
    this.prefix,
    this.suffix,
    this.prefixDistance = 10,
    this.suffixDistance = 10,
    this.splashRadius = 8,
    this.crossAxisAlignment,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(splashRadius),
        child: Padding(
          padding: padding ?? EdgeInsets.zero,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: crossAxisAlignment ?? CrossAxisAlignment.center,
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              prefix ?? const SizedBox.shrink(),
              SizedBox(width: prefix != null ? prefixDistance : 0),
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(
                        text: text1,
                        style: style1,
                        recognizer: TapGestureRecognizer()..onTap = onTap1,
                      ),
                      TextSpan(
                        text: text2,
                        style: style2,
                        recognizer: TapGestureRecognizer()..onTap = onTap2,
                      ),
                      TextSpan(
                        text: text3,
                        style: style3,
                        recognizer: TapGestureRecognizer()..onTap = onTap3,
                      ),
                      TextSpan(
                        text: text4,
                        style: style4,
                        recognizer: TapGestureRecognizer()..onTap = onTap4,
                      ),
                      TextSpan(
                        text: text5,
                        style: style5,
                        recognizer: TapGestureRecognizer()..onTap = onTap5,
                      ),
                    ],
                  ),
                  style: style ?? AppTextStyle.regular.copyWith(fontSize: 13.5),
                  maxLines: maxLines,
                  textAlign: textAlign,
                  overflow: maxLines == null
                      ? TextOverflow.clip
                      : TextOverflow.ellipsis,
                ),
              ),
              SizedBox(width: suffix != null ? suffixDistance : 0),
              suffix ?? const SizedBox.shrink(),
            ],
          ),
        ),
      ),
    );
  }
}
