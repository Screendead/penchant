import 'dart:math' as math;
import 'dart:ui';

/// A side-view stick figure facing +x, in metres with the floor at y = 0 and y up.
///
/// Every angle is a segment's absolute direction in degrees from its proximal joint: 0 points down, 90 forward
/// (+x), 180 up and -90 back. The second arm and leg are the far side; unset, they copy the near side.
class Pose {
  const Pose({
    this.torso = 180,
    this.head = 0,
    this.thigh = 0,
    this.shin = 0,
    this.foot = 90,
    this.thigh2,
    this.shin2,
    this.foot2,
    this.upper = 4,
    this.fore = 10,
    this.upper2,
    this.fore2,
    this.anchor = 'ankle',
    this.at = Offset.zero,
    this.hand,
    this.hand2,
    this.ankle,
    this.ankle2,
    this.legBend = 1,
    this.armBend = -1,
  });

  final double torso;

  /// The neck and head's turn from the torso's line.
  final double head;
  final double thigh, shin, foot, upper, fore;
  final double? thigh2, shin2, foot2, upper2, fore2;

  /// The joint held at [at]; everything else hangs off it.
  final String anchor;
  final Offset at;

  /// Where a wrist or ankle is planted; set, the limb is solved to reach it and its angles are ignored.
  final Offset? hand, hand2, ankle, ankle2;

  /// Which side of the root-to-target line the elbow or knee falls on: 1 counter-clockwise, -1 clockwise.
  final double legBend, armBend;

  Pose copyWith({
    double? torso,
    double? head,
    double? thigh,
    double? shin,
    double? foot,
    double? thigh2,
    double? shin2,
    double? foot2,
    double? upper,
    double? fore,
    double? upper2,
    double? fore2,
    Offset? at,
    Offset? hand,
    Offset? hand2,
    Offset? ankle,
    Offset? ankle2,
  }) => Pose(
    torso: torso ?? this.torso,
    head: head ?? this.head,
    thigh: thigh ?? this.thigh,
    shin: shin ?? this.shin,
    foot: foot ?? this.foot,
    thigh2: thigh2 ?? this.thigh2,
    shin2: shin2 ?? this.shin2,
    foot2: foot2 ?? this.foot2,
    upper: upper ?? this.upper,
    fore: fore ?? this.fore,
    upper2: upper2 ?? this.upper2,
    fore2: fore2 ?? this.fore2,
    anchor: anchor,
    at: at ?? this.at,
    hand: hand ?? this.hand,
    hand2: hand2 ?? this.hand2,
    ankle: ankle ?? this.ankle,
    ankle2: ankle2 ?? this.ankle2,
    legBend: legBend,
    armBend: armBend,
  );

  static Pose lerp(Pose a, Pose b, double t) {
    double l(double x, double y) => x + (y - x) * t;
    Offset? o(Offset? x, Offset? y) =>
        x == null || y == null ? (t < 0.5 ? x : y) : Offset.lerp(x, y, t);
    return Pose(
      torso: l(a.torso, b.torso),
      head: l(a.head, b.head),
      thigh: l(a.thigh, b.thigh),
      shin: l(a.shin, b.shin),
      foot: l(a.foot, b.foot),
      thigh2: l(a.thigh2 ?? a.thigh, b.thigh2 ?? b.thigh),
      shin2: l(a.shin2 ?? a.shin, b.shin2 ?? b.shin),
      foot2: l(a.foot2 ?? a.foot, b.foot2 ?? b.foot),
      upper: l(a.upper, b.upper),
      fore: l(a.fore, b.fore),
      upper2: l(a.upper2 ?? a.upper, b.upper2 ?? b.upper),
      fore2: l(a.fore2 ?? a.fore, b.fore2 ?? b.fore),
      anchor: a.anchor,
      at: Offset.lerp(a.at, b.at, t)!,
      hand: o(a.hand, b.hand),
      hand2: o(a.hand2, b.hand2),
      ankle: o(a.ankle, b.ankle),
      ankle2: o(a.ankle2, b.ankle2),
      legBend: a.legBend,
      armBend: a.armBend,
    );
  }
}

/// Segment lengths, in metres, of a figure about 1.75 m tall.
abstract final class Bones {
  static const double torso = 0.50;
  static const double neck = 0.09;
  static const double headRadius = 0.11;
  static const double upper = 0.30;
  static const double fore = 0.27;
  static const double thigh = 0.44;
  static const double shin = 0.43;
  static const double toe = 0.15;
  static const double heel = 0.05;
}

Offset dir(double degrees) {
  final double r = degrees * math.pi / 180;
  return Offset(math.sin(r), -math.cos(r));
}

/// The figure's joints in world space.
class Rig {
  Rig(this.j);

  final Map<String, Offset> j;

  Offset operator [](String name) => j[name]!;

  Iterable<Offset> get points => j.values;

  Rig shifted(Offset by) => Rig(<String, Offset>{
    for (final MapEntry<String, Offset> e in j.entries) e.key: e.value + by,
  });
}

/// The joint and the end of two bones, [a] then [b], reaching from [root] towards [target]; [bend] picks the side the
/// joint falls on.
(Offset, Offset) ik(
  Offset root,
  Offset target,
  double a,
  double b,
  double bend,
) {
  final Offset v = target - root;
  final double d = v.distance.clamp((a - b).abs() + 1e-4, a + b - 1e-4);
  final double base = math.atan2(v.dy, v.dx);
  final double cosA = ((a * a + d * d - b * b) / (2 * a * d)).clamp(-1.0, 1.0);
  final double mid = base + bend * math.acos(cosA);
  final Offset m = root + Offset(math.cos(mid), math.sin(mid)) * a;
  final double end = math.atan2(target.dy - m.dy, target.dx - m.dx);
  return (m, m + Offset(math.cos(end), math.sin(end)) * b);
}

Rig resolve(Pose p) {
  final Map<String, Offset> j = <String, Offset>{};
  const Offset hip = Offset.zero;
  j['hip'] = hip;
  final Offset shoulder = hip + dir(p.torso) * Bones.torso;
  j['shoulder'] = shoulder;
  final Offset neck = shoulder + dir(p.torso + p.head) * Bones.neck;
  j['neck'] = neck;
  j['head'] = neck + dir(p.torso + p.head) * Bones.headRadius;

  void arm(String s, double upper, double fore) {
    final Offset e = shoulder + dir(upper) * Bones.upper;
    j['elbow$s'] = e;
    j['wrist$s'] = e + dir(fore) * Bones.fore;
  }

  void leg(String s, double thigh, double shin, double foot) {
    final Offset k = hip + dir(thigh) * Bones.thigh;
    j['knee$s'] = k;
    final Offset a = k + dir(shin) * Bones.shin;
    j['ankle$s'] = a;
    j['toe$s'] = a + dir(foot) * Bones.toe;
    j['heel$s'] = a - dir(foot) * Bones.heel;
  }

  arm('', p.upper, p.fore);
  arm('2', p.upper2 ?? p.upper, p.fore2 ?? p.fore);
  leg('', p.thigh, p.shin, p.foot);
  leg('2', p.thigh2 ?? p.thigh, p.shin2 ?? p.shin, p.foot2 ?? p.foot);

  final Offset shift = p.at - j[p.anchor]!;
  for (final String k in j.keys.toList()) {
    j[k] = j[k]! + shift;
  }

  void plantArm(String s, Offset target) {
    final (Offset e, Offset w) = ik(
      j['shoulder']!,
      target,
      Bones.upper,
      Bones.fore,
      p.armBend,
    );
    j['elbow$s'] = e;
    j['wrist$s'] = w;
  }

  void plantLeg(String s, Offset target, double foot) {
    final (Offset k, Offset a) = ik(
      j['hip']!,
      target,
      Bones.thigh,
      Bones.shin,
      p.legBend,
    );
    j['knee$s'] = k;
    j['ankle$s'] = a;
    j['toe$s'] = a + dir(foot) * Bones.toe;
    j['heel$s'] = a - dir(foot) * Bones.heel;
  }

  if (p.hand != null) plantArm('', p.hand!);
  if (p.hand2 != null) plantArm('2', p.hand2!);
  if (p.ankle != null) plantLeg('', p.ankle!, p.foot);
  if (p.ankle2 != null) plantLeg('2', p.ankle2!, p.foot2 ?? p.foot);
  return Rig(j);
}

/// One keyframe: the pose, how long it holds there, and how long the move to the next one takes, in seconds.
typedef Key = (Pose pose, double hold, double move);

/// Loops through [keys] with an ease in and out on each move; t runs 0 to 1 over the whole loop.
Pose keyframes(List<Key> keys, double t) {
  final double total = keys.fold(0, (double s, Key k) => s + k.$2 + k.$3);
  double at = (t - t.floorToDouble()) * total;
  for (int i = 0; i < keys.length; i++) {
    final (Pose pose, double hold, double move) = keys[i];
    if (at < hold) return pose;
    at -= hold;
    if (at < move) {
      final double x = at / move;
      final double eased = x < 0.5
          ? 4 * x * x * x
          : 1 - math.pow(-2 * x + 2, 3) / 2;
      return Pose.lerp(pose, keys[(i + 1) % keys.length].$1, eased);
    }
    at -= move;
  }
  return keys.first.$1;
}

double keysSeconds(List<Key> keys) =>
    keys.fold(0, (double s, Key k) => s + k.$2 + k.$3);

/// The loop position where keyframe [index] is held, for the still pose.
double keyT(List<Key> keys, int index) {
  double at = 0;
  for (int i = 0; i < index; i++) {
    at += keys[i].$2 + keys[i].$3;
  }
  return (at + keys[index].$2 / 2) / keysSeconds(keys);
}

/// A figure facing the viewer, in the same world as [resolve].
///
/// [Pose.torso] is the spine's direction from the pelvis (180 upright) and [Pose.head] the head's turn from it. Arm
/// angles are measured from the spine's downward line: 0 hangs, 90 points out to the side, 180 points up past the
/// ear. The first arm is on the right of the picture and the second mirrors it outwards. The legs stand straight.
Rig resolveFront(Pose p) {
  final Map<String, Offset> j = <String, Offset>{};
  const Offset pelvis = Offset(0, 0.93);
  j['hip'] = pelvis;
  final Offset shoulder = pelvis + dir(p.torso) * Bones.torso;
  j['shoulder'] = shoulder;
  j['neck'] = shoulder + dir(p.torso + p.head) * Bones.neck;
  j['head'] = j['neck']! + dir(p.torso + p.head) * Bones.headRadius;
  final double down = p.torso - 180;
  for (final (String s, double side, double upper, double fore)
      in <(String, double, double, double)>[
        ('', 1, p.upper, p.fore),
        ('2', -1, p.upper2 ?? p.upper, p.fore2 ?? p.fore),
      ]) {
    final Offset root =
        shoulder + dir(p.torso - 90 * side) * 0.18 - dir(p.torso) * 0.03;
    j['armRoot$s'] = root;
    final Offset elbow = root + dir(down + side * upper) * Bones.upper;
    j['elbow$s'] = elbow;
    j['wrist$s'] = elbow + dir(down + side * fore) * Bones.fore;
    final Offset hip = pelvis + Offset(0.1 * side, 0);
    final Offset ankle = Offset(0.13 * side, 0.07);
    j['legRoot$s'] = hip;
    j['knee$s'] = Offset.lerp(hip, ankle, 0.5)!;
    j['ankle$s'] = ankle;
    j['heel$s'] = Offset(0.11 * side, 0);
    j['toe$s'] = Offset(0.21 * side, 0);
  }
  return Rig(j);
}
