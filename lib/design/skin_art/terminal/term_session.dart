import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skin_art/terminal/term_box.dart';
import 'package:tracker/design/skin_art/terminal/terminal_palette.dart';
import 'package:tracker/design/tokens.dart';

// A conversation drawn as a terminal session, for screens that draw
// themselves so under Terminal (skinSquare(context), with TermAnsi for the
// colours): what the person typed as a prompt line, what came back as plain
// output with its Markdown set as a terminal sets it, what was done as
// status lines, and a spinner while it works. Every line is one size.

/// The session's one face and size, regular, in the text colour.
TextStyle termSessionStyle(BuildContext context) => DialTypeScale.body.copyWith(
  fontWeight: FontWeight.w400,
  color: Theme.of(context).colorScheme.onSurface,
);

/// The colours a session reaches for: the terminal's own where the theme
/// has them, the scheme's otherwise, so a widget here never fails off
/// Terminal.
class TermColors {
  TermColors.of(BuildContext context)
    : _ansi = TermAnsi.of(context),
      _scheme = Theme.of(context).colorScheme;

  final TermAnsi? _ansi;
  final ColorScheme _scheme;

  Color get text => _scheme.onSurface;
  Color get prompt => _ansi?.prompt ?? _scheme.primary;
  Color get typed => _ansi?.brightWhite ?? _scheme.onSurface;
  Color get dim => _ansi?.secondary ?? _scheme.onSurfaceVariant;
  Color get ok => _ansi?.green ?? _scheme.primary;
  Color get warn => _ansi?.warning ?? _scheme.tertiary;
  Color get fail => _ansi?.error ?? _scheme.error;
  Color get info => _ansi?.link ?? _scheme.secondary;
  Color get link => _ansi?.link ?? _scheme.secondary;
  Color get star => _ansi?.brightYellow ?? _scheme.tertiary;
  Color get coach => _ansi?.highlight ?? _scheme.secondary;
  Color get bold => _ansi?.bold ?? _scheme.onSurface;
  Color get code => _ansi?.white ?? _scheme.onSurface;
  Color get codeGround => _ansi?.black ?? _scheme.surfaceContainerHigh;
  Color get ground => _scheme.surface;
  Color get onInverse => _scheme.onPrimary;
  Color get added => _ansi?.green ?? _scheme.primary;
  Color get removed => _ansi?.red ?? _scheme.error;
}

/// What a status line reports, as a boot log tags its lines.
enum TermTag {
  ok(' ok '),
  warn('warn'),
  fail('fail'),
  info('info'),
  star(' ** '),
  off(' -- ');

  const TermTag(this.word);

  final String word;

  Color color(TermColors c) => switch (this) {
    TermTag.ok => c.ok,
    TermTag.warn => c.warn,
    TermTag.fail => c.fail,
    TermTag.info => c.info,
    TermTag.star => c.star,
    TermTag.off => c.dim,
  };
}

/// Whether the text is large enough that a hanging indent would starve the
/// line: past it, a wrapped line goes back to the first column, as a
/// terminal's does.
bool termNarrow(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.3;

/// What the person typed: the time, dim, then the prompt and their words,
/// wrapping to the first column as a terminal wraps a long command.
class TermPromptLine extends StatelessWidget {
  const TermPromptLine({
    super.key,
    required this.time,
    required this.text,
    this.note,
  });

  final String time;
  final String text;

  /// Said after the words in red: "not sent".
  final String? note;

  @override
  Widget build(BuildContext context) {
    final TermColors c = TermColors.of(context);
    final TextStyle base = termSessionStyle(context);
    return SelectableText.rich(
      TextSpan(
        style: base.copyWith(color: c.typed),
        children: <InlineSpan>[
          TextSpan(
            text: '$time ',
            style: TextStyle(color: c.dim, fontFeatures: termLiteral),
            semanticsLabel: 'You, $time: ',
          ),
          TextSpan(
            text: r'$ ',
            style: TextStyle(color: c.prompt, fontWeight: FontWeight.w700),
            semanticsLabel: '',
          ),
          TextSpan(text: text),
          if (note case final String n)
            TextSpan(
              text: '  [$n]',
              style: TextStyle(color: c.fail, fontFeatures: termLiteral),
            ),
        ],
      ),
    );
  }
}

/// A dim line before output, as a log heads an entry: the time, who, and
/// whatever else the entry carries. [who] is set in [whoColor].
class TermHeader extends StatelessWidget {
  const TermHeader({
    super.key,
    required this.time,
    required this.who,
    this.whoColor,
    this.rest = const <String>[],
  });

  final String time;
  final String who;
  final Color? whoColor;
  final List<String> rest;

  @override
  Widget build(BuildContext context) {
    final TermColors c = TermColors.of(context);
    return Text.rich(
      TextSpan(
        style: termSessionStyle(context).copyWith(color: c.dim),
        children: <InlineSpan>[
          TextSpan(
            text: '$time ',
            style: const TextStyle(fontFeatures: termLiteral),
          ),
          TextSpan(
            text: who,
            style: TextStyle(
              color: whoColor ?? c.dim,
              fontWeight: FontWeight.w700,
            ),
          ),
          for (final String r in rest) TextSpan(text: ' · $r'),
        ],
      ),
    );
  }
}

/// A day's mark across the session: `── Today ─────────`.
class TermRule extends StatelessWidget {
  const TermRule(this.words, {super.key});

  final String words;

  @override
  Widget build(BuildContext context) {
    final TermColors c = TermColors.of(context);
    final Widget rule = SizedBox(
      height: 1,
      child: ColoredBox(color: c.dim.withValues(alpha: 0.5)),
    );
    // The words take what they need, wrapping only past the line; the
    // rule runs on to the end.
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) => Row(
        children: <Widget>[
          SizedBox(width: 14, child: rule),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: box.maxWidth - 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                words,
                style: termSessionStyle(context).copyWith(color: c.dim),
              ),
            ),
          ),
          Expanded(child: rule),
        ],
      ),
    );
  }
}

/// A word in brackets that does something, `[undo]`, a 44 pt target at
/// any size. [label] is what a screen reader says.
class TermAction extends StatelessWidget {
  const TermAction({
    super.key,
    required this.label,
    required this.onTap,
    this.word,
    this.color,
  });

  final String label;

  /// What shows in the brackets; [label] in lower case by default.
  final String? word;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final TermColors c = TermColors.of(context);
    final Color ink = onTap == null ? c.dim : color ?? c.link;
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          // The word near the target's top, so a row of actions sits
          // close under the line it acts on.
          child: Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: Text(
              '[${word ?? label.toLowerCase()}]',
              style: termSessionStyle(context).copyWith(
                color: ink,
                fontWeight: FontWeight.w700,
                fontFeatures: termLiteral,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One thing done, as a boot log reports it: `[ ok ] Moved Strength B`,
/// then what it was and is as a diff (`- Thursday`, `+ Saturday`), lines
/// under it, and its actions. Read out as [semanticsLabel] where given.
class TermStatus extends StatelessWidget {
  const TermStatus({
    super.key,
    required this.tag,
    required this.text,
    this.removed,
    this.added,
    this.textColor,
    this.semanticsLabel,
    this.below = const <Widget>[],
    this.actions = const <Widget>[],
    this.onTap,
  });

  final TermTag tag;
  final String text;
  final String? removed;
  final String? added;
  final Color? textColor;
  final String? semanticsLabel;
  final List<Widget> below;
  final List<Widget> actions;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final TermColors c = TermColors.of(context);
    final TextStyle base = termSessionStyle(context);
    final bool narrow = termNarrow(context);
    final TextSpan tagSpan = TextSpan(
      text: '[${tag.word}] ',
      style: TextStyle(
        color: tag.color(c),
        fontWeight: FontWeight.w700,
        fontFeatures: termLiteral,
      ),
    );
    final TextSpan said = TextSpan(
      text: onTap == null ? text : '$text >',
      style: TextStyle(color: textColor ?? c.text),
    );
    Widget diff(String mark, String words, Color color) => Text.rich(
      TextSpan(
        style: base.copyWith(color: color),
        children: <InlineSpan>[
          TextSpan(
            text: '$mark ',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontFeatures: termLiteral,
            ),
          ),
          TextSpan(text: words),
        ],
      ),
    );
    final Widget head = Semantics(
      container: true,
      button: onTap != null,
      onTap: onTap,
      label: semanticsLabel ?? text,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (narrow)
            Text.rich(
              TextSpan(style: base, children: <InlineSpan>[tagSpan, said]),
            )
          else
            Text.rich(TextSpan(style: base, children: <InlineSpan>[said])),
          if (removed case final String r) diff('-', r, c.removed),
          if (added case final String a) diff('+', a, c.added),
        ],
      ),
    );
    final List<Widget> rest = <Widget>[
      ...below,
      if (actions.isNotEmpty) Wrap(spacing: 14, children: actions),
    ];
    final Widget body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (onTap == null)
          head
        else
          InkWell(onTap: onTap, excludeFromSemantics: true, child: head),
        ...rest,
      ],
    );
    if (narrow) return body;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        ExcludeSemantics(
          child: Text.rich(
            TextSpan(style: base, children: <InlineSpan>[tagSpan]),
          ),
        ),
        Expanded(child: body),
      ],
    );
  }
}

/// A line under a status line or a notice, dim unless [color] says.
class TermNote extends StatelessWidget {
  const TermNote(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: termSessionStyle(
      context,
    ).copyWith(color: color ?? TermColors.of(context).dim),
  );
}

/// Work under way: a turning `|/-\` and what is being done. It turns ten
/// times a second on a timer, only while it is on screen with motion
/// allowed; [still] holds it.
class TermSpinner extends StatefulWidget {
  const TermSpinner({super.key, required this.words, this.still = false});

  final String words;
  final bool still;

  static const String frames = r'|/-\';

  @override
  State<TermSpinner> createState() => _TermSpinnerState();
}

class _TermSpinnerState extends State<TermSpinner> {
  Timer? _timer;
  int _frame = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _arrange();
  }

  @override
  void didUpdateWidget(TermSpinner old) {
    super.didUpdateWidget(old);
    _arrange();
  }

  void _arrange() {
    final bool turns =
        !widget.still &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled;
    if (turns && _timer == null) {
      _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
        if (mounted) setState(() => _frame++);
      });
    } else if (!turns && _timer != null) {
      _timer!.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final TermColors c = TermColors.of(context);
    const String f = TermSpinner.frames;
    return Text.rich(
      TextSpan(
        style: termSessionStyle(context).copyWith(color: c.dim),
        children: <InlineSpan>[
          TextSpan(
            text: '${f[_frame % f.length]} ',
            style: TextStyle(
              color: c.prompt,
              fontWeight: FontWeight.w700,
              fontFeatures: termLiteral,
            ),
            semanticsLabel: '',
          ),
          TextSpan(text: widget.words),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Output: Markdown as a terminal renders it.

sealed class _Block {
  const _Block();
}

class _Para extends _Block {
  const _Para(this.text);
  final String text;
}

class _Heading extends _Block {
  const _Heading(this.level, this.text);
  final int level;
  final String text;
}

class _Item extends _Block {
  const _Item(this.marker, this.text);
  final String marker;
  final String text;
}

class _Quote extends _Block {
  const _Quote(this.text);
  final String text;
}

class _Code extends _Block {
  const _Code(this.lines);
  final List<String> lines;
}

class _Rule extends _Block {
  const _Rule();
}

final RegExp _heading = RegExp(r'^(#{1,6})\s+(.*?)\s*#*\s*$');
final RegExp _bullet = RegExp(r'^\s*[-*+•]\s+(.*)$');
final RegExp _numbered = RegExp(r'^\s*(\d{1,3})[.)]\s+(.*)$');
final RegExp _quote = RegExp(r'^\s*>\s?(.*)$');
final RegExp _rule = RegExp(r'^\s*([-*_])(\s*\1){2,}\s*$');
final RegExp _fence = RegExp(r'^\s*(```|~~~)');

// The blocks of [text], one a paragraph of plain text if it has no
// Markdown. An unclosed fence runs to the end.
List<_Block> _blocks(String text) {
  final List<_Block> out = <_Block>[];
  final List<String> para = <String>[];
  List<String>? code;
  void flush() {
    if (para.isNotEmpty) {
      out.add(_Para(para.join('\n')));
      para.clear();
    }
  }

  for (final String raw in text.split('\n')) {
    final String line = raw.trimRight();
    if (code != null) {
      if (_fence.hasMatch(line)) {
        out.add(_Code(code));
        code = null;
      } else {
        code.add(raw);
      }
      continue;
    }
    if (_fence.hasMatch(line)) {
      flush();
      code = <String>[];
      continue;
    }
    if (line.trim().isEmpty) {
      flush();
      continue;
    }
    if (_rule.hasMatch(line)) {
      flush();
      out.add(const _Rule());
    } else if (_heading.firstMatch(line) case final RegExpMatch m) {
      flush();
      out.add(_Heading(m[1]!.length, m[2]!));
    } else if (_bullet.firstMatch(line) case final RegExpMatch m) {
      flush();
      out.add(_Item('-', m[1]!));
    } else if (_numbered.firstMatch(line) case final RegExpMatch m) {
      flush();
      out.add(_Item('${m[1]}.', m[2]!));
    } else if (_quote.firstMatch(line) case final RegExpMatch m) {
      flush();
      out.add(_Quote(m[1]!));
    } else {
      para.add(line.trim());
    }
  }
  flush();
  if (code != null && code.isNotEmpty) out.add(_Code(code));
  return out;
}

final RegExp _inline = RegExp(
  r'`([^`]+)`'
  r'|\*\*(.+?)\*\*'
  r'|__(.+?)__'
  r'|(?<![\w*])\*(?![\s*])(.+?)(?<![\s*])\*(?![\w*])'
  r'|(?<!\w)_(?![\s_])(.+?)(?<![\s_])_(?!\w)'
  r'|\[([^\]]+)\]\(([^)\s]+)\)',
);

// [text]'s inline marks as styled runs: code dim on its block, strong in
// the bold colour, emphasis in the highlight colour rather than italic,
// links underlined in the link colour.
List<TextSpan> _inlines(String text, TermColors c) {
  final List<TextSpan> out = <TextSpan>[];
  int at = 0;
  for (final RegExpMatch m in _inline.allMatches(text)) {
    if (m.start > at) out.add(TextSpan(text: text.substring(at, m.start)));
    if (m[1] case final String code) {
      out.add(
        TextSpan(
          text: code,
          style: TextStyle(
            color: c.code,
            backgroundColor: c.codeGround,
            fontFeatures: termLiteral,
          ),
        ),
      );
    } else if ((m[2] ?? m[3]) case final String strong) {
      out.add(
        TextSpan(
          text: strong,
          style: TextStyle(color: c.bold, fontWeight: FontWeight.w700),
        ),
      );
    } else if ((m[4] ?? m[5]) case final String em) {
      out.add(
        TextSpan(
          text: em,
          style: TextStyle(color: c.coach),
        ),
      );
    } else if (m[6] case final String label) {
      out
        ..add(
          TextSpan(
            text: label,
            style: TextStyle(
              color: c.link,
              decoration: TextDecoration.underline,
              decorationColor: c.link,
            ),
          ),
        )
        ..add(
          TextSpan(
            text: ' (${m[7]})',
            style: TextStyle(color: c.dim),
          ),
        );
    }
    at = m.end;
  }
  if (at < text.length) out.add(TextSpan(text: text.substring(at)));
  return out;
}

/// The coach's words as a terminal prints them: plain monospace, wrapped,
/// with Markdown set as a terminal sets it. A heading of one `#` in
/// inverse, deeper ones bold after their marks; list marks and numbers in
/// the highlight colour; code on a dim block; a quote behind a bar.
///
/// With [typed] the words come out as if typed, over at most a second, laid
/// out at their full size from the first frame so nothing around them
/// moves; under reduce motion they are all there at once.
class TermOutput extends StatefulWidget {
  const TermOutput(this.text, {super.key, this.typed = false, this.color});

  final String text;
  final bool typed;
  final Color? color;

  @override
  State<TermOutput> createState() => _TermOutputState();
}

class _TermOutputState extends State<TermOutput>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  AnimationController? _typing;

  // Typed once: kept alive in a scrolling list, so scrolling it out of
  // sight and back does not type it again.
  @override
  bool get wantKeepAlive => widget.typed;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.typed &&
        _typing == null &&
        !MediaQuery.disableAnimationsOf(context)) {
      final int ms = (widget.text.length * 6).clamp(240, 1000);
      _typing =
          AnimationController(
              vsync: this,
              duration: Duration(milliseconds: ms),
            )
            ..addStatusListener((AnimationStatus status) {
              // Done: the words become selectable and read as they are.
              if (status == AnimationStatus.completed && mounted) {
                setState(() {});
              }
            })
            ..forward();
    }
  }

  @override
  void dispose() {
    _typing?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final AnimationController? typing = _typing;
    if (typing == null || typing.isCompleted) return _build(context, null);
    return Semantics(
      label: termPlain(widget.text),
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: typing,
          builder: (BuildContext context, _) {
            if (typing.isCompleted) return _build(context, null);
            return _build(context, (widget.text.length * typing.value).floor());
          },
        ),
      ),
    );
  }

  // [shown] characters drawn, the rest laid out unseen; null shows all,
  // selectable.
  Widget _build(BuildContext context, int? shown) {
    final TermColors c = TermColors.of(context);
    final TextStyle base = termSessionStyle(
      context,
    ).copyWith(color: widget.color ?? c.text);
    int left = shown ?? 1 << 30;
    // The first unshown character carries the cursor: a block of the
    // prompt's colour in its cell, so nothing moves.
    bool cursor = shown != null;

    // [spans] cut at what is left to show; the unshown in no colour.
    TextSpan cut(List<TextSpan> spans, {TextStyle? style}) {
      final List<TextSpan> out = <TextSpan>[];
      void hide(TextSpan s, String t) {
        if (t.isEmpty) return;
        if (cursor && t.trim().isNotEmpty) {
          cursor = false;
          out
            ..add(_hidden(s, t[0], block: c.prompt))
            ..add(_hidden(s, t.substring(1)));
          return;
        }
        out.add(_hidden(s, t));
      }

      for (final TextSpan s in spans) {
        final String t = s.text ?? '';
        if (left >= t.length) {
          out.add(s);
        } else if (left <= 0) {
          hide(s, t);
        } else {
          out.add(TextSpan(text: t.substring(0, left), style: s.style));
          hide(s, t.substring(left));
        }
        left -= t.length;
      }
      return TextSpan(style: style, children: out);
    }

    // A block's own marks (a code ground, a quote's bar, a rule) show once
    // its words start to.
    Color shownOr(Color color) => left > 0 ? color : const Color(0x00000000);

    Widget line(TextSpan span) => shown == null
        ? SelectableText.rich(
            TextSpan(style: base, children: <InlineSpan>[span]),
          )
        : Text.rich(TextSpan(style: base, children: <InlineSpan>[span]));

    final List<Widget> rows = <Widget>[];
    _Block? before;
    for (final _Block b in _blocks(widget.text)) {
      final bool listRun = before is _Item && b is _Item;
      if (rows.isNotEmpty) rows.add(SizedBox(height: listRun ? 2 : 10));
      before = b;
      switch (b) {
        case _Para(:final String text):
          rows.add(line(cut(_inlines(text, c))));
        case _Heading(:final int level, :final String text):
          if (level == 1) {
            rows.add(
              line(
                cut(
                  <TextSpan>[TextSpan(text: ' $text ')],
                  style: TextStyle(
                    color: c.onInverse,
                    backgroundColor: c.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            );
          } else {
            rows.add(
              line(
                cut(<TextSpan>[
                  TextSpan(
                    text: '${'#' * level} ',
                    style: TextStyle(color: c.coach, fontFeatures: termLiteral),
                  ),
                  TextSpan(
                    text: text,
                    style: TextStyle(
                      color: c.bold,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ]),
              ),
            );
          }
        case _Item(:final String marker, :final String text):
          final TextSpan mark = cut(<TextSpan>[
            TextSpan(
              text: '$marker ',
              style: TextStyle(
                color: c.coach,
                fontWeight: FontWeight.w700,
                fontFeatures: termLiteral,
              ),
            ),
          ]);
          rows.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                ExcludeSemantics(
                  child: Text.rich(
                    TextSpan(style: base, children: <InlineSpan>[mark]),
                  ),
                ),
                Expanded(child: line(cut(_inlines(text, c)))),
              ],
            ),
          );
        case _Quote(:final String text):
          rows.add(
            DecoratedBox(
              decoration: BoxDecoration(
                border: BorderDirectional(
                  start: BorderSide(color: shownOr(c.dim), width: 2),
                ),
              ),
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 10),
                child: line(
                  cut(_inlines(text, c), style: TextStyle(color: c.dim)),
                ),
              ),
            ),
          );
        case _Code(:final List<String> lines):
          rows.add(
            ColoredBox(
              color: shownOr(c.codeGround),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: line(
                  cut(
                    <TextSpan>[TextSpan(text: lines.join('\n'))],
                    style: TextStyle(color: c.code, fontFeatures: termLiteral),
                  ),
                ),
              ),
            ),
          );
        case _Rule():
          rows.add(
            SizedBox(
              height: 1,
              child: ColoredBox(color: shownOr(c.dim.withValues(alpha: 0.6))),
            ),
          );
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: rows,
    );
  }

  static TextSpan _hidden(TextSpan s, String t, {Color? block}) => TextSpan(
    text: t,
    style: (s.style ?? const TextStyle()).copyWith(
      color: const Color(0x00000000),
      backgroundColor: block ?? const Color(0x00000000),
      decorationColor: const Color(0x00000000),
    ),
  );
}

/// [text] with its Markdown marks taken out, as a screen reader should
/// hear it.
String termPlain(String text) => <String>[
  for (final _Block b in _blocks(text))
    switch (b) {
      _Para(:final String text) ||
      _Heading(:final String text) ||
      _Quote(:final String text) => _plainInline(text),
      _Item(:final String marker, :final String text) =>
        marker == '-' ? _plainInline(text) : '$marker ${_plainInline(text)}',
      _Code(:final List<String> lines) => lines.join('\n'),
      _Rule() => '',
    },
].where((String s) => s.isNotEmpty).join('\n');

String _plainInline(String text) => text.replaceAllMapped(
  _inline,
  (Match m) => m[1] ?? m[2] ?? m[3] ?? m[4] ?? m[5] ?? m[6]!,
);

/// The width of one character cell in [style] at the text size on screen,
/// for a block cursor.
double termCell(BuildContext context, TextStyle style) {
  final TextPainter p = TextPainter(
    text: TextSpan(text: 'M', style: style),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final double w = p.width;
  p.dispose();
  return math.max(1, w);
}
