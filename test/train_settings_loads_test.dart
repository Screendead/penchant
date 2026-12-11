import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/loads_draft.dart';

// Two 2 kg handles sharing four 0.5, four 1.25 and four 2.5 kg plates and
// two 5 kg ones: the 5s fit one handle only.
LoadsDraft _mockRack() => const LoadsDraft(
  plates: true,
  handles: 2,
  handleKg: 2,
  plateRows: <Plates>[
    (kg: 0.5, count: 4),
    (kg: 1.25, count: 4),
    (kg: 2.5, count: 4),
    (kg: 5, count: 2),
  ],
  weights: <double>[],
  count: 2,
);

void main() {
  test('the card lists exactly what rackLoads makes and says why a pair '
      'stops short', () {
    final LoadsDraft draft = _mockRack();
    final LoadsView view = loadsView(draft, Equipment.dumbbells, pounds: false);
    expect(view.pair, <double>[2, 3, 4.5, 5.5, 7, 8, 9.5, 10.5]);
    expect(view.pair, rackLoads(draft.rack!, together: 2));
    expect(view.one, rackLoads(draft.rack!));
    expect(view.one.first, 2);
    expect(view.one.last, 29);
    expect(view.one, hasLength(33));
    expect(view.top, 10.5);
    expect(view.topPlates, <double>[2.5, 1.25, 0.5]);
    expect(
      view.pairNote,
      'The 5 kg plates need both ends of one handle, so a pair stops at '
      '10.5 kg.',
    );
    expect(view.oneNote, 'Every plate on one handle.');
  });

  test('a row at none is left out of what is saved, and an empty rack '
      'saves as cleared', () {
    final LoadsDraft draft = _mockRack().withPlateCount(5, 0);
    final PlateRack rack = draft.rack! as PlateRack;
    expect(rack.plates.map((Plates p) => p.kg), <double>[0.5, 1.25, 2.5]);
    expect(Rack.fromJson(rack.toJson()), isNotNull);
    expect(
      const LoadsDraft(
        plates: false,
        handles: 2,
        handleKg: 2,
        plateRows: <Plates>[],
        weights: <double>[],
        count: 2,
      ).rack,
      isNull,
    );
  });

  test('an odd plate is named and left off', () {
    final LoadsView view = loadsView(
      _mockRack().withPlateCount(2.5, 5),
      Equipment.dumbbells,
      pounds: false,
    );
    expect(
      view.oneNote,
      'One 2.5 kg plate has nothing to match it on the other end, so it '
      'stays off.',
    );
  });

  test('fixed weights: one of each makes no pair, and kettlebells have '
      'none', () {
    final LoadsDraft single = LoadsDraft.of(
      const ListRack(weights: <double>[8, 12, 16]),
      Equipment.dumbbells,
      pounds: false,
    );
    final LoadsView db = loadsView(single, Equipment.dumbbells, pounds: false);
    expect(db.one, <double>[8, 12, 16]);
    expect(db.pair, isEmpty);
    expect(db.pairNote, contains('no pair'));
    expect(loadsView(single, Equipment.kettlebell, pounds: false).pair, isNull);
    expect(
      loadsView(
        single.copyWith(count: 2),
        Equipment.dumbbells,
        pounds: false,
      ).pair,
      <double>[8, 12, 16],
    );
  });

  test('pounds are stored in kilograms and read back round', () {
    LoadsDraft draft = LoadsDraft.of(
      null,
      Equipment.dumbbells,
      pounds: true,
    ).copyWith(handles: 2);
    for (final Plates p in draft.plateRows) {
      draft = draft.withPlateCount(p.kg, 8);
    }
    draft = draft.withPlateSize(kgOf(1.25, pounds: true), count: 8);
    final LoadsView view = loadsView(draft, Equipment.dumbbells, pounds: true);
    // A 5 lb handle with 1.25, 2.5, 5 and 10 lb plates: every load a
    // multiple of 2.5 lb.
    for (final double lb in view.one) {
      expect(lb % 2.5, 0, reason: '$lb lb');
    }
    // What is stored makes the same loads, each within a quarter pound
    // (plates kept to 0.01 kg can split one load in two).
    final List<double> stored = <double>[
      for (final double kg in rackLoads(draft.rack!)) kg / kgPerPound,
    ];
    bool near(List<double> list, double lb) =>
        list.any((double x) => (x - lb).abs() <= 0.25);
    for (final double lb in stored) {
      expect(near(view.one, lb), isTrue, reason: '$lb lb');
    }
    for (final double lb in view.one) {
      expect(near(stored, lb), isTrue, reason: '$lb lb');
    }
    expect(view.one.last, 155);
    expect(kgOf(45, pounds: true), 20.41);
  });

  test('an adjustable range makes every setting, and reopens as a range', () {
    final LoadsDraft draft = LoadsDraft.of(
      null,
      Equipment.dumbbells,
      pounds: false,
    ).withRange((from: 3, to: 24, by: 1.5), pounds: false);
    final ListRack rack = draft.rack! as ListRack;
    expect(rackLoads(rack), <double>[for (int i = 0; i < 15; i++) 3 + 1.5 * i]);
    expect(rackLoads(rack, together: 2), rackLoads(rack));
    final ListRack read = Rack.fromJson(rack.toJson())! as ListRack;
    expect(read.range, (from: 3.0, to: 24.0, by: 1.5));
    final LoadsDraft reopened = LoadsDraft.of(
      read,
      Equipment.dumbbells,
      pounds: false,
    );
    expect(reopened.mode, LoadsMode.adjustable);
    expect(reopened.rack!.toJson(), rack.toJson());
    expect(
      rackSummary(read, Equipment.dumbbells, pounds: false),
      'A pair, 3 to 24 kg in 1.5s',
    );
  });

  test('a range steps in the unit it was entered in, and caps its top', () {
    final ListRack lb =
        LoadsDraft.of(
              null,
              Equipment.dumbbells,
              pounds: true,
            ).withRange((from: 5, to: 52, by: 2.5), pounds: true).rack!
            as ListRack;
    expect(
      <String>[
        for (final double kg in rackLoads(lb))
          loadNumber(kg, pounds: true, fine: true),
      ],
      <String>[for (int i = 0; i < 20; i++) weightNumber(5 + 2.5 * i)],
    );
    final ListRack wide =
        LoadsDraft.of(
              null,
              Equipment.dumbbells,
              pounds: false,
            ).withRange((from: 1, to: 100, by: 0.5), pounds: false).rack!
            as ListRack;
    expect(wide.weights.length, maxListWeights);
    expect(wide.weights.last, 20.5);
  });

  test('the kit row says what a saved rack makes', () {
    expect(
      rackSummary(_mockRack().rack, Equipment.dumbbells, pounds: false),
      'A pair to 10.5 kg, one to 29 kg',
    );
    expect(
      rackSummary(
        const ListRack(weights: <double>[8, 12, 16]),
        Equipment.kettlebell,
        pounds: false,
      ),
      '8, 12 and 16 kg',
    );
  });
}
