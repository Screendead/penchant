// Suggested intake answers from Apple Health and the person's own log, read
// on the device. A suggestion is shown in the question's own answer form and
// becomes an answer only when the person accepts it; nothing here is kept.

import 'package:tracker/data/category.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/coach/outside.dart';

enum PrefillFrom { health, log }

class IntakeSuggestion {
  const IntakeSuggestion(this.answer, this.from, this.source);

  /// The answer as it would be given; its `at` means nothing until
  /// [answerAt] stamps it.
  final IntakeAnswer answer;
  final PrefillFrom from;

  /// Where it came from, in words shown under the answer.
  final String source;

  IntakeAnswer answerAt(DateTime at) => IntakeAnswer(
    at: at,
    text: answer.text,
    choices: answer.choices,
    number: answer.number,
    yes: answer.yes,
  );
}

/// One unarchived, readable habit's daily totals from the day it was made,
/// up to and including today (0 on a day with none).
class PrefillHabit {
  const PrefillHabit({
    required this.category,
    required this.unit,
    required this.days,
    this.unitLabel,
    this.name,
  });

  final ViceCategory category;
  final String? name;
  final Unit unit;
  final String? unitLabel;
  final Map<DateTime, double> days;
}

class PrefillData {
  const PrefillData({
    required this.today,
    this.health = const <HealthMetric, Map<DateTime, double>>{},
    this.workouts,
    this.habits = const <PrefillHabit>[],
  });

  /// Local midnight.
  final DateTime today;

  /// Each metric's values by local midnight, as [HealthSource.dailyValues]
  /// gives them: a missing day has no data.
  final Map<HealthMetric, Map<DateTime, double>> health;

  /// Workouts from the last [prefillWorkoutWeeks] weeks, or null when Health
  /// cannot say (no Health is not no workouts).
  final List<HealthWorkout>? workouts;
  final List<PrefillHabit> habits;
}

const int prefillWorkoutWeeks = 104;
const int prefillHealthDays = 30;
const int prefillWeightDays = 90;
const int prefillHeightYears = 10;

const String _health30 = 'From Apple Health, last 30 days';
const String _workNights = 'From Apple Health, work nights in the last 30 days';
const String _nights = 'From Apple Health, last 30 nights';
const String _workouts8 = 'From Apple Health workouts, last 8 weeks';
const String _workouts12 = 'From Apple Health workouts, last 12 weeks';
const String _workoutsAll = 'From Apple Health workouts, last 2 years';
const String _log = 'From your Penchant log, last 4 weeks';

/// Every question [data] answers cleanly, by id.
Map<String, IntakeSuggestion> intakeSuggestions(PrefillData data) {
  final Map<String, IntakeSuggestion> out = <String, IntakeSuggestion>{};
  void put(String id, IntakeAnswer? a, PrefillFrom from, String source) {
    final IntakeQuestion q = intakeQuestion(id)!;
    if (a != null && _fits(q, a)) out[id] = IntakeSuggestion(a, from, source);
  }

  void health(String id, IntakeAnswer? a, String source) =>
      put(id, a, PrefillFrom.health, source);
  void log(String id, IntakeAnswer? a) => put(id, a, PrefillFrom.log, _log);

  final DateTime today = data.today;
  final (num, DateTime)? weight = _latest(
    data.health[HealthMetric.bodyMass],
    addDays(today, 1 - prefillWeightDays),
    today,
  );
  if (weight != null) {
    health(
      'body.weight',
      _number(_round(weight.$1, 0.1)),
      _ago(weight.$2, today),
    );
  }
  final (num, DateTime)? height = _latest(
    data.health[HealthMetric.height],
    DateTime(today.year - prefillHeightYears, today.month, today.day),
    today,
  );
  if (height != null) {
    health('body.height', _number(height.$1.round()), 'From Apple Health');
  }

  final List<double> resting = _window(
    data.health[HealthMetric.restingHeartRate],
    today,
    includeToday: true,
  );
  if (resting.length >= 7) {
    health('health.restingHr', _number(_median(resting).round()), _health30);
  }

  // Today's steps are not in yet.
  final List<double> steps = _window(
    data.health[HealthMetric.stepCount],
    today,
    includeToday: false,
  );
  if (steps.length >= 7) {
    health(
      'activity.steps',
      _choice('activity.steps', _stepBucket(_mean(steps))),
      _health30,
    );
  }

  final Map<DateTime, double> asleep =
      data.health[HealthMetric.sleepAsleep] ?? const <DateTime, double>{};
  final List<double> workNights = <double>[
    for (final MapEntry<DateTime, double>(:key, :value) in asleep.entries)
      if (_inLast30(key, today) && _workNight(key) && value > 0) value,
  ];
  if (workNights.length >= 5) {
    health(
      'sleep.hours',
      _number(_round(_mean(workNights) / 60, 0.5)),
      _workNights,
    );
  }
  if (_sleepTimes(data, today) case final String t) {
    health('sleep.times', IntakeAnswer(at: _never, text: t), _nights);
  }

  if (data.workouts case final List<HealthWorkout> all) {
    final List<HealthWorkout> recent = _since(all, addDays(today, -56));
    if (recent.isNotEmpty) {
      health(
        'activity.now',
        IntakeAnswer(at: _never, text: _weekWords(recent)),
        _workouts8,
      );
    }
    if (_best(recent) case final String b) {
      health('activity.best', IntakeAnswer(at: _never, text: b), _workouts8);
    }
    if (_usualTime(_since(all, addDays(today, -84))) case final int i) {
      health('schedule.time', _choice('schedule.time', i), _workouts12);
    }
    if (_longestWeeks(all) >= 52) {
      health('history.longest', _choice('history.longest', 4), _workoutsAll);
    }
  }

  final List<double>? drinks = _habitDaily(
    data.habits,
    today,
    ViceCategory.alcohol,
    (PrefillHabit h) => h.unit == Unit.drink && h.unitLabel == null,
  );
  if (drinks != null) log('diet.alcohol', _number((_mean(drinks) * 7).round()));

  final List<double>? coffees = _habitDaily(
    data.habits,
    today,
    ViceCategory.caffeine,
    (PrefillHabit h) =>
        (h.unit == Unit.drink || h.unit == Unit.item) &&
        (h.unitLabel == null ||
            _caffeineWords.contains(h.unitLabel!.trim().toLowerCase())),
  );
  if (coffees != null) log('diet.caffeine', _number(_mean(coffees).round()));

  final List<double>? nicotine = _habitDaily(
    data.habits,
    today,
    ViceCategory.nicotine,
    _smoked,
  );
  if (nicotine != null) {
    final int used = nicotine.where((double v) => v > 0).length;
    if (used >= nicotine.length * 0.85) {
      log('habits.smoke', _choice('habits.smoke', 3));
    } else if (used > 0) {
      log('habits.smoke', _choice('habits.smoke', 2));
    }
  }
  return out;
}

// Smoking or vaping only: pouches, gum, lozenges and patches are nicotine
// without smoke, and a habit that says neither is left unsuggested.
bool _smoked(PrefillHabit h) {
  final String words = '${h.name ?? ''} ${h.unitLabel ?? ''}'.toLowerCase();
  if (RegExp('pouch|snus|gum|lozenge|patch|spray').hasMatch(words)) {
    return false;
  }
  return h.unit == Unit.puff ||
      RegExp('cig|vape|vaping|smok|puff|roll|joint|pipe').hasMatch(words);
}

/// Whether [data] differs from the answer [given] enough to offer it on the
/// answers page. Free text and preferences never do.
bool prefillDisagrees(IntakeQuestion q, IntakeAnswer given, IntakeAnswer data) {
  if (given.skipped) return false;
  final num? a = given.number;
  final num? d = data.number;
  switch (q.id) {
    case 'body.weight' || 'body.height':
      return a != null && d != null && (a - d).abs() > 2;
    case 'health.restingHr':
      return a != null && d != null && (a - d).abs() > 5;
    case 'sleep.hours' || 'diet.caffeine':
      return a != null && d != null && (a - d).abs() >= 1;
    case 'diet.alcohol':
      if (a == null || d == null) return false;
      final num gap = (a - d).abs();
      return gap > 3 && gap > a * 0.3;
    case 'activity.steps' || 'habits.smoke' || 'history.longest':
      final String? g = given.choices?.firstOrNull;
      final String? x = data.choices?.firstOrNull;
      return g != null && x != null && g != x;
  }
  return false;
}

final DateTime _never = DateTime.fromMillisecondsSinceEpoch(0);

const Set<String> _caffeineWords = <String>{
  'cup',
  'cups',
  'coffee',
  'coffees',
  'tea',
  'teas',
  'can',
  'cans',
  'drink',
  'drinks',
};

bool _fits(IntakeQuestion q, IntakeAnswer a) => switch (q.kind) {
  IntakeKind.number || IntakeKind.scale =>
    a.number != null && a.number! >= q.low! && a.number! <= q.high!,
  IntakeKind.choice =>
    a.choices?.length == 1 && q.choices.contains(a.choices!.single),
  IntakeKind.multi => a.choices != null && a.choices!.every(q.choices.contains),
  IntakeKind.text =>
    a.text != null &&
        a.text!.isNotEmpty &&
        a.text!.length <= IntakeQuestion.maxText,
  IntakeKind.yesNo => a.yes != null,
};

IntakeAnswer _number(num n) => IntakeAnswer(at: _never, number: n);

IntakeAnswer _choice(String id, int i) =>
    IntakeAnswer(at: _never, choices: <String>[intakeQuestion(id)!.choices[i]]);

num _round(num v, double step) {
  final double r = (v / step).round() * step;
  final num whole = r.round();
  return (r - whole).abs() < 1e-9 ? whole : double.parse(r.toStringAsFixed(1));
}

double _mean(List<double> v) =>
    v.reduce((double a, double b) => a + b) / v.length;

double _median(List<double> v) {
  final List<double> s = <double>[...v]..sort();
  final int m = s.length ~/ 2;
  return s.length.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
}

bool _inLast30(DateTime day, DateTime today) =>
    !day.isAfter(today) && day.isAfter(addDays(today, -prefillHealthDays));

List<double> _window(
  Map<DateTime, double>? values,
  DateTime today, {
  required bool includeToday,
}) => <double>[
  for (final MapEntry<DateTime, double>(:key, :value)
      in (values ?? const <DateTime, double>{}).entries)
    if (_inLast30(key, today) &&
        (includeToday || key != today) &&
        value.isFinite &&
        value > 0)
      value,
];

(num, DateTime)? _latest(
  Map<DateTime, double>? values,
  DateTime from,
  DateTime today,
) {
  (num, DateTime)? best;
  for (final MapEntry<DateTime, double>(:key, :value)
      in (values ?? const <DateTime, double>{}).entries) {
    if (key.isBefore(from) || key.isAfter(today) || !value.isFinite) continue;
    if (value <= 0) continue;
    if (best == null || key.isAfter(best.$2)) best = (value, key);
  }
  return best;
}

String _ago(DateTime day, DateTime today) {
  // A day across a clock change is 23 or 25 hours.
  return switch ((today.difference(day).inHours / 24).round()) {
    0 => 'From Apple Health, today',
    1 => 'From Apple Health, yesterday',
    final int n => 'From Apple Health, $n days ago',
  };
}

int _stepBucket(double mean) => mean < 3000
    ? 0
    : mean < 6000
    ? 1
    : mean <= 10000
    ? 2
    : 3;

// The night ending on [day] comes before a working day.
bool _workNight(DateTime day) => day.weekday <= DateTime.friday;

String? _sleepTimes(PrefillData data, DateTime today) {
  final Map<DateTime, double> onset =
      data.health[HealthMetric.sleepOnset] ?? const <DateTime, double>{};
  final Map<DateTime, double> end =
      data.health[HealthMetric.sleepEnd] ?? const <DateTime, double>{};
  String? part(bool work, int least) {
    final List<double> on = <double>[];
    final List<double> off = <double>[];
    for (final DateTime d in onset.keys) {
      if (!_inLast30(d, today) || _workNight(d) != work) continue;
      final double? e = end[d];
      if (e == null) continue;
      on.add(onset[d]!);
      off.add(e);
    }
    if (on.length < least) return null;
    return 'asleep by about ${_clock(_median(on))}, up about '
        '${_clock(_median(off))}';
  }

  final String? week = part(true, 5);
  if (week == null) return null;
  final String? weekend = part(false, 2);
  return weekend == null
      ? 'Weekdays: $week.'
      : 'Weekdays: $week. Weekends: $weekend.';
}

// Minutes after the noon before, to a quarter-hour on a 24-hour clock.
String _clock(double minutesAfterNoon) {
  final int m = ((minutesAfterNoon / 15).round() * 15 + 720) % 1440;
  return '${(m ~/ 60).toString().padLeft(2, '0')}:'
      '${(m % 60).toString().padLeft(2, '0')}';
}

List<HealthWorkout> _since(List<HealthWorkout> all, DateTime from) =>
    <HealthWorkout>[
      for (final HealthWorkout w in all)
        if (!w.start.isBefore(from)) w,
    ];

String _weekWords(List<HealthWorkout> recent) {
  final double perWeek = recent.length / 8;
  final int minutes = recent.fold<int>(
    0,
    (int s, HealthWorkout w) => s + w.end.difference(w.start).inMinutes,
  );
  final int perWeekMinutes = ((minutes / 8) / 5).round() * 5;
  final Map<String, int> kinds = <String, int>{};
  for (final HealthWorkout w in recent) {
    kinds[w.activity] = (kinds[w.activity] ?? 0) + 1;
  }
  final List<String> top =
      (kinds.entries.toList()..sort(
            (MapEntry<String, int> a, MapEntry<String, int> b) =>
                b.value.compareTo(a.value),
          ))
          .take(3)
          .map((MapEntry<String, int> e) => e.key)
          .toList();
  final String count = perWeek < 1
      ? '${recent.length} workout${recent.length == 1 ? '' : 's'} in 8 weeks'
      : '${_round(perWeek, 0.5)} workouts a week';
  final String kindWords = top.length == 1
      ? top.single
      : '${top.sublist(0, top.length - 1).join(', ')} and ${top.last}';
  final String time = perWeek < 1
      ? ''
      : ', about $perWeekMinutes minutes a week';
  return 'About $count$time, mostly $kindWords.';
}

const Set<String> _distanceKinds = <String>{
  'running',
  'walking',
  'hiking',
  'cycling',
};

String? _best(List<HealthWorkout> recent) {
  HealthWorkout? best;
  for (final HealthWorkout w in recent) {
    if (!_distanceKinds.contains(w.activity) || (w.km ?? 0) < 1) continue;
    if (best == null || w.km! > best.km!) best = w;
  }
  if (best == null) return null;
  final String kind =
      '${best.activity[0].toUpperCase()}${best.activity.substring(1)}';
  final num km = _round(best.km!, 0.1);
  return '$kind, $km km in ${best.end.difference(best.start).inMinutes} '
      'minutes.';
}

// The bank's `schedule.time` choice that most workouts start in, when at
// least 6 do and that is 60 % of them.
int? _usualTime(List<HealthWorkout> ws) {
  if (ws.length < 6) return null;
  final List<int> counts = List<int>.filled(6, 0);
  for (final HealthWorkout w in ws) {
    final int h = w.start.hour;
    counts[h < 8
        ? 0
        : h < 11
        ? 1
        : h < 14
        ? 2
        : h < 17
        ? 3
        : h < 20
        ? 4
        : 5]++;
  }
  int top = 0;
  for (int i = 1; i < counts.length; i++) {
    if (counts[i] > counts[top]) top = i;
  }
  return counts[top] >= ws.length * 0.6 ? top : null;
}

// The longest run of consecutive weeks, Monday to Sunday, each with a
// workout.
int _longestWeeks(List<HealthWorkout> ws) {
  final Set<DateTime> weeks = <DateTime>{
    for (final HealthWorkout w in ws)
      addDays(startOfDay(w.start), 1 - w.start.weekday),
  };
  int best = 0;
  for (final DateTime w in weeks) {
    if (weeks.contains(addDays(w, -7))) continue;
    int run = 1;
    while (weeks.contains(addDays(w, 7 * run))) {
      run++;
    }
    if (run > best) best = run;
  }
  return best;
}

// The daily totals of every [category] habit, summed, for the days before
// today each was tracked over the last 4 weeks; null unless every such habit
// counts in a unit [fits] accepts and there are 14 days of them.
List<double>? _habitDaily(
  List<PrefillHabit> habits,
  DateTime today,
  ViceCategory category,
  bool Function(PrefillHabit) fits,
) {
  final List<PrefillHabit> matching = <PrefillHabit>[
    for (final PrefillHabit h in habits)
      if (h.category == category) h,
  ];
  if (matching.isEmpty || !matching.every(fits)) return null;
  final Map<DateTime, double> sum = <DateTime, double>{};
  for (final PrefillHabit h in matching) {
    for (final MapEntry<DateTime, double>(:key, :value) in h.days.entries) {
      if (!key.isBefore(today) || key.isBefore(addDays(today, -28))) continue;
      sum[key] = (sum[key] ?? 0) + (value.isFinite && value > 0 ? value : 0);
    }
  }
  // A habit with nothing logged may be one not kept up: no suggestion.
  if (sum.length < 14 || !sum.values.any((double v) => v > 0)) return null;
  return sum.values.toList();
}
