// The app's records as the streams family reads them
// (docs/design/mood/stage-2.md, "Streams"). Pure.

import 'package:tracker/data/category.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show parseDayKey;
import 'package:tracker/data/habit_strength.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/urge.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/insights/daily_series.dart' show lateDayOf;
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/mood/mood_point.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/model.dart';

MoodSource _sourceOf(MoodLog log) {
  if (log.activityID != null ||
      log.via == MoodVia.entrySheet ||
      log.promptKind == MoodPromptKind.entry) {
    return MoodSource.entry;
  }
  if (!log.prompted) return MoodSource.self;
  return switch (log.promptKind) {
    MoodPromptKind.checkIn => MoodSource.checkIn,
    MoodPromptKind.coach => MoodSource.coach,
    // Asked, by a kind of prompt this build cannot name: a moment the app
    // may not have drawn, so not a random one.
    MoodPromptKind.entry || null => MoodSource.self,
  };
}

/// Each log of [moods] with a place on the wheel. [journal] names the habit
/// of an entry's log; one whose entry is not in it falls back to the single
/// habit the log is about.
List<MoodMoment> moodMomentsFrom(
  Iterable<Mood> moods, {
  Iterable<ViceActivity> journal = const <ViceActivity>[],
}) {
  final Map<String, String> habitOf = <String, String>{
    for (final ViceActivity a in journal) a.id: a.viceID,
  };
  final List<MoodMoment> out = <MoodMoment>[];
  for (final Mood m in moods) {
    final MoodLog? log = m.log;
    if (log == null) continue;
    final MoodPoint? point = moodLogPoint(log);
    if (point == null) continue;
    final MoodSource source = _sourceOf(log);
    final bool overall = log.span == MoodSpan.today;
    final DateTime? described = switch (log.day) {
      final String key when overall => parseDayKey(key),
      _ => null,
    };
    final List<String> about = <String>[
      for (final String tag in log.about) ?moodTagHabit(tag),
    ];
    out.add((
      at: m.at,
      day: described ?? lateDayOf(m.at),
      valence: point.pleasantness,
      energy: point.energy,
      source: source,
      overall: overall,
      habitId: source != MoodSource.entry
          ? null
          : habitOf[log.activityID] ??
                (about.length == 1 ? about.single : null),
      odds: log.prompted ? log.odds : null,
      promptedAt: log.prompted ? log.promptedAt : null,
    ));
  }
  return out;
}

/// The habits among [habits] that are alcohol, and those that are caffeine,
/// by their category or by what their Units view counts; a habit this device
/// cannot open is neither.
({List<String> alcohol, List<String> caffeine}) habitSubstances(
  Iterable<Vice> habits,
) {
  final List<String> alcohol = <String>[];
  final List<String> caffeine = <String>[];
  for (final Vice v in habits) {
    if (v.locked) continue;
    final StrengthUnit? counts = v.strength?.unit;
    if (v.category == ViceCategory.alcohol || (counts?.alcohol ?? false)) {
      alcohol.add(v.id);
    } else if (v.category == ViceCategory.caffeine ||
        counts == StrengthUnit.mg) {
      caffeine.add(v.id);
    }
  }
  return (alcohol: alcohol..sort(), caffeine: caffeine..sort());
}

int? _minutes(String? time) {
  if (time == null || !mealTimePattern.hasMatch(time)) return null;
  return int.parse(time.substring(0, 2)) * 60 + int.parse(time.substring(3));
}

/// Each item of [meals], and one row without figures for a meal with none. A
/// tap's meal that only says it had no food is left out.
List<FoodItem> foodItemsFrom(Iterable<LoggedMeal> meals) {
  final List<FoodItem> out = <FoodItem>[];
  for (final LoggedMeal meal in meals) {
    final MealEntry e = meal.entry;
    if (e.settled) continue;
    final DateTime day = startOfDay(e.day);
    final int? minutes = _minutes(e.time);
    if (e.items.isEmpty) {
      out.add((
        day: day,
        minutes: minutes,
        kcal: null,
        caffeineMg: null,
        alcoholG: null,
        countsAs: '',
      ));
    }
    for (final MealItem item in e.items) {
      final List<String> habits = <String>{
        for (final ItemCount c in item.counts ?? const <ItemCount>[]) c.habit,
      }.toList()..sort();
      out.add((
        day: day,
        minutes: minutes,
        kcal: item.nutrients[Nutrient.kcal],
        caffeineMg: item.nutrients[Nutrient.caffeineMg],
        alcoholG: item.nutrients[Nutrient.alcoholG],
        countsAs: habits.join(foodCountsSeparator),
      ));
    }
  }
  return out;
}

/// The plan's sessions among [logs]: movement snacks are not sessions.
List<SessionMoment> sessionMomentsFrom(Iterable<SessionLog> logs) =>
    <SessionMoment>[
      for (final SessionLog l in logs)
        if (!l.isSnack)
          (
            day: startOfDay(l.plannedFor),
            at: l.startedAt ?? l.loggedAt,
            outcome: l.outcome,
            effort: l.effort,
          ),
    ];

List<WeightMoment> weightMomentsFrom(Iterable<WeighIn> weighIns) =>
    <WeightMoment>[for (final WeighIn w in weighIns) (at: w.at, kg: w.kg)];

/// The urges of [urges] that opened and hold a strength.
List<UrgeMoment> urgeMomentsFrom(Iterable<Urge> urges) => <UrgeMoment>[
  for (final Urge u in urges)
    if (!u.locked)
      if (u.content.strength case final int strength)
        (
          at: u.createdAt.toDate(),
          habitId: u.viceID,
          strength: strength,
          outcome: u.content.outcome,
          outcomeAt: u.content.outcomeAt,
        ),
];
