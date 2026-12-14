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
// crosshair closes on the touch, its coordinates lettered in the margin on
// the top guide; and the outline is traced again from under the finger, two pen
// tips running round to meet on the far side. Every particle is a pure
// function of its age, so a frame allocates nothing.

/// The press's haptic: one precise tick.
Future<void> blueprintPressHaptic() => HapticFeedback.selectionClick();

/// How long a press's particles live, in seconds, the longest included.
const double blueprintPressLife = 0.8;

enum BlueprintParticleKind { guide, corner, crosshair }

@immutable
class BlueprintParticle {
  const BlueprintParticle({
    required this.kind,
    required this.from,
    required this.to,
    required this.delay,
    this.text,
  });

  final BlueprintParticleKind kind;
  // A guide runs from [from] to [to]; a corner sits at [from]; a crosshair
  // sits at [from] with its reading ending at [to].
  final Offset from;
  final Offset to;
  // Seconds after the press that it starts.
  final double delay;
  final String? text;
}

/// The particles a press on [control] at [touch] throws, within [screen].
/// Called once a press; [seed] varies the stagger between presses. A [round]
/// control's marks sit where the guides touch its circle.
List<BlueprintParticle> spawnBlueprintPress(
  Rect control,
  Offset touch,
  Rect screen, {
  int seed = 0,
  bool round = false,
}) {
  double d(int i) => 0.035 * hash01(seed, i);
  return <BlueprintParticle>[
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
        from: round ? _tangent(control, i) : corner(control, i),
        to: round ? _tangent(control, i) : corner(control, i),
        delay: 0.02 * i,
      ),
    // The reading goes in the margin, on the top guide, clear of content.
    BlueprintParticle(
      kind: BlueprintParticleKind.crosshair,
      from: touch,
      to: Offset(screen.right - 20, control.top - 7),
      delay: 0,
      text:
          'X ${(touch.dx - screen.left).round()}  '
          'Y ${(touch.dy - screen.top).round()}',
    ),
  ];
}

// Where the guides touch a round control: the tops of its four quarters.
Offset _tangent(Rect r, int i) => switch (i) {
  0 => r.topCenter,
  1 => r.centerRight,
  2 => r.bottomCenter,
  _ => r.centerLeft,
};

/// Paints [p] at [age] seconds after the press. Draws nothing once dead.
void paintBlueprintParticle(
  Canvas c,
  BlueprintParticle p,
  double age,
  BlueprintInk ink,
) {
  final double t = age - p.delay;
  switch (p.kind) {
    case BlueprintParticleKind.guide:
      paintBlueprintGuide(c, p.from, p.to, t, ink);
    case BlueprintParticleKind.corner:
      paintBlueprintCorner(c, p.from, t, ink);
    case BlueprintParticleKind.crosshair:
      paintBlueprintCrosshair(c, p.from, p.to, p.text!, t, ink);
  }
}

/// A construction guide [t] seconds old: it snaps out from [from] to [to] in
/// 160 ms, holds, and fades by 750 ms, with a stop where it meets the edge.
void paintBlueprintGuide(
  Canvas c,
  Offset from,
  Offset to,
  double t,
  BlueprintInk ink,
) {
  if (t <= 0 || t >= blueprintPressLife || from == to) {
    return;
  }
  final double grow = easeOutExpo(clamp01(t / 0.16));
  final double fade = 1 - span(t, 0.34, 0.75);
  final Color col = ink.construction.withValues(
    alpha: ink.construction.a * fade,
  );
  final Paint paint = strokePaint(col, Weight.thin);
  dashed(c, from, to, paint, dash: 5, gap: 3.5, reveal: grow);
  if (grow > 0.98) {
    final Offset u = to - from;
    final Offset n = Offset(-u.dy, u.dx) / u.distance * 3.5;
    c.drawLine(to - n, to + n, strokePaint(col, Weight.thin));
  }
}

/// A corner's mark [t] seconds old: an X that pops and fades.
void paintBlueprintCorner(Canvas c, Offset at, double t, BlueprintInk ink) {
  if (t <= 0 || t >= blueprintPressLife) {
    return;
  }
  final double pop = easeOutBack(clamp01(t / 0.14));
  final double fade = 1 - span(t, 0.3, 0.6);
  final double s = 3.2 * (1.6 - 0.6 * pop);
  final Paint paint = strokePaint(
    ink.construction.withValues(alpha: fade),
    Weight.thin,
  );
  c.drawLine(at.translate(-s, -s), at.translate(s, s), paint);
  c.drawLine(at.translate(-s, s), at.translate(s, -s), paint);
}

/// The crosshair closing on [touch], [t] seconds old, with [text] lettered
/// so that it ends at [readoutEnd].
void paintBlueprintCrosshair(
  Canvas c,
  Offset touch,
  Offset readoutEnd,
  String text,
  double t,
  BlueprintInk ink,
) {
  if (t <= 0 || t >= blueprintPressLife) {
    return;
  }
  final double close = easeOutCubic(clamp01(t / 0.15));
  final double fade = 1 - span(t, 0.45, 0.8);
  final Paint paint = strokePaint(
    ink.line.withValues(alpha: 0.9 * fade),
    Weight.thin,
  );
  c.drawCircle(touch, lerpDouble(16, 5, close)!, paint);
  const double gap = 3, arm = 13;
  for (int i = 0; i < 4; i++) {
    final Offset u = switch (i) {
      0 => const Offset(1, 0),
      1 => const Offset(0, 1),
      2 => const Offset(-1, 0),
      _ => const Offset(0, -1),
    };
    c.drawLine(touch + u * gap, touch + u * (gap + arm * close), paint);
  }
  final TextPainter tp = annotation(text, ink.construction, size: 7);
  label(
    c,
    text,
    ink.construction,
    readoutEnd - Offset(tp.width / 2, 0),
    opacity: span(t, 0.06, 0.16) * fade,
    size: 7,
  );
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
    ink.construction.withValues(alpha: fade),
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
