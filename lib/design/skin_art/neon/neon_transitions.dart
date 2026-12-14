import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:tracker/design/skin_art/neon/neon_palette.dart';
import 'package:tracker/design/skin_art/neon/neon_tube.dart';

// Two transitions, each a pure plan of progress (0..1) and a seed, painted
// either onto a Canvas from two page painters (the render test) or by a
// render object round one route's child (the app).
//
// Page: a VHS swipe. The new page tracks in from the right behind a ragged
// edge of tape noise; bands of the picture slip sideways as the tracking
// hunts, red and cyan fringes split off every edge, and it all settles.
//
// Place switch: a CRT refresh. A hot scan line runs down the screen, the new
// place written above it, the old one below, with a colour fringe at the
// line and a sliver of picture just above it slipping as it is written.

/// The page transition's length, in seconds.
const double neonVhsSeconds = 0.42;

/// The place switch's length, in seconds.
const double neonScanSeconds = 0.3;

/// One horizontal band of the swipe's edge: from top to bottom the new page
/// is shown right of edge.
typedef NeonBand = ({double top, double bottom, double edge});

/// A band of picture slipped sideways by dx.
typedef NeonSlip = ({double top, double bottom, double dx});

/// The VHS swipe at progress p.
@immutable
class NeonVhsFrame {
  const NeonVhsFrame(this.edge, this.slips, this.split, this.drift, this.dim);

  final List<NeonBand> edge;
  final List<NeonSlip> slips;
  // How far apart the red and cyan fringes sit.
  final double split;
  // The old page's slide to the left.
  final double drift;
  // How far the old page has darkened.
  final double dim;
}

double _easeInOut(double t) =>
    t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3) / 2;

NeonVhsFrame neonVhsFrame(double p, Size size, {int seed = 0}) {
  final double k = _easeInOut(p.clamp(0.0, 1.0));
  final double shake = math.sin(math.pi * p.clamp(0.0, 1.0));
  // The tape's tracking changes in steps, not smoothly: 30 a second.
  final int step = (p * neonVhsSeconds * 30).floor();
  final double x = size.width * (1 - k);
  final List<NeonBand> edge = <NeonBand>[];
  double y = 0;
  int i = 0;
  while (y < size.height) {
    final double h = 6 + neonHash(seed * 37 + i * 3) * 34;
    final double jitter =
        (neonHash(seed * 53 + i * 7 + step * 101) - 0.5) * 2 * 30 * shake;
    edge.add((
      top: y,
      bottom: math.min(size.height, y + h),
      edge: (x + jitter).clamp(0.0, size.width),
    ));
    y += h;
    i++;
  }
  final List<NeonSlip> slips = <NeonSlip>[
    for (int s = 0; s < 3; s++)
      (
        top:
            (neonHash(seed * 11 + s) * size.height + p * size.height * 0.9) %
            size.height,
        bottom:
            (neonHash(seed * 11 + s) * size.height + p * size.height * 0.9) %
                size.height +
            10 +
            neonHash(seed * 19 + s) * 30,
        dx: (neonHash(seed * 23 + s + step * 7) - 0.5) * 2 * 26 * shake,
      ),
  ];
  return NeonVhsFrame(edge, slips, 5 * shake, size.width * 0.14 * k, 0.6 * k);
}

final Paint _fx = Paint();

/// Paints one route's side of the swipe: incoming, its page right of the
/// ragged edge; outgoing, its page drifting left and darkening. Both slip in
/// the same bands for the same seed. paintPage paints the whole page.
void paintNeonVhsSide(
  Canvas canvas,
  Size size,
  NeonVhsFrame f, {
  required bool incoming,
  required void Function(Canvas) paintPage,
}) {
  void whole(double dx) {
    if (incoming) {
      for (final NeonBand b in f.edge) {
        if (b.edge >= size.width) {
          continue;
        }
        canvas
          ..save()
          ..clipRect(Rect.fromLTRB(b.edge, b.top, size.width, b.bottom))
          ..translate(dx, 0);
        paintPage(canvas);
        canvas.restore();
      }
    } else {
      canvas
        ..save()
        ..translate(dx - f.drift, 0);
      paintPage(canvas);
      canvas
        ..drawRect(
          Offset.zero & size,
          _fx..color = NeonInk.skyTop.withValues(alpha: f.dim),
        )
        ..restore();
    }
  }

  canvas
    ..save()
    ..clipRect(Offset.zero & size);
  whole(0);
  for (final NeonSlip s in f.slips) {
    if (s.dx.abs() < 0.5) {
      continue;
    }
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(0, s.top, size.width, s.bottom));
    whole(s.dx);
    canvas.restore();
  }
  canvas.restore();
}

/// Paints the swipe from one page to another, each given as a painter of
/// the whole page: both sides and the tape noise.
void paintNeonVhsSwipe(
  Canvas canvas,
  Size size,
  double p, {
  required void Function(Canvas) paintFrom,
  required void Function(Canvas) paintTo,
  int seed = 0,
}) {
  final NeonVhsFrame f = neonVhsFrame(p, size, seed: seed);
  paintNeonVhsSide(canvas, size, f, incoming: false, paintPage: paintFrom);
  paintNeonVhsSide(canvas, size, f, incoming: true, paintPage: paintTo);
  paintNeonVhsNoise(canvas, size, f, p, seed: seed);
}

final Paint _line = Paint()..blendMode = BlendMode.plus;

/// The swipe's tape noise and colour fringes, over both pages: the part a
/// route transition paints on top of its child.
void paintNeonVhsNoise(
  Canvas canvas,
  Size size,
  NeonVhsFrame f,
  double p, {
  int seed = 0,
}) {
  final double shake = math.sin(math.pi * p.clamp(0.0, 1.0));
  if (shake <= 0.001) {
    return;
  }
  for (final NeonBand b in f.edge) {
    if (b.edge <= 0 || b.edge >= size.width) {
      continue;
    }
    final double h = b.bottom - b.top;
    canvas
      ..drawRect(
        Rect.fromLTWH(b.edge - f.split - 1.5, b.top, 3, h),
        _line..color = const Color(0xFFFF2040).withValues(alpha: 0.8 * shake),
      )
      ..drawRect(
        Rect.fromLTWH(b.edge + f.split - 1.5, b.top, 3, h),
        _line..color = NeonInk.cyan.withValues(alpha: 0.8 * shake),
      )
      ..drawRect(
        Rect.fromLTWH(b.edge - 1, b.top, 2, h),
        _line..color = NeonInk.white.withValues(alpha: 0.9 * shake),
      );
  }
  for (final NeonSlip s in f.slips) {
    canvas
      ..drawRect(
        Rect.fromLTWH(0, s.top - 1, size.width, 1.5),
        _line..color = const Color(0xFFFF2040).withValues(alpha: 0.55 * shake),
      )
      ..drawRect(
        Rect.fromLTWH(0, s.bottom, size.width, 1.5),
        _line..color = NeonInk.cyan.withValues(alpha: 0.55 * shake),
      );
  }
  // Dropouts: short white dashes of tape noise, new each tracking step.
  final int step = (p * neonVhsSeconds * 30).floor();
  for (int i = 0; i < 14; i++) {
    final int k = seed * 71 + step * 97 + i * 13;
    final double y = neonHash(k) * size.height;
    final double x = neonHash(k + 1) * size.width;
    final double w = 20 + neonHash(k + 2) * 120;
    canvas.drawRect(
      Rect.fromLTWH(x - w / 2, y, w, 1 + neonHash(k + 3) * 1.5),
      _line
        ..color = NeonInk.white.withValues(
          alpha: 0.4 * shake * neonHash(k + 4),
        ),
    );
  }
}

/// The place switch at progress p: where the scan line is.
double neonScanLine(double p, Size size) {
  final double k = p.clamp(0.0, 1.0);
  // Nearly linear, as a raster is, eased only at its ends.
  return size.height * (0.7 * k + 0.3 * (0.5 - 0.5 * math.cos(math.pi * k)));
}

/// Paints the incoming place's side of the switch: above the scan line,
/// with a sliver just above it slipping sideways as it is written.
void paintNeonScanSide(
  Canvas canvas,
  Size size,
  double p, {
  required void Function(Canvas) paintPage,
}) {
  final double y = neonScanLine(p, size);
  if (y <= 0) {
    return;
  }
  canvas
    ..save()
    ..clipRect(Rect.fromLTRB(0, 0, size.width, y));
  paintPage(canvas);
  canvas.restore();
  final double slip = 7 * math.sin(math.pi * p.clamp(0.0, 1.0));
  if (y > 14 && slip > 0.5) {
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(0, y - 14, size.width, y))
      ..drawRect(
        Rect.fromLTRB(0, y - 14, size.width, y),
        _fx..color = NeonInk.skyTop,
      )
      ..translate(slip, 0);
    paintPage(canvas);
    canvas.restore();
  }
}

/// Paints the place switch from one place to the next.
void paintNeonScanSwitch(
  Canvas canvas,
  Size size,
  double p, {
  required void Function(Canvas) paintFrom,
  required void Function(Canvas) paintTo,
}) {
  canvas
    ..save()
    ..clipRect(Offset.zero & size);
  paintFrom(canvas);
  paintNeonScanSide(canvas, size, p, paintPage: paintTo);
  paintNeonScanBeam(canvas, size, p);
  canvas.restore();
}

/// The scan line itself and its fringe: what a place switch paints on top.
void paintNeonScanBeam(Canvas canvas, Size size, double p) {
  final double y = neonScanLine(p, size);
  final double a = p <= 0 || p >= 1
      ? 0
      : math.min(1, math.min(p * 8, (1 - p) * 6));
  if (a <= 0) {
    return;
  }
  canvas
    ..drawRect(
      Rect.fromLTWH(0, y - 40, size.width, 40),
      _line
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            NeonInk.pink.withValues(alpha: 0),
            NeonInk.pink.withValues(alpha: 0.28 * a),
          ],
        ).createShader(Rect.fromLTWH(0, y - 40, size.width, 40)),
    )
    ..drawRect(
      Rect.fromLTWH(0, y, size.width, 18),
      _line
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[
            NeonInk.cyan.withValues(alpha: 0.22 * a),
            NeonInk.cyan.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromLTWH(0, y, size.width, 18)),
    );
  _line.shader = null;
  canvas
    ..drawRect(
      Rect.fromLTWH(0, y - 4, size.width, 1.5),
      _line..color = const Color(0xFFFF2040).withValues(alpha: 0.85 * a),
    )
    ..drawRect(
      Rect.fromLTWH(0, y + 2.5, size.width, 1.5),
      _line..color = NeonInk.cyan.withValues(alpha: 0.85 * a),
    )
    ..drawRect(
      Rect.fromLTWH(0, y - 1, size.width, 2),
      _line..color = NeonInk.white.withValues(alpha: a),
    );
}

// The widgets paint a snapshot of the route's page (SnapshotWidget), since a
// page cannot be painted twice in one frame as its layers can have only one
// parent; the image can. Where a page cannot be snapshotted (a platform
// view), it is shown in place with only the beam or the noise.

/// A route's side of the VHS swipe; progress runs 0 to 1 on both sides (the
/// outgoing route passes its secondary animation). The incoming side paints
/// the tape noise.
class NeonVhsTransition extends StatefulWidget {
  const NeonVhsTransition({
    super.key,
    required this.progress,
    required this.incoming,
    this.seed = 0,
    required this.child,
  });

  final Animation<double> progress;
  final bool incoming;
  final int seed;
  final Widget child;

  @override
  State<NeonVhsTransition> createState() => _NeonVhsTransitionState();
}

class _NeonVhsTransitionState extends State<NeonVhsTransition> {
  final SnapshotController _controller = SnapshotController();
  late final _VhsPainter _painter = _VhsPainter(widget);

  @override
  void initState() {
    super.initState();
    widget.progress.addListener(_tick);
    _tick();
  }

  @override
  void didUpdateWidget(NeonVhsTransition old) {
    super.didUpdateWidget(old);
    if (old.progress != widget.progress) {
      old.progress.removeListener(_tick);
      widget.progress.addListener(_tick);
    }
    _painter.widget = widget;
    _tick();
  }

  void _tick() {
    final double p = widget.progress.value;
    _controller.allowSnapshotting = p > 0 && p < 1;
    _painter.changed();
  }

  @override
  void dispose() {
    widget.progress.removeListener(_tick);
    _controller.dispose();
    _painter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SnapshotWidget(
    controller: _controller,
    painter: _painter,
    mode: SnapshotMode.permissive,
    child: widget.child,
  );
}

class _VhsPainter extends SnapshotPainter {
  _VhsPainter(this.widget);

  NeonVhsTransition widget;

  void changed() => notifyListeners();

  bool get _hidden {
    final double p = widget.progress.value;
    return widget.incoming ? p <= 0 : p >= 1;
  }

  @override
  void paintSnapshot(
    PaintingContext context,
    Offset offset,
    Size size,
    ui.Image image,
    Size sourceSize,
    double pixelRatio,
  ) {
    if (_hidden) {
      return;
    }
    final double p = widget.progress.value;
    final NeonVhsFrame f = neonVhsFrame(p, size, seed: widget.seed);
    final Rect src = Offset.zero & Size(image.width + 0.0, image.height + 0.0);
    final Canvas canvas = context.canvas
      ..save()
      ..translate(offset.dx, offset.dy);
    paintNeonVhsSide(
      canvas,
      size,
      f,
      incoming: widget.incoming,
      paintPage: (Canvas c) =>
          c.drawImageRect(image, src, Offset.zero & size, _image),
    );
    if (widget.incoming) {
      paintNeonVhsNoise(canvas, size, f, p, seed: widget.seed);
    }
    canvas.restore();
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset,
    Size size,
    PaintingContextCallback painter,
  ) {
    if (_hidden) {
      return;
    }
    painter(context, offset);
  }

  @override
  bool shouldRepaint(covariant _VhsPainter oldPainter) => true;
}

/// The place switch round the incoming place: written in above the scan
/// line, with the beam on top. The outgoing place is painted beneath it.
class NeonScanTransition extends StatefulWidget {
  const NeonScanTransition({
    super.key,
    required this.progress,
    required this.child,
  });

  final Animation<double> progress;
  final Widget child;

  @override
  State<NeonScanTransition> createState() => _NeonScanTransitionState();
}

class _NeonScanTransitionState extends State<NeonScanTransition> {
  final SnapshotController _controller = SnapshotController();
  late final _ScanPainter _painter = _ScanPainter(widget.progress);

  @override
  void initState() {
    super.initState();
    widget.progress.addListener(_tick);
    _tick();
  }

  @override
  void didUpdateWidget(NeonScanTransition old) {
    super.didUpdateWidget(old);
    if (old.progress != widget.progress) {
      old.progress.removeListener(_tick);
      widget.progress.addListener(_tick);
      _painter.progress = widget.progress;
    }
    _tick();
  }

  void _tick() {
    final double p = widget.progress.value;
    _controller.allowSnapshotting = p > 0 && p < 1;
    _painter.changed();
  }

  @override
  void dispose() {
    widget.progress.removeListener(_tick);
    _controller.dispose();
    _painter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SnapshotWidget(
    controller: _controller,
    painter: _painter,
    mode: SnapshotMode.permissive,
    child: widget.child,
  );
}

class _ScanPainter extends SnapshotPainter {
  _ScanPainter(this.progress);

  Animation<double> progress;

  void changed() => notifyListeners();

  @override
  void paintSnapshot(
    PaintingContext context,
    Offset offset,
    Size size,
    ui.Image image,
    Size sourceSize,
    double pixelRatio,
  ) {
    final double p = progress.value;
    final Rect src = Offset.zero & Size(image.width + 0.0, image.height + 0.0);
    final Canvas canvas = context.canvas
      ..save()
      ..translate(offset.dx, offset.dy);
    paintNeonScanSide(
      canvas,
      size,
      p,
      paintPage: (Canvas c) =>
          c.drawImageRect(image, src, Offset.zero & size, _image),
    );
    paintNeonScanBeam(canvas, size, p);
    canvas.restore();
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset,
    Size size,
    PaintingContextCallback painter,
  ) {
    final double p = progress.value;
    if (p <= 0) {
      return;
    }
    painter(context, offset);
  }

  @override
  bool shouldRepaint(covariant _ScanPainter oldPainter) => true;
}

final Paint _image = Paint()..filterQuality = FilterQuality.medium;

/// The place switch with the place being left as a picture: it stays below
/// the scan line while the new place is written in above it.
class NeonScanReveal extends StatelessWidget {
  const NeonScanReveal({
    super.key,
    required this.progress,
    required this.outgoing,
    required this.child,
  });

  final Animation<double> progress;
  final ui.Image outgoing;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: <Widget>[
      Positioned.fill(
        child: IgnorePointer(
          child: CustomPaint(painter: _OutgoingPainter(progress, outgoing)),
        ),
      ),
      NeonScanTransition(progress: progress, child: child),
    ],
  );
}

class _OutgoingPainter extends CustomPainter {
  _OutgoingPainter(this.progress, this.image) : super(repaint: progress);

  final Animation<double> progress;
  final ui.Image image;

  @override
  void paint(Canvas canvas, Size size) {
    final double p = progress.value;
    if (p >= 1) return;
    final double y = neonScanLine(p, size);
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(0, y, size.width, size.height))
      ..drawImageRect(
        image,
        Offset.zero & Size(image.width + 0.0, image.height + 0.0),
        Offset.zero & size,
        _image,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_OutgoingPainter old) =>
      !identical(old.image, image) || old.progress != progress;
}
