import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'lava_controls.dart';
import 'lava_noise.dart';
import 'lava_palette.dart';
import 'lava_textures.dart';

/// The kinds of particle Lava throws.
enum LavaParticleKind {
  /// A fast streak that arcs and falls, white-yellow to red to dark.
  spark,

  /// A slow glowing mote that rises and sways, flickering as it cools.
  ember,

  /// A tumbling flake of cooled crust.
  ash,

  /// A heavy gob of magma thrown by an eruption, stretched by its speed.
  blob,
}

/// One particle as plain numbers, so a pool can reuse them.
class LavaParticle {
  double x = 0, y = 0, vx = 0, vy = 0;
  double age = 0, life = 1, size = 1, rotation = 0, spin = 0, phase = 0;
  LavaParticleKind kind = LavaParticleKind.spark;
  bool alive = false;

  double get progress => age / life;
}

/// Per-kind physics, in points and seconds.
abstract final class LavaParticlePhysics {
  /// Downward acceleration (negative rises).
  static double gravity(LavaParticleKind k) => switch (k) {
    LavaParticleKind.spark => 560,
    LavaParticleKind.ember => -46,
    LavaParticleKind.ash => 70,
    LavaParticleKind.blob => 820,
  };

  /// Velocity lost per second, as a rate.
  static double drag(LavaParticleKind k) => switch (k) {
    LavaParticleKind.spark => 1.15,
    LavaParticleKind.ember => 1.3,
    LavaParticleKind.ash => 2.6,
    LavaParticleKind.blob => 0.35,
  };

  static void step(LavaParticle p, double dt) {
    p.age += dt;
    if (p.age >= p.life) {
      p.alive = false;
      return;
    }
    final double damp = math.exp(-drag(p.kind) * dt);
    p.vx *= damp;
    p.vy = p.vy * damp + gravity(p.kind) * dt;
    if (p.kind == LavaParticleKind.ember || p.kind == LavaParticleKind.ash) {
      p.vx += math.sin(p.age * 5.5 + p.phase) * 38 * dt;
    }
    p.x += p.vx * dt;
    p.y += p.vy * dt;
    p.rotation += p.spin * dt;
  }
}

/// Where a press's particles come from and how they leave: spit upward from
/// the control's top near the touch, more from a bigger control.
abstract final class LavaSpawn {
  /// The burst for a press on [control] at [touch] (both in the same
  /// coordinates). Calls [emit] once per particle with a fresh particle to
  /// fill; returns how many it emitted.
  static int press(
    Rect control,
    Offset touch,
    int seed,
    LavaParticle Function() emit,
  ) {
    final LavaRandom r = LavaRandom(seed);
    final double size = math.sqrt(control.width * control.height);
    final int sparks = (size / 3.2).round().clamp(14, 26);
    final double tx = touch.dx.clamp(control.left, control.right);
    final double ty = control.top + control.height * 0.3;
    int n = 0;
    for (int i = 0; i < sparks; i++) {
      final double a = -math.pi / 2 + r.gauss() * 0.45;
      final double v = r.range(230, 580);
      emit()
        ..kind = LavaParticleKind.spark
        ..x = tx + r.gauss() * control.width * 0.12
        ..y = ty + r.range(-3, 3)
        ..vx = math.cos(a) * v
        ..vy = math.sin(a) * v
        ..life = r.range(0.45, 1.0)
        ..size = r.range(1.1, 2.0)
        ..phase = r.range(0, 6.28);
      n++;
    }
    final int embers = r.nextInt(4) + 5;
    for (int i = 0; i < embers; i++) {
      emit()
        ..kind = LavaParticleKind.ember
        ..x = tx + r.gauss() * control.width * 0.18
        ..y = ty + r.range(-2, 6)
        ..vx = r.gauss() * 30
        ..vy = -r.range(50, 130)
        ..life = r.range(1.0, 1.9)
        ..size = r.range(1.1, 2.0)
        ..phase = r.range(0, 6.28);
      n++;
    }
    for (int i = 0; i < 3; i++) {
      final double a = -math.pi / 2 + r.gauss() * 0.7;
      final double v = r.range(60, 130);
      emit()
        ..kind = LavaParticleKind.ash
        ..x = tx + r.gauss() * 6
        ..y = ty
        ..vx = math.cos(a) * v
        ..vy = math.sin(a) * v
        ..life = r.range(0.9, 1.4)
        ..size = r.range(2.2, 3.4)
        ..rotation = r.range(0, 6.28)
        ..spin = r.range(-7, 7)
        ..phase = r.range(0, 6.28);
      n++;
    }
    return n;
  }

  /// An eruption from a vent at [vent], [radius] its size: gobs of magma
  /// thrown up and falling back, a spray of sparks, embers, a little ash.
  static int eruption(
    Offset vent,
    double radius,
    int seed,
    LavaParticle Function() emit,
  ) {
    final LavaRandom r = LavaRandom(seed);
    int n = 0;
    for (int i = 0; i < 16; i++) {
      final double a = -math.pi / 2 + r.gauss() * 0.42;
      final double v = r.range(240, 540);
      emit()
        ..kind = LavaParticleKind.blob
        ..x = vent.dx + r.gauss() * radius * 0.25
        ..y = vent.dy - radius * 0.2
        ..vx = math.cos(a) * v
        ..vy = math.sin(a) * v
        ..life = r.range(1.0, 1.5)
        ..size = r.range(2.2, 5.6)
        ..phase = r.range(0, 6.28);
      n++;
    }
    for (int i = 0; i < 32; i++) {
      final double a = -math.pi / 2 + r.gauss() * 0.75;
      final double v = r.range(200, 620);
      emit()
        ..kind = LavaParticleKind.spark
        ..x = vent.dx + r.gauss() * radius * 0.3
        ..y = vent.dy - radius * 0.2
        ..vx = math.cos(a) * v
        ..vy = math.sin(a) * v
        ..life = r.range(0.5, 1.1)
        ..size = r.range(1.1, 2.1)
        ..phase = r.range(0, 6.28);
      n++;
    }
    for (int i = 0; i < 9; i++) {
      emit()
        ..kind = LavaParticleKind.ember
        ..x = vent.dx + r.gauss() * radius * 0.4
        ..y = vent.dy - radius * 0.3
        ..vx = r.gauss() * 40
        ..vy = -r.range(70, 170)
        ..life = r.range(1.2, 2.2)
        ..size = r.range(1.2, 2.2)
        ..phase = r.range(0, 6.28);
      n++;
    }
    for (int i = 0; i < 6; i++) {
      final double a = -math.pi / 2 + r.gauss() * 0.8;
      final double v = r.range(90, 200);
      emit()
        ..kind = LavaParticleKind.ash
        ..x = vent.dx
        ..y = vent.dy - radius * 0.3
        ..vx = math.cos(a) * v
        ..vy = math.sin(a) * v
        ..life = r.range(1.1, 1.7)
        ..size = r.range(2.4, 3.8)
        ..rotation = r.range(0, 6.28)
        ..spin = r.range(-8, 8)
        ..phase = r.range(0, 6.28);
      n++;
    }
    return n;
  }
}

final Paint _line = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round;
final Paint _dot = Paint()..isAntiAlias = true;

/// Paints one particle. Glows are layered strokes and circles, never a blur
/// or a layer, so a few hundred cost little.
void paintLavaParticle(Canvas canvas, LavaParticle p) {
  final double t = p.progress;
  switch (p.kind) {
    case LavaParticleKind.spark:
      final double heat = 1 - t * 1.05;
      final double alpha = 1 - lavaSmoothstep(0.7, 1, t);
      final double speed = math.sqrt(p.vx * p.vx + p.vy * p.vy);
      final double len = (speed * 0.034).clamp(2.5, 17.0);
      final double k = speed > 0 ? len / speed : 0;
      final Offset a = Offset(p.x, p.y);
      final Offset b = Offset(p.x - p.vx * k, p.y - p.vy * k);
      _line
        ..strokeWidth = p.size * 4.6
        ..color = LavaHeat.color(heat * 0.8, 0.18 * alpha);
      canvas.drawLine(a, b, _line);
      _line
        ..strokeWidth = p.size * 1.25
        ..color = LavaHeat.color(heat, alpha);
      canvas.drawLine(a, b, _line);
      // The white-hot head.
      _dot.color = LavaHeat.color(math.min(1, heat + 0.12), alpha);
      canvas.drawCircle(a, p.size * 0.95, _dot);
    case LavaParticleKind.ember:
      final double flicker = 0.72 + 0.28 * math.sin(p.age * 23 + p.phase);
      final double alpha = (1 - lavaSmoothstep(0.55, 1, t)) * flicker;
      final double heat = 0.95 - 0.6 * t;
      final Offset c = Offset(p.x, p.y);
      _dot.color = LavaHeat.color(heat * 0.75, 0.16 * alpha);
      canvas.drawCircle(c, p.size * 3.2, _dot);
      _dot.color = LavaHeat.color(heat, alpha);
      canvas.drawCircle(c, p.size * 0.75, _dot);
    case LavaParticleKind.ash:
      final double glow = 1 - lavaSmoothstep(0, 0.35, t);
      final double alpha = 1 - lavaSmoothstep(0.65, 1, t);
      final Color body = Color.lerp(
        LavaInk.ash,
        LavaHeat.color(0.7),
        glow,
      )!.withValues(alpha: alpha * 0.95);
      canvas.save();
      canvas.translate(p.x, p.y);
      canvas.rotate(p.rotation);
      // Foreshortened as it tumbles.
      canvas.scale(1, 0.35 + 0.65 * math.cos(p.rotation * 0.7).abs());
      _dot.color = body;
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset.zero,
          width: p.size,
          height: p.size * 0.7,
        ),
        _dot,
      );
      canvas.restore();
    case LavaParticleKind.blob:
      final double heat = 0.97 - 0.7 * t;
      final double alpha = 1 - lavaSmoothstep(0.75, 1, t);
      final double speed = math.sqrt(p.vx * p.vx + p.vy * p.vy);
      final double stretch = 1 + math.min(speed / 380, 1.2);
      canvas.save();
      canvas.translate(p.x, p.y);
      canvas.rotate(math.atan2(p.vy, p.vx));
      _dot.color = LavaHeat.color(heat * 0.75, 0.18 * alpha);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: p.size * 4.4 * stretch,
          height: p.size * 4.4,
        ),
        _dot,
      );
      _dot.color = LavaHeat.color(heat, alpha);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset.zero,
          width: p.size * 2 * stretch,
          height: p.size * 2,
        ),
        _dot,
      );
      _dot.color = LavaHeat.color(math.min(1, heat + 0.12), alpha * (1 - t));
      canvas.drawCircle(Offset(p.size * 0.3, 0), p.size * 0.5, _dot);
      canvas.restore();
  }
}

/// A fixed pool of particles with one step and one paint, for an effect
/// layer to own. [isIdle] says when it may stop its ticker.
class LavaParticlePool {
  LavaParticlePool([int capacity = 320])
    : _items = List<LavaParticle>.generate(capacity, (_) => LavaParticle());

  final List<LavaParticle> _items;
  int _cursor = 0;

  bool get isIdle {
    for (final LavaParticle p in _items) {
      if (p.alive) return false;
    }
    return true;
  }

  // Hands out the next slot, overwriting the oldest when full.
  LavaParticle _emit() {
    final LavaParticle p = _items[_cursor];
    _cursor = (_cursor + 1) % _items.length;
    return p
      ..alive = true
      ..age = 0
      ..rotation = 0
      ..spin = 0;
  }

  void press(Rect control, Offset touch, int seed) =>
      _spread(LavaSpawn.press(control, touch, seed, _emit), seed);

  void eruption(Offset vent, double radius, int seed) =>
      _spread(LavaSpawn.eruption(vent, radius, seed, _emit), seed);

  // Ages a new burst by up to two frames each, so it leaves as a spray
  // rather than one bright clump.
  void _spread(int count, int seed) {
    for (int i = 1; i <= count; i++) {
      final int at = (_cursor - i) % _items.length;
      LavaParticlePhysics.step(_items[at], 0.034 * lavaHash1(i, seed + 3));
    }
  }

  void step(double dt) {
    for (final LavaParticle p in _items) {
      if (p.alive) LavaParticlePhysics.step(p, dt);
    }
  }

  void paint(Canvas canvas) {
    for (final LavaParticle p in _items) {
      if (p.alive) paintLavaParticle(canvas, p);
    }
  }
}

// Kept for an effect layer that would rather batch embers through the
// shared sprite sheet than draw circles.
final Float32List _emberXf = Float32List(64 * 4);
final Float32List _emberRects = Float32List(64 * 4);
final Int32List _emberColors = Int32List(64);
final Paint _atlasPaint = Paint()
  ..blendMode = BlendMode.plus
  ..filterQuality = FilterQuality.medium;

/// Draws up to 64 glowing motes in one call through the sprite sheet:
/// [xs], [ys], [sizes] and [heats] (0..1) and [alphas] per mote.
void paintLavaMotes(
  Canvas canvas,
  int count,
  List<double> xs,
  List<double> ys,
  List<double> sizes,
  List<double> heats,
  List<double> alphas,
) {
  final int n = math.min(count, 64);
  if (n == 0) return;
  final ui.Image sheet = LavaTextures.sprites;
  for (int i = 0; i < n; i++) {
    lavaAtlasPut(
      _emberXf,
      _emberRects,
      i,
      LavaTextures.emberSprite,
      xs[i],
      ys[i],
      sizes[i] / 16,
      0,
    );
    _emberColors[i] = LavaHeat.color(heats[i], alphas[i]).toARGB32();
  }
  canvas.drawRawAtlas(
    sheet,
    Float32List.sublistView(_emberXf, 0, n * 4),
    Float32List.sublistView(_emberRects, 0, n * 4),
    Int32List.sublistView(_emberColors, 0, n),
    BlendMode.modulate,
    null,
    _atlasPaint,
  );
}
