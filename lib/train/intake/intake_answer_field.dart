import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/widgets/choices.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// [typed] as `IntakeAnswer.fromJson` will read it back: no control or
/// format characters but the newline, trimmed, and cut to
/// [IntakeQuestion.maxText] UTF-16 units without splitting a pair.
String intakeText(String typed) {
  String t = typed
      .replaceAll('\r\n', '\n')
      .replaceAllMapped(
        RegExp(r'[\p{Cc}\p{Cf}]', unicode: true),
        (Match m) => switch (m[0]) {
          '\n' => '\n',
          '\t' || '\r' => ' ',
          _ => '',
        },
      )
      .trim();
  if (t.length > IntakeQuestion.maxText) {
    int end = IntakeQuestion.maxText;
    final int unit = t.codeUnitAt(end - 1);
    if (unit >= 0xD800 && unit <= 0xDBFF) end--;
    t = t.substring(0, end).trim();
  }
  return t;
}

/// [a] in words, as the answers list shows it.
String intakeAnswerWords(IntakeQuestion q, IntakeAnswer a) {
  if (a.text case final String t) return t;
  if (a.choices case final List<String> c) return c.join(', ');
  if (a.yes case final bool y) {
    return y ? IntakeAnswerField.yes : IntakeAnswerField.no;
  }
  if (a.number case final num n) {
    final String v = n == n.roundToDouble() ? '${n.round()}' : '$n';
    if (q.kind == IntakeKind.scale) return '$v of ${q.high}';
    return q.unit == null ? v : '$v ${q.unit}';
  }
  return '';
}

/// The control for one intake question, of any [IntakeKind]. Reports each
/// change as the new answer, or null once it is cleared; the caller decides
/// when to save.
class IntakeAnswerField extends StatefulWidget {
  const IntakeAnswerField({
    super.key,
    required this.question,
    required this.answer,
    required this.onChanged,
  });

  final IntakeQuestion question;
  final IntakeAnswer? answer;
  final ValueChanged<IntakeAnswer?> onChanged;

  static const String yes = 'Yes';
  static const String no = 'No';
  static const String textHint = 'Say it in your own words';
  static String numberError(IntakeQuestion q) =>
      'A number from ${q.low} to ${q.high}';

  /// Choices that mean "none of the others".
  static const Set<String> noneChoices = <String>{kitNone, 'Nowhere'};

  @override
  State<IntakeAnswerField> createState() => _IntakeAnswerFieldState();
}

class _IntakeAnswerFieldState extends State<IntakeAnswerField> {
  TextEditingController? _text;

  IntakeQuestion get _q => widget.question;

  @override
  void initState() {
    super.initState();
    if (_q.kind == IntakeKind.text || _q.kind == IntakeKind.number) {
      _text = TextEditingController(text: _initialText());
    }
  }

  @override
  void didUpdateWidget(IntakeAnswerField old) {
    super.didUpdateWidget(old);
    // A skip or an edit elsewhere clears or replaces what is in the box.
    final TextEditingController? text = _text;
    if (text != null && widget.answer != old.answer) {
      final String now = _initialText();
      if (_parsed(text.text) != _parsed(now)) {
        text.text = now;
      }
    }
  }

  // Compares by meaning so a re-render never moves the caret.
  Object? _parsed(String s) =>
      _q.kind == IntakeKind.number ? _number(s) : s.trim();

  String _initialText() {
    final IntakeAnswer? a = widget.answer;
    if (a == null || a.skipped) return '';
    if (_q.kind == IntakeKind.number) {
      final num? n = a.number;
      if (n == null) return '';
      return n == n.roundToDouble() ? '${n.round()}' : '$n';
    }
    return a.text ?? '';
  }

  @override
  void dispose() {
    _text?.dispose();
    super.dispose();
  }

  num? _number(String s) {
    final num? n = num.tryParse(s.trim().replaceAll(',', '.'));
    if (n == null || !n.isFinite) return null;
    return n;
  }

  bool _inRange(num n) => n >= _q.low! && n <= _q.high!;

  void _send({String? text, List<String>? choices, num? number, bool? yes}) =>
      widget.onChanged(
        IntakeAnswer(
          at: clock.now(),
          text: text,
          choices: choices,
          number: number,
          yes: yes,
        ),
      );

  List<String> get _chosen => widget.answer?.skipped == false
      ? widget.answer?.choices ?? const <String>[]
      : const <String>[];

  @override
  Widget build(BuildContext context) => switch (_q.kind) {
    IntakeKind.choice => ChoiceRows<String>(
      choices: <Choice<String>>[
        for (final String c in _q.choices) Choice<String>(c, c),
      ],
      selected: _chosen.firstOrNull,
      onChanged: (String c) => _chosen.firstOrNull == c
          ? widget.onChanged(null)
          : _send(choices: <String>[c]),
    ),
    IntakeKind.multi => ChoiceChecks<String>(
      choices: <Choice<String>>[
        for (final String c in _q.choices) Choice<String>(c, c),
      ],
      selected: _chosen.toSet(),
      onToggle: _toggle,
    ),
    IntakeKind.yesNo => ChoiceBar<bool>(
      choices: const <Choice<bool>>[
        Choice<bool>(true, IntakeAnswerField.yes),
        Choice<bool>(false, IntakeAnswerField.no),
      ],
      selected: widget.answer?.skipped == false ? widget.answer?.yes : null,
      onChanged: (bool y) =>
          widget.answer?.yes == y ? widget.onChanged(null) : _send(yes: y),
    ),
    IntakeKind.scale => _ScaleTiles(
      question: _q,
      value: widget.answer?.skipped == false
          ? widget.answer?.number?.round()
          : null,
      onChanged: (int? v) =>
          v == null ? widget.onChanged(null) : _send(number: v),
    ),
    IntakeKind.number => _numberField(context),
    IntakeKind.text => _textField(context),
  };

  void _toggle(String c) {
    final List<String> now = <String>[..._chosen];
    if (now.contains(c)) {
      now.remove(c);
    } else if (IntakeAnswerField.noneChoices.contains(c)) {
      now
        ..clear()
        ..add(c);
    } else {
      now
        ..removeWhere(IntakeAnswerField.noneChoices.contains)
        ..add(c);
    }
    // Kept in the bank's order, as read back.
    final List<String> ordered = <String>[
      for (final String x in _q.choices)
        if (now.contains(x)) x,
    ];
    ordered.isEmpty ? widget.onChanged(null) : _send(choices: ordered);
  }

  Widget _numberField(BuildContext context) {
    final String typed = _text!.text.trim();
    final num? n = _number(typed);
    final bool bad = typed.isNotEmpty && (n == null || !_inRange(n));
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 240),
        child: TextField(
          controller: _text,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.done,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
            LengthLimitingTextInputFormatter(6),
          ],
          style: DialType.of(context).monoL,
          decoration: _box(context).copyWith(
            hintText: '${_q.low}–${_q.high}',
            // Always shown, unlike suffixText, which hides in an empty box.
            suffixIcon: _q.unit == null
                ? null
                : Padding(
                    padding: const EdgeInsetsDirectional.only(end: 16),
                    child: Text(
                      _q.unit!,
                      style: Theme.of(context).textTheme.bodyLarge!.copyWith(
                        color: DialColors.of(context).muted,
                      ),
                    ),
                  ),
            suffixIconConstraints: const BoxConstraints(),
            errorText: bad ? IntakeAnswerField.numberError(_q) : null,
            errorMaxLines: 2,
          ),
          onChanged: (String s) {
            setState(() {});
            final num? v = _number(s);
            if (s.trim().isEmpty) {
              widget.onChanged(null);
            } else if (v != null && _inRange(v)) {
              _send(number: v);
            }
          },
        ),
      ),
    );
  }

  Widget _textField(BuildContext context) {
    final bool long = intakeLongAnswers.contains(_q.id);
    return TextField(
      controller: _text,
      minLines: long ? 4 : 2,
      maxLines: long ? 12 : 6,
      maxLength: IntakeQuestion.maxText,
      keyboardType: TextInputType.multiline,
      textCapitalization: TextCapitalization.sentences,
      buildCounter:
          (
            BuildContext context, {
            required int currentLength,
            required bool isFocused,
            required int? maxLength,
          }) => currentLength > IntakeQuestion.maxText - 150
          ? Text('$currentLength / $maxLength')
          : null,
      decoration: _box(
        context,
      ).copyWith(hintText: IntakeAnswerField.textHint, semanticCounterText: ''),
      onChanged: (String s) {
        final String clean = intakeText(s);
        clean.isEmpty ? widget.onChanged(null) : _send(text: clean);
      },
    );
  }

  // A box, not the theme's pill: answers run to several lines.
  InputDecoration _box(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: skinRadius(context, DialRadius.tile),
      borderSide: BorderSide(color: c, width: w),
    );
    return InputDecoration(
      floatingLabelBehavior: FloatingLabelBehavior.never,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: border(colors.line),
      enabledBorder: border(theme.colorScheme.outline),
      focusedBorder: border(theme.colorScheme.onSurface, 2),
      errorBorder: border(theme.colorScheme.error),
      focusedErrorBorder: border(theme.colorScheme.error, 2),
    );
  }
}

/// A scale's values as tiles, in one row up to six and two rows past that,
/// with the words for each end beneath.
class _ScaleTiles extends StatelessWidget {
  const _ScaleTiles({
    required this.question,
    required this.value,
    required this.onChanged,
  });

  final IntakeQuestion question;
  final int? value;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final int low = question.low!;
    final int high = question.high!;
    final List<int> values = <int>[for (int v = low; v <= high; v++) v];
    final int perRow = values.length <= 6
        ? values.length
        : (values.length / 2).ceil();
    final List<List<int>> rows = <List<int>>[
      for (int i = 0; i < values.length; i += perRow)
        values.sublist(i, (i + perRow).clamp(0, values.length)),
    ];
    final BorderRadius radius = skinRadius(context, DialRadius.tile);

    Widget tile(int v) {
      final bool on = v == value;
      return Semantics(
        button: true,
        selected: on,
        inMutuallyExclusiveGroup: true,
        label: '$v of $high',
        excludeSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: radius,
              color: on ? scheme.primary : null,
              border: Border.all(color: on ? scheme.primary : scheme.outline),
            ),
            child: InkWell(
              borderRadius: radius,
              onTap: () => onChanged(on ? null : v),
              child: SizedBox(
                height: 48,
                child: Center(
                  child: Text(
                    '$v',
                    style: type.monoM.copyWith(
                      color: on ? scheme.onPrimary : scheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final TextStyle ends = theme.textTheme.bodySmall!.copyWith(
      color: colors.muted,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int r = 0; r < rows.length; r++) ...<Widget>[
          if (r > 0) const SizedBox(height: 6),
          Row(
            children: <Widget>[
              for (int i = 0; i < perRow; i++) ...<Widget>[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: i < rows[r].length
                      ? tile(rows[r][i])
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ],
        if (question.lowWord != null || question.highWord != null)
          Padding(
            padding: const EdgeInsets.only(top: DialSpace.xs),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Text('$low  ${question.lowWord ?? ''}', style: ends),
                ),
                const SizedBox(width: DialSpace.s),
                Expanded(
                  child: Text(
                    '${question.highWord ?? ''}  $high',
                    style: ends,
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
