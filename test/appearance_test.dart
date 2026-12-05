import 'package:arduino_control_app/src/commons/custom_form_field.dart';
import 'package:arduino_control_app/src/constants/developer_profile.dart';
import 'package:arduino_control_app/src/models/arduino_workbench_model.dart';
import 'package:arduino_control_app/src/providers/bluetooth_provider.dart';
import 'package:arduino_control_app/src/screens/bluetooth_connect_screen.dart';
import 'package:arduino_control_app/src/screens/settings_screen.dart';
import 'package:arduino_control_app/src/services/arduino_sketch_store.dart';
import 'package:arduino_control_app/src/services/wifi_service.dart';
import 'package:arduino_control_app/src/theme/app_colors.dart';
import 'package:arduino_control_app/src/theme/app_theme.dart';
import 'package:arduino_control_app/src/theme/appearance_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _AppearanceStore extends ArduinoSketchStore {
  JsonObject? value = {'theme': 'light'};

  @override
  Future<JsonObject?> load() async => value;

  @override
  Future<void> save(JsonObject data) async => value = data;
}

class _ConnectedWifiService extends DefaultWifiService {
  @override
  bool get isConnected => true;

  @override
  String get ip => '192.168.4.1';

  @override
  int get port => 80;
}

void _expectContrast(Color foreground, Color background) {
  final foregroundLightness = foreground.computeLuminance();
  final backgroundLightness = background.computeLuminance();
  expect(
    (foregroundLightness + .05) / (backgroundLightness + .05),
    anyOf(greaterThanOrEqualTo(4.5), lessThanOrEqualTo(1 / 4.5)),
  );
}

Color _textColor(WidgetTester tester, String text) {
  final paragraph = tester.renderObject<RenderParagraph>(find.text(text));
  return paragraph.text.style!.color!;
}

void main() {
  testWidgets('Settings applies and saves Dark mode on a narrow screen', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 580);
    addTearDown(tester.view.reset);
    final store = _AppearanceStore();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => BluetoothProvider()),
          ChangeNotifierProvider(create: (_) => AppearanceController(store)),
        ],
        child: Consumer<AppearanceController>(
          builder: (context, appearance, _) => MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: appearance.mode,
            home: const SettingsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Light').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark').hitTestable());
    await tester.pumpAndSettle();

    final settings = tester.element(find.byType(SettingsScreen));
    expect(Theme.of(settings).brightness, Brightness.dark);
    expect(store.value, {'theme': 'dark'});

    final palette = AppPalette.dark;
    final profileButton = find.text('View profile');
    await tester.ensureVisible(profileButton);
    _expectContrast(_textColor(tester, 'View profile'), palette.cardBackground);
    await tester.tap(profileButton);
    await tester.pumpAndSettle();

    _expectContrast(
      _textColor(tester, DeveloperProfile.name),
      palette.lightOrange,
    );
    final email = tester.widget<EditableText>(find.byType(EditableText));
    _expectContrast(email.style.color!, palette.appBackground);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Wi-Fi connection card pairs text and surface in Dark mode', (
    tester,
  ) async {
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => BluetoothProvider(wifiService: _ConnectedWifiService()),
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: const BluetoothConnectScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final connected = find.text('Connected via WiFi');
    final background = tester.widget<Container>(
      find.ancestor(of: connected, matching: find.byType(Container)).first,
    );
    final color = (background.decoration as BoxDecoration).color!;
    expect(color, AppPalette.dark.lightGreen);
    _expectContrast(_textColor(tester, 'Connected via WiFi'), color);
    _expectContrast(_textColor(tester, '192.168.4.1:80'), color);
    expect(tester.takeException(), isNull);
  });

  testWidgets('required field text and validation stay readable in Dark mode', (
    tester,
  ) async {
    final form = GlobalKey<FormState>();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: Form(
            key: form,
            child: CustomFormField(
              label: 'Port',
              isRequiredMark: true,
              initialValue: '8080',
              validator: (_) => 'Invalid port',
            ),
          ),
        ),
      ),
    );
    form.currentState!.validate();
    await tester.pumpAndSettle();

    final background = AppPalette.dark.cardBackground;
    final input = tester.widget<EditableText>(find.byType(EditableText));
    _expectContrast(input.style.color!, background);
    _expectContrast(_textColor(tester, 'Invalid port'), background);
  });
}
