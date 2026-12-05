import 'package:flutter/material.dart';

class AppColors {
  // Primary & Secondary Brand Colors
  static const Color primaryOrange = Color(0xFFFF7900);
  static const Color secondaryOrange = Color(0xFFFF9F43);
  static const Color lightOrange = Color(0xFFFFF1E6);
  static const Color subtleOrange = Color(0xFFFFF7F0);

  // Backgrounds & Surfaces
  static const Color appBackground = Color(0xFFF7F8FA);
  static const Color cardBackground = Color(0xFFFFFFFF);
  static const Color surfaceMuted = Color(0xFFF1F3F5);

  // Typography
  static const Color primaryText = Color(0xFF202124);
  static const Color secondaryText = Color(0xFF777777);
  static const Color mutedText = Color(0xFF9E9E9E);

  // Status & Feedback
  static const Color successGreen = Color(0xFF16A34A);
  static const Color lightGreen = Color(0xFFE8F5E9);
  static const Color errorRed = Color(0xFFDC2626);
  static const Color lightRed = Color(0xFFFFEBEE);
  static const Color warningAmber = Color(0xFFD97706);

  // Borders & Dividers
  static const Color border = Color(0xFFE2E8F0);
  static const Color borderFocused = Color(0xFFFF7900);
  static const Color divider = Color(0xFFE5E7EB);

  static AppPalette of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? AppPalette.dark
      : AppPalette.light;
}

class AppPalette {
  final Color appBackground, cardBackground, surfaceMuted;
  final Color primaryText, secondaryText, mutedText;
  final Color border, divider, lightOrange, subtleOrange;
  final Color lightGreen, lightRed, successGreen, errorRed, warningAmber;

  const AppPalette({
    required this.appBackground,
    required this.cardBackground,
    required this.surfaceMuted,
    required this.primaryText,
    required this.secondaryText,
    required this.mutedText,
    required this.border,
    required this.divider,
    required this.lightOrange,
    required this.subtleOrange,
    required this.lightGreen,
    required this.lightRed,
    required this.successGreen,
    required this.errorRed,
    required this.warningAmber,
  });

  static const light = AppPalette(
    appBackground: AppColors.appBackground,
    cardBackground: AppColors.cardBackground,
    surfaceMuted: AppColors.surfaceMuted,
    primaryText: AppColors.primaryText,
    secondaryText: Color(0xFF576374),
    mutedText: Color(0xFF64748B),
    border: AppColors.border,
    divider: AppColors.divider,
    lightOrange: AppColors.lightOrange,
    subtleOrange: AppColors.subtleOrange,
    lightGreen: AppColors.lightGreen,
    lightRed: AppColors.lightRed,
    successGreen: Color(0xFF166534),
    errorRed: Color(0xFFB91C1C),
    warningAmber: Color(0xFF92400E),
  );

  static const dark = AppPalette(
    appBackground: Color(0xFF12161C),
    cardBackground: Color(0xFF1B222C),
    surfaceMuted: Color(0xFF242E3A),
    primaryText: Color(0xFFF2F5F9),
    secondaryText: Color(0xFFB7C3D0),
    mutedText: Color(0xFF99A9BA),
    border: Color(0xFF354152),
    divider: Color(0xFF303B4A),
    lightOrange: Color(0xFF412B1C),
    subtleOrange: Color(0xFF2F241C),
    lightGreen: Color(0xFF19392E),
    lightRed: Color(0xFF442A2D),
    successGreen: Color(0xFF69DBA0),
    errorRed: Color(0xFFFF9A9A),
    warningAmber: Color(0xFFFFC276),
  );
}
