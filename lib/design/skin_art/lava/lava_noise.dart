import 'dart:math' as math;

// Integer hashing and value noise, deterministic for a seed so a control's
// cracks, drips and plates come out the same on every frame and every launch.

int _mix(int h) {
  h &= 0xffffffff;
  h = ((h ^ (h >> 15)) * 0x2c1b3c6d) & 0xffffffff;
  h = ((h ^ (h >> 12)) * 0x297a2d39) & 0xffffffff;
  h ^= h >> 15;
  return h & 0xffffffff;
}

/// 0..1 for an integer and a seed.
double lavaHash1(int x, int seed) =>
    _mix(x * 374761393 + seed * 668265263 + 0x165667b1) / 4294967295.0;

/// 0..1 for a lattice point and a seed.
double lavaHash2(int x, int y, int seed) =>
    _mix(x * 374761393 + y * 668265263 + seed * 1274126177 + 0x27d4eb2f) /
    4294967295.0;

double _smooth(double t) => t * t * (3 - 2 * t);

/// Smooth 1D value noise, 0..1.
double lavaNoise1(double x, int seed) {
  final int i = x.floor();
  final double f = _smooth(x - i);
  final double a = lavaHash1(i, seed), b = lavaHash1(i + 1, seed);
  return a + (b - a) * f;
}

/// Smooth 2D value noise, 0..1. With a period the lattice wraps, so a texture
/// built from it tiles without a seam.
double lavaNoise2(double x, double y, int seed, {int period = 0}) {
  int ix = x.floor(), iy = y.floor();
  final double fx = _smooth(x - ix), fy = _smooth(y - iy);
  int ix1 = ix + 1, iy1 = iy + 1;
  if (period > 0) {
    ix %= period;
    iy %= period;
    ix1 %= period;
    iy1 %= period;
  }
  final double a = lavaHash2(ix, iy, seed), b = lavaHash2(ix1, iy, seed);
  final double c = lavaHash2(ix, iy1, seed), d = lavaHash2(ix1, iy1, seed);
  final double top = a + (b - a) * fx, bottom = c + (d - c) * fx;
  return top + (bottom - top) * fy;
}

/// Fractal value noise, 0..1. The period applies to the first octave and
/// doubles with each, so the sum still tiles.
double lavaFbm2(
  double x,
  double y,
  int seed, {
  int octaves = 3,
  int period = 0,
}) {
  double sum = 0, amp = 0.5, norm = 0, fx = x, fy = y;
  int p = period;
  for (int o = 0; o < octaves; o++) {
    sum += amp * lavaNoise2(fx, fy, seed + o * 31, period: p);
    norm += amp;
    amp *= 0.5;
    fx *= 2;
    fy *= 2;
    p *= 2;
  }
  return sum / norm;
}

/// A small seeded generator for building geometry once.
class LavaRandom {
  LavaRandom(int seed) : _r = math.Random(seed);
  final math.Random _r;

  double next() => _r.nextDouble();
  double range(double a, double b) => a + (b - a) * _r.nextDouble();
  int nextInt(int n) => _r.nextInt(n);

  /// Roughly normal, mean 0, deviation 1.
  double gauss() =>
      (_r.nextDouble() + _r.nextDouble() + _r.nextDouble() - 1.5) * 2;
}

double lavaClamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

double lavaSmoothstep(double a, double b, double x) {
  final double t = lavaClamp01((x - a) / (b - a));
  return t * t * (3 - 2 * t);
}

double lavaEaseOutCubic(double t) {
  final double u = 1 - lavaClamp01(t);
  return 1 - u * u * u;
}

double lavaEaseInOut(double t) {
  final double x = lavaClamp01(t);
  return x < 0.5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
}
