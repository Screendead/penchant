import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:tracker/design/skin_art/bloom/bloom_palette.dart';
import 'package:tracker/design/skin_art/bloom/bloom_shapes.dart';
import 'package:tracker/design/skin_art/bloom/flower.dart';
import 'package:tracker/design/tokens.dart';

enum BloomButtonKind { filled, outlined, text, icon, circle }

// Where Bloom's chrome needs room the plain chrome does not.
abstract final class BloomMetrics {
  // A button's bud perches on its trailing shoulder; labels end this far in.
  static const double budTrailing = 14;
  // The bud's petal length on a pill, a round button, the Log button.
  static const double pillBud = 7.5;
  static const double roundBud = 5.4;
  static const double logBud = 7.5;
  // How far a card's or the bar's vine reaches into it from its edge; content
  // padding at or past this stays clear of every leaf.
  static const double vineReach = 9;
  // How far the Log button's leaf rosette reaches past its disc.
  static const double logRosette = 10;
  // A petal bead's extent against the round bead's radius r it stands for
  // (same area): this many r long along its hour's spoke, and this wide.
  static const double petalBeadLength = 2.59;
  static const double petalBeadWidth = 1.62;
  // The wreath's stem, in Day Dial face units (DialFace.side 320): outside
  // the disc's rim (124), inside the hour numerals (152).
  static const double wreathRadius = 133;
}

// Where a button's bud sits and where its stem leaves the control.
({Offset from, Offset bud, double radius}) bloomButtonBud(
  Rect r,
  BloomButtonKind kind,
) {
  switch (kind) {
    case BloomButtonKind.filled:
    case BloomButtonKind.outlined:
      final double h = r.height;
      return (
        from: Offset(r.right - h * 0.36, r.top + 1.5),
        bud: Offset(r.right - h * 0.06, r.top - h * 0.16),
        radius: BloomMetrics.pillBud,
      );
    case BloomButtonKind.text:
      return (
        from: Offset(r.right - 13, r.center.dy + 7),
        bud: Offset(r.right - 3, r.center.dy - 3),
        radius: BloomMetrics.pillBud * 0.85,
      );
    case BloomButtonKind.icon:
    case BloomButtonKind.circle:
      final Offset c = r.center;
      final double rad = r.shortestSide / 2;
      return (
        from: c + polar(-math.pi / 3.2, rad - 0.5),
        bud: c + polar(-math.pi / 4.6, rad + 7),
        radius: BloomMetrics.roundBud,
      );
  }
}

// A Bloom button's chrome. [press] is how far it is held down (0..1, eased by
// the caller); [bloom] runs the bud's bloom 0..1 over BloomPress.duration
// after a press (0 at rest); [touch] is the finger, for the light that
// gathers under it.
void paintBloomButton(
  Canvas canvas,
  Rect r,
  BloomButtonKind kind,
  DialPalette p,
  BloomInks ink, {
  double press = 0,
  double bloom = 0,
  bool disabled = false,
  Offset? touch,
  bool shrink = true,
  bool bud = true,
}) {
  final bool round =
      kind == BloomButtonKind.icon || kind == BloomButtonKind.circle;
  final double k = clamp01(press);
  final Offset c = r.center;
  canvas.save();
  if (shrink && k > 0 && !disabled) {
    final double s = 1 - 0.035 * k;
    canvas
      ..translate(c.dx, c.dy)
      ..scale(s, s)
      ..translate(-c.dx, -c.dy);
  }
  final RRect shape = RRect.fromRectAndRadius(
    r,
    Radius.circular(round ? r.shortestSide / 2 : r.height / 2),
  );
  final Paint fill = BloomPaints.fill..style = PaintingStyle.fill;
  switch (kind) {
    case BloomButtonKind.filled:
      if (!disabled) {
        _softShadow(canvas, shape, ink.shadow, 0.20 * (1 - 0.6 * k), 2.5);
      }
      fill.shader = disabled
          ? null
          : Gradient.linear(r.topCenter, r.bottomCenter, <Color>[
              Color.lerp(p.accent, ink.leaf, 0.32 - 0.22 * k)!,
              Color.lerp(p.accent, ink.shadow, 0.12 + 0.25 * k)!,
            ]);
      fill.color = disabled ? p.surface2 : p.accent;
      canvas.drawRRect(shape, fill);
      fill.shader = null;
      if (!disabled) {
        // A great leaf pressed into the pill's leading end, like a watermark.
        canvas
          ..save()
          ..clipRRect(shape);
        paintLeaf(
          canvas,
          Offset(r.left - r.height * 0.25, r.bottom + r.height * 0.1),
          -0.55,
          r.height * 1.7,
          lit: ink.leafLight.withValues(alpha: 0.13),
          shaded: ink.leafLight.withValues(alpha: 0.07),
        );
        _touchLight(canvas, r, touch, ink.leafLight, 0.28 * k);
        canvas.restore();
        canvas.drawRRect(
          shape.deflate(0.75),
          BloomPaints.stroke
            ..strokeWidth = 1
            ..shader = Gradient.linear(r.topCenter, r.center, <Color>[
              const Color(0x38FFFFFF),
              const Color(0x00FFFFFF),
            ]),
        );
        BloomPaints.stroke.shader = null;
      }
    case BloomButtonKind.outlined:
    case BloomButtonKind.icon:
    case BloomButtonKind.circle:
      if (!disabled) {
        _softShadow(canvas, shape, ink.shadow, 0.10 * (1 - 0.6 * k), 2);
      }
      fill.color = disabled
          ? p.surface2
          : Color.lerp(p.surface, ink.blush, 0.45 * k)!;
      canvas.drawRRect(shape, fill);
      if (!disabled && touch != null) {
        canvas
          ..save()
          ..clipRRect(shape);
        _touchLight(canvas, r, touch, ink.rose, 0.10 * k);
        canvas.restore();
      }
      canvas.drawRRect(
        shape.deflate(0.7),
        BloomPaints.stroke
          ..strokeWidth = kind == BloomButtonKind.outlined ? 1.4 : 1
          ..color = disabled
              ? p.line
              : (kind == BloomButtonKind.outlined ? p.accent : p.line),
      );
    case BloomButtonKind.text:
      if (k > 0 && !disabled) {
        fill.color = p.clear.withValues(alpha: k);
        canvas.drawRRect(shape, fill);
      }
  }
  if (bud) {
    final ({Offset from, Offset bud, double radius}) b = bloomButtonBud(
      r,
      kind,
    );
    paintButtonBud(canvas, b.from, b.bud, b.radius, ink, bloom, disabled);
  }
  canvas.restore();
}

// A button's bud: at rest, through a press's bloom, or, disabled, a green
// bud not yet coloured, drooping.
void paintButtonBud(
  Canvas canvas,
  Offset from,
  Offset at,
  double radius,
  BloomInks ink,
  double bloom,
  bool disabled,
) {
  if (disabled) {
    paintSprig(
      canvas,
      from,
      at,
      radius * 0.9,
      ink,
      droop: 0.5,
      stemColor: ink.sageDeep,
      budTint: ink.sage,
      budDeep: ink.sageDeep,
      leafLit: ink.sage,
      leafShaded: ink.sageDeep,
    );
  } else {
    BloomPress.paint(canvas, from, at, radius, bloom, ink);
  }
}

// One blur Paint per blur radius, made once.
final Map<double, Paint> _shadowPaints = <double, Paint>{};

void _softShadow(
  Canvas canvas,
  RRect shape,
  Color ink,
  double alpha,
  double y,
) {
  if (alpha <= 0) return;
  final double sigma = (y.abs() * 1.6 * 4).roundToDouble() / 4;
  final Paint p = _shadowPaints[sigma] ??= Paint()
    ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);
  canvas.drawRRect(
    shape.shift(Offset(0, y)),
    p..color = ink.withValues(alpha: alpha),
  );
}

void _touchLight(Canvas canvas, Rect r, Offset? touch, Color c, double a) {
  if (touch == null || a <= 0) return;
  final double rad = r.longestSide * 0.7;
  canvas.drawCircle(
    touch,
    rad,
    Paint()
      ..shader = Gradient.radial(touch, rad, <Color>[
        c.withValues(alpha: a),
        c.withValues(alpha: 0),
      ]),
  );
}

// A card: raised cream paper with a soft shadow and a hairline rim. The vine
// (BloomVine.card) is painted over it by the caller, so a screen can cache
// the two separately.
void paintBloomCard(Canvas canvas, RRect card, DialPalette p, BloomInks ink) {
  _softShadow(canvas, card, ink.shadow, 0.09, 2);
  canvas.drawRRect(card, BloomPaints.fill..color = p.surface);
  canvas.drawRRect(
    card.deflate(0.5),
    BloomPaints.stroke
      ..strokeWidth = 1
      ..color = p.line,
  );
}

// The place bar: cream paper rising from the bottom edge, a hairline on top
// (the vine, BloomVine.bar, grows along it).
void paintBloomBar(Canvas canvas, Rect bar, DialPalette p, BloomInks ink) {
  canvas.drawRect(
    Rect.fromLTRB(bar.left, bar.top - 10, bar.right, bar.top),
    Paint()
      ..shader = Gradient.linear(
        Offset(0, bar.top - 10),
        Offset(0, bar.top),
        <Color>[
          ink.shadow.withValues(alpha: 0),
          ink.shadow.withValues(alpha: 0.05),
        ],
      ),
  );
  canvas.drawRect(bar, BloomPaints.fill..color = p.surface);
  canvas.drawLine(
    bar.topLeft,
    bar.topRight,
    BloomPaints.stroke
      ..strokeWidth = 1
      ..color = p.line,
  );
}

// The selected place: a leaf-shaped wash behind its icon, pointed at both
// ends, that swells in as [t] goes 0..1.
void paintBloomBarSelection(
  Canvas canvas,
  Rect item,
  DialPalette p,
  BloomInks ink,
  double t,
) {
  if (t <= 0) return;
  final double w = item.width * (0.55 + 0.45 * easeOutBack(t, 1.2));
  final double h = item.height;
  final Offset c = item.center;
  final Path lens = Path()
    ..moveTo(c.dx - w / 2, c.dy + h * 0.08)
    ..cubicTo(
      c.dx - w * 0.30,
      c.dy - h * 0.62, //
      c.dx + w * 0.30,
      c.dy - h * 0.55,
      c.dx + w / 2,
      c.dy - h * 0.08,
    )
    ..cubicTo(
      c.dx + w * 0.30,
      c.dy + h * 0.62, //
      c.dx - w * 0.30,
      c.dy + h * 0.55,
      c.dx - w / 2,
      c.dy + h * 0.08,
    )
    ..close();
  canvas.drawPath(lens, BloomPaints.fill..color = p.clear.withValues(alpha: t));
  canvas.drawPath(
    Path()
      ..moveTo(c.dx - w * 0.42, c.dy + h * 0.07)
      ..quadraticBezierTo(
        c.dx,
        c.dy - h * 0.02,
        c.dx + w * 0.42,
        c.dy - h * 0.07,
      ),
    BloomPaints.stroke
      ..strokeWidth = 1
      ..color = ink.sage.withValues(alpha: 0.55 * t),
  );
}

// The Log button: a deep green disc in a rosette of leaves, a bud at one
// o'clock. [bloom] is a press's BloomPress timeline; [saved] the entry-saved
// occasion's (BloomOccasions.saved draws that one, through this).
void paintBloomLogButton(
  Canvas canvas,
  Offset centre,
  double radius,
  DialPalette p,
  BloomInks ink, {
  double press = 0,
  double bloom = 0,
  double savedOpen = 0,
  int? savedWithout,
}) {
  final double k = clamp01(press);
  final double s = 1 - 0.05 * k;
  canvas
    ..save()
    ..translate(centre.dx, centre.dy)
    ..scale(s, s);
  // The ground's halo, then the rosette.
  canvas.drawCircle(
    Offset.zero,
    radius + BloomMetrics.logRosette + 2,
    BloomPaints.fill..color = p.surface,
  );
  for (int i = 0; i < 10; i++) {
    final double a = -math.pi / 2 + i * (2 * math.pi / 10) + 0.31;
    final bool even = i.isEven;
    paintLeaf(
      canvas,
      polar(a, radius * 0.45),
      a + (even ? 0.12 : -0.12),
      radius * 0.55 + BloomMetrics.logRosette * (even ? 1 : 0.78),
      lit: even ? ink.leafLight : ink.sage,
      shaded: even ? ink.leaf : ink.sageDeep,
      flip: even,
    );
  }
  _softShadow(
    canvas,
    RRect.fromRectAndRadius(
      Rect.fromCircle(center: Offset.zero, radius: radius),
      Radius.circular(radius),
    ),
    ink.shadow,
    0.28 * (1 - 0.5 * k),
    3,
  );
  canvas.drawCircle(
    Offset.zero,
    radius,
    BloomPaints.fill
      ..shader = Gradient.radial(
        Offset(-radius * 0.35, -radius * 0.45),
        radius * 1.6,
        <Color>[
          Color.lerp(p.accent, ink.leaf, 0.42 - 0.3 * k)!,
          Color.lerp(p.accent, ink.shadow, 0.2 + 0.2 * k)!,
        ],
      ),
  );
  BloomPaints.fill.shader = null;
  canvas.drawCircle(
    Offset.zero,
    radius - 0.75,
    BloomPaints.stroke
      ..strokeWidth = 1
      ..color = const Color(0x24FFFFFF),
  );
  final Offset from = polar(-math.pi / 3.1, radius - 1);
  final Offset bud = polar(-math.pi / 4.2, radius + 9);
  if (savedOpen > 0) {
    paintSprig(
      canvas,
      from,
      bud,
      BloomMetrics.logBud * (1 + 1.7 * savedOpen),
      ink,
      open: savedOpen,
      without: savedWithout,
    );
  } else {
    BloomPress.paint(canvas, from, bud, BloomMetrics.logBud, bloom, ink);
  }
  canvas.restore();
}

// What lies under the Log button's own disc: a ring of the ground and a
// rosette of leaves.
void paintLogRosette(
  Canvas canvas,
  Offset centre,
  double radius,
  DialPalette p,
  BloomInks ink,
) {
  canvas.drawCircle(
    centre,
    radius + BloomMetrics.logRosette + 2,
    BloomPaints.fill..color = p.surface,
  );
  for (int i = 0; i < 10; i++) {
    final double a = -math.pi / 2 + i * (2 * math.pi / 10) + 0.31;
    final bool even = i.isEven;
    paintLeaf(
      canvas,
      centre + polar(a, radius * 0.45),
      a + (even ? 0.12 : -0.12),
      radius * 0.55 + BloomMetrics.logRosette * (even ? 1 : 0.78),
      lit: even ? ink.leafLight : ink.sage,
      shaded: even ? ink.leaf : ink.sageDeep,
      flip: even,
    );
  }
}

// Where the Log button's bud sits, for particles spawned from it, and the
// way it faces.
Offset bloomLogBud(Offset centre, double radius) =>
    centre + polar(-math.pi / 4.2, radius + 9);

double bloomLogBudAxis(double radius) {
  final Offset d =
      polar(-math.pi / 4.2, radius + 9) - polar(-math.pi / 3.1, radius - 1);
  return math.atan2(d.dy, d.dx);
}

// A sheet's paper: rounded top corners, the soft shadow it casts upward and
// a grabber that is a twig with two leaves. Vines round its corners are
// BloomVine.sheet.
void paintBloomSheet(
  Canvas canvas,
  Rect sheet,
  DialPalette p,
  BloomInks ink, {
  double radius = DialRadius.sheet,
}) {
  final RRect shape = RRect.fromRectAndCorners(
    sheet,
    topLeft: Radius.circular(radius),
    topRight: Radius.circular(radius),
  );
  _softShadow(canvas, shape, ink.shadow, 0.10, -2);
  canvas.drawRRect(shape, BloomPaints.fill..color = p.surface);
  canvas.drawRRect(
    shape.deflate(0.5),
    BloomPaints.stroke
      ..strokeWidth = 1
      ..color = p.line,
  );
  final Offset g = Offset(sheet.center.dx, sheet.top + 10);
  paintBloomGrabber(canvas, g, ink);
}

// The grabber: a short bowed twig, a leaf springing from each end.
void paintBloomGrabber(Canvas canvas, Offset centre, BloomInks ink) {
  const double half = 17;
  canvas.drawPath(
    Path()
      ..moveTo(centre.dx - half, centre.dy + 1)
      ..quadraticBezierTo(
        centre.dx,
        centre.dy - 2.5,
        centre.dx + half,
        centre.dy + 1,
      ),
    BloomPaints.stroke
      ..strokeWidth = 3
      ..color = ink.sageDeep,
  );
  paintLeaf(
    canvas,
    Offset(centre.dx - half + 1, centre.dy + 0.5),
    math.pi + 0.55,
    8,
    lit: ink.sage,
    shaded: ink.sageDeep,
  );
  paintLeaf(
    canvas,
    Offset(centre.dx + half - 1, centre.dy + 0.5),
    -0.55,
    8,
    lit: ink.sage,
    shaded: ink.sageDeep,
    flip: true,
  );
}

// A habit's entry on the Day Dial as a petal in the habit's colour, lying on
// its hour and pointing out from the hub. Its area matches the round bead of
// [beadRadius] it stands for (BloomMetrics.petalBeadLength and Width give
// its extent). [style] follows HabitMark: 0 filled, 1 ring, 2 dotted ring.
void paintPetalBead(
  Canvas canvas,
  Offset at,
  double angle,
  double beadRadius,
  Color fill,
  Color rim,
  Color ground, {
  int style = 0,
}) {
  final double len = beadRadius * BloomMetrics.petalBeadLength;
  final Paint f = BloomPaints.fill..style = PaintingStyle.fill;
  canvas
    ..save()
    ..translate(at.dx, at.dy)
    ..rotate(angle)
    ..translate(-len * 0.5, 0)
    ..scale(len, len * 0.95);
  if (style == 0) {
    f.color = fill;
    canvas.drawPath(BloomShapes.drop, f);
    canvas.drawPath(
      BloomShapes.drop,
      BloomPaints.stroke
        ..strokeWidth = 1.1 / len
        ..color = rim,
    );
    canvas.drawPath(
      BloomShapes.petalVein,
      BloomPaints.stroke
        ..strokeWidth = 0.7 / len
        ..color = rim.withValues(alpha: 0.45),
    );
  } else {
    f.color = ground;
    canvas.drawPath(BloomShapes.drop, f);
    if (style == 1) {
      canvas.drawPath(
        BloomShapes.drop,
        BloomPaints.stroke
          ..strokeWidth = 2.2 / len
          ..color = fill,
      );
    } else {
      f.color = fill;
      final Float32List d = _petalDots;
      for (int i = 0; i < d.length; i += 2) {
        canvas.drawCircle(Offset(d[i], d[i + 1]), 1.3 / len, f);
      }
    }
  }
  canvas.restore();
}

// Evenly spaced points round the unit petal, for the dotted ring.
final Float32List _petalDots = () {
  final PathMetric m = BloomShapes.drop.computeMetrics().first;
  const int n = 16;
  final Float32List out = Float32List(n * 2);
  for (int i = 0; i < n; i++) {
    final Offset o = m.getTangentForOffset(m.length * i / n)!.position;
    out[i * 2] = o.dx;
    out[i * 2 + 1] = o.dy;
  }
  return out;
}();

// A busy hour's arc (HourArc) as one long petal lying along the dial: pointed
// at both ends, fullest just past its middle, split across its length into
// each habit's share in that habit's colour, a midrib down its centre.
// [shares] are (count, fill, rim) in the arc's order.
void paintPetalArc(
  Canvas canvas,
  Offset centre,
  double radius,
  double start,
  double sweep,
  double halfWidth,
  List<(int, Color, Color)> shares,
) {
  if (shares.isEmpty || sweep <= 0) return;
  const int n = 32;
  double half(double u) =>
      halfWidth *
      math.pow(math.sin(math.pi * u), 0.55).toDouble() *
      (0.85 + 0.3 * u * (1 - u) * 2);
  final Path outline = Path();
  for (int i = 0; i <= n; i++) {
    final double u = i / n;
    final Offset q = centre + polar(start + sweep * u, radius + half(u));
    i == 0 ? outline.moveTo(q.dx, q.dy) : outline.lineTo(q.dx, q.dy);
  }
  for (int i = n; i >= 0; i--) {
    final double u = i / n;
    final Offset q = centre + polar(start + sweep * u, radius - half(u));
    outline.lineTo(q.dx, q.dy);
  }
  outline.close();
  final int total = shares.fold(0, (int a, (int, Color, Color) s) => a + s.$1);
  final Paint f = BloomPaints.fill..style = PaintingStyle.fill;
  canvas
    ..save()
    ..clipPath(outline);
  final Rect wedge = Rect.fromCircle(
    center: centre,
    radius: radius + halfWidth * 2,
  );
  double at = start;
  for (final (int count, Color fill, Color _) in shares) {
    final double part = sweep * count / total;
    f.color = fill;
    canvas.drawArc(wedge, at, part + 0.002, true, f);
    at += part;
  }
  canvas.restore();
  final Color rim = shares.first.$3;
  canvas.drawPath(
    outline,
    BloomPaints.stroke
      ..strokeWidth = 1.1
      ..color = rim,
  );
  at = start;
  for (final (int count, Color _, Color seam) in shares.take(
    shares.length - 1,
  )) {
    at += sweep * count / total;
    canvas.drawLine(
      centre + polar(at, radius - halfWidth),
      centre + polar(at, radius + halfWidth),
      BloomPaints.stroke
        ..strokeWidth = 1
        ..color = seam,
    );
  }
  canvas.drawArc(
    Rect.fromCircle(center: centre, radius: radius),
    start + sweep * 0.08,
    sweep * 0.84,
    false,
    BloomPaints.stroke
      ..strokeWidth = 0.7
      ..color = rim.withValues(alpha: 0.45),
  );
}
