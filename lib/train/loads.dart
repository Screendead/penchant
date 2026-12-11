// The loads a person's kit can really be set to
// (docs/fitness/coach-contract.md, "Loads"): how their dumbbells and
// kettlebells are made up, every load that gives, and which of those lists
// an exercise takes. Pure. Every weight is kilograms to 0.01, whatever unit
// the editor shows.

import 'package:tracker/train/coach/read.dart';
import 'package:tracker/train/model.dart' show kgPerPound;

/// Which loads a menu item takes; an item without one is bodyweight, a band
/// or timed.
enum LoadKind {
  /// One dumbbell at a time.
  db,

  /// A dumbbell in each hand, both at the same load.
  db2,
  kb,

  /// The bar with its plates.
  bar,

  /// A machine's or a cable's stack.
  machine;

  static LoadKind? read(Object? value) => byName(values, value);
}

/// The heaviest single weight a rack holds or makes, in kilograms.
const double maxRackKg = 200;
const int maxPlateSizes = 12;
const int maxPlatesOfASize = 40;
const int maxListWeights = 40;

int _centi(num kg) => (kg * 100).round();

double _kg(int centi) => centi / 100;

double? _weight(Object? value, {bool zero = false}) {
  if (value is! num || !value.isFinite) return null;
  final int c = _centi(value);
  if (c < (zero ? 0 : 1) || c > _centi(maxRackKg)) return null;
  return _kg(c);
}

/// How one kind of weight is made up, kept so the editor reopens as it was
/// left.
sealed class Rack {
  const Rack();

  /// How many of the implement there are: 1 or 2.
  int get count;

  Map<String, Object?> toJson();

  /// Never throws; null for anything that will not read whole.
  static Rack? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final int? n = intIn(m['n'], 1, 2);
    if (n == null) return null;
    switch (m['t']) {
      case 'plates':
        final double? handle = _weight(m['h'], zero: true);
        final Object? raw = m['p'];
        if (handle == null || raw is! List || raw.length > maxPlateSizes) {
          return null;
        }
        final List<Plates> plates = <Plates>[];
        for (final Object? p in raw) {
          if (p is! List || p.length != 2) return null;
          final double? kg = _weight(p[0]);
          final int? many = intIn(p[1], 1, maxPlatesOfASize);
          if (kg == null || many == null) return null;
          plates.add((kg: kg, count: many));
        }
        return PlateRack(handleKg: handle, handles: n, plates: plates);
      case 'list':
        final Object? raw = m['w'];
        if (raw is! List || raw.length > maxListWeights) return null;
        final List<double> weights = <double>[];
        for (final Object? w in raw) {
          final double? kg = _weight(w);
          if (kg == null) return null;
          weights.add(kg);
        }
        return ListRack(count: n, weights: weights, range: _range(m['r']));
    }
    return null;
  }
}

// An unreadable range is dropped and the list kept: the weights are what
// loads come from, the range only how the editor reopens.
DialRange? _range(Object? value) {
  if (value is! List || value.length != 3) return null;
  final double? from = _weight(value[0]);
  final double? to = _weight(value[1]);
  final double? by = _weight(value[2]);
  if (from == null || to == null || by == null || to < from) return null;
  return (from: from, to: to, by: by);
}

/// An adjustable implement's lightest and heaviest setting and the step
/// between settings, as the person entered them, in kilograms.
typedef DialRange = ({double from, double to, double by});

/// Plates of one size: each weighs [kg], and there are [count] of them.
typedef Plates = ({double kg, int count});

/// Handles that take plates: [handles] of them, each weighing [handleKg]
/// empty, sharing [plates].
final class PlateRack extends Rack {
  const PlateRack({
    required this.handleKg,
    required this.plates,
    this.handles = 1,
  });

  final double handleKg;
  final int handles;
  final List<Plates> plates;

  @override
  int get count => handles;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    't': 'plates',
    'h': _kg(_centi(handleKg)),
    'n': handles,
    'p': <List<num>>[
      for (final Plates p in plates) <num>[_kg(_centi(p.kg)), p.count],
    ],
  };
}

/// Weights that come whole (selector dumbbells, fixed pairs, kettlebells):
/// [count] of each of [weights]. [range] is set when the weights are an
/// adjustable implement's settings, so the editor reopens as a range; the
/// loads still come from [weights] alone, which a build without ranges
/// reads as it always did.
final class ListRack extends Rack {
  const ListRack({required this.weights, this.count = 1, this.range});

  @override
  final int count;
  final List<double> weights;
  final DialRange? range;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    't': 'list',
    'n': count,
    'w': <double>[for (final double w in weights) _kg(_centi(w))],
    if (range case final DialRange r)
      'r': <double>[_kg(_centi(r.from)), _kg(_centi(r.to)), _kg(_centi(r.by))],
  };
}

/// Every load [rack] can be set to, ascending and unique, for one implement
/// or for [together] 2 at the same load. Empty when that way of loading is
/// not possible: two together needs two of the implement.
///
/// A handle carries its plates in pairs, one each end. One implement may
/// use every pair; two at the same load share them, so each takes half.
List<double> rackLoads(Rack rack, {int together = 1}) {
  if (together < 1 || together > 2 || together > rack.count) {
    return const <double>[];
  }
  switch (rack) {
    case ListRack(:final List<double> weights):
      final List<int> unique = <int>{
        for (final double w in weights) _centi(w),
      }.where((int c) => c > 0).toList()..sort();
      return <double>[for (final int c in unique) _kg(c)];
    case PlateRack(:final double handleKg, :final List<Plates> plates):
      final int handle = _centi(handleKg);
      // What one end can hold, in hundredths of a kilogram, up to the
      // heaviest load worth listing.
      final int cap = (_centi(maxRackKg) - handle) ~/ 2;
      if (cap < 0) return const <double>[];
      final List<bool> end = List<bool>.filled(cap + 1, false)..[0] = true;
      for (final Plates p in plates) {
        final int w = _centi(p.kg);
        final int pairs = p.count ~/ (2 * together);
        if (w <= 0 || w > cap) continue;
        for (int k = 0; k < pairs; k++) {
          bool grew = false;
          for (int s = cap; s >= w; s--) {
            if (!end[s] && end[s - w]) end[s] = grew = true;
          }
          if (!grew) break;
        }
      }
      return <double>[
        for (int s = 0; s <= cap; s++)
          if (end[s] && handle + 2 * s > 0) _kg(handle + 2 * s),
      ];
  }
}

/// The kit's loads: the dumbbells and the kettlebells, each as the person
/// set them up, either absent when they did not.
class KitLoads {
  const KitLoads({this.db, this.kb});

  final Rack? db;
  final Rack? kb;

  bool get isEmpty => db == null && kb == null;

  Map<String, Object?> toJson() => <String, Object?>{
    'db': ?db?.toJson(),
    'kb': ?kb?.toJson(),
  };

  /// Never throws; a rack that will not read is absent.
  static KitLoads fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    return KitLoads(db: Rack.fromJson(m['db']), kb: Rack.fromJson(m['kb']));
  }
}

/// The loads an item of [kind] can be set to with [kit], for the player to
/// step a set's load through. Empty when the kit does not say (a bar, a
/// machine, a rack never set up) or that way of loading is not possible:
/// the player then steps by a fixed amount.
List<double> loadsFor(LoadKind? kind, KitLoads? kit) {
  final Rack? rack = switch (kind) {
    LoadKind.db || LoadKind.db2 => kit?.db,
    LoadKind.kb => kit?.kb,
    LoadKind.bar || LoadKind.machine || null => null,
  };
  if (rack == null) return const <double>[];
  return rackLoads(rack, together: kind == LoadKind.db2 ? 2 : 1);
}

/// The load in [loads] nearest [kg], the lighter of two as near; null when
/// there are none.
double? nearestLoad(List<double> loads, double kg) {
  double? best;
  for (final double l in loads) {
    if (best == null || (l - kg).abs() < (best - kg).abs()) best = l;
  }
  return best;
}

/// The two loads in [loads] nearest [kg], lighter first; fewer when
/// [loads] holds fewer.
List<double> nearestLoads(List<double> loads, double kg) {
  final List<double> byDistance = <double>[...loads]
    ..sort((double a, double b) {
      final int d = (a - kg).abs().compareTo((b - kg).abs());
      return d != 0 ? d : a.compareTo(b);
    });
  return byDistance.take(2).toList()..sort();
}

/// The load a set starts at: the step's own, else the last one logged for
/// the exercise, moved to the nearest of [loads] (as given when [loads] is
/// empty); null when neither is known. A step's load is moved too, since it
/// may have been planned before the kit changed.
double? startingLoad(List<double> loads, {double? stepKg, double? lastKg}) {
  final double? kg = stepKg ?? lastKg;
  if (kg == null) return null;
  return nearestLoad(loads, kg) ?? kg;
}

/// [kg] as the person reads it: kilograms as stored, to 0.01, or pounds to
/// the half. [fine] reads pounds to the quarter, for the loads editor, where
/// plates are sold in 1.25 lb and a kilogram rack converts to quarters.
double shownLoad(double kg, {bool pounds = false, bool fine = false}) {
  if (!pounds) return _kg(_centi(kg));
  final int parts = fine ? 4 : 2;
  return (kg / kgPerPound * parts).round() / parts;
}

/// "10.5", "2", "1.25": at most two decimals, no trailing zeros.
String weightNumber(double value) {
  final String fixed = value.toStringAsFixed(2);
  return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
}

String loadUnit({bool pounds = false}) => pounds ? 'lb' : 'kg';

/// [kg] in the person's unit, without the unit: "12.5".
String loadNumber(double kg, {bool pounds = false, bool fine = false}) =>
    weightNumber(shownLoad(kg, pounds: pounds, fine: fine));

/// [kg] in the person's unit, with it: "12.5 kg", "27.5 lb".
String loadWords(double kg, {bool pounds = false, bool fine = false}) =>
    '${loadNumber(kg, pounds: pounds, fine: fine)} ${loadUnit(pounds: pounds)}';

/// The next load in [loads] above [kg] ([up]) or below it; null at the end
/// of the list. [loads] is ascending.
double? nextLoad(List<double> loads, double kg, {required bool up}) {
  final int at = _centi(kg);
  if (up) {
    for (final double l in loads) {
      if (_centi(l) > at) return l;
    }
    return null;
  }
  for (final double l in loads.reversed) {
    if (_centi(l) < at) return l;
  }
  return null;
}

/// A step's load in kilograms, 0.5 to 500 with at most two decimals; null
/// for anything else.
double? stepKgIn(Object? value) {
  if (value is! num || !value.isFinite) return null;
  if (value < minStepKg || value > maxStepKg) return null;
  final double hundredths = value * 100;
  if ((hundredths - hundredths.roundToDouble()).abs() > 1e-6) return null;
  return _kg(hundredths.round());
}

const double minStepKg = 0.5;
const double maxStepKg = 500;

/// Most loads of one kind the coach is sent, and the range they lie in.
const int maxCoachLoads = 40;
const double minCoachLoadKg = 0.5;
const double maxCoachLoadKg = 200;

/// The loads the coach may set, as the request's `profile.loads` carries
/// them. A kind with no list was never set up, and takes any load.
class CoachLoads {
  const CoachLoads(this.lists);

  /// Each list ascending, at most [maxCoachLoads] long.
  final Map<LoadKind, List<double>> lists;

  List<double>? operator [](LoadKind? kind) => lists[kind];

  /// Whether a step of [kind] may be set to [kg].
  bool allows(LoadKind kind, double kg) {
    final List<double>? list = lists[kind];
    if (list == null) return true;
    final int c = _centi(kg);
    return list.any((double l) => _centi(l) == c);
  }

  Map<String, Object?> toJson() => <String, Object?>{
    for (final MapEntry<LoadKind, List<double>> e in lists.entries)
      e.key.name: <num>[
        for (final double l in e.value) l == l.roundToDouble() ? l.round() : l,
      ],
  };
}

/// What the coach is told [kit] can be set to; null when no rack was set
/// up. A dumbbell rack gives one list for a single dumbbell and one for a
/// pair, empty when it cannot make a pair.
CoachLoads? coachLoads(KitLoads? kit) {
  if (kit == null || kit.isEmpty) return null;
  return CoachLoads(<LoadKind, List<double>>{
    for (final LoadKind kind in const <LoadKind>[
      LoadKind.db,
      LoadKind.db2,
      LoadKind.kb,
    ])
      if ((kind == LoadKind.kb ? kit.kb : kit.db) != null)
        kind: _forCoach(loadsFor(kind, kit)),
  });
}

// Within the request's range; a longer list is thinned evenly, keeping its
// lightest and heaviest.
List<double> _forCoach(List<double> loads) {
  final List<double> inRange = <double>[
    for (final double l in loads)
      if (l >= minCoachLoadKg && l <= maxCoachLoadKg) l,
  ];
  if (inRange.length <= maxCoachLoads) return inRange;
  final int last = inRange.length - 1;
  return <double>[
    for (int i = 0; i < maxCoachLoads; i++)
      inRange[(i * last / (maxCoachLoads - 1)).round()],
  ];
}
