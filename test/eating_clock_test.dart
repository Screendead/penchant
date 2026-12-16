import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/train/food/clock/eating_clock.dart';
import 'package:tracker/train/food/meal.dart';

LoggedMeal _meal(DateTime day, String time) {
  final MealEntry e = MealEntry(
    day: day,
    time: time,
    text: 'Something',
    items: const <MealItem>[],
    at: day,
  );
  return LoggedMeal(e, id: '$day $time', createdAt: day);
}

void main() {
  test('23:30 and 00:30 average to midnight, an hour apart', () {
    final double mean = circularMean(<double>[23 * 60 + 30, 30])!;
    expect(wrapMinutes(mean), closeTo(0, 1e-6));
    expect(wrapMinutes(30 - (23 * 60 + 30)), 60);
  });

  test('a 01:00 snack belongs to the day before', () {
    final DateTime saturday = DateTime(2026, 12, 12);
    final ({DateTime day, int minute}) c = mealClock(
      _meal(saturday, '01:00').entry,
    );
    expect(c.day, DateTime(2026, 12, 11));
    expect(c.minute, 25 * 60);
  });

  test('the weekend shift is withheld under 6 weekend days', () {
    final DateTime today = DateTime(2026, 12, 16);
    List<LoggedMeal> days(bool Function(DateTime) keep, int span) =>
        <LoggedMeal>[
          for (int ago = 1; ago <= span; ago++)
            if (keep(addDays(today, -ago))) ...<LoggedMeal>[
              _meal(addDays(today, -ago), '08:00'),
              _meal(addDays(today, -ago), '19:00'),
            ],
        ];
    final List<LoggedMeal> weekdays = days((DateTime d) => !isWeekend(d), 30);
    final List<LoggedMeal> five = days(isWeekend, 15);
    final EatingClock short = EatingClock.of(<LoggedMeal>[
      ...weekdays,
      ...five,
    ], today);
    expect(short.weekendDays, 4);
    expect(short.weekend, isNull);
    final EatingClock enough = EatingClock.of(<LoggedMeal>[
      ...weekdays,
      ...days(isWeekend, 30),
    ], today);
    expect(enough.weekendDays, 8);
    expect(enough.weekend, isNotNull);
  });
}
