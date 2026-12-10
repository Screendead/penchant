import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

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
    this.animate = true,
    this.accent,
  });

  /// One of [figureIds]; an unknown id draws 'generic'.
  final String figure;

  /// The width and height of the square it paints in.
  final double size;

  /// False, or with animations disabled, it shows the key pose still.
  final bool animate;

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
      animate: widget.animate,
      accent: widget.accent,
    ),
  );
}

class _FigureLoop extends StatefulWidget {
  const _FigureLoop({
    super.key,
    required this.figure,
    required this.size,
    required this.animate,
    required this.accent,
  });

  final String figure;
  final double size;
  final bool animate;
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

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool moving =
        widget.animate && !MediaQuery.disableAnimationsOf(context);
    if (moving && !_loop.isAnimating) {
      _loop.repeat();
    } else if (!moving && _loop.isAnimating) {
      _loop.stop();
    }
    if (!moving) {
      return ExerciseFigureFrame(
        figure: widget.figure,
        size: widget.size,
        accent: widget.accent,
      );
    }
    return AnimatedBuilder(
      animation: _loop,
      builder: (BuildContext context, Widget? _) => ExerciseFigureFrame(
        figure: widget.figure,
        size: widget.size,
        t: _loop.value,
        accent: widget.accent,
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
    this.t,
    this.accent,
  });

  final String figure;
  final double size;
  final double? t;

  /// The working segments' colour; the theme's primary when null.
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final FigureDef def = _def(figure);
    return CustomPaint(
      size: Size.square(size),
      painter: _FigurePainter(
        figure: figure,
        def: def,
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
    required this.t,
    required this.body,
    required this.accent,
    required this.prop,
    required this.ground,
  });

  final String figure;
  final FigureDef def;
  final double t;
  final Color body, accent, prop, ground;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect world = _boundsOf(figure, def);
    final double span = math.max(
      2.2,
      math.max(world.width, world.height) + 0.35,
    );
    final double scale = size.width / span;
    final Offset centre = world.center;
    Offset map(Offset p) => Offset(
      size.width / 2 + (p.dx - centre.dx) * scale,
      size.height / 2 - (p.dy - centre.dy) * scale,
    );

    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final double stroke = size.width * 0.034;
    final Rig r = def.rig(t);
    final _Props props = _Props(canvas, map, scale, prop, stroke * 0.55);

    if (def.floor) {
      final Paint floor = Paint()
        ..color = prop
        ..strokeWidth = stroke * 0.4
        ..strokeCap = StrokeCap.round;
      final double y = map(Offset.zero).dy + stroke * 0.5;
      canvas.drawLine(Offset(stroke, y), Offset(size.width - stroke, y), floor);
      if (def.scroll > 0) {
        final Paint mark = floor..color = prop.withValues(alpha: 0.5);
        final double step = 0.5 * scale;
        final double shift = (t * def.scroll * scale) % step;
        for (double x = -shift; x < size.width + step; x += step) {
          canvas.drawLine(
            Offset(x, y + stroke * 0.8),
            Offset(x + step * 0.3, y + stroke * 0.8),
            mark,
          );
        }
      }
    }
    def.back?.call(props, r, t);

    if (def.trace != null) {
      final Path path = Path();
      for (int i = 0; i <= 48; i++) {
        final Offset p = map(def.rig(i / 48)[def.trace!]);
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      if (def.frontView) {
        for (int i = 0; i <= 48; i++) {
          final Offset p = map(def.rig(i / 48)['${def.trace!}2']);
          i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = accent.withValues(alpha: 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke * 0.3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    final double glow = def.pulse?.call(t) ?? 0;
    final List<(String, String, String, bool)> segs =
        <(String, String, String, bool)>[];
    void seg(String name, String a, String b, {bool far = false}) =>
        segs.add((name, a, b, far && !def.frontView));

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
        final double alpha = switch ((hot, far)) {
          (true, false) => 1,
          (false, false) => 0.62,
          (true, true) => 0.42,
          (false, true) => 0.26,
        };
        canvas.drawLine(
          map(r[a]),
          map(r[b]),
          Paint()
            ..color = Color.alphaBlend(
              (hot ? accent : body).withValues(alpha: alpha),
              ground,
            )
            ..strokeWidth = stroke
            ..strokeCap = StrokeCap.round,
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
    if (glow > 0) {
      for (final (String name, String a, String b, bool far)
          in <(String, String, String, bool)>[...behind, ...segs]) {
        if (!def.highlight.contains(name)) continue;
        canvas.drawLine(
          map(r[a]),
          map(r[b]),
          Paint()
            ..color = accent.withValues(
              alpha: (0.1 + 0.3 * glow) * (far ? 0.5 : 1),
            )
            ..strokeWidth = stroke * (1.9 + 1.1 * glow)
            ..strokeCap = StrokeCap.round,
        );
      }
    }
    draw(behind);
    canvas.drawCircle(
      map(r['head']),
      (Bones.headRadius + 0.02) * scale,
      Paint()..color = Color.alphaBlend(body.withValues(alpha: 0.62), ground),
    );
    draw(segs);
    def.front?.call(props, r, t);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FigurePainter old) =>
      old.t != t ||
      old.figure != figure ||
      old.body != body ||
      old.accent != accent ||
      old.prop != prop ||
      old.ground != ground;
}

class _Props implements PropCanvas {
  _Props(this.canvas, this.map, this.scale, this.color, this.stroke);

  final Canvas canvas;
  final Offset Function(Offset) map;
  final double scale, stroke;
  final Color color;

  Paint _line(double weight, bool faint) => Paint()
    ..color = faint ? color.withValues(alpha: 0.45) : color
    ..style = PaintingStyle.stroke
    ..strokeWidth = stroke * weight
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void line(Offset a, Offset b, {double weight = 1, bool faint = false}) =>
      canvas.drawLine(map(a), map(b), _line(weight, faint));

  @override
  void circle(Offset c, double r, {bool fill = true}) {
    if (fill) canvas.drawCircle(map(c), r * scale, Paint()..color = color);
    canvas.drawCircle(map(c), r * scale, _line(1, false));
  }

  @override
  void box(Rect r, {double radius = 0.03}) {
    final Rect rect = Rect.fromPoints(map(r.topLeft), map(r.bottomRight));
    final RRect rr = RRect.fromRectAndRadius(
      rect,
      Radius.circular(radius * scale),
    );
    canvas.drawRRect(rr, Paint()..color = color.withValues(alpha: 0.18));
    canvas.drawRRect(rr, _line(1, false));
  }

  @override
  void path(List<Offset> points, {bool faint = false, bool close = false}) {
    final Path p = Path();
    for (int i = 0; i < points.length; i++) {
      final Offset o = map(points[i]);
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    if (close) p.close();
    canvas.drawPath(p, _line(1, faint));
  }
}
