part of 'figures.dart';

/// Nothing left to do today: lying in a hammock with a knee up and an arm over the side, rocking slowly.
FigureDef _hammock() {
  const Offset hook = Offset(1.24, 1.16), end = Offset(0.98, 0.94);
  const double low = 0.5;
  // The cloth's height at [x] from its middle.
  double cloth(double x) => low + (end.dy - low) * (x / end.dx) * (x / end.dx);
  Offset on(double x) => Offset(x, cloth(x) + 0.06);
  // The point lying on the cloth a bone's length from [p], towards the feet (1) or the head (-1).
  Offset along(Offset p, double bone, double side) {
    double near = 0, far = bone;
    for (int i = 0; i < 30; i++) {
      final double mid = (near + far) / 2;
      (on(p.dx + side * mid) - p).distance < bone ? near = mid : far = mid;
    }
    return on(p.dx + side * near);
  }

  // Rocked with the cloth, about a point well above it.
  Offset rocked(Offset p, double t) {
    final double a = 1.6 * math.pi / 180 * math.sin(2 * math.pi * t);
    final Offset v = p - const Offset(0, 2.7);
    return Offset(
      v.dx * math.cos(a) - v.dy * math.sin(a),
      2.7 + v.dx * math.sin(a) + v.dy * math.cos(a),
    );
  }

  final Offset hip = on(0.03);
  final Offset shoulder = along(hip, Bones.torso, -1);
  final Offset nape = shoulder + dir(-140) * Bones.neck;
  final Offset farKnee = along(hip, Bones.thigh, 1);
  final Offset farAnkle = along(farKnee, Bones.shin, 1);
  final (Offset knee, Offset ankle) = ik(
    hip,
    on(0.52),
    Bones.thigh,
    Bones.shin,
    1,
  );
  final Offset flat = on(0.62) - on(0.52);
  final Offset sole = flat / flat.distance;
  // The far arm lies behind the body, so it has no joints.
  final Map<String, Offset> lying = <String, Offset>{
    'hip': hip,
    'shoulder': shoulder,
    'neck': nape,
    'head': nape + dir(-140) * Bones.headRadius,
    'knee2': farKnee,
    'ankle2': farAnkle,
    'toe2': farAnkle + dir(188) * Bones.toe,
    'heel2': farAnkle - dir(188) * Bones.heel,
    'knee': knee,
    'ankle': ankle,
    'toe': ankle + sole * Bones.toe,
    'heel': ankle - sole * Bones.heel,
  };
  return FigureDef(
    seconds: 5.2,
    still: 0,
    rig: (double t) {
      final Map<String, Offset> j = lying.map(
        (String k, Offset p) => MapEntry<String, Offset>(k, rocked(p, t)),
      );
      // The hanging arm follows the cloth a little late.
      final double turn = 2 * math.pi * t;
      final Offset elbow =
          j['shoulder']! + dir(-5 + 4 * math.sin(turn - 0.7)) * Bones.upper;
      j['elbow'] = elbow;
      j['wrist'] = elbow + dir(-2 + 7 * math.sin(turn - 1.1)) * Bones.fore;
      return Rig(j);
    },
    back: (PropCanvas c, Rig r, double t) {
      for (final double side in const <double>[-1, 1]) {
        c.line(
          Offset(side * hook.dx, 0),
          Offset(side * hook.dx, hook.dy + 0.12),
          weight: 1.4,
        );
        c.line(
          Offset(side * hook.dx, hook.dy),
          rocked(Offset(side * end.dx, end.dy), t),
          weight: 0.8,
        );
      }
      c.path(<Offset>[
        for (int i = -20; i <= 20; i++)
          rocked(Offset(i / 20 * end.dx, cloth(i / 20 * end.dx)), t),
      ], hot: true);
    },
    extent: Rect.fromLTRB(-hook.dx - 0.05, 0, hook.dx + 0.05, hook.dy + 0.12),
  );
}
