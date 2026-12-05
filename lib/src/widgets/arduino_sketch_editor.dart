import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../commons/btn/custom_btn.dart';
import '../commons/custom_drop_down_btn.dart';
import '../theme/app_colors.dart';

class ArduinoCodeController extends TextEditingController {
  static final _tokens = RegExp(
    r'''(?<comment>//[^\n]*|/\*[\s\S]*?(?:\*/|(?![\s\S])))|(?<string>"(?:\\[^\n]|[^"\\\n])*"?|'(?:\\[^\n]|[^'\\\n])*'?)|(?<directive>^[ \t]*#[^\n]*)|(?<keyword>\b(?:void|int|short|bool|char|float|double|long|const|constexpr|static|volatile|signed|unsigned|auto|class|struct|namespace|using|enum|if|else|for|while|do|switch|case|default|break|continue|return|true|false|nullptr|new|delete)\b)|(?<number>\b(?:0[xX][0-9A-Fa-f]+|0[bB][01]+|\d+(?:\.\d+)?)(?:[uUlLfF]+)?\b)|(?<arduino>\b(?:setup|loop|pinMode|digitalWrite|digitalRead|analogRead|analogWrite|delay|millis|micros|Serial|String|byte|HIGH|LOW|INPUT|OUTPUT|INPUT_PULLUP|LED_BUILTIN)\b)''',
    multiLine: true,
  );

  static const _colors = {
    'comment': Color(0xFF98A9BE),
    'string': Color(0xFFABD69C),
    'directive': Color(0xFF89C9F1),
    'keyword': Color(0xFFC7ADFC),
    'number': Color(0xFFFFBB7C),
    'arduino': Color(0xFF7BDEC9),
  };

  static const _lightColors = {
    'comment': Color(0xFF566478),
    'string': Color(0xFF276939),
    'directive': Color(0xFF145F81),
    'keyword': Color(0xFF6536A8),
    'number': Color(0xFF9A4515),
    'arduino': Color(0xFF0A635B),
  };

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (withComposing &&
        value.isComposingRangeValid &&
        !value.composing.isCollapsed) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }

    final colors = Theme.of(context).brightness == Brightness.dark
        ? _colors
        : _lightColors;
    final spans = <TextSpan>[];
    var start = 0;
    for (final match in _tokens.allMatches(text)) {
      if (match.start > start) {
        spans.add(TextSpan(text: text.substring(start, match.start)));
      }
      final group = colors.keys.firstWhere(
        (name) => match.namedGroup(name) != null,
      );
      spans.add(
        TextSpan(
          text: match.group(0),
          style: TextStyle(color: colors[group]),
        ),
      );
      start = match.end;
    }
    if (start < text.length) spans.add(TextSpan(text: text.substring(start)));
    return TextSpan(style: style, children: spans);
  }
}

class _ArduinoCodeInputFormatter extends TextInputFormatter {
  static const _pairs = {'{': '}', '(': ')', '[': ']', '"': '"', "'": "'"};
  static const _indent = '  ';
  static final _leadingWhitespace = RegExp(r'^[ \t]*');
  bool restoringHistory = false;

  static int lineStart(String text, int offset) =>
      offset == 0 ? 0 : text.lastIndexOf('\n', offset - 1) + 1;

  static String indentation(String text, int offset) => _leadingWhitespace
      .stringMatch(text.substring(lineStart(text, offset), offset))!;

  static bool _isEscaped(String text, int offset) {
    var index = offset;
    while (index > 0 && text[index - 1] == '\\') {
      index--;
    }
    return (offset - index).isOdd;
  }

  static bool _inLiteralOrComment(String text, int offset) {
    for (final token in ArduinoCodeController._tokens.allMatches(text)) {
      if (token.start >= offset) break;
      if (token.end < offset) continue;
      final comment = token.namedGroup('comment');
      if (comment != null) {
        return offset < token.end ||
            comment.startsWith('//') ||
            !comment.endsWith('*/');
      }
      final literal = token.namedGroup('string');
      if (literal == null) continue;
      final closed =
          literal.length > 1 &&
          literal.endsWith(literal[0]) &&
          !_isEscaped(text, token.end - 1);
      return offset < token.end || !closed;
    }
    return false;
  }

  static TextSelection selectionOf(TextEditingValue value) =>
      value.selection.isValid
      ? value.selection
      : TextSelection.collapsed(offset: value.text.length);

  static TextEditingValue replace(
    TextEditingValue value,
    String text, {
    int? caret,
    int selectedLength = 0,
  }) {
    final selection = selectionOf(value);
    final offset = selection.start + (caret ?? text.length);
    return TextEditingValue(
      text: value.text.replaceRange(selection.start, selection.end, text),
      selection: TextSelection(
        baseOffset: offset,
        extentOffset: offset + selectedLength,
      ),
    );
  }

  static TextEditingValue insert(TextEditingValue value, String key) {
    final text = value.text;
    final selection = selectionOf(value);
    final start = selection.start;
    final next = start < text.length ? text[start] : '';
    if (key == '\t') return indent(value);
    if (key == '\n') return _newline(value);

    if (selection.isCollapsed &&
        next == key &&
        _pairs.containsValue(key) &&
        (_pairs[key] != key || !_isEscaped(text, start))) {
      return value.copyWith(
        selection: TextSelection.collapsed(offset: start + 1),
        composing: TextRange.empty,
      );
    }
    final closing = _pairs[key];
    if (closing == null ||
        (selection.isCollapsed && _inLiteralOrComment(text, start)) ||
        (closing == key && _isEscaped(text, start))) {
      return replace(value, key);
    }

    final selected = text.substring(start, selection.end);
    return replace(
      value,
      '$key$selected$closing',
      caret: 1,
      selectedLength: selected.length,
    );
  }

  static TextEditingValue _newline(TextEditingValue value) {
    final text = value.text;
    final selection = selectionOf(value);
    final start = selection.start;
    final end = selection.end;
    final leading = indentation(text, start);
    final before = text.substring(lineStart(text, start), start).trimRight();
    final opener = before.isEmpty ? '' : before[before.length - 1];
    final closer = _pairs[opener];
    if (closer == null ||
        closer == opener ||
        _inLiteralOrComment(text, start)) {
      return replace(value, '\n$leading');
    }

    final inner = '\n$leading$_indent';
    if (end < text.length && text[end] == closer) {
      return replace(value, '$inner\n$leading', caret: inner.length);
    }
    return replace(value, inner);
  }

  static TextEditingValue indent(
    TextEditingValue value, {
    bool decrease = false,
  }) {
    final selection = selectionOf(value);
    if (selection.isCollapsed && !decrease) return replace(value, _indent);

    final text = value.text;
    final start = lineStart(text, selection.start);
    final last = selection.isCollapsed ? selection.end : selection.end - 1;
    final newline = text.indexOf('\n', last);
    final end = newline == -1 ? text.length : newline;
    final lines = text.substring(start, end).split('\n');
    final edited = <String>[];
    var lineOffset = start;
    var baseDelta = 0;
    var extentDelta = 0;
    for (final line in lines) {
      final remove = line.startsWith('\t')
          ? 1
          : math.min(
              _indent.length,
              _leadingWhitespace.stringMatch(line)!.length,
            );
      edited.add(decrease ? line.substring(remove) : '$_indent$line');
      int adjustment(int offset) {
        if (offset < lineOffset) return 0;
        return decrease
            ? -math.min(remove, offset - lineOffset)
            : _indent.length;
      }

      baseDelta += adjustment(selection.baseOffset);
      extentDelta += adjustment(selection.extentOffset);
      lineOffset += line.length + 1;
    }
    return TextEditingValue(
      text: text.replaceRange(start, end, edited.join('\n')),
      selection: TextSelection(
        baseOffset: selection.baseOffset + baseDelta,
        extentOffset: selection.extentOffset + extentDelta,
      ),
    );
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (restoringHistory ||
        !newValue.composing.isCollapsed ||
        !oldValue.selection.isValid ||
        !newValue.selection.isValid ||
        !newValue.selection.isCollapsed) {
      return newValue;
    }

    final selection = oldValue.selection;
    final start = selection.start;
    final before = oldValue.text;
    final after = newValue.text;
    final caret = newValue.selection.extentOffset;
    // Multi-character updates can be pasted or produced by an IME.
    if (caret == start + 1 &&
        after.length == before.length - (selection.end - start) + 1) {
      final key = after[start];
      if ((key == '\n' ||
              key == '\t' ||
              _pairs.containsKey(key) ||
              _pairs.containsValue(key)) &&
          before.replaceRange(start, selection.end, key) == after) {
        return insert(oldValue, key);
      }
    }

    if (selection.isCollapsed &&
        start > 0 &&
        start < before.length &&
        caret == start - 1 &&
        _pairs[before[start - 1]] == before[start] &&
        before.replaceRange(start - 1, start, '') == after) {
      return TextEditingValue(
        text: before.replaceRange(start - 1, start + 1, ''),
        selection: newValue.selection,
      );
    }
    return newValue;
  }
}

enum _ArduinoSnippet {
  include('Include library', '#include <Library.h>', 'Library.h'),
  configurePin('Configure pin', 'pinMode(LED_BUILTIN, OUTPUT);', 'LED_BUILTIN'),
  writePin(
    'Set digital pin',
    'digitalWrite(LED_BUILTIN, HIGH);',
    'LED_BUILTIN',
  ),
  print('Serial print', 'Serial.println("message");', 'message'),
  conditional('If block', 'if (condition) {\n  \n}', 'condition'),
  loop('For loop', 'for (int i = 0; i < count; i++) {\n  \n}', 'count'),
  function('Function', 'void functionName() {\n  \n}', 'functionName');

  const _ArduinoSnippet(this.label, this.code, this.placeholder);

  final String label;
  final String code;
  final String placeholder;
}

class ArduinoSketchEditor extends StatefulWidget {
  final ArduinoCodeController controller;
  final FocusNode focusNode;
  final bool readOnly;

  const ArduinoSketchEditor({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.readOnly,
  });

  @override
  State<ArduinoSketchEditor> createState() => _ArduinoSketchEditorState();
}

class _ArduinoSketchEditorState extends State<ArduinoSketchEditor> {
  AppPalette get _palette => AppColors.of(context);
  Color get _editorColor => _palette.cardBackground;
  Color get _toolbarColor => _palette.surfaceMuted;
  Color get _borderColor => _palette.border;
  Color get _codeColor => _palette.primaryText;
  Color get _mutedColor => _palette.secondaryText;
  static const _cursorWidth = 2.0;
  static const _codeInsetY = 8.0;
  static const _codeLeft = 10.0;
  static const _codeRight = 12.0;
  static const _keyWidth = 36.0;
  static const _keyHeight = 40.0;
  static const _primaryKeyCount = 5;

  static const _keys = [
    (label: 'Tab', value: '\t', hint: 'Indent'),
    (label: '{', value: '{', hint: 'Insert braces'),
    (label: '(', value: '(', hint: 'Insert parentheses'),
    (label: '[', value: '[', hint: 'Insert brackets'),
    (label: ';', value: ';', hint: 'Insert semicolon'),
    (label: '"', value: '"', hint: 'Insert double quotes'),
    (label: "'", value: "'", hint: 'Insert single quotes'),
    (label: '}', value: '}', hint: 'Close brace'),
    (label: ')', value: ')', hint: 'Close parenthesis'),
    (label: ']', value: ']', hint: 'Close bracket'),
    (label: '=', value: '=', hint: 'Insert equals'),
    (label: ',', value: ',', hint: 'Insert comma'),
    (label: '#', value: '#', hint: 'Insert hash'),
    (label: '<', value: '<', hint: 'Insert less-than sign'),
    (label: '>', value: '>', hint: 'Insert greater-than sign'),
    (label: '/', value: '/', hint: 'Insert slash'),
    (label: '&', value: '&', hint: 'Insert ampersand'),
    (label: '|', value: '|', hint: 'Insert vertical bar'),
  ];

  final _scroll = ScrollController();
  final _undo = UndoHistoryController();
  final _inputFormatter = _ArduinoCodeInputFormatter();
  bool _showAllKeys = false;

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _scroll.dispose();
    _undo.dispose();
    super.dispose();
  }

  void _fontsChanged() => setState(() {});

  void _edit(TextEditingValue value) {
    if (widget.readOnly) return;
    widget.focusNode.requestFocus();
    widget.controller.value = value;
  }

  void _insertKey(String key) =>
      _edit(_ArduinoCodeInputFormatter.insert(widget.controller.value, key));

  void _restoreHistory(VoidCallback restore) {
    _inputFormatter.restoringHistory = true;
    try {
      restore();
    } finally {
      _inputFormatter.restoringHistory = false;
    }
  }

  void _insertSnippet(_ArduinoSnippet? snippet) {
    if (snippet == null) return;
    final value = widget.controller.value;
    final offset = _ArduinoCodeInputFormatter.selectionOf(value).start;
    final indent = _ArduinoCodeInputFormatter.indentation(value.text, offset);
    final code = snippet.code.replaceAll('\n', '\n$indent');
    _edit(
      _ArduinoCodeInputFormatter.replace(
        value,
        code,
        caret: code.indexOf(snippet.placeholder),
        selectedLength: snippet.placeholder.length,
      ),
    );
  }

  Widget _button({
    required String hint,
    required Widget child,
    required VoidCallback? onTap,
  }) => Tooltip(
    message: hint,
    child: SizedBox(
      width: _keyWidth,
      height: _keyHeight,
      child: CustomBtn(
        bgColor: _toolbarColor,
        borderWidth: 0,
        borderColor: Colors.transparent,
        padding: EdgeInsets.zero,
        onTap: widget.readOnly ? null : onTap,
        child: child,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final keysPerRow = math.max(
        1,
        ((constraints.maxWidth - 8) / (_keyWidth + 2)).floor(),
      );
      final primaryRows = ((_primaryKeyCount + 3) / keysPerRow).ceil();
      // The snippets control uses three shortcut widths.
      final extraRows = ((_keys.length - _primaryKeyCount + 3) / keysPerRow)
          .ceil();
      final primaryHeight = primaryRows * (_keyHeight + 2) + 8;
      final expandedHeight = primaryHeight + extraRows * (_keyHeight + 2);
      return _buildEditor(
        context,
        showPosition: constraints.maxHeight >= 64,
        showShortcuts: constraints.maxHeight >= primaryHeight + 76,
        canExpandShortcuts: constraints.maxHeight >= expandedHeight + 86,
      );
    },
  );

  Widget _buildEditor(
    BuildContext context, {
    required bool showPosition,
    required bool showShortcuts,
    required bool canExpandShortcuts,
  }) {
    final codeStyle = GoogleFonts.poppins(
      color: _codeColor,
      fontSize: 13,
      height: 1.65,
      letterSpacing: 0,
    );
    final strut = StrutStyle.fromTextStyle(codeStyle, forceStrutHeight: true);
    final textScaler = MediaQuery.textScalerOf(context);
    return Container(
      decoration: BoxDecoration(
        color: _editorColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final gutterWidth = math.min(
                  textScaler.scale(35),
                  constraints.maxWidth / 4,
                );
                return Stack(
                  children: [
                    Positioned.fill(
                      top: _codeInsetY,
                      bottom: _codeInsetY,
                      child: IgnorePointer(
                        child: ValueListenableBuilder(
                          valueListenable: widget.controller,
                          builder: (context, value, child) => CustomPaint(
                            painter: _LineNumbers(
                              value: value,
                              scroll: _scroll,
                              gutterWidth: gutterWidth,
                              activeLineBackground: _toolbarColor,
                              activeLineNumber: _palette.warningAmber,
                              // RenderEditable reserves the cursor and a 1 px gap.
                              textWidth: math.max(
                                0,
                                constraints.maxWidth -
                                    gutterWidth -
                                    _codeLeft -
                                    _codeRight -
                                    _cursorWidth -
                                    1,
                              ),
                              codeStyle: codeStyle,
                              numberStyle: codeStyle.copyWith(
                                color: _mutedColor,
                                fontSize: 11,
                              ),
                              strut: strut,
                              textScaler: textScaler,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      right: _codeRight,
                      top: _codeInsetY,
                      bottom: _codeInsetY,
                      left: gutterWidth + _codeLeft,
                      child: CallbackShortcuts(
                        bindings: {
                          if (!widget.readOnly) ...{
                            const SingleActivator(LogicalKeyboardKey.tab): () =>
                                _insertKey('\t'),
                            const SingleActivator(
                              LogicalKeyboardKey.tab,
                              shift: true,
                            ): () => _edit(
                              _ArduinoCodeInputFormatter.indent(
                                widget.controller.value,
                                decrease: true,
                              ),
                            ),
                            const SingleActivator(
                              LogicalKeyboardKey.keyZ,
                              control: true,
                            ): () =>
                                _restoreHistory(_undo.undo),
                            const SingleActivator(
                              LogicalKeyboardKey.keyZ,
                              meta: true,
                            ): () =>
                                _restoreHistory(_undo.undo),
                            const SingleActivator(
                              LogicalKeyboardKey.keyZ,
                              control: true,
                              shift: true,
                            ): () =>
                                _restoreHistory(_undo.redo),
                            const SingleActivator(
                              LogicalKeyboardKey.keyZ,
                              meta: true,
                              shift: true,
                            ): () =>
                                _restoreHistory(_undo.redo),
                            const SingleActivator(
                              LogicalKeyboardKey.keyY,
                              control: true,
                            ): () =>
                                _restoreHistory(_undo.redo),
                          },
                        },
                        child: TextField(
                          key: const ValueKey('arduino-sketch-source'),
                          controller: widget.controller,
                          focusNode: widget.focusNode,
                          scrollController: _scroll,
                          undoController: _undo,
                          readOnly: widget.readOnly,
                          autocorrect: false,
                          enableSuggestions: false,
                          smartDashesType: SmartDashesType.disabled,
                          smartQuotesType: SmartQuotesType.disabled,
                          keyboardType: TextInputType.multiline,
                          textInputAction: TextInputAction.newline,
                          textDirection: TextDirection.ltr,
                          inputFormatters: [_inputFormatter],
                          expands: true,
                          maxLines: null,
                          textAlignVertical: TextAlignVertical.top,
                          style: codeStyle,
                          strutStyle: strut,
                          cursorColor: _codeColor,
                          cursorWidth: _cursorWidth,
                          cursorRadius: const Radius.circular(1),
                          decoration: InputDecoration(
                            isCollapsed: true,
                            hintText: 'Write Arduino code',
                            hintStyle: codeStyle.copyWith(color: _mutedColor),
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          if (showPosition) _buildPosition(),
          if (showShortcuts) _buildKeyStrip(canExpand: canExpandShortcuts),
        ],
      ),
    );
  }

  Widget _buildPosition() => Container(
    alignment: Alignment.centerRight,
    padding: const EdgeInsets.fromLTRB(8, 3, 12, 3),
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: _borderColor)),
    ),
    child: ValueListenableBuilder(
      valueListenable: widget.controller,
      builder: (context, value, child) {
        final offset = _ArduinoCodeInputFormatter.selectionOf(
          value,
        ).extentOffset;
        final line =
            '\n'.allMatches(value.text.substring(0, offset)).length + 1;
        final column =
            offset -
            _ArduinoCodeInputFormatter.lineStart(value.text, offset) +
            1;
        return Text(
          'Ln $line, Col $column',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textScaler: MediaQuery.textScalerOf(
            context,
          ).clamp(maxScaleFactor: 1.2),
          style: GoogleFonts.poppins(color: _mutedColor, fontSize: 10),
        );
      },
    ),
  );

  Widget _quickKey(({String label, String value, String hint}) key) => _button(
    hint: key.hint,
    onTap: () => _insertKey(key.value),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        key.label,
        maxLines: 1,
        style: GoogleFonts.poppins(
          color: _codeColor,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );

  Widget _buildKeyStrip({required bool canExpand}) => TextFieldTapRegion(
    child: Container(
      decoration: BoxDecoration(
        color: _toolbarColor,
        border: Border(top: BorderSide(color: _borderColor)),
      ),
      padding: const EdgeInsets.fromLTRB(4, 3, 4, 4),
      child: ValueListenableBuilder(
        valueListenable: _undo,
        builder: (_, history, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              key: const ValueKey('arduino-editor-keys'),
              spacing: 2,
              runSpacing: 2,
              children: [
                for (final key in _keys.take(_primaryKeyCount)) _quickKey(key),
                _button(
                  hint: 'Undo',
                  onTap: history.canUndo
                      ? () => _restoreHistory(_undo.undo)
                      : null,
                  child: const Icon(Icons.undo_rounded, size: 18),
                ),
                _button(
                  hint: 'Redo',
                  onTap: history.canRedo
                      ? () => _restoreHistory(_undo.redo)
                      : null,
                  child: const Icon(Icons.redo_rounded, size: 18),
                ),
                if (canExpand)
                  _button(
                    hint: _showAllKeys ? 'Fewer shortcuts' : 'More shortcuts',
                    onTap: () => setState(() => _showAllKeys = !_showAllKeys),
                    child: Icon(
                      _showAllKeys ? Icons.expand_more : Icons.more_horiz,
                      size: 20,
                    ),
                  ),
              ],
            ),
            if (canExpand && _showAllKeys) ...[
              Divider(color: _borderColor, height: 3),
              Wrap(
                spacing: 2,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final key in _keys.skip(_primaryKeyCount))
                    _quickKey(key),
                  _buildSnippets(),
                ],
              ),
            ],
          ],
        ),
      ),
    ),
  );

  Widget _buildSnippets() => CustomDropdownBtn<_ArduinoSnippet>(
    hint: Text(
      'Snippets',
      style: GoogleFonts.poppins(color: _codeColor, fontSize: 11),
    ),
    btnHeight: 42,
    btnWidth: 112,
    isExpanded: true,
    icon: Icon(Icons.expand_more_rounded, color: _codeColor, size: 16),
    btnDecoration: BoxDecoration(
      color: _toolbarColor,
      borderRadius: BorderRadius.circular(6),
    ),
    items: [
      for (final snippet in _ArduinoSnippet.values)
        DropdownMenuItem(
          value: snippet,
          child: Text(
            snippet.label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(fontSize: 11),
          ),
        ),
    ],
    onChanged: widget.readOnly ? null : _insertSnippet,
  );
}

class _LineNumbers extends CustomPainter {
  _LineNumbers({
    required this.value,
    required this.scroll,
    required this.gutterWidth,
    required this.activeLineBackground,
    required this.activeLineNumber,
    required this.textWidth,
    required this.codeStyle,
    required this.numberStyle,
    required this.strut,
    required this.textScaler,
  }) : super(repaint: scroll);

  final TextEditingValue value;
  final ScrollController scroll;
  final double gutterWidth;
  final Color activeLineBackground;
  final Color activeLineNumber;
  final double textWidth;
  final TextStyle codeStyle;
  final TextStyle numberStyle;
  final StrutStyle strut;
  final TextScaler textScaler;
  late final List<double> _lineTops;
  late final double _lineHeight;
  late final double _textHeight;
  bool _hasLayout = false;

  void _layout() {
    if (_hasLayout) return;
    final code = TextPainter(
      text: TextSpan(text: value.text, style: codeStyle),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      strutStyle: strut,
    )..layout(minWidth: textWidth, maxWidth: textWidth);
    final first = code
        .getOffsetForCaret(const TextPosition(offset: 0), Rect.zero)
        .dy;
    _lineTops = [
      0,
      for (final match in '\n'.allMatches(value.text))
        code.getOffsetForCaret(TextPosition(offset: match.end), Rect.zero).dy -
            first,
    ];
    _lineHeight = code.preferredLineHeight;
    _textHeight = code.height;
    code.dispose();
    _hasLayout = true;
  }

  @override
  void paint(Canvas canvas, Size size) {
    _layout();
    final offset = scroll.hasClients ? scroll.offset : 0.0;
    final selectionOffset = value.selection.isValid
        ? value.selection.extentOffset
        : 0;
    final activeLine = '\n'
        .allMatches(value.text.substring(0, selectionOffset))
        .length;
    final number = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      maxLines: 1,
    );
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final activeTop = _lineTops[activeLine];
    final activeBottom = activeLine + 1 < _lineTops.length
        ? _lineTops[activeLine + 1]
        : math.max(_textHeight, activeTop + _lineHeight);
    canvas.drawRect(
      Rect.fromLTRB(0, activeTop - offset, size.width, activeBottom - offset),
      Paint()..color = activeLineBackground,
    );
    canvas.drawLine(
      Offset(gutterWidth - 0.5, 0),
      Offset(gutterWidth - 0.5, size.height),
      Paint()..color = numberStyle.color!.withAlpha(80),
    );
    for (var index = 0; index < _lineTops.length; index++) {
      final top = _lineTops[index] - offset;
      if (top + _lineHeight < 0) continue;
      if (top > size.height) break;
      number.text = TextSpan(
        text: '${index + 1}',
        style: index == activeLine
            ? numberStyle.copyWith(color: activeLineNumber)
            : numberStyle,
      );
      number.layout();
      number.paint(
        canvas,
        Offset(
          gutterWidth - number.width - 7,
          top + (_lineHeight - number.height) / 2,
        ),
      );
    }
    canvas.restore();
    number.dispose();
  }

  @override
  bool shouldRepaint(_LineNumbers oldDelegate) => true;
}
