import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/painting.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tracker/design/skin_art/blueprint/blueprint_ink.dart';
import 'package:tracker/design/skin_art/blueprint/chrome.dart';
import 'package:tracker/design/skin_art/blueprint/pen.dart';

// A press, drafted. Construction lines snap out from the control's edges to
// the edges of the screen, dashed, and fade; its corners are marked; a
// crosshair closes on the touch with its coordinates; the control's width is
// dimensioned; and the outline is traced again from under the finger, two pen
// tips running round to meet on the far side. Every particle is a pure
// function of its age, so a frame allocates nothing.

/// The press's haptic: one precise tick.
Future<void> blueprintPressHaptic() => HapticFeedback.selectionClick();

/// How long a press's particles live, in seconds, the longest included.
const double blueprintPressLife = 0.8;

enum BlueprintParticleKind { guide, corner, crosshair, dimension }

@immutable
class BlueprintParticle {
  const BlueprintParticle({
    required this.kind,
    required this.from,
    required this.to,
    required this.delay,
    this.text,
    this.normal = const Offset(0, -1),
  });

  final BlueprintParticleKind kind;
  // A guide runs from [from] to [to]; a corner and a crosshair sit at [from];
  // a dimension spans [from] to [to].
  final Offset from;
  final Offset to;
  // Seconds after the press that it starts.
  final double delay;
  final String? text;
  // The side a dimension stands off to.
  final Offset normal;
}

/// The particles a press on [control] at [touch] throws, within [screen].
/// Called once a press; [seed] varies the stagger between presses.
List<BlueprintParticle> spawnBlueprintPress(
  Rect control,
  Offset touch,
  Rect screen, {
  int seed = 0,
}) {
  double d(int i) => 0.035 * hash01(seed, i);
  final List<BlueprintParticle> out = <BlueprintParticle>[
    // Each edge's line carried on both ways to the screen's edge.
    for (final (int i, Offset a, Offset b) in <(int, Offset, Offset)>[
      (0, control.topLeft, Offset(screen.left, control.top)),
      (1, control.topRight, Offset(screen.right, control.top)),
      (2, control.bottomLeft, Offset(screen.left, control.bottom)),
      (3, control.bottomRight, Offset(screen.right, control.bottom)),
      (4, control.topLeft, Offset(control.left, screen.top)),
      (5, control.bottomLeft, Offset(control.left, screen.bottom)),
      (6, control.topRight, Offset(control.right, screen.top)),
      (7, control.bottomRight, Offset(control.right, screen.bottom)),
    ])
      BlueprintParticle(
        kind: BlueprintParticleKind.guide,
        from: a,
        to: b,
        delay: d(i),
      ),
    for (int i = 0; i < 4; i++)
      BlueprintParticle(
        kind: BlueprintParticleKind.corner,
        from: corner(control, i),
        to: corner(control, i),
        delay: 0.02 * i,
      ),
    BlueprintParticle(
      kind: BlueprintParticleKind.crosshair,
      from: touch,
      to: touch,
      delay: 0,
      text:
          'X ${(touch.dx - screen.left).round()}  '
          'Y ${(touch.dy - screen.top).round()}',
    ),
  ];
  // The width, above the control where there is room, else below it.
  final bool above = control.top - screen.top > 34;
  final double y = above ? control.top : control.bottom;
  out.add(
    BlueprintParticle(
      kind: BlueprintParticleKind.dimension,
      from: Offset(control.left, y),
      to: Offset(control.right, y),
      delay: 0.05,
      text: 'W ${control.width.round()}',
      normal: Offset(0, above ? -1 : 1),
    ),
  );
  return out;
}

/// Paints [p] at [age] seconds after the press. Draws nothing once dead.
void paintBlueprintParticle(
  Canvas c,
  BlueprintParticle p,
  double age,
  BlueprintInk ink,
) {
  final double t = age - p.delay;
  if (t <= 0 || t >= blueprintPressLife) {
    return;
  }
  switch (p.kind) {
    case BlueprintParticleKind.guide:
      // Snaps out in 160 ms, holds, fades by 750 ms.
      final double grow = easeOutExpo(clamp01(t / 0.16));
      final double fade = 1 - span(t, 0.34, 0.75);
      final Color col = ink.construction.withValues(
        alpha: ink.construction.a * fade,
      );
      final Paint paint = strokePaint(col, Weight.hair);
      dashed(c, p.from, p.to, paint, dash: 5, gap: 3.5, reveal: grow);
      if (grow > 0.98) {
        // A stop where the guide meets the screen's edge.
        final Offset u = p.to - p.from;
        final Offset n = Offset(-u.dy, u.dx) / u.distance * 3.5;
        c.drawLine(p.to - n, p.to + n, strokePaint(col, Weight.thin));
      }
    case BlueprintParticleKind.corner:
      final double pop = easeOutBack(clamp01(t / 0.14));
      final double fade = 1 - span(t, 0.3, 0.6);
      final double s = 3.2 * (1.6 - 0.6 * pop);
      final Paint paint = strokePaint(
        ink.construction.withValues(alpha: fade),
        Weight.thin,
      );
      c.drawLine(p.from.translate(-s, -s), p.from.translate(s, s), paint);
      c.drawLine(p.from.translate(-s, s), p.from.translate(s, -s), paint);
    case BlueprintParticleKind.crosshair:
      final double close = easeOutCubic(clamp01(t / 0.15));
      final double fade = 1 - span(t, 0.45, 0.8);
      final Color col = ink.line.withValues(alpha: 0.9 * fade);
      final Paint paint = strokePaint(col, Weight.thin);
      final double r = lerpDouble(16, 5, close)!;
      c.drawCircle(p.from, r, paint);
      const double gap = 3, arm = 13;
      for (int i = 0; i < 4; i++) {
        final Offset u = switch (i) {
          0 => const Offset(1, 0),
          1 => const Offset(0, 1),
          2 => const Offset(-1, 0),
          _ => const Offset(0, -1),
        };
        c.drawLine(p.from + u * gap, p.from + u * (gap + arm * close), paint);
      }
      final TextPainter tp = annotation(p.text!, ink.line, size: 7);
      label(
        c,
        p.text!,
        ink.line,
        p.from + Offset(12 + tp.width / 2, -14),
        opacity: span(t, 0.06, 0.16) * fade,
        size: 7,
      );
    case BlueprintParticleKind.dimension:
      final double fade = 1 - span(t, 0.5, 0.8);
      dimension(
        c,
        p.from,
        p.to,
        p.normal,
        12,
        p.text!,
        ink.construction.withValues(alpha: ink.construction.a * fade),
        draw: easeOutCubic(clamp01(t / 0.25)),
        size: 7.5,
      );
  }
}

/// The outline traced again from the touch: [t] runs 0 to 1 over the trace
/// (about 280 ms); two tips leave the point nearest [touch] and meet opposite.
/// Painted over the control's chrome; at 1 it leaves nothing behind.
void paintBlueprintRetrace(
  Canvas c,
  Rect r,
  BlueprintButtonKind kind,
  double t,
  BlueprintInk ink, {
  Offset? touch,
  double press = 0,
}) {
  if (t <= 0 || t >= 1) {
    return;
  }
  final double run = easeInOutCubic(t);
  final double fade = 1 - span(t, 0.8, 1);
  final Paint pen = strokePaint(
    ink.line.withValues(alpha: fade),
    Weight.heavy,
    cap: StrokeCap.round,
  );
  final Offset at = touch ?? r.center;
  switch (kind) {
    case BlueprintButtonKind.filled:
    case BlueprintButtonKind.outlined:
    case BlueprintButtonKind.icon:
      final Rect box = switch (kind) {
        BlueprintButtonKind.filled => blueprintFilledFace(r, press),
        BlueprintButtonKind.icon => Rect.fromCenter(
          center: r.center,
          width: math.min(r.width, r.height) - 8,
          height: math.min(r.width, r.height) - 8,
        ),
        _ => r,
      };
      final double per = 2 * (box.width + box.height);
      final double s0 = perimeterOf(box, at);
      final double reach = per / 2 * run;
      perimeterRun(c, box, s0, s0 + reach, pen);
      perimeterRun(c, box, s0 - reach, s0, pen);
      _nib(c, perimeterPoint(box, s0 + reach), ink, fade);
      _nib(c, perimeterPoint(box, s0 - reach), ink, fade);
    case BlueprintButtonKind.circle:
      final Offset o = r.center;
      final double rad = math.min(r.width, r.height) / 2 - 1.5;
      final double a0 = math.atan2(at.dy - o.dy, at.dx - o.dx);
      final double sweep = math.pi * run;
      final Rect box = Rect.fromCircle(center: o, radius: rad);
      c.drawArc(box, a0, sweep, false, pen);
      c.drawArc(box, a0, -sweep, false, pen);
      _nib(
        c,
        o + Offset(math.cos(a0 + sweep), math.sin(a0 + sweep)) * rad,
        ink,
        fade,
      );
      _nib(
        c,
        o + Offset(math.cos(a0 - sweep), math.sin(a0 - sweep)) * rad,
        ink,
        fade,
      );
    case BlueprintButtonKind.text:
      final double y = r.bottom - 7;
      final double x0 = at.dx.clamp(r.left + 8, r.right - 8);
      final double l = x0 - (x0 - (r.left + 8)) * run;
      final double rr = x0 + (r.right - 8 - x0) * run;
      c.drawLine(Offset(l, y), Offset(rr, y), pen);
      _nib(c, Offset(l, y), ink, fade);
      _nib(c, Offset(rr, y), ink, fade);
  }
}

void _nib(Canvas c, Offset at, BlueprintInk ink, double a) {
  c.drawCircle(
    at,
    4.5,
    fillPaint(ink.construction.withValues(alpha: 0.28 * a)),
  );
  c.drawCircle(at, 1.7, fillPaint(ink.nib.withValues(alpha: a)));
}
