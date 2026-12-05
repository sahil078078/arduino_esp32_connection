import 'dart:async';

import 'package:flutter/material.dart';

import '../commons/btn/custom_btn.dart';
import '../constants/developer_profile.dart';
import '../helper/app_text_style.dart';
import '../theme/app_colors.dart';
import 'main_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1150),
  );
  late final _imageFade = _entrance.drive(
    CurveTween(curve: const Interval(0, .72, curve: Curves.easeOut)),
  );
  late final _imageScale = _imageFade.drive(Tween(begin: .94, end: 1.0));
  late final _componentsFade = _entrance.drive(
    CurveTween(curve: const Interval(.24, 1, curve: Curves.easeOutCubic)),
  );
  late final _componentsSlide = _componentsFade.drive(
    Tween(begin: const Offset(.045, .055), end: Offset.zero),
  );
  late final _contentFade = _entrance.drive(
    CurveTween(curve: const Interval(.17, 1, curve: Curves.easeOutCubic)),
  );
  late final _contentSlide = _contentFade.drive(
    Tween(begin: const Offset(0, .1), end: Offset.zero),
  );
  Timer? _navigationTimer;
  bool _leaving = false;

  @override
  void initState() {
    super.initState();
    _entrance.forward();
    _navigationTimer = Timer(
      const Duration(milliseconds: 2800),
      _goToMainScreen,
    );
  }

  void _goToMainScreen() {
    if (!mounted || _leaving) return;
    _leaving = true;
    _navigationTimer?.cancel();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        pageBuilder: (context, animation, secondaryAnimation) =>
            const MainScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            FadeTransition(opacity: animation, child: child),
        transitionDuration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 250),
      ),
    );
  }

  @override
  void dispose() {
    _navigationTimer?.cancel();
    _entrance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final content = _SplashIntroduction(onContinue: _goToMainScreen);
    final info = reduceMotion
        ? content
        : FadeTransition(
            opacity: _contentFade,
            child: SlideTransition(position: _contentSlide, child: content),
          );

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.of(context).cardBackground,
              AppColors.of(context).subtleOrange,
            ],
          ),
        ),
        child: SafeArea(
          child: GestureDetector(
            onTap: _goToMainScreen,
            excludeFromSemantics: true,
            behavior: HitTestBehavior.opaque,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide =
                    constraints.maxWidth >= 720 &&
                    constraints.maxWidth > constraints.maxHeight;
                final galleryHeight =
                    constraints.maxHeight * (wide ? .25 : .17);
                final boards = _HardwareImage(
                  asset: 'assets/images/hardware_splash.webp',
                  imageKey: const ValueKey('splash-hardware'),
                  label:
                      'Arduino Uno, ESP32, voice module, and L298N motor driver',
                  maxHeight: galleryHeight,
                );
                final components = _HardwareImage(
                  asset: 'assets/images/components_splash.webp',
                  imageKey: const ValueKey('splash-components'),
                  label:
                      'Microcontroller chip, transistor, resistors, capacitors, MOSFET, PAM8403 amplifier, and INMP441 microphone module',
                  maxHeight: galleryHeight,
                );
                final displays = _HardwareImage(
                  asset: 'assets/images/displays_sensors_splash.webp',
                  imageKey: const ValueKey('splash-displays-sensors'),
                  label:
                      'TFT display, OLED display, speaker, temperature and humidity sensor, ultrasonic distance sensor, motion sensor, and photoresistor',
                  maxHeight: constraints.maxHeight * (wide ? .32 : .24),
                );
                final gallery = Row(
                  children: [
                    Expanded(child: boards),
                    const SizedBox(width: 8),
                    Expanded(child: components),
                  ],
                );
                final demo = _FlutterHardwarePreview(
                  progress: _entrance,
                  reduceMotion: reduceMotion,
                );
                final preview = Column(
                  children: [
                    reduceMotion
                        ? gallery
                        : FadeTransition(
                            opacity: _imageFade,
                            child: ScaleTransition(
                              scale: _imageScale,
                              child: gallery,
                            ),
                          ),
                    const SizedBox(height: 10),
                    _buildDeviceDemo(reduceMotion, displays, demo),
                  ],
                );
                return SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (constraints.maxHeight - 32).clamp(
                        0.0,
                        double.infinity,
                      ),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: wide ? 960 : 520),
                        child: wide
                            ? Row(
                                children: [
                                  Expanded(flex: 6, child: preview),
                                  const SizedBox(width: 32),
                                  Expanded(flex: 5, child: info),
                                ],
                              )
                            : Column(
                                children: [
                                  preview,
                                  const SizedBox(height: 18),
                                  info,
                                ],
                              ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDeviceDemo(bool reduceMotion, Widget displays, Widget demo) {
    final panels = Column(
      children: [displays, const SizedBox(height: 8), demo],
    );
    if (reduceMotion) return panels;
    return FadeTransition(
      opacity: _componentsFade,
      child: SlideTransition(position: _componentsSlide, child: panels),
    );
  }
}

class _HardwareImage extends StatelessWidget {
  final String asset;
  final Key imageKey;
  final String label;
  final double maxHeight;

  const _HardwareImage({
    required this.asset,
    required this.imageKey,
    required this.label,
    required this.maxHeight,
  });

  @override
  Widget build(BuildContext context) {
    return Align(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.of(context).lightOrange,
            borderRadius: BorderRadius.circular(22),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1A804615),
                blurRadius: 24,
                offset: Offset(0, 10),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: AspectRatio(
            aspectRatio: 1.5,
            child: Image.asset(
              asset,
              key: imageKey,
              fit: BoxFit.cover,
              semanticLabel: label,
              errorBuilder: (context, error, stackTrace) => const Center(
                child: Icon(
                  Icons.developer_board_rounded,
                  size: 64,
                  color: AppColors.primaryOrange,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FlutterHardwarePreview extends StatelessWidget {
  const _FlutterHardwarePreview({
    required this.progress,
    required this.reduceMotion,
  });

  final Animation<double> progress;
  final bool reduceMotion;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: progress,
    builder: (context, child) {
      final reading = reduceMotion || progress.value >= .62 ? 25 : 24;
      return DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.of(context).cardBackground,
          border: Border.all(color: AppColors.of(context).border),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              const FlutterLogo(size: 21),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Flutter demo',
                  style: AppTextStyle.semiBold.copyWith(fontSize: 12),
                ),
              ),
              Icon(
                Icons.west_rounded,
                size: 17,
                color: AppColors.primaryOrange.withValues(
                  alpha: reduceMotion ? 1 : .35 + .65 * progress.value,
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.thermostat_rounded,
                size: 17,
                color: AppColors.primaryOrange,
              ),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  '$reading °C',
                  key: const ValueKey('splash-demo-temperature'),
                  style: AppTextStyle.semiBold.copyWith(fontSize: 14),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _SplashIntroduction extends StatelessWidget {
  final VoidCallback onContinue;

  const _SplashIntroduction({required this.onContinue});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          'Arduino & ESP32 Controller',
          textAlign: TextAlign.center,
          style: AppTextStyle.bold.copyWith(
            fontSize: 31,
            height: 1.12,
            letterSpacing: -.9,
            color: AppColors.of(context).primaryText,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'USB, Wi-Fi and Bluetooth control',
          textAlign: TextAlign.center,
          style: AppTextStyle.regular.copyWith(
            fontSize: 13,
            color: AppColors.of(context).secondaryText,
          ),
        ),
        const SizedBox(height: 22),
        CustomBtn(
          text: 'Continue',
          height: 46,
          width: 164,
          radius: 10,
          suffix: const Icon(Icons.arrow_forward_rounded, size: 17),
          onTap: onContinue,
        ),
        const SizedBox(height: 16),
        Text(
          'By ${DeveloperProfile.name}',
          textAlign: TextAlign.center,
          style: AppTextStyle.medium.copyWith(
            fontSize: 11,
            color: AppColors.of(context).secondaryText,
          ),
        ),
      ],
    );
  }
}
