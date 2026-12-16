import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/body_load/body_load.dart';
import 'package:tracker/body_load/body_load_day.dart';
import 'package:tracker/data/habit_strength.dart';

import 'fakes.dart';

void main() {
  final DateTime t0 = DateTime(2026, 12, 15, 8);

  test('caffeine halves over one half-life once absorbed', () {
    for (final double h in <double>[3, 5, 7]) {
      final double at2 = caffeineLeft(100, 2, h);
      expect(caffeineLeft(100, 2 + h, h) / at2, closeTo(0.5, 0.01));
    }
    // One half-life after the peak region, about half the dose is left.
    expect(caffeineLeft(100, 0.75 + 5, 5), inInclusiveRange(44, 52));
  });

  test('alcohol clears at the stated rate as one pool', () {
    final LoadCurve curve = LoadCurve.of(
      LoadKind.alcohol,
      <Dose>[(at: t0, amount: 16), (at: t0, amount: 16)],
      t0,
      8 * 60,
    );
    // Absorbed after 40 minutes; then 8 g an hour leave, not 16.
    final double atOneHour = curve.at(t0.add(const Duration(hours: 1)));
    final double atTwoHours = curve.at(t0.add(const Duration(hours: 2)));
    expect(atOneHour - atTwoHours, closeTo(8, 0.01));
    expect(curve.fast[120] < curve.middle[120], isTrue);
    expect(curve.middle[120] < curve.slow[120], isTrue);
    // 32 g at 8 g an hour, the first 40 minutes partly absorbed: clear by
    // about four hours.
    final DateTime clear = curve.clearAfter(t0)!;
    expect(clear.difference(t0).inMinutes, inInclusiveRange(235, 245));
    // Minutes after a drink, the part not yet absorbed is still to clear.
    final DateTime soon = t0.add(const Duration(minutes: 5));
    expect(curve.shown(soon), closeTo(32 - 6 * 8 / 60, 0.01));
  });

  test('entries without a strength give no dose', () {
    final a = fakeActivity('coffee', 2, t0);
    expect(doseOf(const HabitStrength.caffeine(), a), isNull);
    expect(doseOf(const HabitStrength.caffeine(caffeineMg: 95), a), 190);
    expect(
      doseOf(
        const HabitStrength.alcohol(unit: StrengthUnit.ukUnit, servingMl: 175),
        a,
      ),
      isNull,
    );
  });

  test('an entry before midnight still counts after midnight', () {
    final DateTime late = DateTime(2026, 12, 14, 23);
    final DateTime midnight = DateTime(2026, 12, 15);
    for (final LoadKind kind in LoadKind.values) {
      final double amount = kind == LoadKind.caffeine ? 200 : 40;
      final LoadCurve curve = LoadCurve.of(
        kind,
        <Dose>[(at: late, amount: amount)],
        midnight,
        6 * 60,
      );
      expect(curve.at(midnight), greaterThan(0));
      expect(
        curve.shown(midnight.add(const Duration(hours: 1))),
        greaterThan(0),
      );
    }
  });

  test('no dose counts nothing', () {
    for (final LoadKind kind in LoadKind.values) {
      final LoadCurve curve = LoadCurve.of(kind, const <Dose>[], t0, 60);
      expect(curve.slow.every((double v) => v == 0), isTrue);
    }
  });
}
