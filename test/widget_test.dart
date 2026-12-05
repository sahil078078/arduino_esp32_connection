import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:arduino_control_app/main.dart';
import 'package:arduino_control_app/src/dialogs/pin_configuration_dialog.dart';
import 'package:arduino_control_app/src/providers/bluetooth_provider.dart';
import 'package:arduino_control_app/src/screens/controller_dashboard_screen.dart';
import 'package:arduino_control_app/src/screens/main_screen.dart';
import 'package:arduino_control_app/src/screens/settings_screen.dart';
import 'package:arduino_control_app/src/screens/splash_screen.dart';
import 'package:arduino_control_app/src/theme/app_colors.dart';
import 'package:arduino_control_app/src/theme/app_theme.dart';
import 'package:arduino_control_app/src/widgets/led_control_card.dart';
import 'package:arduino_control_app/src/widgets/pwm_control_card.dart';
import 'package:arduino_control_app/src/widgets/rgb_led_control_card.dart';
import 'package:arduino_control_app/src/widgets/voice_control_card.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('main tabs fit a narrow display with enlarged text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 580);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => BluetoothProvider(),
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!,
          ),
          home: const MainScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in [
      'Connect',
      'Controls',
      'Code',
      'Terminal',
      'Settings',
    ]) {
      await tester.tap(
        find.descendant(
          of: find.byType(BottomNavigationBar),
          matching: find.text(label),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        tester.takeException(),
        isNull,
        reason: 'Layout on the $label tab',
      );
      if (label == 'Connect') {
        await tester.tap(find.text('Wi-Fi'));
        await tester.pumpAndSettle();
        expect(
          tester.takeException(),
          isNull,
          reason: 'Layout on the Wi-Fi setup',
        );
      }
      if (label == 'Controls') {
        final dashboard = find
            .descendant(
              of: find.byType(ControllerDashboardScreen),
              matching: find.byType(ListView),
            )
            .first;
        for (var section = 0; section < 3; section++) {
          await tester.drag(dashboard, const Offset(0, -470));
          await tester.pump(const Duration(milliseconds: 400));
          expect(
            tester.takeException(),
            isNull,
            reason: 'Controls after scrolling',
          );
        }
      }
    }
  });

  testWidgets('GPIO and relay settings fit a narrow screen with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 580);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => BluetoothProvider(),
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.8)),
            child: child!,
          ),
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final configure = find.text('Configure GPIO & Relay Pins');
    await tester.scrollUntilVisible(configure.hitTestable(), 120);
    await tester.pumpAndSettle();
    await tester.tap(configure);
    await tester.pumpAndSettle();
    final sheet = find.byType(PinConfigurationDialog);
    final relay = find.text('ON: B   •   OFF: b');
    await tester.scrollUntilVisible(
      relay.hitTestable(),
      150,
      scrollable: find.descendant(of: sheet, matching: find.byType(Scrollable)),
    );
    await tester.pumpAndSettle();
    final pin = find.byKey(const ValueKey('Relay Channel 2'));
    expect(tester.getRect(relay).bottom, lessThan(tester.getRect(pin).top));
    expect(tester.getSize(pin).width, greaterThan(230));
    expect(find.text('Save pins'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Arduino/Esp32 Controller splash screen & voice controller smoke test',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const ArduinoBluetoothApp());
      await tester.pump();

      // 1. Verify Splash Screen is displayed first with Developer Info
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.text('Arduino & ESP32 Controller'), findsOneWidget);
      expect(find.byKey(const ValueKey('splash-hardware')), findsOneWidget);
      expect(find.byKey(const ValueKey('splash-components')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('splash-displays-sensors')),
        findsOneWidget,
      );
      expect(find.byType(FlutterLogo), findsOneWidget);
      expect(find.text('24 °C'), findsOneWidget);
      expect(find.text('By Sahil Prajapati'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 900));
      expect(find.text('25 °C'), findsOneWidget);

      // 2. Advance time past the splash timer (2.8s) and finish transition
      await tester.pump(const Duration(milliseconds: 3000));
      await tester.pumpAndSettle();

      // 3. Verify main controller screen and tabs
      expect(find.text('Arduino/Esp32 Controller'), findsOneWidget);
      expect(find.text('Connect'), findsWidgets);
      expect(find.text('Controls'), findsOneWidget);
      expect(find.text('Terminal'), findsOneWidget);
      expect(find.text('Code'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);

      // 4. Verify core cards are present on dashboard
      expect(find.byType(LedControlCard), findsOneWidget);
      expect(find.byType(RgbLedControlCard), findsOneWidget);
      expect(find.text('LED & Relay Control'), findsOneWidget);
      expect(find.text('RGB LED Module (4-Pin)'), findsOneWidget);

      // Scroll to PwmControlCard in the dashboard list
      await tester.scrollUntilVisible(
        find.byType(PwmControlCard),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(PwmControlCard), findsOneWidget);
      expect(find.text('PWM Duty Cycle'), findsOneWidget);

      // Scroll to VoiceControlCard in the dashboard list
      await tester.scrollUntilVisible(
        find.byType(VoiceControlCard),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.byType(VoiceControlCard), findsOneWidget);
      expect(find.text('Voice Command Control'), findsOneWidget);
    },
  );

  testWidgets('Dark splash demo fits a narrow display with reduced motion', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: true,
            textScaler: const TextScaler.linear(1.6),
          ),
          child: child!,
        ),
        home: const SplashScreen(),
      ),
    );
    await tester.pump();
    final demoLabel = tester.renderObject<RenderParagraph>(
      find.text('Flutter demo'),
    );
    final textLightness = demoLabel.text.style!.color!.computeLuminance();
    final cardLightness = AppPalette.dark.cardBackground.computeLuminance();
    expect(
      (textLightness + .05) / (cardLightness + .05),
      greaterThanOrEqualTo(4.5),
    );
    expect(find.text('25 °C'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('developer profile fits a narrow display and copies email', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 560);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => BluetoothProvider(),
        child: MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.35)),
            child: child!,
          ),
          home: const SettingsScreen(),
        ),
      ),
    );

    await tester.tap(find.text('View profile'));
    await tester.pumpAndSettle();
    expect(find.text('Developer profile'), findsOneWidget);
    expect(find.text('Sahil Prajapati'), findsOneWidget);

    await tester.ensureVisible(find.byTooltip('Copy email address'));
    await tester.tap(find.byTooltip('Copy email address'));
    await tester.pumpAndSettle();
    expect(copied, 'sahil078078@gmail.com');
    await tester.ensureVisible(find.text('Stack Overflow'));
    expect(tester.takeException(), isNull);
  });
}
