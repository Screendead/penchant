import 'dart:math' as math;

// Shared curves and deterministic noise for Abyss's art. Everything is a pure
// function of its inputs, so any frame can be drawn at any moment.

// A stable 0..1 value for (i, salt).
double abyssHash(int i, [int salt = 0]) {
  int h = (i * 374761393 + salt * 668265263) & 0x7fffffff;
  h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff;
  h ^= h >> 16;
  return (h & 0xffffff) / 0x1000000;
}

double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

double easeOutCubic(double t) {
  final double u = 1 - clamp01(t);
  return 1 - u * u * u;
}

double easeInCubic(double t) {
  final double u = clamp01(t);
  return u * u * u;
}

double easeInOutCubic(double t) {
  final double u = clamp01(t);
  return u < 0.5 ? 4 * u * u * u : 1 - math.pow(-2 * u + 2, 3) / 2;
}

double easeInOutSine(double t) => 0.5 - 0.5 * math.cos(math.pi * clamp01(t));

double smoothstep(double a, double b, double v) {
  final double u = clamp01((v - a) / (b - a));
  return u * u * (3 - 2 * u);
}

// 0..1 over [a, b] of [t], clamped.
double phaseIn(double t, double a, double b) => clamp01((t - a) / (b - a));

// A jellyfish bell's beat over one cycle (phase 0..1): a quick contraction to
// 1, then a long slow relaxation back to 0.
double bellBeat(double phase) {
  final double p = phase - phase.floorToDouble();
  const double peak = 0.2;
  if (p < peak) {
    final double u = p / peak;
    return u * u * (3 - 2 * u);
  }
  final double u = (p - peak) / (1 - peak);
  return math.pow(1 - u, 2.4).toDouble();
}

// A bioluminescent flash at [age] seconds after it was triggered: a bright
// spike, then a glow that fades over [decay] seconds. Zero before it starts.
double flash(double age, {double decay = 1.1}) {
  if (age < 0) return 0;
  final double spike = math.exp(-age * 9);
  return clamp01(
    0.55 * spike + math.exp(-age / decay) * smoothstep(0, .06, age),
  );
}

// A damped spring settling from 1 to 0, for a squish or a wobble.
double dampedWobble(double t, {double freq = 2.6, double damping = 5}) {
  if (t <= 0) return 0;
  return math.exp(-damping * t) * math.sin(2 * math.pi * freq * t);
}
