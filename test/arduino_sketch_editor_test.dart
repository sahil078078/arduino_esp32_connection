import 'package:arduino_control_app/src/theme/app_colors.dart';
import 'package:arduino_control_app/src/theme/app_theme.dart';
import 'package:arduino_control_app/src/widgets/arduino_sketch_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('quick keys and mobile input pair symbols and indent blocks', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 600);
    addTearDown(tester.view.reset);
    final source = ArduinoCodeController();
    final focus = FocusNode();
    addTearDown(source.dispose);
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: ArduinoSketchEditor(
            controller: source,
            focusNode: focus,
            readOnly: false,
          ),
        ),
      ),
    );

    final editor = find.byKey(const ValueKey('arduino-sketch-source'));
    final keys = find.byKey(const ValueKey('arduino-editor-keys'));
    expect(tester.widget(keys), isA<Wrap>());
    final compactHeight = tester.getSize(editor).height;
    expect(find.byTooltip('Insert vertical bar'), findsNothing);
    await tester.tap(find.byTooltip('More shortcuts'));
    await tester.pump();
    expect(tester.getSize(editor).height, lessThan(compactHeight));
    expect(
      tester.getTopLeft(find.byTooltip('Insert vertical bar')).dy,
      greaterThan(tester.getTopLeft(find.byTooltip('Indent')).dy),
    );
    await tester.tap(find.byTooltip('Fewer shortcuts'));
    await tester.pump();
    expect(tester.getSize(editor).height, compactHeight);
    await tester.showKeyboard(editor);
    tester.view.viewInsets = const FakeViewPadding(bottom: 330);
    await tester.pump();
    expect(tester.getSize(editor).height, greaterThan(150));
    final decorator = tester.widget<InputDecorator>(
      find.byType(InputDecorator),
    );
    expect(decorator.isFocused, isTrue);
    expect(decorator.decoration.focusedBorder, InputBorder.none);
    final editable = tester.widget<EditableText>(find.byType(EditableText));
    expect(editable.cursorColor, AppPalette.light.primaryText);
    await tester.tap(find.byTooltip('Insert braces'));
    await tester.pump();
    expect(source.text, '{}');
    expect(source.selection.extentOffset, 1);

    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '{\n}',
        selection: TextSelection.collapsed(offset: 2),
      ),
    );
    await tester.pump();
    expect(source.text, '{\n  \n}');
    expect(source.selection.extentOffset, 4);
    expect(find.text('Ln 2, Col 3'), findsOneWidget);

    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '{\n  (\n}',
        selection: TextSelection.collapsed(offset: 5),
      ),
    );
    await tester.pump();
    expect(source.text, '{\n  ()\n}');
    expect(source.selection.extentOffset, 5);

    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '{\n  )\n}',
        selection: TextSelection.collapsed(offset: 4),
      ),
    );
    await tester.pump();
    expect(source.text, '{\n  \n}');

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(source.text, '{\n    \n}');

    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('paste keeps code intact and quick keys wrap a selection', (
    tester,
  ) async {
    final source = ArduinoCodeController();
    final focus = FocusNode();
    addTearDown(source.dispose);
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ArduinoSketchEditor(
            controller: source,
            focusNode: focus,
            readOnly: false,
          ),
        ),
      ),
    );

    const code = 'Serial.println("Hello");\n';
    final editor = find.byKey(const ValueKey('arduino-sketch-source'));
    await tester.enterText(editor, code);
    await tester.pump(const Duration(milliseconds: 600));
    expect(source.text, code);

    source.selection = const TextSelection(baseOffset: 16, extentOffset: 21);
    await tester.tap(find.byTooltip('Insert brackets'));
    await tester.pump(const Duration(milliseconds: 600));
    expect(source.text, 'Serial.println("[Hello]");\n');
    expect(source.selection.textInside(source.text), 'Hello');

    await tester.tap(find.byTooltip('Undo'));
    await tester.pump();
    expect(source.text, code);
    await tester.tap(find.byTooltip('Redo'));
    await tester.pump();
    expect(source.text, 'Serial.println("[Hello]");\n');

    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
