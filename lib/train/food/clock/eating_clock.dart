// When the person eats, from the food log's times: each day's first and last
// meal, the usual window, how far the first meal moves, and the weekend
// shift, each with what the data can say about it. Pure.

import 'dart:math' as math;

import 'package:tracker/data/day.dart';
import 'package:tracker/train/food/meal.dart';

const int minutesInDay = 24 * 60;

/// Meals before this minute past midnight belong to the day before.
const int dayStartsAt = 4 * 60;

/// The fewest meals that give a day a window.
const int mealsForWindow = 2;

/// The counted days each "usual" figure, and the period it is compared
/// with, is taken over.
const int usualDays = 28;

/// The fewest counted days the page draws figures from.
const int clockMinDays = 10;

const int minWeekendDays = 6;
const int minWeekdays = 15;

const int _resamples = 1000;

/// The interval is the middle 90% of the resampled differences.
const double _tail = 0.05;

const int _seed = 34;

/// Minutes past [day]'s midnight, from [dayStartsAt] up to the next day's.
typedef ClockMeal = ({LoggedMeal meal, int minute});

/// [m] wrapped into (-720, 720].
double wrapMinutes(double m) {
  final double r = m % minutesInDay;
  return r > minutesInDay / 2 ? r - minutesInDay : r;
}

double _angle(double minute) => minute / minutesInDay * 2 * math.pi;

({double sin, double cos}) _resultant(Iterable<double> minutes) {
  double s = 0, c = 0;
  int n = 0;
  for (final double m in minutes) {
    s += math.sin(_angle(m));
    c += math.cos(_angle(m));
    n++;
  }
  return (sin: s / n, cos: c / n);
}

/// The circular mean of times of day, in [0, 1440); null when they cancel
/// out.
double? circularMean(Iterable<double> minutes) {
  final ({double sin, double cos}) r = _resultant(minutes);
  if (math.sqrt(r.sin * r.sin + r.cos * r.cos) < 1e-9) return null;
  final double a = math.atan2(r.sin, r.cos);
  return (a / (2 * math.pi) * minutesInDay) % minutesInDay;
}

/// The circular standard deviation of times of day, in minutes.
double circularSd(Iterable<double> minutes) {
  final ({double sin, double cos}) r = _resultant(minutes);
  final double length = math
      .sqrt(r.sin * r.sin + r.cos * r.cos)
      .clamp(1e-12, 1.0);
  return math.sqrt(-2 * math.log(length)) / (2 * math.pi) * minutesInDay;
}

double _median(List<double> xs) {
  final List<double> s = <double>[...xs]..sort();
  final int n = s.length;
  return n.isOdd ? s[n ~/ 2] : (s[n ~/ 2 - 1] + s[n ~/ 2]) / 2;
}

/// The median of times of day measured round their circular mean, in
/// [0, 1440).
double circularMedian(List<double> minutes) {
  final double centre = circularMean(minutes) ?? minutes.first;
  return (centre +
          _median(<double>[
            for (final double m in minutes) wrapMinutes(m - centre),
          ])) %
      minutesInDay;
}

/// Where [meal] falls: its eating day, and minutes past that day's
/// midnight. A meal before [dayStartsAt] belongs to the day before.
({DateTime day, int minute}) mealClock(MealEntry meal) {
  final String? time = meal.time;
  final DateTime local = meal.at.toLocal();
  final DateTime day = time == null ? startOfDay(local) : startOfDay(meal.day);
  final int minute = time == null
      ? local.hour * 60 + local.minute
      : int.parse(time.substring(0, 2)) * 60 + int.parse(time.substring(3));
  return minute < dayStartsAt
      ? (day: addDays(day, -1), minute: minute + minutesInDay)
      : (day: day, minute: minute);
}

bool isWeekend(DateTime day) =>
    day.weekday == DateTime.saturday || day.weekday == DateTime.sunday;

class ClockDay {
  const ClockDay(this.day, this.meals);

  final DateTime day;

  /// By time.
  final List<ClockMeal> meals;

  bool get counted => meals.length >= mealsForWindow;
  bool get weekend => isWeekend(day);
  int get first => meals.first.minute;
  int get last => meals.last.minute;
  int get window => last - first;
  double get middle => (first + last) / 2;
}

/// A difference and the middle 90% of its resamples.
typedef Spread = ({double value, double low, double high});

extension SpreadWords on Spread {
  /// The interval leaves zero out.
  bool get clear => low > 0 || high < 0;
}

/// The usual times over some counted days, in minutes past midnight.
typedef Usual = ({double first, double last, double window, double moves});

/// Usual figures now against the [usualDays] counted days before; each
/// change is null when there are not that many before.
class ClockChanges {
  const ClockChanges({this.first, this.last, this.window, this.moves});

  final Spread? first;
  final Spread? last;
  final Spread? window;
  final Spread? moves;
}

class EatingClock {
  const EatingClock({
    required this.days,
    required this.usual,
    required this.changes,
    required this.weekend,
    required this.weekendDays,
    required this.weekdays,
  });

  /// Every day from the first logged one to [today], newest first.
  final List<ClockDay> days;

  /// Over the latest [usualDays] counted days; null under [clockMinDays].
  final Usual? usual;
  final ClockChanges changes;

  /// Weekend middles less weekday ones; null under [minWeekendDays] or
  /// [minWeekdays].
  final Spread? weekend;
  final int weekendDays;
  final int weekdays;

  int get countedDays => days.where((ClockDay d) => d.counted).length;

  /// Today is left out: its window has not closed.
  static EatingClock of(Iterable<LoggedMeal> log, DateTime today) {
    final Map<DateTime, List<ClockMeal>> byDay = <DateTime, List<ClockMeal>>{};
    for (final LoggedMeal m in log) {
      if (m.entry.settled) continue;
      final ({DateTime day, int minute}) c = mealClock(m.entry);
      if (c.day.isAfter(today)) continue;
      (byDay[c.day] ??= <ClockMeal>[]).add((meal: m, minute: c.minute));
    }
    final List<ClockDay> days = <ClockDay>[];
    if (byDay.isNotEmpty) {
      final DateTime earliest = byDay.keys.reduce(
        (DateTime a, DateTime b) => a.isBefore(b) ? a : b,
      );
      for (int ago = 0; ago <= daysBetween(earliest, today); ago++) {
        final DateTime day = addDays(today, -ago);
        days.add(
          ClockDay(
            day,
            <ClockMeal>[
              ...?byDay[day],
            ]..sort((ClockMeal a, ClockMeal b) => a.minute.compareTo(b.minute)),
          ),
        );
      }
    }
    final List<ClockDay> counted = <ClockDay>[
      for (final ClockDay d in days)
        if (d.counted && d.day != today) d,
    ];
    final List<ClockDay> now = counted.take(usualDays).toList();
    final List<ClockDay> before = counted
        .skip(usualDays)
        .take(usualDays)
        .toList();
    final List<ClockDay> ends = <ClockDay>[
      for (final ClockDay d in counted)
        if (d.weekend) d,
    ];
    final List<ClockDay> weekdays = <ClockDay>[
      for (final ClockDay d in counted)
        if (!d.weekend) d,
    ];
    final math.Random random = math.Random(_seed);
    final bool enough = counted.length >= clockMinDays;
    final bool compare = enough && before.length >= usualDays;
    Spread? change(double Function(List<ClockDay>) f, {bool circular = true}) =>
        compare ? _compare(now, before, f, random, circular: circular) : null;
    return EatingClock(
      days: days,
      usual: enough ? _usual(now) : null,
      changes: ClockChanges(
        first: change(_first),
        last: change(_last),
        window: change(_window, circular: false),
        moves: change(_moves, circular: false),
      ),
      weekend:
          enough &&
              ends.length >= minWeekendDays &&
              weekdays.length >= minWeekdays
          ? _compare(ends, weekdays, _middle, random, circular: true)
          : null,
      weekendDays: ends.length,
      weekdays: weekdays.length,
    );
  }
}

double _first(List<ClockDay> days) =>
    circularMedian(<double>[for (final ClockDay d in days) d.first * 1.0]);

double _last(List<ClockDay> days) =>
    circularMedian(<double>[for (final ClockDay d in days) d.last * 1.0]);

double _window(List<ClockDay> days) =>
    _median(<double>[for (final ClockDay d in days) d.window * 1.0]);

double _moves(List<ClockDay> days) =>
    circularSd(<double>[for (final ClockDay d in days) d.first * 1.0]);

double _middle(List<ClockDay> days) =>
    circularMean(<double>[for (final ClockDay d in days) d.middle]) ?? 0;

Usual _usual(List<ClockDay> days) => (
  first: _first(days),
  last: _last(days),
  window: _window(days),
  moves: _moves(days),
);

/// [f] of [a] less [f] of [b], with the middle 90% of the same difference
/// over days resampled within each group.
Spread _compare(
  List<ClockDay> a,
  List<ClockDay> b,
  double Function(List<ClockDay>) f,
  math.Random random, {
  required bool circular,
}) {
  double diff(List<ClockDay> x, List<ClockDay> y) {
    final double d = f(x) - f(y);
    return circular ? wrapMinutes(d) : d;
  }

  List<ClockDay> resample(List<ClockDay> days) => <ClockDay>[
    for (int i = 0; i < days.length; i++) days[random.nextInt(days.length)],
  ];

  final double value = diff(a, b);
  final List<double> draws = <double>[
    for (int i = 0; i < _resamples; i++)
      // Resampled differences stay near the observed one, so they are
      // unwrapped round it rather than round zero.
      value +
          (circular
              ? wrapMinutes(diff(resample(a), resample(b)) - value)
              : diff(resample(a), resample(b)) - value),
  ]..sort();
  return (
    value: value,
    low: draws[(_tail * _resamples).floor()],
    high: draws[((1 - _tail) * _resamples).ceil() - 1],
  );
}
