import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/training.dart';
import 'package:tracker/train/kitchen/supermarket.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/settings_edits.dart';
import 'package:tracker/train/train_setup.dart' show TrainSettings;

// Each settings edit changes its own stored fields and nothing else, and the
// result reads back as it was written.

const PlateRack _rack = PlateRack(
  handleKg: 2,
  plates: <Plates>[(kg: 1.25, count: 4), (kg: 2.5, count: 4)],
);
const ListRack _bells = ListRack(weights: <double>[8, 12, 16], count: 1);

final TrainingProfile _base = TrainingProfile(
  weekSetAt: DateTime.utc(2026, 12, 1, 9, 30),
  startedOn: DateTime(2026, 12, 7),
  birthYear: 1990,
  startWeek: 5,
  restingHr: 58,
  bodyKg: 72.5,
  trainAtMinute: 7 * 60 + 15,
  weekdays: const <int>{2, 4, 6},
  equipment: const <Equipment>{Equipment.dumbbells, Equipment.kettlebell},
  cardio: CardioActivity.cycling,
  notify: false,
  coachHealthSeen: 1,
  kit: const KitLoads(db: _rack, kb: _bells),
);

Map<String, Object?> _content(TrainingProfile p) =>
    jsonDecode(jsonEncode(trainingProfileContent(p))) as Map<String, Object?>;

Set<String> _changed(ProfileEdit edit, {TrainingProfile? from}) {
  final Map<String, Object?> before = _content(from ?? _base);
  final TrainingProfile after = edit(from ?? _base);
  final Map<String, Object?> written = _content(after);
  // What was written reads back the same.
  expect(_content(readTrainingProfile(written)!), written);
  return <String>{
    for (final String k in <String>{...before.keys, ...written.keys})
      if (jsonEncode(before[k]) != jsonEncode(written[k])) k,
  };
}

void main() {
  test('each schedule, kit and unit edit changes only its own field', () {
    expect(_changed(withWeekdays(<int>{1, 3})), <String>{weekdaysField});
    expect(_changed(withTrainAt(18 * 60)), <String>{trainAtMinuteField});
    expect(_changed(withNotify(true)), <String>{notifyField});
    expect(_changed(withCardio(CardioActivity.rowing)), <String>{cardioField});
    expect(_changed(withPounds(true)), <String>{liftsInPoundsField});
    expect(_changed(withKit(Equipment.band, true)), <String>{equipmentField});
  });

  test('the supermarket is set, read back and cleared alone', () {
    expect(_changed(withSupermarket(Supermarket.ocado)), <String>{
      supermarketField,
    });
    final TrainingProfile set = withSupermarket(Supermarket.ocado)(_base);
    expect(readTrainingProfile(_content(set))!.supermarket, Supermarket.ocado);
    expect(_changed(withSupermarket(null), from: set), <String>{
      supermarketField,
    });
    expect(
      readTrainingProfile(<String, Object?>{
        ..._content(_base),
        supermarketField: 'corner shop',
      })!.supermarket,
      isNull,
    );
  });

  test('taking a kit away keeps its loads for when it comes back', () {
    final TrainingProfile without = withKit(Equipment.dumbbells, false)(_base);
    expect(without.equipment, <Equipment>{Equipment.kettlebell});
    expect(without.kit?.db, _base.kit?.db);
    expect(_changed(withKit(Equipment.dumbbells, false)), <String>{
      equipmentField,
    });
  });

  test('loads: a rack replaces that kit’s alone; clearing returns it to any '
      'load', () {
    const PlateRack other = PlateRack(
      handleKg: 2.5,
      plates: <Plates>[(kg: 5, count: 2)],
    );
    expect(_changed(withLoads(Equipment.dumbbells, other)), <String>{kitField});
    expect(withLoads(Equipment.dumbbells, other)(_base).kit?.kb, _bells);

    final TrainingProfile cleared = withLoads(Equipment.dumbbells, null)(_base);
    expect(cleared.kit?.db, isNull);
    expect(cleared.kit?.kb, _bells);
    expect(cleared.equipment, _base.equipment);

    final TrainingProfile none = withLoads(Equipment.kettlebell, null)(cleared);
    expect(_content(none).containsKey(kitField), isFalse);
    expect(readTrainingProfile(_content(none))!.kit, isNull);
  });

  test('a rack saved for kit not yet had adds the kit', () {
    final TrainingProfile p = withLoads(Equipment.kettlebell, _bells)(
      _base.copyWith(equipment: <Equipment>{Equipment.dumbbells}),
    );
    expect(p.equipment, contains(Equipment.kettlebell));
  });

  test('about you changes the year and weight, and can clear the weight', () {
    expect(_changed(withAbout(1985, 80)), <String>{
      birthYearField,
      bodyKgField,
    });
    expect(_changed(withAbout(1990, null)), <String>{bodyKgField});
    expect(withAbout(1990, null)(_base).bodyKg, isNull);
  });

  test('sharing Health on records the words it was shared under', () {
    expect(_changed(withHealth(true)), <String>{
      coachSeesHealthField,
      coachHealthSeenField,
    });
    expect(withHealth(true)(_base).coachHealthSeen, coachHealthWords);
    expect(_changed(withHealth(false), from: withHealth(true)(_base)), <String>{
      coachSeesHealthField,
    });
  });

  test('first run saves the loads and the unit it was set up with', () {
    final TrainingProfile p = TrainSettings(
      birthYear: 1990,
      bodyKg: null,
      trainAtMinute: 18 * 60,
      weekdays: const <int>{1, 3, 5},
      equipment: const <Equipment>{Equipment.dumbbells},
      cardio: CardioActivity.walking,
      notify: true,
      startWeek: 3,
      kit: const KitLoads(db: _rack),
      liftsInPounds: true,
    ).first(DateTime(2026, 12, 9, 10));
    final TrainingProfile read = readTrainingProfile(_content(p))!;
    expect(read.kit?.db?.toJson(), _rack.toJson());
    expect(read.liftsInPounds, isTrue);
    expect(read.startWeek, 3);

    final TrainingProfile skipped = const TrainSettings(
      birthYear: 1990,
      bodyKg: null,
      trainAtMinute: 18 * 60,
      weekdays: <int>{1},
      equipment: <Equipment>{Equipment.dumbbells},
      cardio: CardioActivity.walking,
      notify: false,
      kit: KitLoads(),
    ).first(DateTime(2026, 12, 9, 10));
    expect(skipped.kit, isNull);
  });
}
