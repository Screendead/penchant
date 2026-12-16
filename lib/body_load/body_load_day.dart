import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/body_load/body_load.dart';
import 'package:tracker/body_load/body_load_preview.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/habit_strength.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/unarchived_vice_list_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';

/// One habit with a strength, and what of it is still in the body from
/// yesterday's start to tomorrow's end.
class HabitLoad {
  const HabitLoad({
    required this.vice,
    required this.mark,
    required this.kind,
    required this.curve,
    required this.without,
  });

  final Vice vice;
  final HabitMark mark;
  final LoadKind kind;
  final LoadCurve curve;

  /// Today's entries with no strength to count.
  final int without;
}

/// An entry's caffeine in mg, or its alcohol in grams, at its own strength
/// else the habit's: null when neither is known.
double? doseOf(HabitStrength strength, ViceActivity activity) {
  final num measure = activity.measure;
  if (measure <= 0) return null;
  if (!strength.unit.alcohol) {
    final double? mg = activity.caffeineMg ?? strength.caffeineMg;
    return mg == null ? null : mg * measure;
  }
  final double? abv = activity.abv ?? strength.abv;
  if (abv != null) {
    return abv * strength.servingMl! / 1000 * gramsPerUkUnit * measure;
  }
  final double? grams = strength.drinkGrams;
  return grams == null ? null : grams * measure;
}

/// Today's load for each unarchived habit with a strength and an entry
/// since yesterday began, in tally order; null while the switch is off or
/// the days load. Reads only the two day queries Today already makes.
final bodyLoadTodayProvider = Provider.autoDispose<List<HabitLoad>?>((ref) {
  if (!ref.watch(bodyLoadPreviewProvider)) return null;
  final List<Vice>? vices = ref.watch(unarchivedViceListProvider).value;
  if (vices == null) return null;
  final List<Vice> strong = <Vice>[
    for (final Vice v in vices)
      if (v.strength != null) v,
  ];
  if (strong.isEmpty) return const <HabitLoad>[];
  final DateTime today = ref.watch(todayProvider);
  final DateTime yesterday = addDays(today, -1);
  final List<ViceActivity>? todays = ref
      .watch(viceActivityDayProvider(today))
      .value;
  final List<ViceActivity>? yesterdays = ref
      .watch(viceActivityDayProvider(yesterday))
      .value;
  if (todays == null || yesterdays == null) return null;
  final Map<String, HabitMark> marks = habitMarks(
    ref.watch(viceListProvider).value ?? vices,
  );
  final List<HabitLoad> loads = <HabitLoad>[];
  for (final Vice vice in strong) {
    final HabitStrength strength = vice.strength!;
    final List<Dose> doses = <Dose>[];
    int without = 0;
    for (final (List<ViceActivity> day, bool isToday)
        in <(List<ViceActivity>, bool)>[(yesterdays, false), (todays, true)]) {
      for (final ViceActivity a in day) {
        if (a.viceID != vice.id) continue;
        final double? amount = doseOf(strength, a);
        if (amount == null) {
          if (isToday && a.measure > 0) without++;
        } else {
          doses.add((at: a.createdAt.toDate(), amount: amount));
        }
      }
    }
    if (doses.isEmpty && without == 0) continue;
    loads.add(
      HabitLoad(
        vice: vice,
        mark: marks[vice.id] ?? const HabitMark(0),
        kind: strength.unit.alcohol ? LoadKind.alcohol : LoadKind.caffeine,
        curve: LoadCurve.of(
          strength.unit.alcohol ? LoadKind.alcohol : LoadKind.caffeine,
          doses,
          yesterday,
          3 * 24 * 60,
        ),
        without: without,
      ),
    );
  }
  return loads;
});
