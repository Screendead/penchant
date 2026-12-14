import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'lava_crust.dart';
import 'lava_noise.dart';
import 'lava_palette.dart';
import 'lava_textures.dart';

// The Day Dial's rim: a ring of magma flowing round the dial, with plates of
// crust riding on it, drifting slower than the flow beneath so the gaps
// between them open and close. The ring's mesh and the plates' shapes are
// built once per radius; a frame is two rotations and a dozen plates.

class _Rim {
  _Rim(this.ring, this.plates, this.cracks, this.spans, this.tones);
  final ui.Vertices ring;
  final List<Path> plates;
  final List<Path> cracks;
  final List<double> spans;
  final List<Color> tones;
}

final LinkedHashMap<(double, double, int), _Rim> _rims =
    LinkedHashMap<(double, double, int), _Rim>();

_Rim _rimFor(double radius, double width, int seed) {
  final (double, double, int) key = (radius, width, seed);
  final _Rim? hit = _rims.remove(key);
  if (hit != null) return _rims[key] = hit;
  final _Rim built = _buildRim(radius, width, seed);
  _rims[key] = built;
  if (_rims.length > 8) _rims.remove(_rims.keys.first);
  return built;
}

_Rim _buildRim(double radius, double width, int seed) {
  // Magma: a strip round the ring in three rings of vertices, darker red at
  // both edges, its texture wrapped a whole number of times so it has no
  // seam.
  const int segs = 120;
  final double tile = LavaTextures.moltenTile.width;
  final int wraps = math.max(1, (2 * math.pi * radius / tile).round());
  final Float32List pos = Float32List((segs + 1) * 3 * 2);
  final Float32List tex = Float32List((segs + 1) * 3 * 2);
  final Int32List col = Int32List((segs + 1) * 3);
  const List<double> across = <double>[-0.5, 0, 0.5];
  final List<int> shade = <int>[
    const Color(0xFF8A3014).toARGB32(),
    const Color(0xFFFFFFFF).toARGB32(),
    const Color(0xFF6A220E).toARGB32(),
  ];
  for (int i = 0; i <= segs; i++) {
    final double a = 2 * math.pi * i / segs;
    for (int j = 0; j < 3; j++) {
      final double r = radius + across[j] * width;
      final int v = i * 3 + j;
      pos[v * 2] = math.cos(a) * r;
      pos[v * 2 + 1] = math.sin(a) * r;
      tex[v * 2] = i / segs * wraps * tile;
      tex[v * 2 + 1] = (across[j] + 0.5) * width * 1.6;
      col[v] = shade[j];
    }
  }
  final Uint16List idx = Uint16List(segs * 2 * 6);
  int k = 0;
  for (int i = 0; i < segs; i++) {
    for (int j = 0; j < 2; j++) {
      final int a = i * 3 + j, b = a + 1, c = a + 3, d = a + 4;
      idx[k++] = a;
      idx[k++] = c;
      idx[k++] = b;
      idx[k++] = b;
      idx[k++] = c;
      idx[k++] = d;
    }
  }
  final ui.Vertices ring = ui.Vertices.raw(
    ui.VertexMode.triangles,
    pos,
    textureCoordinates: tex,
    colors: col,
    indices: idx,
  );

  // Plates, each drawn centred on angle 0.
  final int n = (2 * math.pi * radius / 40).round().clamp(8, 18);
  final LavaRandom rnd = LavaRandom(seed + 404);
  final List<Path> plates = <Path>[];
  final List<Path> cracks = <Path>[];
  final List<double> spans = <double>[];
  final double slot = 2 * math.pi / n;
  for (int p = 0; p < n; p++) {
    final double span = slot * rnd.range(0.66, 0.8);
    spans.add(span);
    final double outer = radius + width * 0.5 - width * 0.08;
    final double inner = radius - width * 0.5 + width * 0.1;
    final Path path = Path();
    const int steps = 16;
    // Outer edge, clockwise.
    for (int s = 0; s <= steps; s++) {
      final double a = -span / 2 + span * s / steps;
      final double r =
          outer - width * 0.14 * lavaNoise1(s * 0.55, seed + p * 13);
      final double x = math.cos(a) * r, y = math.sin(a) * r;
      if (s == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    // A jagged broken end.
    for (int s = 1; s < 3; s++) {
      final double r = outer - (outer - inner) * s / 3;
      final double a = span / 2 + rnd.range(-0.06, 0.04) * slot;
      path.lineTo(math.cos(a) * r, math.sin(a) * r);
    }
    for (int s = steps; s >= 0; s--) {
      final double a = -span / 2 + span * s / steps;
      final double r =
          inner + width * 0.14 * lavaNoise1(s * 0.55 + 50, seed + p * 13);
      path.lineTo(math.cos(a) * r, math.sin(a) * r);
    }
    for (int s = 2; s >= 1; s--) {
      final double r = outer - (outer - inner) * s / 3;
      final double a = -span / 2 + rnd.range(-0.04, 0.06) * slot;
      path.lineTo(math.cos(a) * r, math.sin(a) * r);
    }
    path.close();
    plates.add(path);
    // One hairline across most plates.
    final Path crack = Path();
    if (rnd.next() < 0.7) {
      final double a = rnd.range(-span * 0.3, span * 0.3);
      crack
        ..moveTo(math.cos(a) * (outer - 1), math.sin(a) * (outer - 1))
        ..lineTo(
          math.cos(a + rnd.range(-0.05, 0.05)) * radius,
          math.sin(a + rnd.range(-0.05, 0.05)) * radius,
        )
        ..lineTo(
          math.cos(a + rnd.range(-0.06, 0.06)) * (inner + 1.5),
          math.sin(a + rnd.range(-0.06, 0.06)) * (inner + 1.5),
        );
    }
    cracks.add(crack);
  }
  final List<Color> tones = <Color>[
    for (int p = 0; p < n; p++)
      Color.fromRGBO(255, 220, 190, 0.03 + 0.05 * lavaHash1(p, seed + 9)),
  ];
  return _Rim(ring, plates, cracks, spans, tones);
}

final Paint _paint = Paint()..isAntiAlias = true;
final Paint _stroke = Paint()
  ..style = PaintingStyle.stroke
  ..strokeJoin = StrokeJoin.round
  ..strokeCap = StrokeCap.round;

/// The Day Dial rim at [center], its ring centred on [radius] and [width]
/// wide. Magma flows round at about a turn every 100 s; the plates drift at
/// a third of that and sway, so the glowing gaps between them breathe.
void paintLavaDialRim(
  Canvas canvas,
  Offset center,
  double radius,
  double width, {
  required double time,
  int seed = 0,
  double heat = 1,
}) {
  final _Rim rim = _rimFor(radius, width, seed);
  canvas.save();
  canvas.translate(center.dx, center.dy);

  final double breath = 0.5 + 0.5 * math.sin(6.2832 * time / 4.2);
  _stroke
    ..strokeWidth = width * 2.6
    ..color = LavaHeat.color(0.4, (0.07 + 0.03 * breath) * heat);
  canvas.drawCircle(Offset.zero, radius, _stroke);
  _stroke
    ..strokeWidth = width * 1.6
    ..color = LavaHeat.color(0.46, (0.12 + 0.04 * breath) * heat);
  canvas.drawCircle(Offset.zero, radius, _stroke);

  canvas.save();
  canvas.rotate(time * 0.063);
  _paint
    ..shader = LavaTextures.molten
    ..color = const Color(0xFFFFFFFF);
  canvas.drawVertices(rim.ring, BlendMode.modulate, _paint);
  _paint.shader = null;
  canvas.restore();

  final int n = rim.plates.length;
  final double slot = 2 * math.pi / n;
  for (int p = 0; p < n; p++) {
    final double gap = slot - rim.spans[p];
    final double sway =
        gap *
        0.3 *
        math.sin(time * (0.21 + 0.07 * lavaHash1(p, seed)) + p * 1.7);
    final double a = slot * p + time * 0.021 + sway;
    canvas.save();
    canvas.rotate(a);
    // The plate's basalt turns with it.
    _paint
      ..shader = LavaTextures.crust
      ..color = const Color(0xFFFFFFFF);
    canvas.drawPath(rim.plates[p], _paint);
    _paint.shader = null;
    _paint.color = Color.fromRGBO(
      255,
      220,
      190,
      0.03 + 0.05 * lavaHash1(p, seed + 9),
    );
    canvas.drawPath(rim.plates[p], _paint);
    // Heat licking up the plate's edges, then the bright seam itself.
    _stroke
      ..strokeWidth = 4.5
      ..color = LavaHeat.color(0.5, 0.32 * heat);
    canvas.drawPath(rim.plates[p], _stroke);
    _stroke
      ..strokeWidth = 1.1
      ..color = LavaHeat.color(0.8 + 0.15 * breath, 0.9 * heat);
    canvas.drawPath(rim.plates[p], _stroke);
    lavaStrokeGlow(
      canvas,
      rim.cracks[p],
      (0.35 + 0.35 * lavaCrackLevel(1, 0, time, p % 3, seed)) * heat,
      0.6,
    );
    canvas.restore();
  }
  canvas.restore();
}
