import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skin_art/terminal/terminal_palette.dart';
import 'package:tracker/design/skin_art/terminal/term_text.dart';

/// A mark on the scope: an entry at its angle (0 at the top, clockwise) and
/// its distance out as a fraction of the radius, in its habit's colour.
@immutable
class TermBlip {
  const TermBlip(this.angle, this.distance, this.color);
  final double angle;
  final double distance;
  final Color color;
}

/// The Day Dial's rim as a radar scope: hour ticks, quarter-hour ticks and
/// range rings burnt into the glass (recorded once per size as a Picture),
/// and a sweep that turns once a minute, leaving a phosphor afterglow behind
/// it. Blips flare as the beam crosses them and fade over the turn.
class TermRadar {
  TermRadar({this.ink = TermInk.standard, this.trail = math.pi * 0.42});

  final TermInk ink;
  // The afterglow's length behind the beam, in radians.
  final double trail;

  static const double period = 60;

  double? _radius;
  double? _inner;
  ui.Picture? _glass;
  Path? _wedge;
  final Paint _sweep = Paint();
  final Paint _beam = Paint()..strokeWidth = 1.5;
  final Paint _beamGlow = Paint()..strokeWidth = 6;
  final Paint _blip = Paint();

  /// The beam's angle at [seconds], 0 at the top, clockwise.
  static double beamAngle(double seconds) =>
      (seconds % period) / period * 2 * math.pi;

  void _prepare(double radius, double inner, TermTextCache text) {
    if (_radius == radius && _inner == inner) {
      return;
    }
    _radius = radius;
    _inner = inner;
    _glass?.dispose();
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    final Paint ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = ink.phosphor.withValues(alpha: 0.55);
    c.drawCircle(Offset.zero, radius, ring);
    c.drawCircle(
      Offset.zero,
      radius + 1.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = ink.phosphor.withValues(alpha: 0.06),
    );
    c.drawCircle(
      Offset.zero,
      inner,
      ring..color = ink.phosphor.withValues(alpha: 0.22),
    );
    // Range rings and the crosshair, dotted.
    final double scope = inner > 0 ? inner : radius - 12;
    final Paint dot = Paint()..color = ink.phosphor.withValues(alpha: 0.16);
    for (final double f in <double>[0.36, 0.68]) {
      final double rr = scope * f;
      final int steps = (2 * math.pi * rr / 4).floor();
      for (int i = 0; i < steps; i++) {
        final double a = i / steps * 2 * math.pi;
        c.drawRect(
          Rect.fromCenter(
            center: Offset(math.cos(a), math.sin(a)) * rr,
            width: 1,
            height: 1,
          ),
          dot,
        );
      }
    }
    for (double d = -scope; d <= scope; d += 4) {
      c.drawRect(Rect.fromLTWH(d, 0, 1, 1), dot);
      c.drawRect(Rect.fromLTWH(0, d, 1, 1), dot);
    }
    final Paint tick = Paint()..strokeCap = StrokeCap.butt;
    for (int i = 0; i < 96; i++) {
      final double a = i / 96 * 2 * math.pi - math.pi / 2;
      final bool hour = i % 4 == 0;
      final bool major = i % 24 == 0;
      final double len = major ? 9 : (hour ? 6 : 3);
      tick
        ..strokeWidth = major ? 2 : 1
        ..color = ink.phosphor.withValues(
          alpha: major ? 0.95 : (hour ? 0.6 : 0.3),
        );
      final Offset u = Offset(math.cos(a), math.sin(a));
      c.drawLine(u * (radius - len), u * radius, tick);
    }
    final TextStyle label = TermType.glow(
      9,
      color: ink.dim,
      weight: FontWeight.w600,
      tracking: 0.5,
      bloom: 0,
    );
    for (int h = 0; h < 24; h += 6) {
      final double a = h / 24 * 2 * math.pi - math.pi / 2;
      final TextPainter tp = text.painter(h.toString().padLeft(2, '0'), label);
      final Offset at = Offset(math.cos(a), math.sin(a)) * (radius - 17);
      tp.paint(c, at - Offset(tp.width / 2, tp.height / 2));
    }
    _glass = rec.endRecording();
    _wedge = Path()
      ..moveTo(inner, 0)
      ..lineTo(radius, 0)
      ..arcTo(
        Rect.fromCircle(center: Offset.zero, radius: radius),
        0,
        -trail,
        false,
      )
      ..lineTo(math.cos(-trail) * inner, math.sin(-trail) * inner)
      ..arcTo(
        Rect.fromCircle(center: Offset.zero, radius: inner),
        -trail,
        trail,
        false,
      )
      ..close();
    // In the wedge's own frame the beam lies along angle 0 and the glow
    // trails back through negative angles.
    _sweep.shader = ui.Gradient.sweep(
      Offset.zero,
      <Color>[
        ink.phosphor.withValues(alpha: 0),
        ink.phosphor.withValues(alpha: 0.05),
        ink.phosphor.withValues(alpha: 0.32),
      ],
      const <double>[0, 0.6, 1],
      TileMode.clamp,
      2 * math.pi - trail,
      2 * math.pi,
    );
    _beam.color = ink.hot.withValues(alpha: 0.95);
    _beamGlow.color = ink.phosphor.withValues(alpha: 0.18);
  }

  /// Paints the scope centred on [center]. The sweep fills the band from
  /// [inner] to [radius]; pass inner 0 for a whole scope.
  void paint(
    Canvas canvas,
    Offset center,
    double radius, {
    required double seconds,
    required TermTextCache text,
    double inner = 0,
    List<TermBlip> blips = const <TermBlip>[],
  }) {
    _prepare(radius, inner, text);
    final double beam = beamAngle(seconds);
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.drawPicture(_glass!);
    canvas.save();
    canvas.rotate(beam - math.pi / 2);
    canvas.drawPath(_wedge!, _sweep);
    canvas.drawLine(Offset(inner, 0), Offset(radius, 0), _beamGlow);
    canvas.drawLine(Offset(inner, 0), Offset(radius, 0), _beam);
    canvas.restore();
    for (final TermBlip b in blips) {
      // Seconds since the beam last crossed this blip.
      final double since =
          ((beam - b.angle) % (2 * math.pi)) / (2 * math.pi) * period;
      final double glow = math.exp(-since / 7);
      final double a = b.angle - math.pi / 2;
      final Offset at =
          Offset(math.cos(a), math.sin(a)) * (radius * b.distance);
      final double s = 5 + 3 * glow;
      _blip.color = b.color.withValues(alpha: 0.45 + 0.55 * glow);
      canvas.drawRect(Rect.fromCenter(center: at, width: s, height: s), _blip);
      if (since < 1.2) {
        final double u = since / 1.2;
        _blip
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = b.color.withValues(alpha: 0.7 * (1 - u));
        canvas.drawRect(
          Rect.fromCenter(center: at, width: s + 14 * u, height: s + 14 * u),
          _blip,
        );
        _blip
          ..style = PaintingStyle.fill
          ..color = ink.hot.withValues(alpha: 0.9 * (1 - u));
        canvas.drawRect(
          Rect.fromCenter(center: at, width: 2, height: 2),
          _blip,
        );
      }
    }
    canvas.restore();
  }
}
