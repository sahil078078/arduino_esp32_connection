import 'package:arduino_control_app/src/screens/esp32_browser_screen.dart';
import 'package:arduino_control_app/src/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('browser controls fit a narrow display with a cutout', (
    tester,
  ) async {
    const cutoutPadding = FakeViewPadding(
      left: 24,
      top: 48,
      right: 12,
      bottom: 28,
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    tester.view.padding = cutoutPadding;
    tester.view.viewPadding = cutoutPadding;
    addTearDown(tester.view.reset);

    final requests = <Uri>[];
    await http.runWithClient(
      () async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.4)),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => Esp32BrowserScreen.open(
                    context,
                    ip: '192.168.4.1',
                    port: 80,
                  ),
                  child: const Text('Browser'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Browser'));
        await tester.pumpAndSettle();

        final title = find.text('ESP32 Browser');
        expect(tester.getTopLeft(title).dy, greaterThanOrEqualTo(48));
        final address = tester.getRect(find.byType(TextFormField));
        expect(address.left, greaterThanOrEqualTo(24));
        expect(address.right, lessThanOrEqualTo(308));
        expect(find.text('Open page').hitTestable(), findsOneWidget);
        expect(find.text('Refresh').hitTestable(), findsOneWidget);

        await tester.tap(find.text('Ping'));
        await tester.pumpAndSettle();
        expect(requests.map((uri) => uri.path), ['/', '/ping']);
        await tester.scrollUntilVisible(
          find.text('HTTP 200'),
          100,
          scrollable: find
              .descendant(
                of: find.byType(ListView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(find.text('HTTP 200'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
      () => MockClient((request) async {
        requests.add(request.url);
        return http.Response('OK', 200);
      }),
    );
  });
}
