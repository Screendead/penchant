import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skin_art/terminal/chrome.dart';
import 'package:tracker/design/skin_art/terminal/crt_veil.dart';
import 'package:tracker/design/skin_art/terminal/glyph_rain.dart';
import 'package:tracker/design/skin_art/terminal/glyph_rom.dart';
import 'package:tracker/design/skin_art/terminal/occasions.dart';
import 'package:tracker/design/skin_art/terminal/press.dart';
import 'package:tracker/design/skin_art/terminal/term_box.dart';
import 'package:tracker/design/skin_art/terminal/term_idioms.dart';
import 'package:tracker/design/skin_art/terminal/term_text.dart';
import 'package:tracker/design/skin_art/terminal/term_figure.dart';
import 'package:tracker/design/skin_art/terminal/terminal_palette.dart';
import 'package:tracker/design/skins/figure_marks.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/tokens.dart';

// Terminal: a CRT. Controls are bracketed commands that invert and tear when
// pressed and throw characters; cards are panes; the bar is a tmux status
// line; the dial is a radar scope; glyph rain falls behind everything and
// the glass over it has scanlines and a rolling refresh band.

const TermInk _ink = TermInk.standard;
final TermTextCache _text = TermTextCache();

// Particle kinds: what a character is drawn from.
const int _binary = 0;
const int _hex = 1;
const int _kana = 2;

class TerminalSkin extends Skin {
  const TerminalSkin();

  static const Set<SkinPart> _dressed = <SkinPart>{
    SkinPart.filledButton,
    SkinPart.outlinedButton,
    SkinPart.trainFilled,
    SkinPart.trainOutline,
    SkinPart.card,
    SkinPart.tile,
    SkinPart.circleButton,
    SkinPart.placeBar,
    SkinPart.placeButton,
    SkinPart.logButton,
    SkinPart.sheet,
    SkinPart.pill,
    SkinPart.chip,
    SkinPart.textButton,
    SkinPart.iconButton,
    SkinPart.strip,
    SkinPart.row,
    SkinPart.fanTile,
    SkinPart.themeTile,
    SkinPart.dial,
  };

  static bool _filled(SkinPart p) =>
      p == SkinPart.filledButton || p == SkinPart.trainFilled;

  @override
  bool skins(SkinPart part) => _dressed.contains(part);

  @override
  bool paintFigure(Canvas canvas, Size size, List<FigureMark> marks) {
    paintTermFigure(canvas, size, marks, _ink);
    return true;
  }

  // The brackets' glow, and the serifs that stand proud of the box.
  @override
  EdgeInsets get buttonRoom => const EdgeInsets.fromLTRB(3, 3, 3, 3);

  @override
  Duration get pressSpan => const Duration(milliseconds: 300);

  // The primary command's cursor blinks.
  @override
  bool animates(SkinPart part) => _filled(part);

  // The cursor is on or off, half a second each.
  @override
  int ambientFps(SkinPart part) => _filled(part) ? 4 : super.ambientFps(part);

  // A pane draws its frame in when it first appears, a cursor at the head.
  @override
  Duration appearSpan(SkinPart part) =>
      part == SkinPart.card || part == SkinPart.tile
      ? const Duration(milliseconds: 240)
      : Duration.zero;

  @override
  SkinHaptic haptic(SkinPart part) => SkinHaptic.selection;

  // The undo bar is a message line: a square phosphor block, its words in
  // the tube's black.
  @override
  SkinBar undoBar(DialPalette palette) => SkinBar(
    fill: palette.accent,
    ink: palette.onAccent,
    shape: const RoundedRectangleBorder(),
  );

  @override
  SkinPhysics get physics => const SkinPhysics(gravity: 90);

  // One monospace face for everything, the private one where present.
  @override
  SkinType get type => SkinType(
    text: TermType.family,
    display: TermType.family,
    mono: TermType.family,
    scale: TermType.scale,
    upperCaseLabels: true,
  );

  // A terminal draws no curves: every corner the app rounds is square.
  @override
  double corner(double radius) => 0;

  // A bar of characters, `[#####-----]`.
  @override
  Widget progress(
    BuildContext context,
    double? value, {
    Color? color,
    String? semanticsLabel,
  }) => TermProgressBar(
    value: value,
    color: color,
    semanticsLabel: semanticsLabel,
  );

  // `== TITLE ==`.
  @override
  Widget? heading(BuildContext context, String text, TextStyle style) =>
      TermHeading(text, style: style);

  // What the theme leaves to Material's own shapes, squared; text selection
  // in the terminal's selection blue; and the sixteen colours (TermAnsi).
  @override
  ThemeData dress(ThemeData theme, DialPalette palette) {
    const RoundedRectangleBorder square = RoundedRectangleBorder();
    const TermAnsi ansi = TermAnsi.standard;
    final RoundedRectangleBorder boxed = RoundedRectangleBorder(
      side: BorderSide(color: palette.outline),
    );
    return theme.copyWith(
      extensions: theme.extensions.values.followedBy(<TermAnsi>[ansi]),
      // No ink spreads on a terminal: a pressed row is held in reverse
      // video, a block of the selection colour.
      splashFactory: NoSplash.splashFactory,
      highlightColor: ansi.selection.withValues(alpha: 0.35),
      hoverColor: ansi.selection.withValues(alpha: 0.18),
      focusColor: ansi.selection.withValues(alpha: 0.35),
      textSelectionTheme: theme.textSelectionTheme.copyWith(
        selectionColor: ansi.selection.withValues(alpha: 0.45),
        selectionHandleColor: ansi.selection,
      ),
      iconButtonTheme: IconButtonThemeData(
        style: (theme.iconButtonTheme.style ?? const ButtonStyle()).copyWith(
          shape: const WidgetStatePropertyAll<OutlinedBorder>(square),
        ),
      ),
      checkboxTheme: theme.checkboxTheme.copyWith(shape: square),
      listTileTheme: theme.listTileTheme.copyWith(shape: square),
      progressIndicatorTheme: theme.progressIndicatorTheme.copyWith(
        borderRadius: BorderRadius.zero,
        stopIndicatorRadius: 0,
      ),
      scrollbarTheme: theme.scrollbarTheme.copyWith(radius: Radius.zero),
      sliderTheme: theme.sliderTheme.copyWith(
        trackShape: const RectangularSliderTrackShape(),
      ),
      datePickerTheme: theme.datePickerTheme.copyWith(
        shape: square,
        dayShape: const WidgetStatePropertyAll<OutlinedBorder>(square),
        yearShape: const WidgetStatePropertyAll<OutlinedBorder>(square),
        todayBorder: BorderSide(color: palette.accent),
      ),
      timePickerTheme: theme.timePickerTheme.copyWith(
        shape: square,
        hourMinuteShape: square,
        dayPeriodShape: square,
      ),
      bottomSheetTheme: theme.bottomSheetTheme.copyWith(
        dragHandleSize: const Size(32, 2),
      ),
      // Dialogs and menus are boxes drawn in a single line.
      dialogTheme: theme.dialogTheme.copyWith(shape: boxed),
      popupMenuTheme: theme.popupMenuTheme.copyWith(shape: boxed),
      menuTheme: MenuThemeData(
        style: (theme.menuTheme.style ?? const MenuStyle()).copyWith(
          shape: WidgetStatePropertyAll<OutlinedBorder>(boxed),
        ),
      ),
      tooltipTheme: theme.tooltipTheme.copyWith(
        decoration: BoxDecoration(
          color: palette.surface2,
          border: Border.all(color: palette.outline),
        ),
        textStyle: theme.textTheme.bodySmall!.copyWith(color: palette.text),
      ),
    );
  }

  @override
  SkinLayer get backdrop => const _Rain();

  @override
  SkinLayer get veil => const _Glass();

  @override
  PageTransitionsBuilder get pageTransitions => const _TypeIn();

  @override
  Duration get placeSwitchDuration => const Duration(milliseconds: 60);

  // A hard cut with one torn frame between: the old place, a frame of it
  // torn over the new, then the new.
  @override
  SkinPlaceReveal get placeReveal =>
      (
        BuildContext context,
        Animation<double> t,
        Widget incoming,
        ui.Image outgoing,
      ) => _Reveal(t: t, incoming: incoming, outgoing: outgoing);

  // Cards and sheets are square panes: the corners the app rounds are
  // filled back in behind it.
  @override
  void paintUnder(Canvas canvas, SkinSurface s) {
    switch (s.part) {
      case SkinPart.card ||
          SkinPart.tile ||
          SkinPart.sheet ||
          SkinPart.strip ||
          SkinPart.themeTile:
        canvas.drawRect(s.rect, Paint()..color = _body(s));
      case SkinPart.trainFilled:
        canvas.drawRect(
          termSnap(s.rect),
          Paint()..color = s.disabled ? s.palette.surface2 : s.palette.accent,
        );
      case SkinPart.trainOutline:
        canvas.drawRect(
          s.rect,
          Paint()..color = s.palette.bg.withValues(alpha: 0.85),
        );
      default:
    }
  }

  @override
  void paintBody(Canvas canvas, SkinSurface s) {
    final Rect r = termSnap(s.rect);
    if (s.part == SkinPart.filledButton) {
      final Color fill = s.fill ?? s.palette.accent;
      canvas.drawRect(r, Paint()..color = fill);
      return;
    }
    // Outlined: the tube through the box, so the rain does not cross the
    // label.
    canvas.drawRect(r, Paint()..color = s.palette.bg.withValues(alpha: 0.85));
  }

  // A round icon button is the inside of a CircleButton, dressed already:
  // a second inversion would cancel the first.
  static bool _inner(SkinSurface s) =>
      s.part == SkinPart.iconButton && s.radius >= s.rect.shortestSide / 2 - 1;

  @override
  void paintOver(Canvas canvas, SkinSurface s) {
    if (_inner(s)) {
      return;
    }
    final Rect r = termSnap(s.rect);
    switch (s.part) {
      case SkinPart.card ||
          SkinPart.tile ||
          SkinPart.sheet ||
          SkinPart.strip ||
          SkinPart.themeTile:
        _squareOff(canvas, s, _body(s));
      case SkinPart.trainOutline:
        _squareOff(canvas, s, s.palette.bg, edge: true);
      case SkinPart.chip:
        // A chip is a command too: square, bracketed, a block when chosen
        // (its own fill, edge to edge).
        if (!s.selected) {
          _squareOff(canvas, s, s.palette.surface, edge: true);
          _brackets(canvas, termSnap(s.rect).deflate(3), s, filled: false);
        }
      default:
    }
    switch (s.part) {
      case SkinPart.filledButton || SkinPart.trainFilled:
        _brackets(canvas, r, s, filled: true);
        if (!s.disabled && !s.pressed && (s.still || termCursorOn(s.time))) {
          // The cursor waits at the end of the command line.
          final double h = math.min(16, r.height * 0.4).roundToDouble();
          canvas.drawRect(
            Rect.fromLTWH(
              r.right - 10 - h * 0.6,
              (r.center.dy - h / 2).roundToDouble(),
              (h * 0.6).roundToDouble(),
              h,
            ),
            Paint()..color = s.palette.onAccent,
          );
        }
      case SkinPart.outlinedButton || SkinPart.trainOutline:
        _brackets(canvas, r, s, filled: false);
      case SkinPart.card || SkinPart.tile when s.sinceShown < 0.24:
        _traceFrame(canvas, r, s.sinceShown / 0.24);
      case SkinPart.card:
        paintTermPane(
          canvas,
          r,
          text: _text,
          coord:
              '0x${(s.seed & 0xFF).toRadixString(16).toUpperCase().padLeft(2, '0')}',
          fill: false,
        );
      case SkinPart.tile:
        paintTermPane(canvas, r, text: _text, fill: false);
      case SkinPart.sheet || SkinPart.strip:
        paintTermSheet(canvas, r, text: _text, fill: false, grabber: false);
      case SkinPart.themeTile:
        // A theme is a pane in its own ground; the one in use burns bright.
        paintTermPane(
          canvas,
          r,
          text: _text,
          fill: false,
          focus: s.selected ? 1 : 0,
        );
      case SkinPart.fanTile:
        _fanEntry(canvas, s);
      case SkinPart.circleButton:
        // Square like everything else: the glyph in brackets, `[<]`.
        _iconBox(canvas, r, s, max: r.size);
      case SkinPart.logButton:
        _logBlock(canvas, r);
      case SkinPart.placeBar:
        _statusLine(canvas, r);
      case SkinPart.placeButton:
        // Where the tmux window does not fit, the app's icon stays and the
        // current place is inverted round it.
        if ((s.label == null || !_window(canvas, r, s)) && s.selected) {
          _invert(canvas, _windowRect(r));
        }
      case SkinPart.pill:
        if (s.selected) {
          _invert(canvas, r);
        }
      case SkinPart.textButton:
        // A prompt: a dotted underline along the foot of the label.
        if (!s.disabled && r.width > 40) {
          termDotted(
            canvas,
            r.left + 10,
            r.right - 10,
            (r.bottom - 7).roundToDouble(),
            1,
            2,
            Paint()..color = _ink.phosphor.withValues(alpha: 0.55),
          );
        }
      case SkinPart.iconButton:
        _iconBox(canvas, r, s);
      default:
    }
    _press(canvas, r, s);
  }

  // The app's rounded edge, covered: the band between its rounded shape and
  // the square box, filled in the body's colour, so the pane's square frame
  // is the only edge.
  // With [edge] the component's own outline is covered too, square or not:
  // a command's frame is its brackets.
  static void _squareOff(
    Canvas canvas,
    SkinSurface s,
    Color color, {
    bool edge = false,
  }) {
    if (s.radius < 1 && !edge) {
      return;
    }
    final Rect box = termSnap(s.rect);
    final double inset = edge ? 2.5 : math.min(2.5, s.radius);
    final Path band = Path.combine(
      PathOperation.difference,
      Path()..addRect(box),
      Path()..addRRect(
        RRect.fromRectAndRadius(
          box.deflate(inset),
          Radius.circular(math.max(0, s.radius - inset)),
        ),
      ),
    );
    canvas.drawPath(band, Paint()..color = color);
  }

  // The frame written round the pane, [p] of the way.
  static void _traceFrame(Canvas canvas, Rect r, double p) {
    final double w = r.width, h = r.height;
    double left = 2 * (w + h) * Curves.easeOut.transform(p);
    final Paint line = Paint()..color = _ink.phosphor.withValues(alpha: 0.7);
    Offset head = r.topLeft;
    for (final (Offset from, Offset dir, double len)
        in <(Offset, Offset, double)>[
          (r.topLeft, const Offset(1, 0), w),
          (r.topRight - const Offset(1, 0), const Offset(0, 1), h),
          (r.bottomRight - const Offset(0, 1), const Offset(-1, 0), w),
          (r.bottomLeft, const Offset(0, -1), h),
        ]) {
      final double run = math.min(left, len);
      if (run <= 0) {
        break;
      }
      final Offset to = from + dir * run;
      canvas.drawRect(Rect.fromPoints(from, to + const Offset(1, 1)), line);
      head = to;
      left -= run;
    }
    canvas.drawRect(
      Rect.fromCenter(center: head, width: 6, height: 10),
      Paint()..color = _ink.hot,
    );
  }

  // A place as a tmux window, `0:today*`: the place's index and name
  // written over the button, the current one inverted and starred, the
  // others plain.
  // The system's text size, as the bar's own labels take it: never below
  // 1 and, as PlaceBar clamps them, never past 1.3.
  static double _textScale() => WidgetsBinding
      .instance
      .platformDispatcher
      .textScaleFactor
      .clamp(1.0, 1.3);

  // What a window says, longest first, until one fits: `1:training`,
  // `1:train` (cut to five letters), then `1` alone, each measured as it is
  // drawn with 6 pt either side, so none is ever clipped or overlaps its
  // neighbour.
  static String? _windowText(SkinSurface s, double avail, TextStyle style) {
    final String name = s.label!.toLowerCase();
    final String i = '${s.index ?? 0}';
    final String flag = s.selected ? '*' : '';
    final List<String> forms = <String>[
      '$i:$name$flag',
      if (name.length > 5) '$i:${name.substring(0, 5)}$flag',
      '$i$flag',
    ];
    for (final String f in forms) {
      if (_text.painter(f, style).width <= avail) {
        return f;
      }
    }
    return null;
  }

  // A place as a tmux window, `0:today*`, written over the button at the
  // system's text size; false where nothing fits, to leave the app's icon.
  static bool _window(Canvas canvas, Rect r, SkinSurface s) {
    final double scale = _textScale();
    final double band = (24 * scale).roundToDouble();
    final TextStyle style = TermType.glow(
      11.5 * scale,
      weight: s.selected ? FontWeight.w700 : FontWeight.w500,
      color: s.selected ? _ink.tube : _ink.phosphor,
      bloom: s.selected ? 0 : 0.6,
    );
    final String? label = band > r.height
        ? null
        : _windowText(s, r.width - 12, style);
    if (label == null) {
      return false;
    }
    canvas.drawRect(r, Paint()..color = s.palette.surface);
    // The status line's band, continuous across the windows.
    canvas.drawRect(
      Rect.fromCenter(center: r.center, width: r.width, height: band),
      Paint()..color = _ink.phosphor.withValues(alpha: 0.13),
    );
    final TextPainter tp = _text.painter(label, style);
    final Offset at = Offset(
      (r.center.dx - tp.width / 2).roundToDouble(),
      (r.center.dy - tp.height / 2).roundToDouble(),
    );
    if (s.selected) {
      canvas.drawRect(
        Rect.fromLTWH(at.dx - 6, r.center.dy - band / 2, tp.width + 12, band),
        Paint()..color = _ink.phosphor,
      );
    }
    tp.paint(canvas, at);
    return true;
  }

  // An icon button: square brackets round the glyph, `[?]`.
  static void _iconBox(
    Canvas canvas,
    Rect r,
    SkinSurface s, {
    Size max = const Size(40, 36),
  }) {
    final Rect box = termSnap(
      Rect.fromCenter(
        center: r.center,
        width: math.min(r.width, max.width) - 2,
        height: math.min(r.height, max.height) - 2,
      ),
    );
    final Paint p = Paint()..color = s.disabled ? _ink.faint : _ink.phosphor;
    const double serif = 5, t = 1.5;
    termVLine(canvas, box.left, box.top, box.bottom, t, p);
    termVLine(canvas, box.right - t, box.top, box.bottom, t, p);
    for (final double y in <double>[box.top, box.bottom - t]) {
      termHLine(canvas, box.left, box.left + serif, y, t, p);
      termHLine(canvas, box.right - serif, box.right, y, t, p);
    }
  }

  // A pane's own fill: a Train card's tint where it has one.
  static Color _body(SkinSurface s) =>
      s.fill != null && s.fill!.a == 1 ? s.fill! : s.palette.surface;

  // A wedge of the Log fan as a menu entry: its outline drawn in phosphor
  // over the habit's own colour (left untouched inside), and on a press the
  // outline flares hot and fades as the entry is chosen.
  static void _fanEntry(Canvas canvas, SkinSurface s) {
    final Path? shape = s.shape;
    if (shape == null) {
      return;
    }
    canvas.drawPath(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = _ink.phosphor.withValues(alpha: 0.75),
    );
    final double t = s.sincePress;
    if (t.isFinite && !s.still && t < 0.3) {
      final double u = t / 0.3;
      canvas.drawPath(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * (1 - u) + 1
          ..color = _ink.hot.withValues(alpha: 1 - u),
      );
    }
  }

  static bool _pane(SkinPart p) =>
      p == SkinPart.card ||
      p == SkinPart.tile ||
      p == SkinPart.row ||
      p == SkinPart.sheet ||
      p == SkinPart.strip ||
      p == SkinPart.themeTile;

  static Rect _windowRect(Rect r) => Rect.fromCenter(
    center: r.center,
    width: math.min(r.width - 6, 80),
    height: r.height - 8,
  );

  static final Paint _difference = Paint()
    ..blendMode = BlendMode.difference
    ..color = _ink.phosphor;

  static void _invert(Canvas canvas, Rect r) => canvas.drawRect(r, _difference);

  static void _brackets(
    Canvas canvas,
    Rect r,
    SkinSurface s, {
    required bool filled,
  }) {
    final bool disabled = s.disabled;
    final Color? own = s.part == SkinPart.filledButton ? s.fill : null;
    final Color c = disabled
        ? _ink.faint
        : (own != null && own.r > own.g ? own : _ink.phosphor);
    final double serif = math.min(10, r.width / 6).roundToDouble();
    final double t = filled ? 2 : 1.5;
    void draw(Paint p, double g) {
      termVLine(
        canvas,
        r.left - 3 - g,
        r.top - 3 - g,
        r.bottom + 3 + g,
        t + 2 * g,
        p,
      );
      termVLine(
        canvas,
        r.right + 3 - t - g,
        r.top - 3 - g,
        r.bottom + 3 + g,
        t + 2 * g,
        p,
      );
      for (final double y in <double>[r.top - 3 - g, r.bottom + 3 - t - g]) {
        termHLine(canvas, r.left - 3 - g, r.left + serif + g, y, t + 2 * g, p);
        termHLine(
          canvas,
          r.right - serif - g,
          r.right + 3 + g,
          y,
          t + 2 * g,
          p,
        );
      }
    }

    if (!disabled) {
      draw(Paint()..color = c.withValues(alpha: 0.16), 1.5);
    }
    draw(Paint()..color = c, 0);
  }

  // The press: two frames inverted, then the tear.
  static void _press(Canvas canvas, Rect r, SkinSurface s) {
    final double t = s.sincePress;
    if (t.isInfinite || s.still || s.part == SkinPart.fanTile) {
      return;
    }
    if (_pane(s.part)) {
      // A pane or a row pressed refreshes: a bright scan line runs down it
      // once, its frame lit behind. Added light, not an inversion, so a
      // habit's colour or a chart's line keeps its hue under it.
      final double u = (t / 0.22).clamp(0.0, 1.0);
      if (u >= 1) {
        return;
      }
      canvas.drawRect(
        r.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = _ink.hot.withValues(alpha: 0.7 * (1 - u)),
      );
      final double y = r.top + (r.height - 3) * Curves.easeIn.transform(u);
      canvas.drawRect(
        Rect.fromLTWH(r.left, y - 6, r.width, 12),
        Paint()
          ..blendMode = BlendMode.plus
          ..color = _ink.phosphor.withValues(alpha: 0.12 * (1 - u)),
      );
      canvas.drawRect(
        Rect.fromLTWH(r.left, y, r.width, 2),
        Paint()
          ..blendMode = BlendMode.plus
          ..color = _ink.hot.withValues(alpha: 0.6 * (1 - u)),
      );
      return;
    }
    final double p = t / 1.0;
    if (termInvert(p) > 0) {
      _invert(canvas, r);
      return;
    }
    final double amount = termGlitchAmount(p);
    if (amount <= 0) {
      return;
    }
    final int frame = (p * 30).floor();
    double y = r.top;
    int i = 0;
    // Torn slices: bands of the control inverted and thrown sideways.
    while (y < r.bottom) {
      final double h = 2 + termHash(s.seed + i * 13, frame) * r.height * 0.3;
      final double k = termHash(s.seed * 7 + i, frame * 3 + 1);
      if (k > 0.55) {
        final double dx = (k - 0.75) * 2 * 18 * amount;
        canvas.drawRect(
          Rect.fromLTRB(
            r.left + dx,
            y,
            r.right + dx,
            math.min(r.bottom, y + h),
          ),
          _difference,
        );
      }
      y += h;
      i++;
    }
    // The red and blue guns slipping either side of the green.
    final double split = 3 * amount;
    final Paint gun = Paint()..blendMode = BlendMode.plus;
    gun.color = _ink.red.withValues(alpha: 0.55 * amount);
    canvas.drawRect(Rect.fromLTWH(r.left - split, r.top, 2, r.height), gun);
    gun.color = _ink.blue.withValues(alpha: 0.55 * amount);
    canvas.drawRect(
      Rect.fromLTWH(r.right + split - 2, r.top, 2, r.height),
      gun,
    );
  }

  // The whole control jumps sideways with the tear.
  @override
  Matrix4? pressTransform(SkinSurface s) {
    if (_inner(s) || _pane(s.part)) {
      return null;
    }
    final double amount = termGlitchAmount(s.sincePress);
    if (amount <= 0) {
      return null;
    }
    final int frame = (s.sincePress * 60).floor();
    final double dx = (termHash(s.seed, frame) - 0.5) * 6 * amount;
    return Matrix4.translationValues(dx.roundToDouble(), 0, 0);
  }

  @override
  void onPress(SkinPress press, SkinFx fx) {
    // The CircleButton round it throws the characters.
    if (press.part == SkinPart.iconButton &&
        (press.rect.width - press.rect.height).abs() < 2) {
      return;
    }
    // A crisp double tick: the engine's tick, then a second.
    Timer(
      const Duration(milliseconds: 55),
      () => fx.haptic(SkinHaptic.selection),
    );
    final math.Random rnd = fx.random;
    final Rect rect = press.rect;
    final bool small =
        press.part == SkinPart.placeButton ||
        press.part == SkinPart.pill ||
        press.part == SkinPart.chip ||
        press.part == SkinPart.fanTile;
    final double perimeter = 2 * (rect.width + rect.height);
    final int count = small
        ? 8
        : _pane(press.part)
        ? 12
        : (perimeter / 12).round().clamp(14, 36);
    for (int i = 0; i < count; i++) {
      Offset at;
      if (i < count / 3 || press.part == SkinPart.fanTile) {
        at =
            press.touch +
            Offset(rnd.nextDouble() * 10 - 5, rnd.nextDouble() * 6 - 3);
      } else {
        final double d = rnd.nextDouble() * perimeter;
        final double w = rect.width, h = rect.height;
        at = d < w
            ? Offset(rect.left + d, rect.top)
            : d < w + h
            ? Offset(rect.right, rect.top + d - w)
            : d < 2 * w + h
            ? Offset(rect.right - (d - w - h), rect.bottom)
            : Offset(rect.left, rect.bottom - (d - 2 * w - h));
      }
      Offset dir = at - press.touch;
      if (dir.distance < 1) {
        final double a = rnd.nextDouble() * 2 * math.pi;
        dir = Offset(math.cos(a), math.sin(a));
      }
      final double angle =
          math.atan2(dir.dy, dir.dx) + (rnd.nextDouble() - 0.5) * 0.9;
      final double speed = (small ? 60 : 110) + rnd.nextDouble() * 300;
      final double k = rnd.nextDouble();
      fx.emit(
        kind: k < 0.45 ? _binary : (k < 0.7 ? _hex : _kana),
        at: at,
        velocity: Offset(math.cos(angle), math.sin(angle) - 0.4) * speed,
        size: 8 + rnd.nextDouble() * 6,
        life: 0.4 + rnd.nextDouble() * 0.55,
        drag: 3.4,
      );
    }
  }

  static final Paint _glyph = Paint()..filterQuality = FilterQuality.low;

  @override
  void paintParticle(Canvas canvas, SkinParticle p, DialPalette palette) {
    final double u = p.t;
    final int frame = (p.age * 60).floor();
    // Dying phosphor flickers off a frame at a time.
    if (u > 0.55 && termHash(p.seed, frame) < u - 0.45) {
      return;
    }
    final int kana = GlyphRom.count - GlyphRom.firstKana;
    final int epoch = frame ~/ (4 + p.seed % 4);
    final double pick = termHash(p.seed, epoch);
    final int glyph = switch (p.kind) {
      _binary => pick < 0.5 ? GlyphRom.zero : GlyphRom.one,
      _hex => (pick * 16).floor(),
      _ => GlyphRom.firstKana + (pick * kana).floor(),
    };
    final double scale = GlyphRom.scaleFor(p.size);
    final Rect src = GlyphRom.source(glyph);
    final Color c = (p.age < 0.08 ? _ink.hot : _ink.phosphor).withValues(
      alpha: math.pow(1 - u, 1.2).toDouble(),
    );
    _glyph.colorFilter = ColorFilter.mode(c, BlendMode.modulate);
    canvas.drawImageRect(
      GlyphRom.atlas(),
      src,
      Rect.fromCenter(
        center: Offset(p.x, p.y),
        width: src.width * scale,
        height: src.height * scale,
      ),
      _glyph,
    );
  }

  @override
  void onOccasion(SkinOccasion occasion, SkinFx fx) {
    if (occasion != SkinOccasion.entrySaved) {
      return;
    }
    // A spray of bits off the committed line's [ ok ].
    final math.Random rnd = fx.random;
    final Offset ok =
        fx.where.origin ??
        fx.where.logButton?.center ??
        Offset(fx.screen.width - 40, fx.screen.height - 118);
    for (int i = 0; i < 14; i++) {
      final double a = -math.pi / 2 + (rnd.nextDouble() - 0.5) * 2.2;
      fx.emit(
        kind: rnd.nextDouble() < 0.6 ? _binary : _hex,
        at: ok,
        velocity:
            Offset(math.cos(a), math.sin(a)) * (80 + rnd.nextDouble() * 200),
        size: 8 + rnd.nextDouble() * 4,
        life: 0.5 + rnd.nextDouble() * 0.5,
        drag: 3,
        delay: fx.where.origin == null ? 0.55 : 0,
      );
    }
  }

  @override
  SkinOverlay? overlayAt(SkinOccasion occasion, SkinOccasionContext where) =>
      switch (occasion) {
        SkinOccasion.launch => const _Boot(),
        SkinOccasion.themeChosen => const _PowerCycle(),
        // The commit line sits just above the bar, wherever the bar is.
        SkinOccasion.entrySaved => _Commit(bar: where.placeBar),
      };

  @override
  bool get animatesDial => true;

  // paintBead's ring follows the beam.
  @override
  bool get animatesBeads => true;

  @override
  int get dialFps => _fps;

  @override
  void paintDial(
    Canvas canvas,
    Rect disc,
    DialPalette palette, {
    double time = 0,
    bool still = false,
  }) => _scope(canvas, disc, still ? null : time);

  // The beam crossing a bead lights a square ring round it that opens and
  // fades: under the bead, which stays the app's own.
  @override
  bool paintBead(
    Canvas canvas,
    Offset centre,
    double angle,
    double radius,
    HabitMark mark,
    DialColors colors, {
    double time = 0,
    bool still = false,
  }) {
    if (still) {
      return false;
    }
    final double since =
        ((_beamAngle(time) - angle) % (2 * math.pi)) /
        (2 * math.pi) *
        _sweepPeriod;
    if (since < 1.4) {
      final double u = since / 1.4;
      final double side = radius * 2 + 4 + 16 * u;
      canvas.drawRect(
        Rect.fromCenter(center: centre, width: side, height: side),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = colors.habit(mark).withValues(alpha: 0.8 * (1 - u)),
      );
    }
    return false;
  }
}

const double _sweepPeriod = 60;

// The beam in canvas radians (0 along +x, clockwise), turning once a minute
// from the top; held at two o'clock when still.
double _beamAngle(double? time) => time == null
    ? -math.pi / 2 + math.pi / 3
    : (time % _sweepPeriod) / _sweepPeriod * 2 * math.pi - math.pi / 2;

// The Log button: the disc in phosphor cells, recorded once per size.
final Map<int, ui.Picture> _discs = <int, ui.Picture>{};

// The Log button as a block cursor: a square of phosphor with the plus cut
// out of it in the tube's black, bracketed, a faint square of glow round it.
void _logBlock(Canvas canvas, Rect r) {
  final double d = r.shortestSide;
  final ui.Picture disc = _discs.putIfAbsent(d.round(), () {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    paintTermLogBlock(Canvas(rec), d);
    return rec.endRecording();
  });
  canvas.save();
  canvas.translate(r.center.dx.roundToDouble(), r.center.dy.roundToDouble());
  canvas.drawPicture(disc);
  canvas.restore();
}

// The bar's status line: a green band across, the top rule lit, the session
// name in the corner.
void _statusLine(Canvas canvas, Rect r) {
  termHLine(
    canvas,
    r.left,
    r.right,
    r.top,
    1,
    Paint()..color = _ink.phosphor.withValues(alpha: 0.55),
  );
  canvas.drawRect(
    Rect.fromLTWH(r.left, r.top + 1, r.width, 3),
    Paint()..color = _ink.phosphor.withValues(alpha: 0.07),
  );
}

// The dial as a scope: range rings and a crosshair in dots, the afterglow
// of a sweep, and the beam, recorded once per size.
final Map<int, _Scope> _scopes = <int, _Scope>{};

void _scope(Canvas canvas, Rect disc, double? time) {
  final double radius = disc.width / 2;
  final _Scope scope = _scopes.putIfAbsent(
    radius.round(),
    () => _Scope(radius),
  );
  canvas.save();
  canvas.translate(disc.center.dx, disc.center.dy);
  canvas.drawPicture(scope.rings);
  canvas.rotate(_beamAngle(time));
  canvas.drawPath(scope.wedge, scope.glow);
  canvas.drawLine(Offset.zero, Offset(radius, 0), scope.beamGlow);
  canvas.drawLine(Offset.zero, Offset(radius, 0), scope.beam);
  canvas.restore();
}

// Range rings and a crosshair in dots, recorded once; the sweep's
// afterglow trails anticlockwise behind a beam along +x.
class _Scope {
  _Scope(double radius)
    : rings = _rings(radius),
      wedge = Path()
        ..moveTo(0, 0)
        ..lineTo(radius, 0)
        ..arcTo(
          Rect.fromCircle(center: Offset.zero, radius: radius),
          0,
          -_trail,
          false,
        )
        ..close();

  static const double _trail = math.pi * 0.42;

  final ui.Picture rings;
  final Path wedge;
  final Paint glow = Paint()
    ..shader = ui.Gradient.sweep(
      Offset.zero,
      <Color>[
        _ink.phosphor.withValues(alpha: 0),
        _ink.phosphor.withValues(alpha: 0.05),
        _ink.phosphor.withValues(alpha: 0.3),
      ],
      const <double>[0, 0.6, 1],
      TileMode.clamp,
      2 * math.pi - _trail,
      2 * math.pi,
    );
  final Paint beamGlow = Paint()
    ..strokeWidth = 5
    ..color = _ink.phosphor.withValues(alpha: 0.18);
  final Paint beam = Paint()
    ..strokeWidth = 1.4
    ..color = _ink.hot.withValues(alpha: 0.9);

  static ui.Picture _rings(double radius) {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    final Paint dot = Paint()..color = _ink.phosphor.withValues(alpha: 0.22);
    for (final double f in <double>[0.36, 0.68]) {
      final double rr = radius * f;
      final int steps = (2 * math.pi * rr / 5).floor();
      for (int i = 0; i < steps; i++) {
        final double a = i / steps * 2 * math.pi;
        c.drawRect(
          Rect.fromCenter(
            center: Offset(math.cos(a), math.sin(a)) * rr,
            width: 1.2,
            height: 1.2,
          ),
          dot,
        );
      }
    }
    for (double d = -radius; d <= radius; d += 5) {
      c.drawRect(Rect.fromLTWH(d, -0.6, 1.2, 1.2), dot);
      c.drawRect(Rect.fromLTWH(-0.6, d, 1.2, 1.2), dot);
    }
    return rec.endRecording();
  }
}

// One rate for the rain, the glass and the scope: the clock beats at the
// fastest rate on screen, so a faster one would set the whole screen's.
// Nothing here steps more than ten times a second.
const int _fps = 15;

// The ground: the tube, its bloom and the glyph rain.
class _Rain extends SkinLayer {
  const _Rain();

  static final TermBackdrop _rain = TermBackdrop(seed: 7);

  @override
  bool get animated => true;

  @override
  int get fps => _fps;

  @override
  bool get hasStatic => true;

  // A flat fill and a wide soft gradient.
  @override
  double get bakeScale => 0.5;

  @override
  void paintStatic(Canvas canvas, Size size, SkinLayerState state) =>
      _rain.paintGround(canvas, size);

  @override
  void paint(Canvas canvas, Size size, SkinLayerState state) =>
      _rain.paintRain(canvas, size, state.time, opacity: state.still ? 0.7 : 1);
}

// The glass: scanlines, vignette, and while motion is allowed the refresh
// band and the odd dip.
class _Glass extends SkinLayer {
  const _Glass();

  static final CrtVeil _veil = CrtVeil();

  @override
  bool get animated => true;

  @override
  int get fps => _fps;

  @override
  bool get hasStatic => true;

  @override
  void paintStatic(Canvas canvas, Size size, SkinLayerState state) =>
      _veil.paintGlass(canvas, size);

  // Rounded up to a whole millisecond, so a rest never ends just short of
  // the band and has to be taken again.
  @override
  Duration? nextActiveIn(double time) =>
      Duration(milliseconds: (_veil.nextMove(time) * 1000).ceil());

  @override
  void paint(Canvas canvas, Size size, SkinLayerState state) {
    if (!state.still) {
      _veil.paintBeam(canvas, size, state.time);
    }
  }
}

// A pushed page types itself in, line by line from the top, over the old one.
class _TypeIn extends PageTransitionsBuilder {
  const _TypeIn();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final bool reduced = MediaQuery.disableAnimationsOf(context);
    // However long the route runs, the typing takes its first 180 ms; under
    // reduce motion the page fades in over its first 150 ms.
    final int ms = math.max(1, route.transitionDuration.inMilliseconds);
    Widget page(Animation<double> a) => reduced
        ? FadeTransition(
            opacity: CurvedAnimation(
              parent: a,
              curve: Interval(0, math.min(1, 150 / ms)),
            ),
            child: child,
          )
        : _TypeInView(
            progress: CurvedAnimation(
              parent: a,
              curve: Interval(0, math.min(1, 180 / ms)),
            ),
            child: child,
          );
    if (Theme.of(context).platform != TargetPlatform.iOS ||
        route.fullscreenDialog) {
      return page(animation);
    }
    // The iOS back swipe lives only inside CupertinoRouteTransitionMixin, as
    // in DialPageTransitionsBuilder: held still at rest, following the finger
    // while a swipe moves it.
    final bool swiping = route.popGestureInProgress;
    return IgnorePointer(
      ignoring:
          reduced && !swiping && animation.status == AnimationStatus.reverse,
      child: CupertinoRouteTransitionMixin.buildPageTransitions<T>(
        route,
        context,
        swiping ? animation : kAlwaysCompleteAnimation,
        swiping && !reduced ? secondaryAnimation : kAlwaysDismissedAnimation,
        page(swiping ? kAlwaysCompleteAnimation : animation),
      ),
    );
  }
}

class _TypeInView extends AnimatedWidget {
  const _TypeInView({required this.progress, required this.child})
    : super(listenable: progress);

  final Animation<double> progress;
  final Widget child;

  static const double _line = 18;

  @override
  Widget build(BuildContext context) {
    final double p = progress.value;
    if (p >= 1) {
      return child;
    }
    return CustomPaint(
      foregroundPainter: _CursorPainter(p),
      child: ClipPath(clipper: _Written(p), child: child),
    );
  }
}

class _Written extends CustomClipper<Path> {
  _Written(this.p);
  final double p;

  @override
  Path getClip(Size size) {
    final int total = (size.height / _TypeInView._line).ceil();
    final double head = p * total;
    final int rows = head.floor();
    final double y = rows * _TypeInView._line;
    return Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, y))
      ..addRect(
        Rect.fromLTWH(0, y, (head - rows) * size.width, _TypeInView._line),
      );
  }

  @override
  bool shouldReclip(_Written old) => old.p != p;
}

class _CursorPainter extends CustomPainter {
  _CursorPainter(this.p);
  final double p;

  @override
  void paint(Canvas canvas, Size size) {
    if (p <= 0) {
      return;
    }
    const double line = _TypeInView._line;
    final int total = (size.height / line).ceil();
    final double head = p * total;
    final int rows = head.floor();
    final Rect cursor = Rect.fromLTWH(
      ((head - rows) * size.width).roundToDouble(),
      rows * line + 2,
      line * 0.55,
      line - 4,
    );
    canvas.drawRect(
      cursor.inflate(3),
      Paint()..color = _ink.phosphor.withValues(alpha: 0.25),
    );
    canvas.drawRect(cursor, Paint()..color = _ink.hot);
  }

  @override
  bool shouldRepaint(_CursorPainter old) => old.p != p;
}

// The place switch: the old place's picture, then one torn frame, then
// the new place alone. The new place is always in the tree, under it.
class _Reveal extends AnimatedWidget {
  const _Reveal({
    required this.t,
    required this.incoming,
    required this.outgoing,
  }) : super(listenable: t);

  final Animation<double> t;
  final Widget incoming;
  final ui.Image outgoing;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: <Widget>[
      incoming,
      Positioned.fill(
        child: IgnorePointer(
          child: CustomPaint(painter: _RevealPainter(t.value, outgoing)),
        ),
      ),
    ],
  );
}

class _RevealPainter extends CustomPainter {
  _RevealPainter(this.v, this.outgoing);
  final double v;
  final ui.Image outgoing;

  @override
  void paint(Canvas canvas, Size size) {
    if (v >= 0.67) {
      return;
    }
    final Rect src = Rect.fromLTWH(
      0,
      0,
      outgoing.width.toDouble(),
      outgoing.height.toDouble(),
    );
    final Paint image = Paint()..filterQuality = FilterQuality.low;
    if (v < 0.34) {
      canvas.drawImageRect(outgoing, src, Offset.zero & size, image);
      return;
    }
    // Bands of the old place left behind, thrown sideways.
    final math.Random rnd = math.Random(5);
    final double k = outgoing.height / size.height;
    for (int i = 0; i < 5; i++) {
      final double y = rnd.nextDouble() * size.height;
      final double h = 6 + rnd.nextDouble() * 50;
      final double dx = (rnd.nextDouble() - 0.5) * 70;
      canvas.drawImageRect(
        outgoing,
        Rect.fromLTWH(0, y * k, src.width, h * k),
        Rect.fromLTWH(dx, y, size.width, h),
        image,
      );
    }
    final Paint invert = Paint()
      ..blendMode = BlendMode.difference
      ..color = _ink.phosphor;
    for (int i = 0; i < 4; i++) {
      final double y = rnd.nextDouble() * size.height;
      canvas.drawRect(
        Rect.fromLTWH(
          (rnd.nextDouble() - 0.5) * 60,
          y,
          size.width,
          2 + rnd.nextDouble() * 14,
        ),
        invert,
      );
    }
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..blendMode = BlendMode.plus
        ..color = _ink.red.withValues(alpha: 0.1),
    );
  }

  @override
  bool shouldRepaint(_RevealPainter old) =>
      old.v != v || !identical(old.outgoing, outgoing);
}

// Launch: the boot log, then the beam wipes down onto the app.
class _Boot extends SkinOverlay {
  const _Boot();

  @override
  Duration get duration => TermBoot.length;

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) =>
      TermBoot.paint(canvas, size, t, _text);
}

// Theme chosen: the old picture shrinks to a line and a dot, the tube goes
// dark, the new theme swaps in, and the picture opens from a green line.
class _PowerCycle extends SkinOverlay {
  const _PowerCycle();

  @override
  Duration get duration => TermPowerCycle.length;

  @override
  Duration get swapAfter => const Duration(milliseconds: 560);

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) {
    final Offset c = size.center(Offset.zero);
    final Paint black = Paint()..color = const Color(0xFF000000);
    double open;
    if (t < 0.2) {
      open = 1 - Curves.easeInCubic.transform(t / 0.2);
    } else if (t < 0.6) {
      open = 0;
    } else {
      open = Curves.easeOutCubic.transform(((t - 0.6) / 0.18).clamp(0, 1));
    }
    final double h = size.height * open / 2;
    // The tube outside the slit the picture shows through.
    canvas.drawRect(Rect.fromLTRB(0, 0, size.width, c.dy - h), black);
    canvas.drawRect(Rect.fromLTRB(0, c.dy + h, size.width, size.height), black);
    if (t < 0.2) {
      canvas.drawRect(
        Rect.fromLTRB(0, c.dy - h, size.width, c.dy + h),
        Paint()..color = Color.fromRGBO(255, 255, 255, 0.85 * t / 0.2),
      );
    } else if (t < 0.6) {
      canvas.drawRect(Rect.fromLTRB(0, c.dy - 1, size.width, c.dy + 1), black);
      final double u = (t - 0.2) / 0.4;
      // Collapse to a dot, dark, then the green dot and line.
      TermPowerCycle.paint(
        canvas,
        size,
        0.2 + u * 0.4,
        (Canvas _) {},
        (Canvas _) {},
      );
    } else {
      final double over = 1 - ((t - 0.62) / 0.16).clamp(0.0, 1.0);
      canvas.drawRect(
        Rect.fromLTRB(0, c.dy - h, size.width, c.dy + h),
        Paint()
          ..blendMode = BlendMode.plus
          ..color = _ink.phosphor.withValues(alpha: 0.5 * over * over),
      );
      if (open < 1) {
        canvas.drawRect(
          Rect.fromCenter(center: c, width: size.width, height: 2),
          Paint()..color = _ink.hot.withValues(alpha: 1 - open),
        );
      }
    }
  }
}

// Entry saved: the commit line at the foot of the window.
// Entry saved: the message goes into the tmux status line, either side of
// the Log button, so it never lands on the undo bar above. With no bar on
// screen (the Mac's rail), the commit line types itself at the window's
// foot.
class _Commit extends SkinOverlay {
  const _Commit({this.bar});

  final Rect? bar;

  @override
  Duration get duration => TermCommit.length;

  @override
  void paint(Canvas canvas, Size size, double t, DialPalette palette) {
    final Rect? b = bar;
    if (b == null) {
      TermCommit.paint(canvas, size, t, _text, bottom: 24, seed: 9);
      return;
    }
    // The windows' row: PlaceBar's button, 6 pt padding round a 32 pt pill,
    // 3 pt and the label's line, under the bar's top rule.
    final double scale = TerminalSkin._textScale();
    TermStatusMessage.paint(
      canvas,
      b,
      b.top + 3 + (47 + 16 * scale) / 2,
      t,
      _text,
      scale: scale,
      seed: 9,
    );
  }
}
