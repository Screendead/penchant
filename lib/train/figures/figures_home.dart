part of 'figures.dart';

/// Bodyweight, band and accessory moves.
final Map<String, FigureDef> _homeFigures = <String, FigureDef>{
  'gluteBridge': _hGluteBridge(),
  'deadBug': _hDeadBug(),
  'birdDog': _hBirdDog(),
  'clamshell': _hClamshell(),
  'sideLegRaise': _hSideLegRaise(),
  'bandWalk': _hBandWalk(),
  'lateralRaise': _keys(
    const <Key>[
      (Pose(upper: 6, fore: 10), 0.3, 1.0),
      (Pose(upper: 86, fore: 94), 0.4, 1.6),
    ],
    still: 1,
    frontView: true,
    highlight: _both(<String>['upper', 'fore']),
    trace: 'wrist',
    front: (PropCanvas c, Rig r, double t) {
      c.circle(r['wrist'], 0.065);
      c.circle(r['wrist2'], 0.065);
    },
  ),
  'bicepsCurl': _keys(
    const <Key>[
      (Pose(upper: 3, fore: 5), 0.3, 1.0),
      (Pose(upper: 12, fore: 150), 0.4, 1.6),
    ],
    still: 1,
    highlight: _both(<String>['upper', 'fore']),
    trace: 'wrist',
    front: (PropCanvas c, Rig r, double t) => _dumbbells(c, r),
  ),
  'tricepsExtension': _keys(
    // The forearm's -50 to -160 turns it in over the head; 200 would swing it out and down.
    const <Key>[
      (Pose(upper: 160, fore: -50), 0.3, 1.2),
      (Pose(upper: 172, fore: -160), 0.4, 1.5),
    ],
    still: 0,
    frontView: true,
    highlight: _both(<String>['upper', 'fore']),
    trace: 'wrist',
    back: (PropCanvas c, Rig r, double t) => _hHangingBell(
      c,
      Offset.lerp(r['wrist'], r['wrist2'], 0.5)! + const Offset(0, 0.04),
    ),
  ),
  'kneePushUp': _hKneePushUp(),
  'inclinePushUp': _hInclinePushUp(),
  'mountainClimber': FigureDef(
    seconds: 0.7,
    rig: _hClimber,
    still: 0,
    highlight: _both(<String>['thigh']),
    trace: 'knee',
  ),
  'burpee': _hBurpee(),
  'superman': _keys(
    const <Key>[
      (
        Pose(
          torso: 90,
          upper: 92,
          fore: 92,
          thigh: -90,
          shin: -90,
          foot: -84,
          anchor: 'hip',
          at: Offset(0, 0.09),
        ),
        0.4,
        1.1,
      ),
      (
        Pose(
          torso: 102,
          head: 6,
          upper: 120,
          fore: 120,
          thigh: -101,
          shin: -101,
          foot: -100,
          anchor: 'hip',
          at: Offset(0, 0.09),
        ),
        1.4,
        1.3,
      ),
    ],
    still: 1,
    highlight: <String>{'torso', 'thigh', 'thigh2'},
  ),
  'wallSit': _keys(
    const <Key>[
      (Pose(thigh: 90, upper: 88, fore: 90, at: Offset(0.44, 0)), 0.2, 1.8),
      (
        Pose(
          torso: 180.5,
          thigh: 90.8,
          shin: 0.4,
          upper: 90,
          fore: 92,
          at: Offset(0.44, 0),
        ),
        0.2,
        2.2,
      ),
    ],
    still: 0,
    highlight: _both(<String>['thigh']),
    back: (PropCanvas c, Rig r, double t) =>
        c.box(const Rect.fromLTRB(-0.28, 0, -0.13, 1.85), radius: 0),
    extent: const Rect.fromLTRB(-0.28, 0, -0.13, 1.85),
  ),
  'russianTwist': _hTracked(
    const <_HKey>[
      (<double>[-60], 0.15, 0.75),
      (<double>[60], 0.15, 0.75),
    ],
    (List<double> v) => _hTwist(v[0]),
    still: 1,
    highlight: <String>{'torso'},
    trace: 'wrist',
    front: (PropCanvas c, Rig r, double t) => c.circle(r['wrist'], 0.06),
  ),
  'bicycleCrunch': _hBicycle(),
  'bandPullApart': _hTracked(
    const <_HKey>[
      (<double>[10], 0.3, 1.0),
      (<double>[88], 0.5, 1.4),
    ],
    (List<double> v) => _hPullApart(v[0]),
    still: 1,
    frontView: true,
    highlight: _both(<String>['upper']),
    trace: 'wrist',
    front: (PropCanvas c, Rig r, double t) {
      final Offset a = r['wrist2'], b = r['wrist'];
      final double slack = 0.07 * (1 - ((b.dx - a.dx) / 1.5).clamp(0.0, 1.0));
      _hCurve(c, a, b, Offset.lerp(a, b, 0.5)! - Offset(0, 0.05 + slack));
    },
  ),
  'swim': FigureDef(
    seconds: 1.5,
    rig: _hSwim,
    still: 0.75,
    highlight: _both(<String>['upper', 'fore']),
    floor: false,
    extent: const Rect.fromLTRB(-1.15, 0.5, 1.15, 0.65),
    back: (PropCanvas c, Rig r, double t) => c.path(<Offset>[
      for (int i = 0; i <= 46; i++)
        Offset(
          -1.15 + i * 0.05,
          0.61 + 0.015 * math.sin(2 * math.pi * (-1.15 + i * 0.05 + t) / 0.5),
        ),
    ], faint: true),
  ),
  'skipRope': FigureDef(
    seconds: 0.55,
    rig: _hSkip,
    still: 0.5,
    frontView: true,
    highlight: _both(<String>['shin']),
    extent: const Rect.fromLTRB(-0.5, 0, 0.5, 2.0),
    front: (PropCanvas c, Rig r, double t) {
      final double turn = 2 * math.pi * t + math.pi;
      final Offset a = r['wrist2'] + const Offset(0, -0.08);
      final Offset b = r['wrist'] + const Offset(0, -0.08);
      final Offset apex = Offset(0, 1.0 + 0.98 * math.cos(turn));
      _hCurve(c, a, b, apex, faint: math.sin(turn) < -0.05);
      c.line(r['wrist2'], a, weight: 1.6);
      c.line(r['wrist'], b, weight: 1.6);
    },
  ),
};

/// One keyframe of plain numbers, for drawings [Pose] cannot carry: the values, the hold, the move.
typedef _HKey = (List<double> v, double hold, double move);

/// [keyframes] for plain numbers: the same loop and the same ease.
List<double> _hTrack(List<_HKey> keys, double t) {
  final double total = keys.fold(0, (double s, _HKey k) => s + k.$2 + k.$3);
  double at = (t - t.floorToDouble()) * total;
  for (int i = 0; i < keys.length; i++) {
    final (List<double> v, double hold, double move) = keys[i];
    if (at < hold) return v;
    at -= hold;
    if (at < move) {
      final double x = at / move;
      final double e = x < 0.5
          ? 4 * x * x * x
          : 1 - math.pow(-2 * x + 2, 3) / 2;
      final List<double> w = keys[(i + 1) % keys.length].$1;
      return <double>[
        for (int k = 0; k < v.length; k++) v[k] + (w[k] - v[k]) * e,
      ];
    }
    at -= move;
  }
  return keys.first.$1;
}

FigureDef _hTracked(
  List<_HKey> keys,
  Rig Function(List<double> v) build, {
  required int still,
  Set<String> highlight = const <String>{},
  String? trace,
  PropsAt? back,
  PropsAt? front,
  Rect? extent,
  bool frontView = false,
}) {
  final double total = keys.fold(0, (double s, _HKey k) => s + k.$2 + k.$3);
  double at = keys[still].$2 / 2;
  for (int i = 0; i < still; i++) {
    at += keys[i].$2 + keys[i].$3;
  }
  return FigureDef(
    seconds: total,
    rig: (double t) => build(_hTrack(keys, t)),
    still: at / total,
    highlight: highlight,
    trace: trace,
    back: back,
    front: front,
    extent: extent,
    frontView: frontView,
  );
}

/// The middle joint of a two-bone limb from [root] to [end]: [bend] 1 puts it counter-clockwise of the line.
Offset _hJoint(Offset root, Offset end, double a, double b, double bend) {
  final Offset v = end - root;
  final double d = v.distance.clamp((a - b).abs() + 1e-4, a + b - 1e-4);
  final double cosA = ((a * a + d * d - b * b) / (2 * a * d)).clamp(-1.0, 1.0);
  final double mid = math.atan2(v.dy, v.dx) + bend * math.acos(cosA);
  return root + Offset(math.cos(mid), math.sin(mid)) * a;
}

/// A quadratic curve from [a] to [b] that passes through [through] halfway.
void _hCurve(
  PropCanvas c,
  Offset a,
  Offset b,
  Offset through, {
  bool faint = false,
}) {
  final Offset q = through * 2 - (a + b) / 2;
  c.path(<Offset>[
    for (int i = 0; i <= 20; i++)
      a * ((1 - i / 20) * (1 - i / 20)) +
          q * (2 * (1 - i / 20) * (i / 20)) +
          b * ((i / 20) * (i / 20)),
  ], faint: faint);
}

/// A dumbbell held upright by its top end.
void _hHangingBell(PropCanvas c, Offset top) {
  const Offset handle = Offset(0, 0.24);
  c.line(top, top - handle, weight: 1.2);
  for (final Offset p in <Offset>[top, top - handle]) {
    c.box(Rect.fromCenter(center: p, width: 0.17, height: 0.05), radius: 0.015);
  }
}

/// A standing figure facing the viewer, as [resolveFront], with the pelvis and each ankle placed. The thigh is drawn
/// short, as if tipped towards the viewer, so bent knees come forward more than they splay. On [tiptoe] the feet
/// point down.
Rig _hFront(
  Pose arms, {
  required Offset pelvis,
  required Offset ankle,
  required Offset ankle2,
  bool tiptoe = false,
}) {
  final Rig base = resolveFront(arms);
  final Offset shift = pelvis - base['hip'];
  final Map<String, Offset> j = <String, Offset>{
    for (final MapEntry<String, Offset> e in base.j.entries)
      e.key: e.value + shift,
  };
  for (final (String s, double side, Offset a) in <(String, double, Offset)>[
    ('', 1, ankle),
    ('2', -1, ankle2),
  ]) {
    final Offset root = pelvis + Offset(0.1 * side, 0);
    j['legRoot$s'] = root;
    j['knee$s'] = _hJoint(root, a, 0.37, Bones.shin, side);
    j['ankle$s'] = a;
    j['heel$s'] =
        a + (tiptoe ? const Offset(0, 0.01) : Offset(-0.02 * side, -0.07));
    j['toe$s'] =
        a + (tiptoe ? Offset(0.03 * side, -0.1) : Offset(0.08 * side, -0.07));
  }
  return Rig(j);
}

FigureDef _hGluteBridge() {
  const Offset foot = Offset(0.88, 0);
  Pose p(double torso) => Pose(
    torso: torso,
    head: -90 - torso,
    upper: 90,
    fore: 90,
    anchor: 'shoulder',
    at: const Offset(0, 0.08),
    ankle: foot,
    ankle2: foot,
  );
  return _keys(
    <Key>[(p(-88), 0.3, 1.0), (p(-66), 0.9, 1.4)],
    still: 1,
    highlight: _both(<String>['thigh']),
    trace: 'hip',
  );
}

FigureDef _hDeadBug() {
  // An arm reaching overhead is at 250, not -110, so it travels back over the head rather than through the body.
  Pose p({
    double arm = 180,
    double arm2 = 180,
    bool leg = false,
    bool leg2 = false,
  }) => Pose(
    torso: -90,
    upper: arm,
    fore: arm,
    upper2: arm2,
    fore2: arm2,
    thigh: leg ? 96 : 180,
    shin: leg ? 96 : 90,
    foot: leg ? 176 : 180,
    thigh2: leg2 ? 96 : 180,
    shin2: leg2 ? 96 : 90,
    foot2: leg2 ? 176 : 180,
    anchor: 'hip',
    at: const Offset(0, 0.09),
  );
  return _keys(
    <Key>[
      (p(), 0.2, 1.1),
      (p(arm: 250, leg2: true), 0.5, 1.1),
      (p(), 0.2, 1.1),
      (p(arm2: 250, leg: true), 0.5, 1.1),
    ],
    still: 1,
    highlight: <String>{'torso'},
  );
}

FigureDef _hBirdDog() {
  Pose p({bool reach = false, bool reach2 = false}) => Pose(
    torso: 98,
    head: -10,
    upper: reach ? 96 : 0,
    fore: reach ? 96 : 0,
    upper2: reach2 ? 96 : 0,
    fore2: reach2 ? 96 : 0,
    thigh: reach2 ? -94 : 0,
    shin: reach2 ? -94 : -90,
    foot: reach2 ? -4 : -80,
    thigh2: reach ? -94 : 0,
    shin2: reach ? -94 : -90,
    foot2: reach ? -4 : -80,
    anchor: 'hip',
    at: const Offset(0, 0.49),
  );
  return _keys(
    <Key>[
      (p(), 0.2, 1.0),
      (p(reach: true), 0.8, 1.0),
      (p(), 0.2, 1.0),
      (p(reach2: true), 0.8, 1.0),
    ],
    still: 1,
    highlight: <String>{'torso'},
  );
}

/// Lying on the left side, seen from in front: head on the outstretched lower arm, upper arm along the side. The
/// upper leg is the first side and is drawn last.
Rig _hSideLying({
  required Offset knee,
  required Offset ankle,
  required Offset knee2,
  required Offset ankle2,
}) {
  const Offset shoulder = Offset(-0.5, 0.21);
  final Map<String, Offset> j = <String, Offset>{
    'hip': const Offset(0, 0.19),
    'shoulder': shoulder,
    'neck': shoulder + const Offset(-0.09, 0),
    'head': shoulder + const Offset(-0.21, 0),
    'armRoot': const Offset(-0.47, 0.38),
    'elbow': const Offset(-0.2, 0.4),
    'wrist': const Offset(0.05, 0.34),
    'armRoot2': const Offset(-0.47, 0.04),
    'elbow2': const Offset(-0.76, 0.04),
    'wrist2': const Offset(-1.02, 0.04),
    'legRoot': const Offset(0, 0.29),
    'legRoot2': const Offset(0, 0.09),
  };
  for (final (String s, Offset k, Offset a) in <(String, Offset, Offset)>[
    ('', knee, ankle),
    ('2', knee2, ankle2),
  ]) {
    final Offset along = (a - k) / (a - k).distance;
    j['knee$s'] = k;
    j['ankle$s'] = a;
    j['heel$s'] = a - along * 0.03;
    j['toe$s'] = a + along * 0.07 + const Offset(0, -0.02);
  }
  return Rig(j);
}

FigureDef _hClamshell() => _hTracked(
  // The upper knee turns about the line from hip to ankle: below it closed, above it open.
  const <_HKey>[
    (<double>[0.33, 0.215], 0.3, 0.9),
    (<double>[0.37, 0.5], 0.6, 1.1),
  ],
  (List<double> v) => _hSideLying(
    knee: Offset(v[0], v[1]),
    ankle: const Offset(0.64, 0.17),
    knee2: const Offset(0.33, 0.06),
    ankle2: const Offset(0.64, 0.06),
  ),
  still: 1,
  frontView: true,
  highlight: <String>{'thigh'},
);

FigureDef _hSideLegRaise() => _hTracked(
  const <_HKey>[
    (<double>[-8], 0.3, 1.0),
    (<double>[38], 0.6, 1.3),
  ],
  (List<double> v) {
    final double a = v[0] * math.pi / 180;
    final Offset along = Offset(math.cos(a), math.sin(a));
    final Offset knee = const Offset(0, 0.29) + along * Bones.thigh;
    return _hSideLying(
      knee: knee,
      ankle: knee + along * Bones.shin,
      knee2: const Offset(0.44, 0.07),
      ankle2: const Offset(0.87, 0.06),
    );
  },
  still: 1,
  frontView: true,
  highlight: <String>{'thigh', 'shin'},
);

FigureDef _hBandWalk() {
  // Pelvis x, then each ankle's x and lift, the right of the picture first: a step right and a step back.
  const List<double> narrow = <double>[0, 0.17, 0, -0.17, 0];
  const List<double> out = <double>[0.05, 0.3, 0.08, -0.17, 0];
  const List<double> wide = <double>[0.11, 0.39, 0, -0.17, 0];
  const List<double> follow = <double>[0.17, 0.39, 0, -0.04, 0.08];
  const List<double> narrow2 = <double>[0.22, 0.39, 0, 0.05, 0];
  return _hTracked(
    const <_HKey>[
      (narrow, 0.1, 0.22),
      (out, 0, 0.22),
      (wide, 0.08, 0.22),
      (follow, 0, 0.22),
      (narrow2, 0.1, 0.22),
      (follow, 0, 0.22),
      (wide, 0.08, 0.22),
      (out, 0, 0.22),
    ],
    (List<double> v) => _hFront(
      const Pose(upper: 30, fore: -30),
      pelvis: Offset(v[0], 0.83),
      ankle: Offset(v[1], 0.07 + v[2]),
      ankle2: Offset(v[3], 0.07 + v[4]),
    ),
    still: 2,
    frontView: true,
    highlight: _both(<String>['thigh']),
    front: (PropCanvas c, Rig r, double t) {
      final Offset a = Offset.lerp(r['legRoot'], r['knee'], 0.8)!;
      final Offset b = Offset.lerp(r['legRoot2'], r['knee2'], 0.8)!;
      c.line(b - const Offset(0.05, 0), a + const Offset(0.05, 0), weight: 1.8);
    },
  );
}

FigureDef _hKneePushUp() {
  Pose p(double body) => Pose(
    torso: body,
    thigh: body - 180,
    shin: -122,
    foot: -128,
    anchor: 'knee',
    at: const Offset(0, 0.05),
  );
  final Pose up = p(124), down = p(100);
  final Offset hand = Offset(resolve(up)['shoulder'].dx, 0);
  return _keys(
    <Key>[
      (up.copyWith(hand: hand, hand2: hand), 0.3, 1.2),
      (down.copyWith(hand: hand, hand2: hand), 0.25, 0.9),
    ],
    still: 1,
    highlight: _both(<String>['upper', 'fore']),
    trace: 'shoulder',
  );
}

FigureDef _hInclinePushUp() {
  const double top = 0.45;
  Pose p(double body) => Pose(
    torso: body,
    thigh: body - 180,
    shin: body - 180,
    foot: body - 90,
    anchor: 'toe',
  );
  final Pose up = p(130), down = p(114);
  final Offset hand = Offset(resolve(up)['shoulder'].dx + 0.22, top + 0.01);
  final Rect bench = Rect.fromLTRB(hand.dx - 0.1, 0, hand.dx + 0.5, top);
  return _keys(
    <Key>[
      (up.copyWith(hand: hand, hand2: hand), 0.3, 1.2),
      (down.copyWith(hand: hand, hand2: hand), 0.25, 0.9),
    ],
    still: 1,
    highlight: _both(<String>['upper', 'fore']),
    trace: 'shoulder',
    back: (PropCanvas c, Rig r, double t) =>
        _bench(c, bench.left, bench.right, top),
    extent: bench,
  );
}

/// A high plank with the hands fixed: each knee drives to the chest in turn, and the hips rise as the legs pass.
Rig _hClimber(double t) {
  final double p = 2 * math.pi * t;
  (double, double, double) leg(double q) {
    final double thigh = -5 + 65 * math.cos(q);
    final double s = math.sin(q);
    final double shin = thigh - (70 + 70 * math.cos(q) + 40 * s * s);
    return (thigh, shin, shin + 100);
  }

  final (double t1, double s1, double f1) = leg(p);
  final (double t2, double s2, double f2) = leg(p + math.pi);
  return resolve(
    Pose(
      torso: 101 + 9 * math.cos(2 * p),
      thigh: t1,
      shin: s1,
      foot: f1,
      thigh2: t2,
      shin2: s2,
      foot2: f2,
      upper: 0,
      fore: 0,
      anchor: 'wrist',
      at: const Offset(0.9, 0),
    ),
  );
}

/// [p] moved so its [joint] is at [x] and its lowest foot point at [lift].
Pose _hPut(Pose p, {String joint = 'ankle', double x = 0, double lift = 0}) {
  final Rig r = resolve(p);
  final double low = <String>[
    'toe',
    'heel',
    'toe2',
    'heel2',
  ].map((String k) => r[k].dy).reduce(math.min);
  return p.copyWith(at: p.at + Offset(x - r[joint].dx, lift - low));
}

FigureDef _hBurpee() {
  const Pose stand = Pose(upper: 4, fore: 8);
  const Pose crouch = Pose(
    torso: 125,
    head: 25,
    thigh: 105,
    shin: -35,
    foot: 70,
    upper: 30,
    fore: 30,
  );
  const Pose plank = Pose(
    torso: 110,
    thigh: -70,
    shin: -70,
    foot: 28,
    upper: 0,
    fore: 0,
  );
  const Pose jump = Pose(
    torso: 182,
    head: -4,
    upper: 158,
    fore: 166,
    thigh: 4,
    shin: -4,
    foot: 25,
  );
  final double hands = resolve(crouch)['wrist'].dx;
  return _keys(
    <Key>[
      (_hPut(stand), 0.25, 0.4),
      (_hPut(crouch), 0.05, 0.3),
      (_hPut(plank, joint: 'wrist', x: hands), 0.2, 0.3),
      (_hPut(crouch), 0.05, 0.35),
      (_hPut(jump, lift: 0.28), 0.05, 0.35),
    ],
    still: 1,
    highlight: _both(<String>['thigh', 'shin']),
  );
}

/// A V-sit, side on and seen from a little above: built in three dimensions (x forward, y up, z towards the viewer)
/// and flattened, so hands turned [phi] degrees to the near side drop towards the floor and to the far side rise
/// behind the hip.
Rig _hTwist(double phi) {
  const double look = 20 * math.pi / 180;
  Offset flat(double x, double y, double z) =>
      Offset(x, y * math.cos(look) - z * math.sin(look));
  final double s = math.sin(phi * math.pi / 180);
  final double c = math.cos(phi * math.pi / 180);
  const double lean = 40 * math.pi / 180;
  final double sx = -math.sin(lean), sy = math.cos(lean);
  const double hx = 0, hy = 0.12;
  final double cx = hx + Bones.torso * sx, cy = hy + Bones.torso * sy;
  final double handX = cx - 0.08 * sx + 0.42 * c;
  final double handY = cy - 0.08 * sy - 0.06 - 0.22 * s.abs();
  final double handZ = 0.42 * s;
  final Map<String, Offset> j = <String, Offset>{
    'hip': flat(hx, hy, 0),
    'shoulder': flat(cx, cy, 0),
    'neck': flat(cx - 0.04, cy + 0.08, 0),
    'head': flat(cx - 0.09, cy + 0.18, 0),
  };
  for (final (String k, double side) in <(String, double)>[
    ('', 1),
    ('2', -1),
  ]) {
    // The near shoulder (side 1) goes back as the chest turns to the near side.
    final double rx = cx - 0.18 * side * s, rz = 0.18 * side * c;
    j['armRoot$k'] = flat(rx, cy, rz);
    j['elbow$k'] = flat(
      (rx + handX) / 2 + 0.03,
      (cy + handY) / 2 - 0.05,
      (rz + handZ) / 2 + 0.05 * side,
    );
    j['wrist$k'] = flat(handX, handY, handZ + 0.03 * side);
    final double z = 0.1 * side - 0.06 * s;
    final double kx = 0.44 * math.cos(lean), ky = hy + 0.44 * math.sin(lean);
    final double ax = kx + 0.39, ay = ky - 0.18;
    j['knee$k'] = flat(kx, ky, z);
    j['ankle$k'] = flat(ax, ay, z);
    j['heel$k'] = flat(ax - 0.04, ay + 0.02, z);
    j['toe$k'] = flat(ax + 0.13, ay - 0.06, z);
  }
  return Rig(j);
}

FigureDef _hBicycle() {
  // Lying on the back, head to the left, shoulders curled up; the elbow opposite the driven knee comes forward to it.
  Pose p({required bool near}) => Pose(
    torso: -112,
    head: -16,
    upper: near ? 210 : 125,
    upper2: near ? 125 : 210,
    thigh: near ? 196 : 98,
    shin: near ? 94 : 98,
    foot: near ? 178 : 178,
    thigh2: near ? 98 : 196,
    shin2: near ? 98 : 94,
    foot2: near ? 178 : 178,
    anchor: 'hip',
    at: const Offset(0, 0.09),
  );
  final List<Key> keys = <Key>[
    (p(near: true), 0.15, 0.6),
    (p(near: false), 0.15, 0.6),
  ];
  Rig rig(double t) {
    final Rig r = resolve(keyframes(keys, t));
    final Offset spine = (r['head'] - r['neck']) / Bones.headRadius;
    final Offset hands = r['head'] + Offset(spine.dy, -spine.dx) * 0.08;
    return Rig(<String, Offset>{...r.j, 'wrist': hands, 'wrist2': hands});
  }

  return FigureDef(
    seconds: keysSeconds(keys),
    rig: rig,
    still: keyT(keys, 0),
    highlight: <String>{'torso'},
  );
}

/// Arms straight out in front at [phi] 0 and out to the sides at 90; seen from a little above, so an arm pointing
/// at the viewer drops below the shoulder.
Rig _hPullApart(double phi) {
  final double s = math.sin(phi * math.pi / 180);
  final double c = math.cos(phi * math.pi / 180);
  final Rig base = resolveFront(const Pose());
  final Map<String, Offset> j = Map<String, Offset>.of(base.j);
  for (final (String k, double side) in <(String, double)>[
    ('', 1),
    ('2', -1),
  ]) {
    final Offset root = base['armRoot$k'];
    j['elbow$k'] =
        root + Offset(side * Bones.upper * s, -0.28 * Bones.upper * c);
    j['wrist$k'] =
        root +
        Offset(
          side * (Bones.upper + Bones.fore) * s,
          -0.28 * (Bones.upper + Bones.fore) * c,
        );
  }
  return Rig(j);
}

/// Front crawl, side on: each arm pulls under the body and recovers over the water with the elbow high and the hand
/// hanging below it, half a stroke apart, over a six-beat flutter kick.
Rig _hSwim(double t) {
  (double, double) arm(double q) {
    q = q % 1;
    final double up = 90 - 360 * q;
    if (q < 0.5) return (up, up - 35 * math.sin(2 * math.pi * q));
    // Recovery, as (loop position, upper, fore): the elbow rises up and back, the hand hangs below it and then
    // reaches forward.
    const List<(double, double, double)> over = <(double, double, double)>[
      (0.5, -90, -90),
      (0.62, -125, -40),
      (0.75, -160, 10),
      (0.88, -220, 60),
      (1.0, -270, 90),
    ];
    int i = 0;
    while (over[i + 1].$1 < q) {
      i++;
    }
    final (double q0, double u0, double f0) = over[i];
    final (double q1, double u1, double f1) = over[i + 1];
    final double x = (q - q0) / (q1 - q0);
    return (u0 + (u1 - u0) * x, f0 + (f1 - f0) * x);
  }

  (double, double, double) leg(double k) {
    final double thigh = -90 + 9 * math.sin(k);
    final double shin = thigh - 7 * (1 + math.sin(k - 0.8));
    return (thigh, shin, shin - 4);
  }

  final (double u1, double f1) = arm(t);
  final (double u2, double f2) = arm(t + 0.5);
  final double k = 6 * math.pi * t;
  final (double h1, double s1, double p1) = leg(k);
  final (double h2, double s2, double p2) = leg(k + math.pi);
  return resolve(
    Pose(
      torso: 92,
      upper: u1,
      fore: f1,
      upper2: u2,
      fore2: f2,
      thigh: h1,
      shin: s1,
      foot: p1,
      thigh2: h2,
      shin2: s2,
      foot2: p2,
      anchor: 'hip',
      at: const Offset(0, 0.5),
    ),
  );
}

/// Skipping, seen from in front: one hop per turn of the rope, highest as it passes under the feet at the loop's
/// start.
Rig _hSkip(double t) {
  final double c = math.cos(2 * math.pi * t);
  final double lift = 0.08 * math.pow(math.max(0, c), 1.5);
  final double dip = 0.03 * math.max(0, -c);
  final double circle = 6 * math.sin(2 * math.pi * t);
  return _hFront(
    Pose(upper: 22 + circle, fore: 62 - circle),
    pelvis: Offset(0, 0.93 + lift - dip),
    ankle: Offset(0.08, 0.11 + lift),
    ankle2: Offset(-0.08, 0.11 + lift),
    tiptoe: true,
  );
}
