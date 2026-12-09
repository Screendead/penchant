part of 'figures.dart';

/// Warm-up and mobility moves.
final Map<String, FigureDef> _warmupFigures = <String, FigureDef>{
  'march': FigureDef(
    seconds: 1.3,
    rig: (double t) => _wMarch(t, knee: 72, arm: 30, hop: 0, lean: 0),
    still: 0.25,
    highlight: _both(<String>['thigh']),
  ),
  'highKnees': FigureDef(
    seconds: 0.62,
    rig: (double t) => _wMarch(t, knee: 96, arm: 46, hop: 0.06, lean: 4),
    still: 0.25,
    highlight: _both(<String>['thigh', 'shin']),
  ),
  'armCircles': FigureDef(
    seconds: 1.6,
    rig: _wArmCircles,
    still: 0.36,
    highlight: _both(<String>['upper', 'fore']),
    trace: 'wrist',
  ),
  'legSwings': FigureDef(
    seconds: 1.5,
    rig: _wLegSwings,
    still: 0,
    highlight: <String>{'thigh', 'shin'},
    trace: 'ankle',
  ),
  'hipCircles': FigureDef(
    seconds: 2.4,
    rig: _wHipCircles,
    still: 0.1,
    highlight: <String>{'torso'},
    trace: 'hip',
    frontView: true,
  ),
  'torsoTwist': FigureDef(
    seconds: 2.4,
    rig: _wTwist,
    still: 0.25,
    highlight: _both(<String>['upper', 'fore']),
    trace: 'wrist',
    frontView: true,
  ),
  'sideBend': _wSideBend(),
  'jumpingJack': FigureDef(
    seconds: 1.0,
    rig: _wJack,
    still: 0.5,
    highlight: _both(<String>['upper', 'fore', 'thigh', 'shin']),
    frontView: true,
  ),
  'inchworm': _wInchworm(),
  'catCow': _wCatCow(),
  'childsPose': _wChildsPose(),
  'downDog': _wDownDog(),
  'hipFlexorStretch': _wHipFlexor(),
  'hamstringStretch': _wHamstring(),
  'worldsGreatest': _wWorldsGreatest(),
  'openBook': _wOpenBook(),
  'shoulderRolls': FigureDef(
    seconds: 1.8,
    rig: _wShoulderRolls,
    still: 0,
    highlight: _both(<String>['upper']),
    trace: 'armRoot',
  ),
  'ankleBounce': _wAnkleBounce(),
};

/// A point in front-view space: x to the picture's right, y up, z toward the viewer.
typedef _W3 = (double, double, double);

/// How far a point nearer the viewer drops on the page: the front views are seen from a little above.
const double _wDepth = 0.3;

Offset _wSee(_W3 p) => Offset(p.$1, p.$2 - _wDepth * p.$3);

/// Two-bone reach from [root] to [target]; [bend] picks the side the middle joint falls on, as in [Pose.armBend].
(Offset, Offset) _wIk(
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

/// A front-view figure like [resolveFront], with the pelvis free to move, the ankles [stance] out from the middle,
/// the shoulders turned [twist] degrees about the spine (positive turns the chest to the picture's right) and arms
/// given as [resolveFront] angles, as 3D points [arms] (elbow, wrist, elbow2, wrist2 from the shoulders' centre,
/// before the twist), or as planted wrists [hands] with the elbows out.
Rig _wFront({
  _W3 pelvis = (0, 0.93, 0),
  double torso = 180,
  double head = 0,
  double twist = 0,
  double upper = 8,
  double fore = 10,
  double? upper2,
  double? fore2,
  List<_W3>? arms,
  (Offset, Offset)? hands,
  double stance = 0.13,
  double lift = 0,
}) {
  final Map<String, Offset> j = <String, Offset>{};
  final Offset hip = _wSee(pelvis) + Offset(0, lift);
  j['hip'] = hip;
  j['hip2'] = hip;
  final Offset spine = dir(torso);
  final Offset across = dir(torso - 90);
  final Offset shoulder = hip + spine * Bones.torso;
  j['shoulder'] = shoulder;
  j['neck'] = shoulder + dir(torso + head) * Bones.neck;
  j['head'] = j['neck']! + dir(torso + head) * Bones.headRadius;
  final double tw = twist * math.pi / 180;
  Offset body(_W3 p) {
    final double x = p.$1 * math.cos(tw) + p.$3 * math.sin(tw);
    final double z = -p.$1 * math.sin(tw) + p.$3 * math.cos(tw);
    return shoulder + across * x + spine * p.$2 - Offset(0, _wDepth * z);
  }

  final double down = torso - 180;
  for (final (String s, double side, double up, double lo)
      in <(String, double, double, double)>[
        ('', 1, upper, fore),
        ('2', -1, upper2 ?? upper, fore2 ?? fore),
      ]) {
    final Offset root = body((0.18 * side, -0.03, 0));
    j['armRoot$s'] = root;
    if (arms != null) {
      j['elbow$s'] = body(arms[s.isEmpty ? 0 : 2]);
      j['wrist$s'] = body(arms[s.isEmpty ? 1 : 3]);
    } else if (hands != null) {
      final (Offset e, Offset w) = _wIk(
        root,
        s.isEmpty ? hands.$1 : hands.$2,
        Bones.upper,
        Bones.fore,
        side,
      );
      j['elbow$s'] = e;
      j['wrist$s'] = w;
    } else {
      final Offset elbow = root + dir(down + side * up) * Bones.upper;
      j['elbow$s'] = elbow;
      j['wrist$s'] = elbow + dir(down + side * lo) * Bones.fore;
    }
    final Offset legRoot = hip + Offset(0.1 * side, 0);
    final Offset ankle = Offset(stance * side, 0.07 + lift);
    j['legRoot$s'] = legRoot;
    final Offset leg = ankle - legRoot;
    final double reach = (Bones.thigh + Bones.shin) / 2;
    final double slack = math.max(0, reach * reach - leg.distanceSquared / 4);
    final Offset out = Offset(-leg.dy, leg.dx) / leg.distance * side;
    j['knee$s'] =
        Offset.lerp(legRoot, ankle, 0.5)! + out * math.sqrt(slack) * 0.4;
    j['ankle$s'] = ankle;
    j['heel$s'] = Offset((stance - 0.02) * side, lift);
    j['toe$s'] = Offset((stance + 0.08) * side, lift);
  }
  return Rig(j);
}

/// Rounds (positive [bulge]) or hollows (negative) the back: the spine becomes two segments meeting [bulge] metres
/// behind its middle, the arms hang from the true shoulder and the neck carries on the upper segment's line.
Rig _wArch(Rig r, double bulge) {
  if (bulge.abs() < 1e-3) return r;
  final Offset hip = r['hip'], shoulder = r['shoulder'];
  final Offset u = (shoulder - hip) / Bones.torso;
  final Offset apex =
      Offset.lerp(hip, shoulder, 0.5)! + Offset(-u.dy, u.dx) * bulge;
  final Offset top = shoulder - apex;
  final Offset up = top / top.distance;
  final double turn = math.atan2(up.dy, up.dx) - math.atan2(u.dy, u.dx);
  final Offset look = (r['head'] - r['neck']) / Bones.headRadius;
  final Offset turned = Offset(
    look.dx * math.cos(turn) - look.dy * math.sin(turn),
    look.dx * math.sin(turn) + look.dy * math.cos(turn),
  );
  final Offset neck = shoulder + up * Bones.neck;
  return Rig(<String, Offset>{
    ...r.j,
    'shoulder': apex,
    'armRoot': shoulder,
    'armRoot2': shoulder,
    'neck': neck,
    'head': neck + turned * Bones.headRadius,
  });
}

/// One keyframe of a flowing move: the pose, how rounded the back is (see [_wArch]), the hold and the move.
typedef _WKey = (Pose pose, double arch, double hold, double move);

FigureDef _wFlow(
  List<_WKey> keys, {
  required int still,
  Set<String> highlight = const <String>{},
  String? trace,
  PropsAt? back,
  PropsAt? front,
  Rect? extent,
}) {
  final List<Key> poses = <Key>[for (final _WKey k in keys) (k.$1, k.$3, k.$4)];
  final List<Key> arches = <Key>[
    for (final _WKey k in keys) (Pose(torso: k.$2), k.$3, k.$4),
  ];
  return FigureDef(
    seconds: keysSeconds(poses),
    rig: (double t) =>
        _wArch(resolve(keyframes(poses, t)), keyframes(arches, t).torso),
    still: keyT(poses, still),
    highlight: highlight,
    trace: trace,
    back: back,
    front: front,
    extent: extent,
  );
}

/// An exercise mat on the floor from [left] to [right].
PropsAt _wMat(double left, double right) =>
    (PropCanvas c, Rig r, double t) =>
        c.box(Rect.fromLTRB(left, -0.075, right, -0.04), radius: 0.015);

Rig _wMarch(
  double t, {
  required double knee,
  required double arm,
  required double hop,
  required double lean,
}) {
  final double p = 2 * math.pi * t;
  (double, double, double) leg(double phase) {
    final double up = math.pow(math.max(0, math.sin(phase)), 1.3).toDouble();
    final double thigh = knee * up;
    final double shin = thigh - (knee + 8) * up;
    final double stance = hop > 0 ? 62 : 90;
    return (thigh, shin, shin + stance + (68 - stance) * up);
  }

  final (double h1, double s1, double f1) = leg(p);
  final (double h2, double s2, double f2) = leg(p + math.pi);
  final double a = arm * math.sin(p);
  final Rig r = _ground(
    resolve(
      Pose(
        torso: 180 - lean,
        head: lean,
        thigh: h1,
        shin: s1,
        foot: f1,
        thigh2: h2,
        shin2: s2,
        foot2: f2,
        upper: -a,
        fore: -a + 85,
        upper2: a,
        fore2: a + 85,
        anchor: 'hip',
        at: const Offset(0, 1),
      ),
    ),
  );
  final double c = math.cos(p);
  return r.shifted(Offset(0, hop * math.pow(c * c, 6).toDouble()));
}

Rig _wArmCircles(double t) {
  final double a = 360 * t;
  return resolve(
    Pose(upper: a + 6, fore: a + 12, upper2: a - 24, fore2: a - 18, head: 4),
  );
}

Rig _wLegSwings(double t) {
  final double c = math.cos(2 * math.pi * t);
  final double thigh = 22 + 52 * c;
  final double flex = 6 + 22 * math.max(0, -c);
  final double shin = thigh - flex;
  return resolve(
    Pose(
      torso: 180 + 0.08 * (thigh - 22),
      head: -0.08 * (thigh - 22),
      thigh: thigh,
      shin: shin,
      foot: shin + 80,
      thigh2: 0,
      shin2: 0,
      foot2: 90,
      upper: -26 * c,
      fore: -26 * c + 24,
      upper2: 26 * c,
      fore2: 26 * c + 24,
      anchor: 'ankle2',
    ),
  );
}

Rig _wHipCircles(double t) {
  final double p = 2 * math.pi * t;
  final double x = 0.13 * math.cos(p);
  final _W3 pelvis = (x, 0.89, 0.16 * math.sin(p));
  final Offset hip = _wSee(pelvis);
  final double lean = math.asin((1.4 * x).clamp(-1.0, 1.0)) * 180 / math.pi;
  return _wFront(
    pelvis: pelvis,
    torso: 180 + lean,
    head: -lean * 0.8,
    hands: (hip + const Offset(0.17, 0.1), hip + const Offset(-0.17, 0.1)),
    stance: 0.2,
  );
}

Rig _wTwist(double t) {
  final double twist = 62 * math.sin(2 * math.pi * t);
  final Rig r = _wFront(
    twist: twist,
    pelvis: (0, 0.91, 0),
    stance: 0.22,
    arms: const <_W3>[
      (0.11, -0.04, 0.27),
      (0.03, -0.05, 0.55),
      (-0.11, -0.04, 0.27),
      (-0.03, -0.05, 0.55),
    ],
  );
  return Rig(<String, Offset>{
    ...r.j,
    'head': r['head'] + Offset(0.05 * math.sin(twist * math.pi / 180), 0),
  });
}

FigureDef _wSideBend() {
  const List<Key> keys = <Key>[
    (Pose(upper: 8, fore: 10), 0.5, 2.2),
    (Pose(torso: 154, upper: 6, fore: 0, upper2: 168, fore2: 222), 1.6, 2.2),
    (Pose(upper: 8, fore: 10), 0.5, 2.2),
    (Pose(torso: 206, upper: 168, fore: 222, upper2: 6, fore2: 0), 1.6, 2.2),
  ];
  return FigureDef(
    seconds: keysSeconds(keys),
    rig: (double t) {
      final Pose p = keyframes(keys, t);
      return _wFront(
        torso: p.torso,
        head: (180 - p.torso) * 0.3,
        upper: p.upper,
        fore: p.fore,
        upper2: p.upper2,
        fore2: p.fore2,
        stance: 0.2,
        pelvis: (0, 0.91, 0),
      );
    },
    still: keyT(keys, 1),
    highlight: <String>{'torso'},
    frontView: true,
  );
}

Rig _wJack(double t) {
  final double p = 2 * math.pi * t;
  final double open = (1 - math.cos(p)) / 2;
  final double s = math.sin(p);
  final double stance = 0.13 + 0.3 * open;
  const double leg = Bones.thigh + Bones.shin - 0.02;
  final double drop =
      leg - math.sqrt(leg * leg - (stance - 0.1) * (stance - 0.1));
  return _wFront(
    pelvis: (0, 0.93 - drop, 0),
    upper: 10 + 158 * open,
    fore: 12 + 166 * open,
    stance: stance,
    lift: 0.08 * s * s,
  );
}

FigureDef _wInchworm() {
  const Offset toe = Offset(0.15, 0);
  const Pose stand = Pose(upper: 4, fore: 8, anchor: 'toe', at: toe);
  const Pose fold = Pose(
    torso: 36,
    head: 10,
    thigh: 40,
    shin: -12,
    anchor: 'toe',
    at: toe,
  );
  const Pose pike = Pose(
    torso: 58,
    thigh: -26,
    shin: -26,
    foot: 52,
    anchor: 'toe',
    at: toe,
  );
  const Pose plank = Pose(
    torso: 109,
    head: -4,
    thigh: -71,
    shin: -71,
    foot: 20,
    anchor: 'toe',
    at: toe,
  );
  Offset under(Pose p, double ahead) =>
      Offset(resolve(p)['shoulder'].dx + ahead, 0);
  final Offset hang = resolve(stand)['wrist'];
  final Offset down = under(fold, 0.42);
  final Offset out = under(pike, 0.12);
  final Offset flat = under(plank, 0);
  Pose at(Pose p, Offset h) => p.copyWith(hand: h, hand2: h);
  return _wFlow(
    <_WKey>[
      (at(stand, hang), 0, 0.5, 1.3),
      (at(fold, down), 0.07, 0.3, 1.1),
      (at(pike, out), 0, 0, 1.0),
      (at(plank, flat), 0, 0.9, 1.0),
      (at(pike, out), 0, 0, 1.1),
      (at(fold, down), 0.07, 0.3, 1.4),
    ],
    still: 3,
    highlight: _both(<String>['upper', 'fore']),
    trace: 'hip',
  );
}

FigureDef _wCatCow() {
  const Offset hand = Offset(0.5, 0);
  Pose p(double torso, double head) => Pose(
    torso: torso,
    head: head,
    thigh: 0,
    shin: -90,
    foot: -100,
    anchor: 'knee',
    at: Offset.zero,
    hand: hand,
    hand2: hand,
  );
  return _wFlow(
    <_WKey>[(p(102, -62), 0.13, 0.9, 2.1), (p(98, 52), -0.12, 0.9, 2.1)],
    still: 0,
    highlight: <String>{'torso', 'neck'},
    back: _wMat(-0.6, 0.75),
    extent: const Rect.fromLTRB(-0.6, 0, 0.75, 0.1),
  );
}

FigureDef _wChildsPose() {
  const Offset hand = Offset(0.62, 0.02);
  Pose p(double torso) => Pose(
    torso: torso,
    head: 8,
    thigh: 42,
    shin: -90,
    foot: -96,
    anchor: 'knee',
    at: Offset.zero,
    hand: hand,
    hand2: hand,
  );
  return _wFlow(
    <_WKey>[(p(68), 0.05, 0.6, 3.2), (p(71), 0.08, 0.6, 3.6)],
    still: 0,
    highlight: <String>{'torso', 'neck'},
    back: _wMat(-0.75, 0.85),
    extent: const Rect.fromLTRB(-0.75, 0, 0.85, 0.1),
  );
}

FigureDef _wDownDog() {
  const Offset hand = Offset(1.1, 0);
  Pose p(Offset ankle, double foot, Offset ankle2, double foot2) => Pose(
    torso: 42,
    head: 2,
    foot: foot,
    foot2: foot2,
    anchor: 'hip',
    at: const Offset(0.4, 0.8),
    hand: hand,
    hand2: hand,
    ankle: ankle,
    ankle2: ankle2,
  );
  const Offset flat = Offset(0.02, 0.02);
  const Offset up = Offset(0.1, 0.1);
  return _wFlow(
    <_WKey>[
      (p(flat, 92, flat, 92), 0, 0.8, 0.7),
      (p(up, 32, flat, 92), 0, 0.4, 0.7),
      (p(flat, 92, flat, 92), 0, 0.2, 0.7),
      (p(flat, 92, up, 32), 0, 0.4, 0.7),
    ],
    still: 0,
    highlight: <String>{'torso', 'thigh', 'shin'},
    back: _wMat(-0.25, 1.3),
    extent: const Rect.fromLTRB(-0.25, 0, 1.3, 0.1),
  );
}

FigureDef _wHipFlexor() {
  const Offset front = Offset(0.62, 0);
  Pose p(double thigh, double torso, double upper, double fore) => Pose(
    torso: torso,
    head: 180 - torso,
    thigh: thigh,
    shin: -88,
    foot: -98,
    upper: upper,
    fore: fore,
    anchor: 'knee',
    at: Offset.zero,
    ankle2: front,
    foot2: 90,
  );
  Pose onKnee(Pose pose) =>
      pose.copyWith(hand2: resolve(pose)['knee2'] + const Offset(0.02, 0.05));
  return _wFlow(
    <_WKey>[
      (onKnee(p(-6, 178, 4, 10)), 0, 0.6, 2.0),
      (onKnee(p(-30, 186, 176, 190)), 0, 2.4, 2.0),
    ],
    still: 1,
    highlight: <String>{'thigh', 'torso'},
    trace: 'hip',
    back: _wMat(-0.65, 0.85),
    extent: const Rect.fromLTRB(-0.65, 0, 0.85, 0.1),
  );
}

FigureDef _wHamstring() {
  const Offset heel = Offset(0.36, 0.045);
  Pose p(Offset hip, double torso, double head, double arm) => Pose(
    torso: torso,
    head: head,
    foot: 148,
    foot2: 90,
    upper: arm,
    fore: arm + 6,
    upper2: arm - 4,
    fore2: arm + 2,
    anchor: 'hip',
    at: hip,
    ankle: heel,
    ankle2: const Offset(-0.1, 0),
  );
  return _wFlow(
    <_WKey>[
      (p(const Offset(-0.06, 0.8), 178, 0, 8), 0, 0.6, 2.0),
      (p(const Offset(-0.2, 0.72), 116, 14, 36), 0, 2.2, 1.8),
    ],
    still: 1,
    highlight: <String>{'thigh', 'shin'},
    trace: 'shoulder',
  );
}

FigureDef _wWorldsGreatest() {
  const Offset ankle = Offset(0.5, 0);
  const Offset rear = Offset(-0.78, 0.05);
  const Offset floor = Offset(0.44, 0);
  const Pose base = Pose(
    torso: 108,
    head: 12,
    foot: 90,
    foot2: 25,
    anchor: 'hip',
    at: Offset(0, 0.38),
    ankle: ankle,
    ankle2: rear,
  );
  final Pose open = base.copyWith(torso: 112, head: 70, hand2: floor);
  final Offset sky = resolve(open)['shoulder'] + const Offset(0.02, 0.56);
  return _wFlow(
    <_WKey>[
      (base.copyWith(hand: floor, hand2: floor), 0, 0.5, 1.3),
      (open.copyWith(hand: sky), 0, 1.6, 1.3),
    ],
    still: 1,
    highlight: <String>{'upper', 'fore', 'torso'},
    trace: 'wrist',
    back: _wMat(-1.0, 0.8),
    extent: const Rect.fromLTRB(-1.0, 0, 0.8, 0.1),
  );
}

/// Seen from above, a little toward the head: lying on the left side, knees bent, the top arm sweeping over to the
/// floor behind as the chest opens. A front view, so the shoulders' line shows the chest turning.
FigureDef _wOpenBook() {
  const List<Key> keys = <Key>[
    (Pose(torso: 0), 0.6, 2.4),
    (Pose(torso: 176), 1.6, 2.4),
  ];
  const double reach = Bones.upper + Bones.fore;
  const Offset hip = Offset(-0.5, 0);
  const Offset knee = Offset(-0.5, -0.44);
  const Offset ankle = Offset(-0.93, -0.42);
  const Offset under = Offset(0.03, -0.03);
  return FigureDef(
    seconds: keysSeconds(keys),
    rig: (double t) {
      final double a = keyframes(keys, t).torso * math.pi / 180;
      final double b = 0.55 * a;
      final Offset top = Offset(0.05 * math.cos(b), 0.17 * math.sin(b));
      final Offset wrist =
          top + Offset(0.5 * math.sin(a), -math.cos(a)) * reach;
      final Offset bottom = -top;
      final Offset wrist2 = bottom + const Offset(0.04, -reach);
      return Rig(<String, Offset>{
        'hip': hip,
        'shoulder': Offset.zero,
        'neck': const Offset(Bones.neck, 0),
        'head': Offset(
          Bones.neck + Bones.headRadius,
          0.05 * (1 - math.cos(a)) / 2,
        ),
        'armRoot': top,
        'armRoot2': bottom,
        'elbow': Offset.lerp(top, wrist, Bones.upper / reach)!,
        'wrist': wrist,
        'elbow2': Offset.lerp(bottom, wrist2, Bones.upper / reach)!,
        'wrist2': wrist2,
        'legRoot': hip,
        'knee': knee,
        'ankle': ankle,
        'heel': ankle + const Offset(0.05, 0),
        'toe': ankle + const Offset(-0.15, -0.02),
        'legRoot2': hip + under,
        'knee2': knee + under,
        'ankle2': ankle + under,
        'heel2': ankle + under + const Offset(0.05, 0),
        'toe2': ankle + under + const Offset(-0.15, -0.02),
      });
    },
    still: keyT(keys, 1),
    highlight: <String>{'upper', 'fore', 'torso'},
    trace: 'wrist',
    floor: false,
    frontView: true,
    back: (PropCanvas c, Rig r, double t) => c.path(
      const <Offset>[
        Offset(-1.15, -0.8),
        Offset(0.45, -0.8),
        Offset(0.45, 0.8),
        Offset(-1.15, 0.8),
      ],
      faint: true,
      close: true,
    ),
    extent: const Rect.fromLTRB(-1.15, -0.8, 0.45, 0.8),
  );
}

Rig _wShoulderRolls(double t) {
  final double p = 2 * math.pi * t;
  final Offset roll = Offset(-0.09 * math.sin(p), 0.09 * math.cos(p));
  final double swing = -10 * math.sin(p);
  final Rig r = resolve(
    Pose(
      upper: 6 + swing,
      fore: 20 + swing,
      upper2: 2 + swing,
      fore2: 16 + swing,
    ),
  );
  return Rig(<String, Offset>{
    ...r.j,
    'shoulder': r['shoulder'] + roll,
    'armRoot': r['shoulder'] + roll,
    'armRoot2': r['shoulder'] + roll,
    'elbow': r['elbow'] + roll,
    'wrist': r['wrist'] + roll,
    'elbow2': r['elbow2'] + roll,
    'wrist2': r['wrist2'] + roll,
  });
}

FigureDef _wAnkleBounce() {
  Pose p(double knee, double foot, double rise) => Pose(
    torso: 178,
    head: 2,
    thigh: knee,
    shin: -knee,
    foot: foot,
    upper: 10,
    fore: 60,
    upper2: 4,
    fore2: 54,
    anchor: 'toe',
    at: Offset(0.15, rise),
  );
  return _keys(
    <Key>[(p(12, 66, 0), 0.03, 0.2), (p(0, 42, 0.1), 0.02, 0.2)],
    still: 1,
    highlight: _both(<String>['shin', 'foot']),
    trace: 'heel',
  );
}
