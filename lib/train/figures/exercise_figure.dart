import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/figure_marks.dart';
import 'package:tracker/design/skins/skin.dart';

import 'figures.dart';
import 'pose.dart';

/// Ids every figure has a drawing for, in the order the contact sheet shows them.
final List<String> figureIds = List<String>.unmodifiable(figureDefs.keys);

FigureDef _def(String id) => figureDefs[id] ?? figureDefs['generic']!;

/// An animated drawing of how an exercise moves, looping at the movement's own tempo.
///
/// A new [figure] cross-fades in over the old one, so one widget can step through several moves.
class ExerciseFigure extends StatefulWidget {
  const ExerciseFigure({
    super.key,
    required this.figure,
    this.size = 220,
    this.width,
    this.animate = true,
    this.rests = false,
    this.accent,
  });

  /// One of [figureIds]; an unknown id draws 'generic'.
  final String figure;

  /// The height it paints in, and the width unless [width] is given.
  final double size;
  final double? width;

  /// False, or with animations disabled, it shows the key pose still.
  final bool animate;

  /// It moves for [moves] each time it comes on screen, then holds its key pose: for a page that is left open, where
  /// the player's figure goes on as long as the step does.
  final bool rests;

  static const Duration moves = Duration(seconds: 40);

  /// The working segments' colour; the theme's primary when null.
  final Color? accent;

  @override
  State<ExerciseFigure> createState() => _ExerciseFigureState();
}

class _ExerciseFigureState extends State<ExerciseFigure> {
  // Keys the switcher's child by each change, not by id, so A, B, A inside one fade never holds two equal keys.
  int _change = 0;

  @override
  void didUpdateWidget(ExerciseFigure old) {
    super.didUpdateWidget(old);
    if (old.figure != widget.figure) _change++;
  }

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: MediaQuery.disableAnimationsOf(context)
        ? const Duration(milliseconds: 150)
        : const Duration(milliseconds: 320),
    switchInCurve: Curves.easeOut,
    switchOutCurve: Curves.easeIn,
    child: _FigureLoop(
      key: ValueKey<int>(_change),
      figure: widget.figure,
      size: widget.size,
      width: widget.width,
      animate: widget.animate,
      rests: widget.rests,
      accent: widget.accent,
    ),
  );
}

class _FigureLoop extends StatefulWidget {
  const _FigureLoop({
    super.key,
    required this.figure,
    required this.size,
    required this.width,
    required this.animate,
    required this.rests,
    required this.accent,
  });

  final String figure;
  final double size;
  final double? width;
  final bool animate;
  final bool rests;
  final Color? accent;

  @override
  State<_FigureLoop> createState() => _FigureLoopState();
}

class _FigureLoopState extends State<_FigureLoop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: Duration(
      milliseconds: (_def(widget.figure).seconds * 1000).round(),
    ),
  );

  bool _on = false;
  bool _rested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Back on screen: a figure that had come to rest moves again.
    final bool on = TickerMode.valuesOf(context).enabled;
    if (on && !_on) _rested = false;
    _on = on;
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  Future<void> _play() async {
    if (!widget.rests) {
      unawaited(_loop.repeat());
      return;
    }
    final FigureDef def = _def(widget.figure);
    final int loops =
        (ExerciseFigure.moves.inMilliseconds / (def.seconds * 1000)).ceil();
    try {
      await _loop.repeat(count: loops).orCancel;
      _loop.value = 0;
      await _loop
          .animateTo(def.still, duration: _loop.duration! * def.still)
          .orCancel;
    } on TickerCanceled {
      return;
    }
    if (mounted) setState(() => _rested = true);
  }

  @override
  Widget build(BuildContext context) {
    final bool moving =
        widget.animate && !_rested && !MediaQuery.disableAnimationsOf(context);
    if (moving && !_loop.isAnimating) {
      unawaited(_play());
    } else if (!moving && _loop.isAnimating) {
      _loop.stop();
    }
    if (!moving) {
      return ExerciseFigureFrame(
        figure: widget.figure,
        size: widget.size,
        width: widget.width,
        accent: widget.accent,
      );
    }
    // Drawn thirty times a second whatever the display's rate: a lit figure is blurred on every frame it is drawn.
    final double frames = _def(widget.figure).seconds * 30;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _loop,
        builder: (BuildContext context, Widget? _) => ExerciseFigureFrame(
          figure: widget.figure,
          size: widget.size,
          width: widget.width,
          t: (_loop.value * frames).floorToDouble() / frames,
          accent: widget.accent,
        ),
      ),
    );
  }
}

/// One frame of a figure's loop: [t] from 0 to 1, or its still pose when null.
class ExerciseFigureFrame extends StatelessWidget {
  const ExerciseFigureFrame({
    super.key,
    required this.figure,
    this.size = 220,
    this.width,
    this.t,
    this.accent,
  });

  final String figure;
  final double size;
  final double? width;
  final double? t;

  /// The working segments' colour; the theme's primary when null.
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final FigureDef def = _def(figure);
    return CustomPaint(
      size: Size(width ?? size, size),
      painter: _FigurePainter(
        figure: figure,
        def: def,
        skin: Skin.of(context),
        t: t ?? def.still,
        body: scheme.onSurface,
        accent: accent ?? scheme.primary,
        prop: scheme.outline,
        ground: scheme.surface,
      ),
    );
  }
}

final Map<String, Rect> _bounds = <String, Rect>{};

Rect _boundsOf(String id, FigureDef def) => _bounds.putIfAbsent(id, () {
  double l = double.infinity, b = double.infinity;
  double r = -double.infinity, top = -double.infinity;
  for (int i = 0; i < 24; i++) {
    for (final Offset p in def.rig(i / 24).points) {
      l = math.min(l, p.dx);
      r = math.max(r, p.dx);
      b = math.min(b, p.dy);
      top = math.max(top, p.dy);
    }
  }
  if (def.floor) b = math.min(b, 0);
  final Rect body = Rect.fromLTRB(l, b, r, top + Bones.headRadius);
  return def.extent == null ? body : body.expandToInclude(def.extent!);
});

class _FigurePainter extends CustomPainter {
  _FigurePainter({
    required this.figure,
    required this.def,
    required this.skin,
    required this.t,
    required this.body,
    required this.accent,
    required this.prop,
    required this.ground,
  });

  final String figure;
  final FigureDef def;
  final Skin skin;
  final double t;
  final Color body, accent, prop, ground;

  @override
  void paint(Canvas canvas, Size size) {
    final List<FigureMark> marks = figureMarks(figure, def, t, size);
    if (skin.paintFigure(canvas, size, marks)) return;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (int i = 0; i < marks.length;) {
      final FigureMark first = marks[i];
      int end = i + 1;
      while (end < marks.length &&
          marks[end].ink == first.ink &&
          marks[end].alpha == first.alpha) {
        end++;
      }
      // What it holds is see-through as one thing: its parts never darken where they cross.
      final bool layered = first.ink == FigureInk.prop && end - i > 1;
      if (layered) {
        canvas.saveLayer(
          null,
          Paint()..color = prop.withValues(alpha: prop.a * first.alpha),
        );
      }
      for (; i < end; i++) {
        _ink(canvas, marks[i], solid: layered);
      }
      if (layered) canvas.restore();
    }
    canvas.restore();
  }

  // The app's own ink. A limb is mixed with the ground rather than drawn see-through, so joints never darken.
  void _ink(Canvas canvas, FigureMark m, {required bool solid}) {
    Color mixed(Color c) =>
        Color.alphaBlend(c.withValues(alpha: m.alpha), ground);
    final Color color = switch (m.ink) {
      FigureInk.body => mixed(body),
      FigureInk.hot => mixed(accent),
      FigureInk.prop => prop.withValues(alpha: solid ? 1 : prop.a * m.alpha),
      FigureInk.trace || FigureInk.glow => accent.withValues(alpha: m.alpha),
    };
    final Path path = m.path;
    if (m.box != null) {
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.18));
    }
    if (m.fill) canvas.drawPath(path, Paint()..color = color);
    if (m.fill && m.ink == FigureInk.body) return;
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = m.width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_FigurePainter old) =>
      old.t != t ||
      old.figure != figure ||
      old.skin != skin ||
      old.body != body ||
      old.accent != accent ||
      old.prop != prop ||
      old.ground != ground;
}

/// What the figure draws at [t] of its loop, in paint order, fitted to [size].
List<FigureMark> figureMarks(
  String figure,
  FigureDef def,
  double t,
  Size size,
) {
  final Rect world = _boundsOf(figure, def);
  final double side = size.shortestSide;
  // The same size of person in every figure, unless its width or its height would not fit.
  final double scale = math.min(
    side / 2.2,
    math.min(
      size.width / (world.width + 0.35),
      size.height / (world.height + 0.35),
    ),
  );
  final Offset centre = world.center;
  Offset map(Offset p) => Offset(
    size.width / 2 + (p.dx - centre.dx) * scale,
    size.height / 2 - (p.dy - centre.dy) * scale,
  );
  final double stroke = side * 0.034;
  final Rig r = def.rig(t);
  final List<FigureMark> marks = <FigureMark>[];
  final _Props props = _Props(marks, map, scale, stroke * 0.55);

  if (def.floor) {
    final double y = map(Offset.zero).dy + stroke * 0.5;
    marks.add(
      FigureMark.run(
        <Offset>[Offset(stroke, y), Offset(size.width - stroke, y)],
        ink: FigureInk.prop,
        width: stroke * 0.4,
      ),
    );
    if (def.scroll > 0) {
      final double step = 0.5 * scale;
      final double shift = (t * def.scroll * scale) % step;
      for (double x = -shift; x < size.width + step; x += step) {
        final double from = x.clamp(0, size.width).toDouble();
        final double to = (x + step * 0.3).clamp(0, size.width).toDouble();
        if (to <= from) continue;
        marks.add(
          FigureMark.run(
            <Offset>[
              Offset(from, y + stroke * 0.8),
              Offset(to, y + stroke * 0.8),
            ],
            ink: FigureInk.prop,
            alpha: 0.5,
            width: stroke * 0.4,
          ),
        );
      }
    }
  }
  def.back?.call(props, r, t);

  if (def.trace case final String trace) {
    for (final String joint in <String>[
      trace,
      if (def.frontView) '${trace}2',
    ]) {
      marks.add(
        FigureMark.run(
          <Offset>[for (int i = 0; i <= 48; i++) map(def.rig(i / 48)[joint])],
          ink: FigureInk.trace,
          alpha: 0.35,
          width: stroke * 0.3,
        ),
      );
    }
  }

  final List<(String, String, String, bool)> segs =
      <(String, String, String, bool)>[];
  void seg(String name, String a, String b, {bool far = false}) {
    // A limb hidden behind the body has no joints.
    if (!r.j.containsKey(a) || !r.j.containsKey(b)) return;
    segs.add((name, a, b, far && !def.frontView));
  }

  String root(String joint, String fallback) =>
      r.j.containsKey(joint) ? joint : fallback;

  void leg(String s, {bool far = false}) {
    seg('thigh$s', root('legRoot$s', 'hip'), 'knee$s', far: far);
    seg('shin$s', 'knee$s', 'ankle$s', far: far);
    seg('foot$s', 'heel$s', 'toe$s', far: far);
  }

  void arm(String s, {bool far = false}) {
    seg('upper$s', root('armRoot$s', 'shoulder'), 'elbow$s', far: far);
    seg('fore$s', 'elbow$s', 'wrist$s', far: far);
  }

  void draw(List<(String, String, String, bool)> list) {
    for (final (String name, String a, String b, bool far) in list) {
      final bool hot = def.highlight.contains(name);
      marks.add(
        FigureMark.run(
          <Offset>[map(r[a]), map(r[b])],
          ink: hot ? FigureInk.hot : FigureInk.body,
          alpha: switch ((hot, far)) {
            (true, false) => 1,
            (false, false) => 0.62,
            (true, true) => 0.42,
            (false, true) => 0.26,
          },
          width: stroke,
          far: far,
        ),
      );
    }
  }

  arm('2', far: true);
  leg('2', far: true);
  leg('');
  seg('torso', 'hip', 'shoulder');
  if (def.frontView) {
    seg('torso', 'legRoot2', 'legRoot');
    seg('torso', 'armRoot2', 'armRoot');
  }
  seg('neck', 'shoulder', 'neck');
  final List<(String, String, String, bool)> behind = segs.toList();
  segs.clear();
  arm('');

  // A held position's working segments swell and fade with its breath, under the whole body.
  final double glow = def.pulse?.call(t) ?? 0;
  if (glow > 0) {
    for (final (String name, String a, String b, bool far)
        in <(String, String, String, bool)>[...behind, ...segs]) {
      if (!def.highlight.contains(name)) continue;
      marks.add(
        FigureMark.run(
          <Offset>[map(r[a]), map(r[b])],
          ink: FigureInk.glow,
          alpha: (0.1 + 0.3 * glow) * (far ? 0.5 : 1),
          width: stroke * (1.9 + 1.1 * glow),
          far: far,
        ),
      );
    }
  }
  draw(behind);
  marks.add(
    FigureMark.circle(
      map(r['head']),
      (Bones.headRadius + 0.02) * scale,
      ink: FigureInk.body,
      alpha: 0.62,
      width: stroke,
      fill: true,
    ),
  );
  draw(segs);
  def.front?.call(props, r, t);
  return marks;
}

class _Props implements PropCanvas {
  _Props(this.marks, this.map, this.scale, this.stroke);

  final List<FigureMark> marks;
  final Offset Function(Offset) map;
  final double scale, stroke;

  @override
  void line(Offset a, Offset b, {double weight = 1, bool faint = false}) =>
      marks.add(
        FigureMark.run(
          <Offset>[map(a), map(b)],
          ink: FigureInk.prop,
          alpha: faint ? 0.45 : 1,
          width: stroke * weight,
        ),
      );

  @override
  void circle(Offset c, double r, {bool fill = true}) => marks.add(
    FigureMark.circle(
      map(c),
      r * scale,
      ink: FigureInk.prop,
      width: stroke,
      fill: fill,
    ),
  );

  @override
  void box(Rect r, {double radius = 0.03}) => marks.add(
    FigureMark.box(
      Rect.fromPoints(map(r.topLeft), map(r.bottomRight)),
      radius * scale,
      ink: FigureInk.prop,
      width: stroke,
    ),
  );

  @override
  void path(
    List<Offset> points, {
    bool faint = false,
    bool close = false,
    bool hot = false,
  }) => marks.add(
    FigureMark.run(
      <Offset>[for (final Offset p in points) map(p)],
      ink: hot ? FigureInk.hot : FigureInk.prop,
      alpha: faint ? 0.45 : 1,
      width: stroke,
      closed: close,
    ),
  );
}
