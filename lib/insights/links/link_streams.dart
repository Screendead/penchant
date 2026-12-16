// What the streams family reads beside the journal's uses: mood, food,
// training, weight, urges and check-ins, each as plain records another
// isolate can take (docs/design/mood/stage-2.md, "Streams"). Records compare
// by value, so a re-read that changed nothing runs no engine.

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:tracker/data/day.dart';
import 'package:tracker/data/urge.dart' show UrgeOutcome;
import 'package:tracker/insights/stats.dart';
import 'package:tracker/train/model.dart' show SessionOutcome;

/// How a mood log came to be made. The split decides what a log may be
/// compared with: a log exists at a moment someone chose unless the app
/// picked the moment at random.
enum MoodSource {
  /// The person opened the wheel themselves.
  self,

  /// Made on a habit entry's sheet, or asked for right after a log: it
  /// exists only because the habit was used then.
  entry,

  /// Asked for after a random check-in: a moment the app drew.
  checkIn,

  /// The coach asked.
  coach,
}

/// One mood log with a known place on the wheel. "Can't say", a log whose
/// feelings this build cannot place, a locked log and an unanswered prompt
/// give none.
typedef MoodMoment = ({
  /// When it was felt: the log's time, which for an entry's log is the
  /// entry's.
  DateTime at,

  /// The local day it counts on: the day a "today overall" log describes,
  /// else the evening [at] belongs to, as a use's day is.
  DateTime day,

  /// Pleasantness and energy, each -1 to 1, from the vocabulary.
  double valence,
  double energy,
  MoodSource source,

  /// About the day as a whole, not a moment.
  bool overall,

  /// For [MoodSource.entry], the habit whose entry it belongs to, when the
  /// entry is known.
  String? habitId,

  /// The chance the prompt was shown when it was; null when nobody asked.
  double? odds,

  /// When the prompt came; null when nobody asked. For
  /// [MoodSource.checkIn] it is the moment the app drew.
  DateTime? promptedAt,
});

/// How long after the moment the app drew an answer still stands for that
/// moment. A prompt can be answered until the end of its day, and one
/// answered hours later, when the person next picked up the phone (to log a
/// drink, say), is a moment they chose.
const Duration drawnMomentWindow = Duration(minutes: 60);

bool _soonAfter(DateTime at, DateTime? promptedAt) {
  if (promptedAt == null) return false;
  final Duration late = at.difference(promptedAt);
  return !late.isNegative && late <= drawnMomentWindow;
}

/// Whether [m] is a feeling at a moment the app drew: asked for after a
/// random check-in, about that moment, and answered within
/// [drawnMomentWindow] of it. The only logs that are a fair sample of the
/// person's moments.
bool moodAtDrawnMoment(MoodMoment m) =>
    m.source == MoodSource.checkIn &&
    !m.overall &&
    _soonAfter(m.at, m.promptedAt);

/// One item of a logged meal, or for a meal with no items one row without
/// figures, so the meal's day and time still count. A figure the item does
/// not state is null, never 0.
typedef FoodItem = ({
  /// The local day the meal was eaten.
  DateTime day,

  /// The meal's time, in minutes after [day]'s midnight; null when none was
  /// given.
  int? minutes,
  double? kcal,
  double? caffeineMg,
  double? alcoholG,

  /// The habits this item was also logged as an entry of, their ids sorted
  /// and joined by [foodCountsSeparator]; empty for none. Such an item and
  /// that entry are one event.
  String countsAs,
});

/// A habit's document id never holds one.
const String foodCountsSeparator = '/';

/// Whether [item] is also an entry of [habitId].
bool foodCountsAs(FoodItem item, String habitId) =>
    item.countsAs.isNotEmpty &&
    item.countsAs.split(foodCountsSeparator).contains(habitId);

/// One logged session of the plan (never a movement snack).
typedef SessionMoment = ({
  /// The local day it was planned for.
  DateTime day,

  /// When it was started, else when it was logged; null when neither is
  /// known.
  DateTime? at,
  SessionOutcome outcome,

  /// Borg 6 to 20; null when not given.
  int? effort,
});

/// One weigh-in made in the app. Apple Health's body mass is not read here.
typedef WeightMoment = ({DateTime at, double kg});

/// One urge noted on its own, apart from any entry.
typedef UrgeMoment = ({
  DateTime at,
  String habitId,

  /// 1 to 5.
  int strength,

  /// [UrgeOutcome.hadOne] means the urge became a use: the entry that
  /// followed is the same event.
  UrgeOutcome? outcome,
  DateTime? outcomeAt,
});

/// One answered random check-in.
typedef CheckInMoment = ({
  /// When it was answered.
  DateTime at,

  /// The random moment it was drawn for; null on an answer from before it
  /// was kept.
  DateTime? promptedAt,

  /// 0 (no urge) to 5.
  int strength,
});

/// Whether [c] was answered within [drawnMomentWindow] of the moment the app
/// drew, so its urge is that moment's.
bool checkInAtDrawnMoment(CheckInMoment c) => _soonAfter(c.at, c.promptedAt);

/// Every stream of the streams family, each in no promised order. An empty
/// list is a stream with nothing logged, not a failure to say so.
@immutable
class InsightStreams {
  const InsightStreams({
    this.moods = const <MoodMoment>[],
    this.food = const <FoodItem>[],
    this.sessions = const <SessionMoment>[],
    this.weighIns = const <WeightMoment>[],
    this.urges = const <UrgeMoment>[],
    this.checkIns = const <CheckInMoment>[],
    this.alcoholHabits = const <String>[],
    this.caffeineHabits = const <String>[],
  });

  final List<MoodMoment> moods;
  final List<FoodItem> food;
  final List<SessionMoment> sessions;
  final List<WeightMoment> weighIns;
  final List<UrgeMoment> urges;
  final List<CheckInMoment> checkIns;

  /// The habits that are themselves alcohol, and those that are caffeine, by
  /// id, sorted: what such a habit is set against must not be the same
  /// substance logged again with a meal.
  final List<String> alcoholHabits;
  final List<String> caffeineHabits;

  @override
  bool operator ==(Object other) =>
      other is InsightStreams &&
      listEquals(other.moods, moods) &&
      listEquals(other.food, food) &&
      listEquals(other.sessions, sessions) &&
      listEquals(other.weighIns, weighIns) &&
      listEquals(other.urges, urges) &&
      listEquals(other.checkIns, checkIns) &&
      listEquals(other.alcoholHabits, alcoholHabits) &&
      listEquals(other.caffeineHabits, caffeineHabits);

  @override
  int get hashCode => Object.hash(
    moods.length,
    food.length,
    sessions.length,
    weighIns.length,
    urges.length,
    checkIns.length,
    alcoholHabits.length,
    caffeineHabits.length,
  );
}

/// The fewest logs at drawn moments before their time of day is taken out
/// of them ([moodDays]).
const int minClockLogs = 30;

/// One log at a drawn moment as a day's mood takes it: its day, its clock
/// minutes after that day's midnight (past 1440 after the next one), and
/// its pleasantness and energy less what the person's logs usually are at
/// that time of day ([drawnMoods]).
typedef DrawnMood = ({DateTime day, int minute, double valence, double energy});

int _clockMinute(MoodMoment m) =>
    m.at.hour * 60 +
    m.at.minute +
    (startOfDay(m.at) == startOfDay(m.day) ? 0 : Duration.minutesPerDay);

// [values], one for each of [minutes], less what they usually are at that
// time of day beyond their level: a curve over the clock (level, slope and
// bend) fitted to them all. Unchanged under [minClockLogs] of them, or when
// they all come at one time.
List<double> _lessClock(List<int> minutes, List<double> values) {
  if (values.length < minClockLogs) return values;
  final List<double> clock = <double>[
    for (final int minute in minutes) (minute - 780) / 360,
  ];
  final LinearFit? fit = fitLeastSquares(<List<double>>[
    for (final double u in clock) <double>[1, u, u * u],
  ], values);
  if (fit == null) return values;
  double curve(double u) =>
      fit.coefficients[1] * u + fit.coefficients[2] * u * u;
  final double level = mean(<double>[for (final double u in clock) curve(u)]);
  return <double>[
    for (int i = 0; i < values.length; i++) values[i] - curve(clock[i]) + level,
  ];
}

/// The logs at moments the app drew at random ([moodAtDrawnMoment]) on days
/// up to and including [through], each less what the person's logs usually
/// are at its time of day: energy falls through the day, and a day whose
/// morning prompts went unanswered (the morning after a late night) would
/// read as a day of less energy for the hours its answers came at.
List<DrawnMood> drawnMoods(
  Iterable<MoodMoment> moods, {
  required DateTime through,
}) {
  final DateTime last = startOfDay(through);
  final List<MoodMoment> logs = <MoodMoment>[
    for (final MoodMoment m in moods)
      if (moodAtDrawnMoment(m) && !startOfDay(m.day).isAfter(last)) m,
  ];
  final List<int> minutes = <int>[
    for (final MoodMoment m in logs) _clockMinute(m),
  ];
  final List<double> valence = _lessClock(minutes, <double>[
    for (final MoodMoment m in logs) m.valence,
  ]);
  final List<double> energy = _lessClock(minutes, <double>[
    for (final MoodMoment m in logs) m.energy,
  ]);
  return <DrawnMood>[
    for (int i = 0; i < logs.length; i++)
      (
        day: startOfDay(logs[i].day),
        minute: minutes[i],
        valence: valence[i],
        energy: energy[i],
      ),
  ];
}

/// The day's mood: each day's mean pleasantness and energy over [logs]. A
/// day with none has no value.
///
/// Only logs at drawn moments make a day's series. An entry's log exists on
/// days with a use alone, and at the moment of use, so a mean that took it
/// in would differ between days with the habit and days without for that
/// reason only; a log the person started, one about the day overall, or a
/// prompt answered long after it came, comes at a moment or on a day they
/// chose.
({Map<DateTime, double> valence, Map<DateTime, double> energy}) moodDays(
  Iterable<DrawnMood> logs,
) {
  Map<DateTime, double> days(double Function(DrawnMood m) of) {
    final Map<DateTime, List<double>> byDay = <DateTime, List<double>>{};
    for (final DrawnMood m in logs) {
      byDay.putIfAbsent(m.day, () => <double>[]).add(of(m));
    }
    return <DateTime, double>{
      for (final MapEntry<DateTime, List<double>> d in byDay.entries)
        d.key: mean(d.value),
    };
  }

  return (
    valence: days((DrawnMood m) => m.valence),
    energy: days((DrawnMood m) => m.energy),
  );
}
