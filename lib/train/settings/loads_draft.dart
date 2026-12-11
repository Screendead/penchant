// The loads editor's draft and what it shows, as pure functions over
// lib/train/loads.dart: every load listed comes from rackLoads, never from
// arithmetic of its own. Weights are kilograms to 0.01 throughout; pounds
// exist only where a value is shown or picked.

import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';

/// The two kinds of kit that take loads.
bool takesLoads(Equipment kit) =>
    kit == Equipment.dumbbells || kit == Equipment.kettlebell;

/// The kit an exercise of [kind] is loaded from, for a link from the player;
/// null for a bar or a machine.
Equipment? kitForLoad(LoadKind? kind) => switch (kind) {
  LoadKind.db || LoadKind.db2 => Equipment.dumbbells,
  LoadKind.kb => Equipment.kettlebell,
  LoadKind.bar || LoadKind.machine || null => null,
};

Rack? rackOf(KitLoads? kit, Equipment which) =>
    which == Equipment.kettlebell ? kit?.kb : kit?.db;

/// [kit] with [which]'s rack set to [rack], or cleared when null.
KitLoads withRack(KitLoads? kit, Equipment which, Rack? rack) =>
    which == Equipment.kettlebell
    ? KitLoads(db: kit?.db, kb: rack)
    : KitLoads(db: rack, kb: kit?.kb);

double _centi(double kg) => (kg * 100).roundToDouble() / 100;

/// A value read in [pounds] or kilograms, as kilograms to 0.01.
double kgOf(double shown, {required bool pounds}) =>
    _centi(pounds ? shown * kgPerPound : shown);

/// Plate sizes offered with one tap, in the unit they are sold in.
List<double> commonPlates({required bool pounds}) => pounds
    ? const <double>[1.25, 2.5, 5, 10, 15, 25, 35, 45]
    : const <double>[0.5, 1, 1.25, 1.5, 2, 2.5, 5, 7.5, 10, 15, 20];

/// What a handle can weigh, empty: kilograms by halves to 12, pounds by
/// halves to 30.
List<double> handleSteps({required bool pounds}) => <double>[
  for (int i = 0; i <= (pounds ? 60 : 24); i++) i / 2,
];

/// Weights that come whole, offered with one tap.
List<double> commonWeights(Equipment which, {required bool pounds}) =>
    switch ((which, pounds)) {
      (Equipment.kettlebell, false) => const <double>[
        4, 6, 8, 10, 12, 14, 16, 18, 20, 24, 28, 32, 36, 40, 48, //
      ],
      (Equipment.kettlebell, true) => const <double>[
        10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60, 70, 80, 90, //
      ],
      (_, false) => const <double>[
        1, 2, 2.5, 3, 4, 5, 6, 7, 7.5, 8, 9, 10, 12, 12.5, 14, 15, 16, //
        17.5, 18, 20, 22.5, 24, 25, 27.5, 30, 32.5, 35, 40, //
      ],
      (_, true) => const <double>[
        3, 5, 8, 10, 12, 15, 17.5, 20, 22.5, 25, 30, 35, 40, 45, 50, //
        52.5, 55, 60, 70, 80, 90, 100, //
      ],
    };

/// How a rack is made up, as the editor's chips offer it.
enum LoadsMode { adjustable, plates, fixed }

/// Common adjustable sets, one tap each, in the unit they are sold in.
List<({String name, DialRange range})> dialPresets({required bool pounds}) =>
    pounds
    ? const <({String name, DialRange range})>[
        (name: '5 to 25 lb in 2.5s', range: (from: 5, to: 25, by: 2.5)),
        (name: '5 to 50 lb in 5s', range: (from: 5, to: 50, by: 5)),
        (name: '10 to 90 lb in 5s', range: (from: 10, to: 90, by: 5)),
      ]
    : const <({String name, DialRange range})>[
        (name: '2 to 24 kg in 2s', range: (from: 2, to: 24, by: 2)),
        (name: '2.5 to 25 kg in 2.5s', range: (from: 2.5, to: 25, by: 2.5)),
        (name: '5 to 40 kg in 2.5s', range: (from: 5, to: 40, by: 2.5)),
      ];

/// Steps an adjustable implement's increment can take, in the person's
/// unit.
List<double> dialIncrements({required bool pounds}) => pounds
    ? const <double>[1, 2, 2.5, 3, 5, 10]
    : const <double>[0.5, 1, 1.25, 1.5, 2, 2.5, 3, 4, 5];

/// Lightest settings offered for an adjustable implement, in the person's
/// unit: halves to 50 kg or 100 lb.
List<double> dialStarts({required bool pounds}) => <double>[
  for (int i = 1; i <= (pounds ? 200 : 100); i++) i / 2,
];

/// [shown] (in one unit, any unit) with its top moved onto a setting: from
/// one step above its lightest to the most a list holds, and no heavier
/// than [maxShown].
DialRange snapRange(DialRange shown, {required double maxShown}) {
  final int from = (shown.from * 100).round();
  final int by = (shown.by * 100).round();
  if (by <= 0) return shown;
  final int most = ((maxShown * 100).round() - from) ~/ by;
  final int steps = (((shown.to * 100).round() - from) / by).round().clamp(
    1,
    (maxListWeights - 1).clamp(1, most < 1 ? 1 : most),
  );
  return (from: shown.from, to: (from + steps * by) / 100, by: shown.by);
}

/// Every setting of [shown], in the same unit: its lightest, then one step
/// at a time to its heaviest, at most [maxListWeights].
List<double> rangeSettings(DialRange shown) {
  final int from = (shown.from * 100).round();
  final int to = (shown.to * 100).round();
  final int by = (shown.by * 100).round();
  if (by <= 0 || from <= 0) return const <double>[];
  return <double>[
    for (int c = from, i = 0; c <= to && i < maxListWeights; c += by, i++)
      c / 100,
  ];
}

/// [range] (kilograms) in the person's unit.
DialRange shownRange(DialRange range, {required bool pounds}) => (
  from: shownLoad(range.from, pounds: pounds, fine: true),
  to: shownLoad(range.to, pounds: pounds, fine: true),
  by: shownLoad(range.by, pounds: pounds, fine: true),
);

/// What the editor holds while the person works: both ways of loading at
/// once, so switching between them loses nothing until Save.
class LoadsDraft {
  const LoadsDraft({
    required this.plates,
    required this.handles,
    required this.handleKg,
    required this.plateRows,
    required this.weights,
    required this.count,
    this.dial = false,
    this.range = const (from: 2, to: 24, by: 2),
    this.rangeWeights = const <double>[],
  });

  /// Plates on handles; otherwise fixed weights.
  final bool plates;
  final int handles;
  final double handleKg;

  /// Ascending by weight; a row may stand at 0 until saved.
  final List<Plates> plateRows;

  /// Fixed weights, in kilograms, ascending.
  final List<double> weights;

  /// How many of each fixed weight or adjustable implement: 1 or 2.
  final int count;

  /// Not on plates: an adjustable implement's [range] rather than fixed
  /// [weights].
  final bool dial;

  /// The adjustable range, in kilograms.
  final DialRange range;

  /// The range's settings, in kilograms, worked out in the unit it was
  /// entered in.
  final List<double> rangeWeights;

  LoadsMode get mode => plates
      ? LoadsMode.plates
      : dial
      ? LoadsMode.adjustable
      : LoadsMode.fixed;

  LoadsDraft withMode(LoadsMode mode) => copyWith(
    plates: mode == LoadsMode.plates,
    dial: mode == LoadsMode.adjustable,
  );

  /// The adjustable range set to [shown], in the person's unit, its top
  /// moved onto a setting.
  LoadsDraft withRange(DialRange shown, {required bool pounds}) {
    final DialRange snapped = snapRange(
      shown,
      maxShown: shownLoad(maxRackKg, pounds: pounds, fine: true),
    );
    return copyWith(
      plates: false,
      dial: true,
      range: (
        from: kgOf(snapped.from, pounds: pounds),
        to: kgOf(snapped.to, pounds: pounds),
        by: kgOf(snapped.by, pounds: pounds),
      ),
      rangeWeights: <double>[
        for (final double w in rangeSettings(snapped)) kgOf(w, pounds: pounds),
      ],
    );
  }

  /// The draft a rack reopens as, or a starting point for [which] in the
  /// person's unit.
  factory LoadsDraft.of(Rack? rack, Equipment which, {required bool pounds}) {
    final LoadsDraft blank = LoadsDraft(
      plates: which == Equipment.dumbbells,
      handles: 2,
      handleKg: kgOf(pounds ? 5 : 2, pounds: pounds),
      plateRows: <Plates>[
        for (final double p
            in pounds
                ? const <double>[2.5, 5, 10]
                : const <double>[1.25, 2.5, 5])
          (kg: kgOf(p, pounds: pounds), count: 0),
      ],
      weights: const <double>[],
      count: which == Equipment.dumbbells ? 2 : 1,
    );
    final LoadsDraft fresh = blank
        .withRange(dialPresets(pounds: pounds).first.range, pounds: pounds)
        .copyWith(plates: blank.plates, dial: false);
    return switch (rack) {
      PlateRack(:final int handles, :final double handleKg) => fresh.copyWith(
        plates: true,
        handles: handles,
        handleKg: handleKg,
        plateRows: <Plates>[...rack.plates]
          ..sort((Plates a, Plates b) => a.kg.compareTo(b.kg)),
      ),
      ListRack(:final int count, range: final DialRange range) =>
        fresh.copyWith(
          plates: false,
          dial: true,
          range: range,
          rangeWeights: <double>[...rack.weights]..sort(),
          count: count,
        ),
      ListRack(:final int count) => fresh.copyWith(
        plates: false,
        weights: <double>[...rack.weights]..sort(),
        count: count,
      ),
      null => fresh,
    };
  }

  LoadsDraft copyWith({
    bool? plates,
    int? handles,
    double? handleKg,
    List<Plates>? plateRows,
    List<double>? weights,
    int? count,
    bool? dial,
    DialRange? range,
    List<double>? rangeWeights,
  }) => LoadsDraft(
    plates: plates ?? this.plates,
    handles: handles ?? this.handles,
    handleKg: handleKg ?? this.handleKg,
    plateRows: plateRows ?? this.plateRows,
    weights: weights ?? this.weights,
    count: count ?? this.count,
    dial: dial ?? this.dial,
    range: range ?? this.range,
    rangeWeights: rangeWeights ?? this.rangeWeights,
  );

  /// [plateRows] with [kg]'s count set to [count].
  LoadsDraft withPlateCount(double kg, int count) => copyWith(
    plateRows: <Plates>[
      for (final Plates p in plateRows)
        _centi(p.kg) == _centi(kg) ? (kg: p.kg, count: count) : p,
    ],
  );

  /// A new plate size at [count]; nothing when the size is there already
  /// or [maxPlateSizes] are.
  LoadsDraft withPlateSize(double kg, {int count = 2}) {
    if (!canAddPlateSize ||
        plateRows.any((Plates p) => _centi(p.kg) == _centi(kg))) {
      return this;
    }
    return copyWith(
      plateRows: <Plates>[...plateRows, (kg: _centi(kg), count: count)]
        ..sort((Plates a, Plates b) => a.kg.compareTo(b.kg)),
    );
  }

  bool get canAddPlateSize => plateRows.length < maxPlateSizes;

  bool hasWeight(double kg) =>
      weights.any((double w) => _centi(w) == _centi(kg));

  /// [kg] added to the fixed weights, or taken away when there.
  LoadsDraft toggledWeight(double kg) => hasWeight(kg)
      ? copyWith(
          weights: <double>[
            for (final double w in weights)
              if (_centi(w) != _centi(kg)) w,
          ],
        )
      : weights.length >= maxListWeights
      ? this
      : copyWith(weights: <double>[...weights, _centi(kg)]..sort());

  /// The draft as it would be saved: plate rows at 0 left out, since a
  /// stored row of none makes the whole rack unreadable. Null when it makes
  /// no load, so the kit goes back to any load rather than to none.
  Rack? get rack {
    final Rack candidate = shownRack;
    if (rackLoads(candidate).isEmpty) return null;
    // Only what reads back whole is saved.
    return Rack.fromJson(candidate.toJson());
  }

  /// The draft's rack even when it makes nothing, for showing.
  Rack get shownRack => plates
      ? PlateRack(
          handleKg: _centi(handleKg),
          handles: handles,
          plates: <Plates>[
            for (final Plates p in plateRows)
              if (p.count > 0) (kg: _centi(p.kg), count: p.count),
          ],
        )
      : dial
      ? ListRack(weights: rangeWeights, count: count, range: range)
      : ListRack(weights: weights, count: count);
}

// rackLoads counts in hundredths up to 200; in units of 2.5 lb a quarter
// pound is exact and 200 units pass the heaviest rack, 441 lb.
const double _lbUnit = 2.5;

Rack _inPounds(Rack rack) {
  double units(double kg) => shownLoad(kg, pounds: true, fine: true) / _lbUnit;
  return switch (rack) {
    PlateRack(:final int handles, :final double handleKg) => PlateRack(
      handles: handles,
      handleKg: units(handleKg),
      plates: <Plates>[
        for (final Plates p in rack.plates) (kg: units(p.kg), count: p.count),
      ],
    ),
    ListRack(:final int count, :final List<double> weights) => ListRack(
      count: count,
      weights: <double>[for (final double w in weights) units(w)],
    ),
  };
}

/// What "Loads you can make" says about a draft.
class LoadsView {
  const LoadsView({
    required this.one,
    required this.pair,
    required this.oneNote,
    required this.pairNote,
    required this.topPlates,
  });

  /// Every load of one alone, ascending, in the person's unit.
  final List<double> one;

  /// Every load of a pair, each hand, in the person's unit; null where a
  /// pair means nothing (kettlebells: no exercise takes two).
  final List<double>? pair;
  final String oneNote;
  final String? pairNote;

  /// The plates on each end at the headline load, heaviest first, in
  /// kilograms; empty for fixed weights.
  final List<double> topPlates;

  /// The load the card leads with: a pair's heaviest where there is one,
  /// else one alone's.
  double? get top => (pair?.isNotEmpty ?? false)
      ? pair!.last
      : one.isEmpty
      ? null
      : one.last;
}

String _join(List<String> words) => switch (words.length) {
  0 => '',
  1 => words.first,
  _ => '${words.sublist(0, words.length - 1).join(', ')} and ${words.last}',
};

String _capital(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// The card for [draft] of [which], in the person's unit.
LoadsView loadsView(LoadsDraft draft, Equipment which, {required bool pounds}) {
  final Rack rack = draft.shownRack;
  // In pounds the loads are worked out over the plates as sold (2.5 lb, not
  // the 1.13 kg stored), so 0.01 kg rounding never shows as 95.25 lb.
  List<double> loads(int together) => pounds
      ? <double>[
          for (final double units in rackLoads(
            _inPounds(rack),
            together: together,
          ))
            if (units * _lbUnit <=
                shownLoad(maxRackKg, pounds: true, fine: true))
              units * _lbUnit,
        ]
      : rackLoads(rack, together: together);
  final List<double> one = loads(1);
  final bool dumbbells = which == Equipment.dumbbells;
  final List<double> pair = dumbbells ? loads(2) : const <double>[];
  String w(double kg) => loadWords(kg, pounds: pounds, fine: true);
  final String unit = loadUnit(pounds: pounds);
  final double? heaviest = rackLoads(rack).lastOrNull;
  final bool capped = heaviest != null && heaviest >= maxRackKg - 0.005;

  if (rack is ListRack) {
    return LoadsView(
      one: one,
      pair: dumbbells ? pair : null,
      oneNote: one.isEmpty
          ? 'Pick the weights you have.'
          : dumbbells
          ? 'For exercises with one dumbbell.'
          : 'For swings, goblet squats and carries.',
      pairNote: !dumbbells || one.isEmpty
          ? null
          : draft.count < 2
          ? '${draft.dial ? 'With only one' : 'With one of each'} there is '
                'no pair, so exercises with a dumbbell in each hand get no '
                'load set.'
          : 'For anything that takes one in each hand.',
      topPlates: const <double>[],
    );
  }

  final List<Plates> rows = (rack as PlateRack).plates;
  // The plates on each end at a load using every pair there is.
  List<double> endAt(int together) => <double>[
    for (final Plates p in rows.reversed)
      for (int i = 0; i < p.count ~/ (2 * together); i++) p.kg,
  ];

  // Plates a pair cannot use but one handle can: fewer than four of a
  // size, or two over a multiple of four.
  final List<String> pairless = <String>[
    for (final Plates p in rows)
      if (p.count % 4 >= 2)
        p.count < 4 ? 'the ${w(p.kg)} plates' : 'two of the ${w(p.kg)} plates',
  ];
  final List<String> odd = <String>[
    for (final Plates p in rows)
      if (p.count.isOdd) w(p.kg),
  ];

  final String? pairNote;
  if (!dumbbells) {
    pairNote = null;
  } else if (draft.handles < 2) {
    pairNote = 'A pair needs two handles.';
  } else if (pair.isEmpty) {
    pairNote = 'Add plates to make a pair.';
  } else if (rows.isEmpty) {
    pairNote = 'The handles alone, until plates are added.';
  } else if (pairless.isNotEmpty && pair.last < (one.isEmpty ? 0 : one.last)) {
    pairNote =
        '${_capital(_join(pairless))} need both ends of one handle, so a '
        'pair stops at ${weightNumber(pair.last)} $unit.';
  } else {
    pairNote = 'Every plate shared between the two handles.';
  }

  final String oneNote;
  if (one.isEmpty) {
    oneNote = 'Add a handle weight or plates.';
  } else if (capped) {
    oneNote = 'Loads stop at ${w(maxRackKg)}.';
  } else if (odd.length == 1) {
    oneNote =
        'One ${odd.first} plate has nothing to match it on the other end, '
        'so it stays off.';
  } else if (odd.isNotEmpty) {
    oneNote =
        'The odd ${_join(odd)} plates have nothing to match them on the '
        'other end, so they stay off.';
  } else if (rows.isEmpty) {
    oneNote = 'The handle alone, until plates are added.';
  } else {
    oneNote = 'Every plate on one handle.';
  }

  final bool pairLeads = pair.isNotEmpty;
  return LoadsView(
    one: one,
    pair: dumbbells ? pair : null,
    oneNote: oneNote,
    pairNote: pairNote,
    topPlates: capped && !pairLeads
        ? const <double>[]
        : endAt(pairLeads ? 2 : 1),
  );
}

/// One line about a saved rack, for the kit row: "A pair to 10.5 kg, one to
/// 29 kg"; null when there is none.
String? rackSummary(Rack? rack, Equipment which, {required bool pounds}) {
  if (rack == null) return null;
  final LoadsView view = loadsView(
    LoadsDraft.of(rack, which, pounds: pounds),
    which,
    pounds: pounds,
  );
  final List<double> one = view.one;
  if (one.isEmpty) return null;
  final String unit = loadUnit(pounds: pounds);
  String w(double shown) => '${weightNumber(shown)} $unit';
  final String range = one.length == 1
      ? w(one.first)
      : '${w(one.first)} to ${w(one.last)}';
  if (rack case ListRack(range: final DialRange r)) {
    final DialRange shown = shownRange(r, pounds: pounds);
    final String set = one.length == 1
        ? range
        : '${weightNumber(one.first)} to ${w(one.last)} in '
              '${weightNumber(shown.by)}s';
    return which == Equipment.dumbbells && rack.count == 2
        ? 'A pair, $set'
        : set;
  }
  if (rack is ListRack) {
    final String list = one.length <= 4
        ? '${_join(<String>[for (final double v in one) weightNumber(v)])} $unit'
        : range;
    return which == Equipment.dumbbells && rack.count == 2
        ? 'Pairs: $list'
        : list;
  }
  final List<double> pair = view.pair ?? const <double>[];
  return pair.isEmpty
      ? 'On a handle: $range'
      : 'A pair to ${w(pair.last)}, one to ${w(one.last)}';
}
