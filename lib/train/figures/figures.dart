import 'dart:math' as math;
import 'dart:ui';

import 'pose.dart';

part 'figures_home.dart';
part 'figures_warmup.dart';

/// Draws props in world space.
abstract interface class PropCanvas {
  void line(Offset a, Offset b, {double weight = 1, bool faint = false});
  void circle(Offset c, double r, {bool fill = true});
  void box(Rect r, {double radius = 0.03});
  void path(List<Offset> points, {bool faint = false, bool close = false});
}

typedef PropsAt = void Function(PropCanvas c, Rig r, double t);

class FigureDef {
  const FigureDef({
    required this.seconds,
    required this.rig,
    required this.still,
    this.highlight = const <String>{},
    this.trace,
    this.back,
    this.front,
    this.floor = true,
    this.scroll = 0,
    this.extent,
    this.frontView = false,
  });

  /// One loop's length.
  final double seconds;
  final Rig Function(double t) rig;

  /// Where in the loop the most informative pose sits, for a still figure.
  final double still;

  /// Segments drawn in the accent colour: torso, upper, fore, thigh, shin, foot, with a 2 for the far side.
  final Set<String> highlight;

  /// A joint whose path over the loop is drawn faintly.
  final String? trace;
  final PropsAt? back, front;
  final bool floor;

  /// Metres the floor's marks move back per loop, so a figure walking on the spot reads as moving.
  final double scroll;

  /// Props' reach beyond the figure, kept in view.
  final Rect? extent;

  /// Drawn facing the viewer ([resolveFront]): both sides at full strength, and a trace on both wrists.
  final bool frontView;
}

Set<String> _both(List<String> s) => <String>{
  ...s,
  for (final String x in s) '${x}2',
};

FigureDef _keys(
  List<Key> keys, {
  required int still,
  Set<String> highlight = const <String>{},
  String? trace,
  PropsAt? back,
  PropsAt? front,
  bool ground = false,
  Rect? extent,
  bool frontView = false,
}) => FigureDef(
  extent: extent,
  frontView: frontView,
  seconds: keysSeconds(keys),
  rig: (double t) {
    final Pose p = keyframes(keys, t);
    final Rig r = frontView ? resolveFront(p) : resolve(p);
    return ground ? _ground(r) : r;
  },
  still: keyT(keys, still),
  highlight: highlight,
  trace: trace,
  back: back,
  front: front,
);

Rig _ground(Rig r) {
  final double low = <String>[
    'toe',
    'heel',
    'toe2',
    'heel2',
  ].map((String k) => r[k].dy).reduce(math.min);
  return r.shifted(Offset(0, -low));
}

void _dumbbells(PropCanvas c, Rig r, [bool both = true]) {
  if (both) c.circle(r['wrist2'], 0.06);
  c.circle(r['wrist'], 0.065);
}

double _bump(double phase, double centre, double width) {
  double d = (phase - centre) % (2 * math.pi);
  if (d > math.pi) d -= 2 * math.pi;
  return math.exp(-(d / width) * (d / width));
}

Rig _gait(
  double t, {
  required double hipAmp,
  required double hipMid,
  required double swing,
  required double load,
  required double armAmp,
  required double elbow,
  required double lean,
}) {
  (double, double, double) leg(double p) {
    final double hip = hipMid + hipAmp * math.cos(p);
    final double flex =
        swing * _bump(p, 1.4 * math.pi, 0.38 * math.pi) +
        load * _bump(p, 0.2 * math.pi, 0.2 * math.pi);
    final double shin = hip - flex;
    final double foot =
        shin + 90 - 25 * _bump(p, 0.95 * math.pi, 0.18 * math.pi);
    return (hip, shin, foot);
  }

  final double p = 2 * math.pi * t;
  final (double h1, double s1, double f1) = leg(p);
  final (double h2, double s2, double f2) = leg(p + math.pi);
  final double a1 = -armAmp * math.cos(p);
  return _ground(
    resolve(
      Pose(
        torso: 180 - lean,
        head: lean * 0.6,
        thigh: h1,
        shin: s1,
        foot: f1,
        thigh2: h2,
        shin2: s2,
        foot2: f2,
        upper: a1,
        fore: a1 + elbow,
        upper2: -a1,
        fore2: -a1 + elbow,
        anchor: 'hip',
        at: const Offset(0, 1),
      ),
    ),
  );
}

final Map<String, FigureDef> figureDefs = <String, FigureDef>{
  'squat': _keys(
    const <Key>[
      (Pose(upper: 12, fore: 20), 0.6, 1.5),
      (
        Pose(torso: 145, head: 18, thigh: 88, shin: -32, upper: 82, fore: 86),
        0.3,
        1.3,
      ),
    ],
    still: 1,
    highlight: _both(<String>['thigh', 'shin']),
    trace: 'hip',
  ),
  'splitSquat': _splitSquat(),
  'reverseLunge': _keys(
    const <Key>[
      (Pose(ankle2: Offset.zero), 0.4, 0.6),
      (
        Pose(
          torso: 178,
          thigh: 30,
          shin: -8,
          ankle2: Offset(-0.4, 0.15),
          foot2: 70,
        ),
        0,
        0.9,
      ),
      (
        Pose(
          torso: 176,
          thigh: 85,
          shin: -12,
          ankle2: Offset(-0.8, 0.13),
          foot2: 38,
        ),
        0.3,
        0.9,
      ),
      (
        Pose(
          torso: 178,
          thigh: 30,
          shin: -8,
          ankle2: Offset(-0.4, 0.15),
          foot2: 70,
        ),
        0,
        0.6,
      ),
    ],
    still: 2,
    highlight: <String>{'thigh', 'shin'},
    trace: 'hip',
  ),
  'stepUp': _keys(
    const <Key>[
      (
        Pose(
          torso: 165,
          head: 10,
          thigh: 80,
          shin: -15,
          at: Offset(0.15, 0.35),
          ankle2: Offset(-0.3, 0),
        ),
        0.3,
        0.6,
      ),
      (
        Pose(
          torso: 172,
          head: 5,
          thigh: 40,
          shin: -10,
          at: Offset(0.15, 0.35),
          ankle2: Offset(-0.25, 0.47),
          foot2: 60,
        ),
        0,
        0.6,
      ),
      (Pose(at: Offset(0.15, 0.35), ankle2: Offset(0.05, 0.37)), 0.4, 0.7),
      (
        Pose(
          torso: 172,
          head: 5,
          thigh: 40,
          shin: -10,
          at: Offset(0.15, 0.35),
          ankle2: Offset(-0.25, 0.47),
          foot2: 60,
        ),
        0,
        0.8,
      ),
    ],
    still: 0,
    highlight: <String>{'thigh', 'shin'},
    trace: 'hip',
    back: (PropCanvas c, Rig r, double t) =>
        c.box(const Rect.fromLTRB(-0.05, 0, 0.6, 0.35)),
    extent: const Rect.fromLTRB(-0.05, 0, 0.6, 0.35),
  ),
  'romanianDeadlift': _keys(
    _hingeKeys,
    still: 1,
    highlight: _both(<String>['thigh']),
    trace: 'wrist',
    front: (PropCanvas c, Rig r, double t) => _dumbbells(c, r),
  ),
  'oneLegDeadlift': _keys(
    const <Key>[
      (Pose(upper: 2, fore: 2, thigh2: 8, shin2: -40, foot2: 50), 0.4, 1.6),
      (
        Pose(
          torso: 100,
          head: 10,
          thigh: 25,
          shin: -6,
          thigh2: -80,
          shin2: -80,
          foot2: 2,
          upper: 0,
          fore: 0,
        ),
        0.4,
        1.4,
      ),
    ],
    still: 1,
    highlight: <String>{'thigh', 'shin'},
    front: (PropCanvas c, Rig r, double t) => _dumbbells(c, r, false),
  ),
  'hipThrust': _hipThrust(),
  'calfRaise': _keys(
    const <Key>[
      (Pose(anchor: 'toe', at: Offset(0.15, 0)), 0.4, 0.8),
      (Pose(foot: 42, anchor: 'toe', at: Offset(0.15, 0)), 0.8, 1.2),
    ],
    still: 1,
    highlight: _both(<String>['shin']),
    trace: 'heel',
  ),
  'legCurl': _legCurl(),
  'pushUp': _pushUp(),
  'pikePushUp': _pikePushUp(),
  'floorPress': _floorPress(),
  'overheadPress': _keys(
    const <Key>[
      (Pose(upper: 55, fore: 176), 0.4, 1.0),
      (Pose(upper: 170, fore: 173), 0.4, 1.5),
    ],
    still: 1,
    frontView: true,
    highlight: _both(<String>['upper', 'fore']),
    trace: 'wrist',
    front: (PropCanvas c, Rig r, double t) {
      _frontDumbbell(c, r['wrist']);
      _frontDumbbell(c, r['wrist2']);
    },
  ),
  'row': _keys(
    _rowKeys,
    still: 1,
    highlight: _both(<String>['upper', 'fore']),
    trace: 'wrist',
    front: (PropCanvas c, Rig r, double t) => _dumbbells(c, r),
  ),
  'pullUp': FigureDef(
    seconds: _pullUpKeys.fold(0, (double s, Key k) => s + k.$2 + k.$3),
    rig: (double t) => resolve(keyframes(_pullUpKeys, t)),
    still: keyT(_pullUpKeys, 1),
    highlight: _both(<String>['upper', 'fore']),
    trace: 'shoulder',
    floor: false,
    extent: const Rect.fromLTRB(-0.5, -0.05, 0.5, 0.05),
    back: (PropCanvas c, Rig r, double t) {
      c.line(
        const Offset(-0.5, 0),
        const Offset(0.5, 0),
        weight: 0.6,
        faint: true,
      );
      c.circle(Offset.zero, 0.035);
    },
  ),
  'hollowHold': _hold(
    const Pose(
      torso: -100,
      head: -18,
      upper: -112,
      fore: -110,
      thigh: 100,
      shin: 100,
      foot: 112,
      anchor: 'hip',
      at: Offset(0, 0.06),
    ),
    const Pose(
      torso: -102,
      head: -18,
      upper: -114,
      fore: -112,
      thigh: 101.5,
      shin: 101.5,
      foot: 113,
      anchor: 'hip',
      at: Offset(0, 0.06),
    ),
    highlight: <String>{'torso', 'thigh', 'thigh2'},
  ),
  'sidePlank': _sidePlank(),
  'plank': _hold(
    const Pose(
      torso: 96,
      thigh: -84,
      shin: -84,
      foot: 10,
      upper: 0,
      fore: 90,
      anchor: 'elbow',
      at: Offset.zero,
    ),
    const Pose(
      torso: 96.6,
      thigh: -83.4,
      shin: -83.4,
      foot: 10.6,
      upper: 0,
      fore: 90,
      anchor: 'elbow',
      at: Offset.zero,
    ),
    highlight: <String>{'torso'},
  ),
  'swing': _keys(
    const <Key>[
      (
        Pose(torso: 112, head: 25, thigh: 32, shin: -8, upper: -20, fore: -22),
        0.1,
        0.55,
      ),
      (Pose(torso: 182, upper: 92, fore: 92), 0.15, 0.6),
    ],
    still: 1,
    highlight: _both(<String>['thigh']),
    trace: 'wrist',
    front: (PropCanvas c, Rig r, double t) {
      final Offset w = r['wrist'];
      final Offset along = (w - r['elbow']) / Bones.fore;
      c.line(w, w + along * 0.06);
      c.circle(w + along * 0.13, 0.09);
    },
  ),
  'walk': FigureDef(
    seconds: 1.1,
    rig: (double t) => _gait(
      t,
      hipAmp: 20,
      hipMid: 3,
      swing: 58,
      load: 12,
      armAmp: 16,
      elbow: 14,
      lean: 2,
    ),
    still: 0,
    highlight: _both(<String>['thigh', 'shin']),
    scroll: 1.4,
  ),
  'briskWalk': FigureDef(
    seconds: 0.95,
    rig: (double t) => _gait(
      t,
      hipAmp: 24,
      hipMid: 4,
      swing: 64,
      load: 15,
      armAmp: 34,
      elbow: 80,
      lean: 5,
    ),
    still: 0,
    highlight: _both(<String>['thigh', 'shin']),
    scroll: 1.6,
  ),
  'run': FigureDef(
    seconds: 0.72,
    rig: (double t) => _gait(
      t,
      hipAmp: 30,
      hipMid: 12,
      swing: 105,
      load: 25,
      armAmp: 38,
      elbow: 95,
      lean: 9,
    ),
    still: 0.1,
    highlight: _both(<String>['thigh', 'shin']),
    scroll: 2.4,
  ),
  'cycle': FigureDef(
    seconds: 0.7,
    rig: _cycle,
    still: 0.1,
    highlight: _both(<String>['thigh', 'shin']),
    back: _bike,
    extent: const Rect.fromLTRB(-0.8, 0, 1.1, 1.3),
    front: (PropCanvas c, Rig r, double t) {
      final Offset p = _pedal(t);
      c.line(_crank, p, weight: 0.8);
    },
  ),
  'rowErg': _rowErg(),
  'elliptical': FigureDef(
    seconds: 1.15,
    rig: _elliptical,
    extent: const Rect.fromLTRB(-0.45, 0, 0.85, 1.1),
    still: 0,
    highlight: _both(<String>['thigh', 'shin']),
    back: (PropCanvas c, Rig r, double t) {
      c.line(const Offset(-0.45, 0.06), const Offset(0.85, 0.06));
      c.line(const Offset(0.7, 0.06), const Offset(0.7, 0.3));
      c.path(<Offset>[
        for (int i = 0; i <= 32; i++)
          _ellipseCentre +
              Offset(
                0.23 * math.cos(i * math.pi / 16),
                0.07 * math.sin(i * math.pi / 16),
              ),
      ], faint: true);
      c.line(const Offset(0.7, 0.3), r['wrist2'], weight: 0.7, faint: true);
    },
    front: (PropCanvas c, Rig r, double t) {
      c.line(const Offset(0.7, 0.3), r['wrist'], weight: 0.7);
      c.line(r['heel'], r['toe'], weight: 0.6);
    },
  ),
  'stairs': FigureDef(
    seconds: 1.2,
    rig: _stairs,
    still: 0.1,
    highlight: _both(<String>['thigh', 'shin']),
    floor: false,
    extent: const Rect.fromLTRB(-0.6, -0.4, 0.8, 0),
    back: (PropCanvas c, Rig r, double t) {
      final double s = (2 * t) % 1;
      final List<Offset> pts = <Offset>[];
      for (int k = -5; k <= 7; k++) {
        pts
          ..add(Offset(0.28 * k, 0.18 * k) - Offset(0.28, 0.18) * s)
          ..add(Offset(0.28 * (k + 1), 0.18 * k) - Offset(0.28, 0.18) * s);
      }
      c.path(_clipX(pts, -0.6, 0.8));
    },
  ),
  'breathe': _keys(
    const <Key>[
      (Pose(upper: 10, fore: 12), 0.6, 4),
      (Pose(upper: 166, fore: 170), 1.2, 5.5),
    ],
    still: 1,
    frontView: true,
    highlight: <String>{'torso'},
    trace: 'wrist',
  ),
  'stretch': _stretch(),
  'generic': _keys(
    const <Key>[
      (Pose(anchor: 'hip', at: Offset(0, 1)), 0, 0.4),
      (
        Pose(
          anchor: 'hip',
          at: Offset(0, 1),
          thigh: 75,
          shin: 2,
          foot: 80,
          thigh2: 0,
          shin2: 0,
          foot2: 90,
          upper: -22,
          fore: -10,
          upper2: 25,
          fore2: 60,
        ),
        0.1,
        0.4,
      ),
      (Pose(anchor: 'hip', at: Offset(0, 1)), 0, 0.4),
      (
        Pose(
          anchor: 'hip',
          at: Offset(0, 1),
          thigh2: 75,
          shin2: 2,
          foot2: 80,
          thigh: 0,
          shin: 0,
          foot: 90,
          upper2: -22,
          fore2: -10,
          upper: 25,
          fore: 60,
        ),
        0.1,
        0.4,
      ),
    ],
    still: 1,
    highlight: _both(<String>['thigh']),
    ground: true,
  ),
  'backSquat': _barbellSquat(front: false),
  'frontSquat': _barbellSquat(front: true),
  'deadlift': _deadlift(),
  'romanianDeadliftBar': _keys(
    _hingeKeys,
    still: 1,
    highlight: _both(<String>['thigh']),
    trace: 'wrist',
    back: (PropCanvas c, Rig r, double t) => _plate(c, r['wrist']),
    front: (PropCanvas c, Rig r, double t) => _barEnd(c, r['wrist']),
  ),
  'rowBar': _keys(
    _rowKeys,
    still: 1,
    highlight: _both(<String>['upper', 'fore']),
    trace: 'wrist',
    back: (PropCanvas c, Rig r, double t) => _plate(c, r['wrist']),
    front: (PropCanvas c, Rig r, double t) => _barEnd(c, r['wrist']),
  ),
  'hipThrustBar': _hipThrust(barbell: true),
  'benchPress': _benchPress(incline: false),
  'inclinePress': _benchPress(incline: true),
  'overheadPressBar': _overheadPressBar(),
  'latPulldown': _latPulldown(),
  'cableRow': _cableRow(),
  'legPress': _legPress(),
  'legExtension': _seatedLeg(curl: false),
  'legCurlMachine': _seatedLeg(curl: true),
  'facePull': _facePull(),
  ..._warmupFigures,
  ..._homeFigures,
};

void _bench(PropCanvas c, double left, double right, double top) {
  c.box(Rect.fromLTRB(left, top - 0.1, right, top));
  c.line(Offset(left + 0.06, top - 0.1), Offset(left + 0.06, 0));
  c.line(Offset(right - 0.06, top - 0.1), Offset(right - 0.06, 0));
}

FigureDef _splitSquat() {
  const Offset rear = Offset(-0.78, 0.47);
  return _keys(
    const <Key>[
      (
        Pose(
          torso: 172,
          thigh: 15,
          shin: -5,
          foot2: -92,
          ankle2: rear,
          upper: 0,
          fore: 0,
        ),
        0.4,
        1.6,
      ),
      (
        Pose(
          torso: 164,
          thigh: 86,
          shin: -14,
          foot2: -92,
          ankle2: rear,
          upper: 0,
          fore: 0,
        ),
        0.3,
        1.2,
      ),
    ],
    still: 1,
    highlight: <String>{'thigh', 'shin'},
    trace: 'hip',
    back: (PropCanvas c, Rig r, double t) => _bench(c, -1.25, -0.62, 0.45),
    extent: const Rect.fromLTRB(-1.25, 0, -0.62, 0.45),
    front: (PropCanvas c, Rig r, double t) => _dumbbells(c, r),
  );
}

FigureDef _pushUp() {
  const Pose up = Pose(
    torso: 109,
    thigh: -71,
    shin: -71,
    foot: 20,
    anchor: 'toe',
  );
  const Pose down = Pose(
    torso: 99.5,
    thigh: -80.5,
    shin: -80.5,
    foot: 10,
    anchor: 'toe',
  );
  final Offset hand = Offset(resolve(up)['shoulder'].dx, 0);
  return _keys(
    <Key>[
      (up.copyWith(hand: hand, hand2: hand), 0.3, 1.4),
      (down.copyWith(hand: hand, hand2: hand), 0.25, 0.9),
    ],
    still: 1,
    highlight: _both(<String>['upper', 'fore']),
    trace: 'shoulder',
  );
}

FigureDef _pikePushUp() {
  const Offset hand = Offset(0.9, 0);
  return _keys(
    const <Key>[
      (
        Pose(
          torso: 50,
          thigh: -30,
          shin: -30,
          foot: 40,
          anchor: 'toe',
          hand: hand,
          hand2: hand,
        ),
        0.3,
        1.4,
      ),
      (
        Pose(
          torso: 35,
          head: -5,
          thigh: -40,
          shin: -40,
          foot: 50,
          anchor: 'toe',
          hand: hand,
          hand2: hand,
        ),
        0.25,
        1.0,
      ),
    ],
    still: 1,
    highlight: _both(<String>['upper', 'fore']),
    trace: 'head',
  );
}

const List<Key> _pullUpKeys = <Key>[
  (
    Pose(
      torso: 180,
      upper: 176,
      fore: 178,
      thigh: 8,
      shin: -6,
      foot: 40,
      anchor: 'wrist',
    ),
    0.4,
    1.1,
  ),
  (
    Pose(
      torso: 178,
      head: 6,
      upper: 22,
      fore: 174,
      thigh: 14,
      shin: -10,
      foot: 40,
      anchor: 'wrist',
    ),
    0.4,
    1.6,
  ),
];

FigureDef _hold(Pose a, Pose b, {required Set<String> highlight}) =>
    _keys(<Key>[(a, 0.2, 1.8), (b, 0.2, 2.2)], still: 0, highlight: highlight);

const Offset _crank = Offset(0.12, 0.29);

Offset _pedal(double t, [double phase = 0]) {
  final double a = math.pi / 2 - 2 * math.pi * t + phase;
  return _crank + Offset(math.cos(a), math.sin(a)) * 0.17;
}

Rig _cycle(double t) {
  const Offset hip = Offset(0, 0.95);
  const Offset bar = Offset(0.68, 1.08);
  Offset ankle(Offset pedal) => pedal - dir(80) * 0.07;
  return resolve(
    Pose(
      torso: 140,
      head: 22,
      foot: 80,
      anchor: 'hip',
      at: hip,
      ankle: ankle(_pedal(t)),
      ankle2: ankle(_pedal(t, math.pi)),
      hand: bar,
      hand2: bar,
    ),
  );
}

void _bike(PropCanvas c, Rig r, double t) {
  const Offset rear = Offset(-0.45, 0.33), front = Offset(0.75, 0.33);
  const Offset seat = Offset(-0.02, 0.86), head = Offset(0.58, 0.9);
  c.circle(rear, 0.33, fill: false);
  c.circle(front, 0.33, fill: false);
  c.path(<Offset>[rear, _crank, seat, rear], close: true);
  c.path(<Offset>[seat, head, _crank]);
  c.line(head, front);
  c.line(head, const Offset(0.66, 1.06));
  c.line(const Offset(-0.12, 0.9), const Offset(0.08, 0.9), weight: 1.2);
  c.line(_crank, _pedal(t, math.pi), weight: 0.8, faint: true);
}

FigureDef _rowErg() {
  const Offset foot = Offset(0.65, 0.2);
  Pose p(double hipX, double torso, double head, Offset handle) => Pose(
    torso: torso,
    head: head,
    foot: 135,
    anchor: 'hip',
    at: Offset(hipX, 0.38),
    ankle: foot,
    ankle2: foot,
    hand: handle,
    hand2: handle,
  );
  final List<Key> keys = <Key>[
    (p(0.25, 150, 22, const Offset(0.9, 0.52)), 0.1, 0.45),
    (p(0.0, 155, 20, const Offset(0.68, 0.53)), 0, 0.35),
    (p(-0.19, 195, -12, const Offset(-0.08, 0.64)), 0.15, 0.4),
    (p(-0.19, 168, 6, const Offset(0.4, 0.58)), 0, 0.9),
  ];
  return FigureDef(
    seconds: keysSeconds(keys),
    rig: (double t) => resolve(keyframes(keys, t)),
    still: keyT(keys, 0),
    highlight: <String>{'thigh', 'shin', 'thigh2', 'shin2', 'torso'},
    trace: 'wrist',
    extent: const Rect.fromLTRB(-0.45, 0, 1.25, 0.6),
    back: (PropCanvas c, Rig r, double t) {
      const Offset fly = Offset(1.1, 0.45);
      c.line(const Offset(-0.45, 0.27), const Offset(1.0, 0.27));
      c.line(const Offset(-0.4, 0.27), const Offset(-0.4, 0));
      c.line(const Offset(1.1, 0.3), const Offset(1.1, 0));
      c.circle(fly, 0.15, fill: false);
      c.line(const Offset(0.6, 0.1), const Offset(0.82, 0.36), weight: 1.2);
      c.box(
        Rect.fromCenter(
          center: r['hip'] - const Offset(0, 0.07),
          width: 0.26,
          height: 0.05,
        ),
        radius: 0.02,
      );
      c.line(fly, r['wrist'], weight: 0.5, faint: true);
    },
    front: (PropCanvas c, Rig r, double t) => c.line(
      r['wrist'] + const Offset(0, 0.05),
      r['wrist'] - const Offset(0, 0.05),
      weight: 1.4,
    ),
  );
}

const Offset _ellipseCentre = Offset(0.05, 0.2);

Rig _elliptical(double t) {
  final double a = -2 * math.pi * t;
  Offset pedal(double x) =>
      _ellipseCentre + Offset(0.23 * math.cos(x), 0.07 * math.sin(x));
  Offset handle(double x) =>
      Offset(0.48 - 0.13 * math.cos(x), 1.02 + 0.03 * math.sin(x));
  return resolve(
    Pose(
      torso: 178,
      head: 2,
      foot: 85,
      anchor: 'hip',
      at: const Offset(0, 1.0),
      ankle: pedal(a) - dir(85) * 0.06,
      ankle2: pedal(a + math.pi) - dir(85) * 0.06,
      hand: handle(a + math.pi),
      hand2: handle(a),
    ),
  );
}

Rig _stairs(double t) {
  final double s = (2 * t) % 1;
  final bool second = (2 * t) % 2 >= 1;
  const Offset rise = Offset(0.28, 0.18);
  Offset bez(double u) {
    const Offset p0 = Offset(0.08, 0),
        p1 = Offset(0.08, 0.42),
        p2 = Offset(0.5, 0.52),
        p3 = Offset(0.64, 0.36);
    final double v = 1 - u;
    return p0 * (v * v * v) +
        p1 * (3 * v * v * u) +
        p2 * (3 * v * u * u) +
        p3 * (u * u * u);
  }

  final Offset stance = const Offset(0.36, 0.18) - rise * s;
  final Offset swing = bez(s) - rise * s;
  final double arm = 22 * math.cos(2 * math.pi * t);
  return resolve(
    Pose(
      torso: 172,
      head: 6,
      foot: 90,
      upper: arm,
      fore: arm + 35,
      upper2: -arm,
      fore2: -arm + 35,
      anchor: 'hip',
      at: const Offset(0.02, 0.86),
      ankle: second ? swing : stance,
      ankle2: second ? stance : swing,
    ),
  );
}

void _frontDumbbell(PropCanvas c, Offset w) {
  c.line(w - const Offset(0.09, 0), w + const Offset(0.09, 0), weight: 1.2);
  c.box(
    Rect.fromCenter(
      center: w - const Offset(0.09, 0),
      width: 0.05,
      height: 0.12,
    ),
    radius: 0.015,
  );
  c.box(
    Rect.fromCenter(
      center: w + const Offset(0.09, 0),
      width: 0.05,
      height: 0.12,
    ),
    radius: 0.015,
  );
}

FigureDef _hipThrust({bool barbell = false}) {
  const Offset shoulder = Offset(0, 0.44);
  const Offset foot = Offset(0.93, 0);
  Pose p(
    double torso,
    double head,
    double upper,
    double fore,
    double thigh2,
    double shin2,
  ) => Pose(
    torso: torso,
    head: head,
    upper: upper,
    fore: fore,
    thigh2: thigh2,
    shin2: shin2,
    foot2: shin2 + 90,
    foot: 90,
    anchor: 'shoulder',
    at: shoulder,
    ankle: foot,
  );
  return _keys(
    <Key>[
      (p(-120, -25, 70, 76, 118, 118), 0.3, 1.0),
      (p(-90, -45, 98, 96, 135, 135), 0.8, 1.3),
    ],
    still: 1,
    highlight: <String>{'thigh'},
    trace: 'hip',
    back: (PropCanvas c, Rig r, double t) {
      _bench(c, -0.55, 0.06, 0.38);
      if (barbell) _plate(c, _onFloor(r['hip']));
    },
    front: barbell
        ? (PropCanvas c, Rig r, double t) => _barEnd(c, _onFloor(r['hip']))
        : null,
    extent: const Rect.fromLTRB(-0.55, 0, 0.06, 0.38),
  );
}

FigureDef _legCurl() {
  const Offset shoulder = Offset(0, 0.07);
  Pose p(double torso, Offset ankle) => Pose(
    torso: torso,
    head: -86 - torso,
    upper: 93,
    fore: 92,
    foot: 150,
    anchor: 'shoulder',
    at: shoulder,
    ankle: ankle,
    ankle2: ankle,
  );
  return _keys(
    <Key>[
      (p(-68, const Offset(0.86, 0.07)), 0.4, 1.4),
      (p(-81, const Offset(1.3, 0.07)), 0.3, 1.0),
    ],
    still: 0,
    highlight: _both(<String>['thigh']),
    trace: 'heel',
    front: (PropCanvas c, Rig r, double t) => c.box(
      Rect.fromCenter(
        center: Offset(r['heel'].dx, 0.0175),
        width: 0.3,
        height: 0.035,
      ),
      radius: 0.015,
    ),
  );
}

FigureDef _floorPress() {
  const Offset foot = Offset(-0.5, 0);
  Pose p(double upper, double fore) => Pose(
    torso: 90,
    head: 0,
    upper: upper,
    fore: fore,
    foot: -90,
    legBend: -1,
    anchor: 'hip',
    at: const Offset(0, 0.11),
    ankle: foot,
    ankle2: foot,
  );
  return _keys(
    <Key>[(p(178, 180), 0.4, 1.8), (p(285, 178), 0.4, 1.0)],
    still: 0,
    highlight: _both(<String>['upper', 'fore']),
    trace: 'wrist',
    front: (PropCanvas c, Rig r, double t) => _dumbbells(c, r),
  );
}

FigureDef _sidePlank() {
  const Pose base = Pose(
    torso: 102,
    thigh: -78,
    shin: -78,
    foot: -90,
    upper: 0,
    fore: 90,
    anchor: 'elbow',
  );
  final Rig at = resolve(base);
  final Offset hand = at['hip'] + const Offset(0.04, 0.06);
  return _hold(
    base.copyWith(hand2: hand),
    base.copyWith(
      torso: 102.8,
      thigh: -77.2,
      shin: -77.2,
      hand2: hand + const Offset(0, 0.006),
    ),
    highlight: <String>{'torso'},
  );
}

FigureDef _stretch() {
  const Pose down = Pose(upper: 8, fore: 10);
  const Pose up = Pose(upper: 162, fore: 168);
  return _keys(
    const <Key>[
      (down, 0.5, 3),
      (up, 0.8, 2.5),
      (Pose(torso: 164, upper: 162, fore: 168), 2, 2.5),
      (up, 0.4, 2.5),
      (Pose(torso: 196, upper: 162, fore: 168), 2, 2.5),
      (up, 0.4, 3),
    ],
    still: 2,
    frontView: true,
    highlight: <String>{'torso'},
  );
}

List<Offset> _clipX(List<Offset> pts, double left, double right) {
  final List<Offset> out = <Offset>[];
  for (int i = 0; i + 1 < pts.length; i++) {
    final Offset a = pts[i], b = pts[i + 1];
    if (b.dx < left || a.dx > right) continue;
    Offset at(double x) =>
        b.dx == a.dx ? a : Offset.lerp(a, b, (x - a.dx) / (b.dx - a.dx))!;
    final Offset s = a.dx < left ? at(left) : a;
    final Offset e = b.dx > right ? at(right) : b;
    if (out.isEmpty || out.last != s) out.add(s);
    out.add(e);
  }
  return out;
}

const List<Key> _hingeKeys = <Key>[
  (Pose(upper: 4, fore: 4), 0.4, 1.8),
  (
    Pose(torso: 115, head: 12, thigh: 35, shin: -3, upper: -8, fore: -8),
    0.3,
    1.3,
  ),
];

const List<Key> _rowKeys = <Key>[
  (
    Pose(torso: 115, head: 25, thigh: 30, shin: -8, upper: 0, fore: 0),
    0.3,
    0.9,
  ),
  (
    Pose(torso: 115, head: 25, thigh: 30, shin: -8, upper: -75, fore: -8),
    0.4,
    1.4,
  ),
];

/// A full-size plate's radius: a loaded bar on the floor sits this high.
const double _plateRadius = 0.22;

/// A barbell seen end on: the plate behind the figure.
void _plate(PropCanvas c, Offset bar) {
  c.circle(bar, _plateRadius, fill: false);
  c.circle(bar, 0.12, fill: false);
}

/// The bar's end, drawn over the hand that holds it.
void _barEnd(PropCanvas c, Offset bar) => c.circle(bar, 0.03);

Offset _onFloor(Offset bar) => Offset(bar.dx, math.max(bar.dy, _plateRadius));

FigureDef _barbellSquat({required bool front}) {
  // The arms follow the torso so the bar stays on the shoulders as it leans.
  Pose p(double torso, double head, double thigh, double shin) => Pose(
    torso: torso,
    head: head,
    thigh: thigh,
    shin: shin,
    upper: front ? torso - 90 : torso - 200,
    fore: front ? torso + 70 : torso - 15,
  );
  final List<Key> keys = front
      ? <Key>[(p(180, 0, 0, 0), 0.6, 1.5), (p(160, 8, 92, -36), 0.3, 1.3)]
      : <Key>[(p(180, 0, 0, 0), 0.6, 1.5), (p(140, 22, 90, -34), 0.3, 1.3)];
  Offset bar(Rig r) {
    final Offset spine = (r['shoulder'] - r['hip']) / Bones.torso;
    final Offset forward = Offset(spine.dy, -spine.dx);
    return r['shoulder'] + forward * (front ? 0.09 : -0.07) - spine * 0.02;
  }

  return _keys(
    keys,
    still: 1,
    highlight: _both(<String>['thigh', 'shin']),
    trace: 'hip',
    back: (PropCanvas c, Rig r, double t) => _plate(c, bar(r)),
    front: (PropCanvas c, Rig r, double t) => _barEnd(c, bar(r)),
    extent: const Rect.fromLTRB(-0.3, 0, 0.3, 1.7),
  );
}

FigureDef _deadlift() {
  const Offset floorBar = Offset(0.06, _plateRadius);
  final List<Key> keys = <Key>[
    (
      const Pose(
        torso: 120,
        head: 18,
        thigh: 72,
        shin: -24,
        hand: floorBar,
        hand2: floorBar,
      ),
      0.5,
      1.3,
    ),
    (const Pose(hand: Offset(0.04, 0.82), hand2: Offset(0.04, 0.82)), 0.4, 1.5),
  ];
  return _keys(
    keys,
    still: 0,
    highlight: _both(<String>['thigh']),
    trace: 'wrist',
    back: (PropCanvas c, Rig r, double t) => _plate(c, r['wrist']),
    front: (PropCanvas c, Rig r, double t) => _barEnd(c, r['wrist']),
  );
}

FigureDef _benchPress({required bool incline}) {
  const double top = 0.45;
  const Offset hip = Offset(0, 0.56);
  final Offset foot = incline
      ? const Offset(0.5, 0.07)
      : const Offset(-0.55, 0.07);
  Pose p(double upper, double fore) => Pose(
    torso: incline ? 235 : 90,
    head: incline ? -25 : 0,
    upper: upper,
    fore: fore,
    foot: incline ? 90 : 60,
    legBend: incline ? 1 : -1,
    anchor: 'hip',
    at: hip,
    ankle: foot,
    ankle2: foot,
  );
  final List<Key> keys = incline
      ? <Key>[(p(172, 175), 0.4, 1.8), (p(15, 150), 0.4, 1.0)]
      : <Key>[(p(178, 180), 0.4, 1.8), (p(285, 178), 0.4, 1.0)];
  return _keys(
    keys,
    still: 0,
    highlight: _both(<String>['upper', 'fore']),
    trace: 'wrist',
    back: (PropCanvas c, Rig r, double t) {
      if (incline) {
        final Offset spine = (r['shoulder'] - r['hip']) / Bones.torso;
        final Offset behind = Offset(-spine.dy, spine.dx) * 0.11;
        c.box(Rect.fromLTRB(-0.12, top - 0.1, 0.3, top));
        c.line(
          r['hip'] + behind,
          r['shoulder'] + behind + spine * 0.12,
          weight: 1.6,
        );
        c.line(const Offset(0.05, top - 0.1), Offset.zero);
      } else {
        _bench(c, -0.3, 0.85, top);
        _plate(c, r['wrist']);
      }
    },
    front: (PropCanvas c, Rig r, double t) =>
        incline ? _dumbbells(c, r) : _barEnd(c, r['wrist']),
    extent: incline
        ? const Rect.fromLTRB(-0.55, 0, 0.6, 0.9)
        : const Rect.fromLTRB(-0.3, 0, 0.85, 0.45),
  );
}

FigureDef _overheadPressBar() {
  final List<Key> keys = <Key>[
    (const Pose(upper: 50, fore: 172), 0.4, 1.0),
    (const Pose(upper: 160, fore: 165), 0.4, 1.5),
  ];
  return _keys(
    keys,
    still: 1,
    frontView: true,
    highlight: _both(<String>['upper', 'fore']),
    trace: 'wrist',
    extent: const Rect.fromLTRB(-0.75, 1.2, 0.75, 2.4),
    front: (PropCanvas c, Rig r, double t) {
      final double y = (r['wrist'].dy + r['wrist2'].dy) / 2;
      final double reach = math.max(r['wrist'].dx, -r['wrist2'].dx) + 0.22;
      c.line(Offset(-reach - 0.06, y), Offset(reach + 0.06, y), weight: 1.2);
      for (final double side in <double>[-1, 1]) {
        c.box(
          Rect.fromCenter(
            center: Offset(side * reach, y),
            width: 0.05,
            height: 2 * _plateRadius,
          ),
          radius: 0.015,
        );
      }
    },
  );
}

void _seat(PropCanvas c, Offset hip, {double back = 0}) {
  c.box(
    Rect.fromLTRB(hip.dx - 0.2, hip.dy - 0.16, hip.dx + 0.25, hip.dy - 0.08),
  );
  c.line(Offset(hip.dx, hip.dy - 0.16), Offset(hip.dx, 0));
  if (back > 0) {
    c.line(
      Offset(hip.dx - 0.16, hip.dy - 0.08),
      Offset(hip.dx - 0.2, hip.dy - 0.08 + back),
      weight: 1.6,
    );
  }
}

FigureDef _latPulldown() {
  const Offset hip = Offset(0, 0.58);
  const Offset pulley = Offset(0.03, 2.25);
  Pose p(double torso, Offset bar) => Pose(
    torso: torso,
    head: 180 - torso + 6,
    thigh: 90,
    shin: 0,
    anchor: 'hip',
    at: hip,
    hand: bar,
    hand2: bar,
    armBend: 1,
  );
  final List<Key> keys = <Key>[
    (p(188, const Offset(0.0, 1.62)), 0.4, 1.2),
    (p(196, const Offset(0.03, 1.04)), 0.4, 1.6),
  ];
  return _keys(
    keys,
    still: 1,
    highlight: _both(<String>['upper', 'fore']),
    trace: 'wrist',
    extent: const Rect.fromLTRB(-0.3, 0, 0.5, 2.3),
    back: (PropCanvas c, Rig r, double t) {
      _seat(c, hip);
      c.box(const Rect.fromLTRB(0.16, 0.66, 0.42, 0.72), radius: 0.03);
      c.line(r['wrist'], pulley, weight: 0.5, faint: true);
      c.circle(pulley, 0.05, fill: false);
    },
    front: (PropCanvas c, Rig r, double t) => c.circle(r['wrist'], 0.03),
  );
}

FigureDef _cableRow() {
  const Offset hip = Offset(0, 0.38);
  const Offset foot = Offset(0.78, 0.2);
  const Offset pulley = Offset(1.12, 0.6);
  Pose p(double torso, Offset hand) => Pose(
    torso: torso,
    head: 180 - torso,
    foot: 170,
    anchor: 'hip',
    at: hip,
    ankle: foot,
    ankle2: foot,
    hand: hand,
    hand2: hand,
  );
  final List<Key> keys = <Key>[
    (p(160, const Offset(0.72, 0.6)), 0.3, 1.0),
    (p(182, const Offset(0.18, 0.66)), 0.4, 1.5),
  ];
  return _keys(
    keys,
    still: 1,
    highlight: _both(<String>['upper', 'fore']),
    trace: 'wrist',
    extent: const Rect.fromLTRB(-0.3, 0, 1.2, 0.9),
    back: (PropCanvas c, Rig r, double t) {
      c.box(const Rect.fromLTRB(-0.3, 0.22, 0.9, 0.3));
      c.line(const Offset(-0.25, 0.22), const Offset(-0.25, 0));
      c.line(const Offset(0.85, 0.22), const Offset(0.85, 0));
      c.line(const Offset(0.86, 0.3), const Offset(0.86, 0.12), weight: 1.4);
      c.line(const Offset(1.15, 0), const Offset(1.15, 0.9));
      c.line(r['wrist'], pulley, weight: 0.5, faint: true);
      c.circle(pulley, 0.04, fill: false);
    },
    front: (PropCanvas c, Rig r, double t) => c.circle(r['wrist'], 0.03),
  );
}

FigureDef _legPress() {
  const Offset hip = Offset(0, 0.45);
  const double line = 135;
  Pose p(double reach) {
    final Offset ankle = hip + dir(line) * reach;
    return Pose(
      torso: 245,
      head: -45,
      foot: 225,
      upper: 175,
      fore: 140,
      anchor: 'hip',
      at: hip,
      ankle: ankle,
      ankle2: ankle,
      hand: const Offset(0.08, 0.42),
      hand2: const Offset(0.08, 0.42),
    );
  }

  final List<Key> keys = <Key>[(p(0.83), 0.4, 1.5), (p(0.42), 0.3, 1.2)];
  return _keys(
    keys,
    still: 1,
    highlight: _both(<String>['thigh', 'shin']),
    trace: 'ankle',
    extent: const Rect.fromLTRB(-0.55, 0, 0.95, 1.25),
    back: (PropCanvas c, Rig r, double t) {
      final Offset spine = (r['shoulder'] - r['hip']) / Bones.torso;
      final Offset under = Offset(-spine.dy, spine.dx) * 0.1;
      c.line(
        r['hip'] + under,
        r['shoulder'] + under + spine * 0.12,
        weight: 1.6,
      );
      c.box(Rect.fromLTRB(-0.2, hip.dy - 0.14, 0.15, hip.dy - 0.08));
      c.line(Offset(0, hip.dy - 0.14), Offset.zero);
      c.line(
        hip + dir(line) * 0.3,
        hip + dir(line) * 1.05,
        weight: 0.6,
        faint: true,
      );
      c.line(hip + dir(line) * 1.05, Offset((hip + dir(line) * 1.05).dx, 0));
    },
    front: (PropCanvas c, Rig r, double t) {
      final Offset plate = r['ankle'] + dir(line) * 0.04;
      c.line(
        plate + dir(line + 90) * 0.24,
        plate - dir(line + 90) * 0.16,
        weight: 1.6,
      );
    },
  );
}

FigureDef _seatedLeg({required bool curl}) {
  const Offset hip = Offset(0, 0.6);
  Pose p(double shin) => Pose(
    torso: 176,
    thigh: 90,
    shin: shin,
    foot: shin + 90,
    upper: 10,
    fore: 60,
    anchor: 'hip',
    at: hip,
  );
  final List<Key> keys = curl
      ? <Key>[(p(82), 0.3, 1.2), (p(-10), 0.4, 1.8)]
      : <Key>[(p(-5), 0.3, 1.2), (p(82), 0.6, 1.8)];
  return _keys(
    keys,
    still: 1,
    highlight: _both(<String>['shin']),
    trace: 'ankle',
    extent: const Rect.fromLTRB(-0.3, 0, 0.95, 1.1),
    back: (PropCanvas c, Rig r, double t) {
      _seat(c, hip, back: 0.55);
      c.line(Offset(r['knee'].dx, hip.dy - 0.12), Offset(r['knee'].dx, 0.06));
      if (curl) {
        c.box(
          Rect.fromLTRB(0.12, hip.dy + 0.13, 0.4, hip.dy + 0.19),
          radius: 0.03,
        );
      }
    },
    front: (PropCanvas c, Rig r, double t) {
      final Offset along = (r['ankle'] - r['knee']) / Bones.shin;
      final Offset side = Offset(along.dy, -along.dx) * (curl ? -1 : 1);
      c.circle(r['ankle'] - along * 0.06 + side * 0.07, 0.05);
      c.line(r['knee'], r['ankle'] + side * 0.07, weight: 0.5, faint: true);
    },
  );
}

FigureDef _facePull() {
  const Offset pulley = Offset(1.05, 1.75);
  final List<Key> keys = <Key>[
    (const Pose(upper: 108, fore: 110), 0.3, 1.1),
    (const Pose(upper: 115, fore: 222, head: 4), 0.5, 1.4),
  ];
  return _keys(
    keys,
    still: 1,
    highlight: _both(<String>['upper']),
    trace: 'wrist',
    extent: const Rect.fromLTRB(-0.3, 0, 1.15, 1.9),
    back: (PropCanvas c, Rig r, double t) {
      c.line(const Offset(1.1, 0), const Offset(1.1, 1.9));
      c.circle(pulley, 0.04, fill: false);
      c.line(r['wrist'], pulley, weight: 0.5, faint: true);
    },
    front: (PropCanvas c, Rig r, double t) => c.line(
      r['wrist'] + const Offset(0, 0.05),
      r['wrist'] - const Offset(0, 0.05),
      weight: 1.4,
    ),
  );
}
