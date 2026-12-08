// A training block (docs/fitness/coach-contract.md, "Blocks"): the coach's
// 8 to 12 week outline of phases and dated re-tests, and the re-test results,
// which outlive any block. Authored weeks reach only this week and next, so a
// re-test is a date here until the coach places it with that week's
// set_week.

import 'package:tracker/data/day.dart';
import 'package:tracker/train/coach/read.dart';

const int minBlockWeeks = 8;
const int maxBlockWeeks = 12;
const int maxPhases = 6;
const int maxRetests = 8;
const int maxRetestResults = 200;

/// What a re-test measures, in the unit the result is written in.
enum RetestMeasure {
  minutes('min'),
  reps('reps'),
  kg('kg'),
  km('km');

  const RetestMeasure(this.unit);

  final String unit;
}

class BlockPhase {
  const BlockPhase({
    required this.weeks,
    required this.name,
    required this.focus,
  });

  final int weeks;

  /// 1 to 40 characters: "Base", "Build".
  final String name;

  /// Up to 200 characters.
  final String focus;

  Map<String, Object?> toJson() => <String, Object?>{
    'weeks': weeks,
    'name': name,
    'focus': focus,
  };

  static BlockPhase? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final int? weeks = intIn(m['weeks'], 1, maxBlockWeeks);
    final String? name = textIn(m['name'], 40);
    final String? focus = textIn(m['focus'], 200);
    if (weeks == null || name == null || focus == null) return null;
    return BlockPhase(weeks: weeks, name: name, focus: focus);
  }
}

/// A re-test as the coach outlines it; [id] is the device's.
class Retest {
  const Retest({
    required this.id,
    required this.day,
    required this.title,
    required this.measure,
  });

  /// "t3"; empty in an action, before the device numbers it.
  final String id;
  final DateTime day;

  /// 1 to 40 characters: "Timed 5 km walk-run", "Goblet squat 5-rep max".
  final String title;
  final RetestMeasure measure;

  static final RegExp idPattern = RegExp(r'^t\d{1,6}$');

  Map<String, Object?> toJson() => <String, Object?>{
    if (id.isNotEmpty) 'id': id,
    'day': dayKey(day),
    'title': title,
    'measure': measure.name,
  };

  static Retest? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final Object? id = m['id'];
    final DateTime? day = dayIn(m['day']);
    final String? title = textIn(m['title'], 40);
    final RetestMeasure? measure = byName(RetestMeasure.values, m['measure']);
    if (day == null || title == null || measure == null) return null;
    if (id != null && (id is! String || !idPattern.hasMatch(id))) return null;
    return Retest(
      id: id is String ? id : '',
      day: day,
      title: title,
      measure: measure,
    );
  }
}

class TrainingBlock {
  const TrainingBlock({
    required this.start,
    required this.weeks,
    required this.goal,
    required this.phases,
    required this.retests,
    required this.setAt,
  });

  /// A Monday.
  final DateTime start;
  final int weeks;
  final String goal;
  final List<BlockPhase> phases;
  final List<Retest> retests;
  final DateTime setAt;

  DateTime get end => addDays(start, weeks * 7);

  /// The block's week for [day], 1 to [weeks]; 0 before it starts and
  /// [weeks] + 1 after it ends.
  int weekOf(DateTime day) {
    final int d = daysBetween(start, startOfDay(day));
    if (d < 0) return 0;
    return (d ~/ 7 + 1).clamp(1, weeks + 1);
  }

  /// The phase [week] falls in, or null outside the block.
  BlockPhase? phaseOf(int week) {
    int through = 0;
    for (final BlockPhase p in phases) {
      through += p.weeks;
      if (week >= 1 && week <= through) return p;
    }
    return null;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'start': dayOut(start),
    'weeks': weeks,
    'goal': goal,
    'phases': <Object?>[for (final BlockPhase p in phases) p.toJson()],
    'retests': <Object?>[for (final Retest r in retests) r.toJson()],
    'setAt': instantOut(setAt),
  };

  static TrainingBlock? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final DateTime? start = dayIn(m['start']);
    final int? weeks = intIn(m['weeks'], minBlockWeeks, maxBlockWeeks);
    final String? goal = textIn(m['goal'], 200);
    final DateTime? setAt = instantIn(m['setAt']);
    if (start == null || weeks == null || goal == null || setAt == null) {
      return null;
    }
    return TrainingBlock(
      start: start,
      weeks: weeks,
      goal: goal,
      phases: listOf<BlockPhase>(
        m['phases'],
        BlockPhase.fromJson,
        max: maxPhases,
      ),
      retests: listOf<Retest>(m['retests'], Retest.fromJson, max: maxRetests),
      setAt: setAt,
    );
  }
}

/// One re-test's result. Kept whatever block comes after: the record of what
/// the person did is never taken away.
class RetestResult {
  const RetestResult({
    required this.retest,
    required this.title,
    required this.measure,
    required this.day,
    required this.value,
    required this.at,
  });

  final String retest;
  final String title;
  final RetestMeasure measure;
  final DateTime day;
  final double value;
  final DateTime at;

  Map<String, Object?> toJson() => <String, Object?>{
    'retest': retest,
    'title': title,
    'measure': measure.name,
    'day': dayOut(day),
    'value': value,
    'at': instantOut(at),
  };

  static RetestResult? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final Object? id = m['retest'];
    final String? title = textIn(m['title'], 40);
    final RetestMeasure? measure = byName(RetestMeasure.values, m['measure']);
    final DateTime? day = dayIn(m['day']);
    final Object? value = m['value'];
    final DateTime? at = instantIn(m['at']);
    if (id is! String ||
        !Retest.idPattern.hasMatch(id) ||
        title == null ||
        measure == null ||
        day == null ||
        value is! num ||
        !value.isFinite ||
        at == null) {
      return null;
    }
    return RetestResult(
      retest: id,
      title: title,
      measure: measure,
      day: day,
      value: value.toDouble(),
      at: at,
    );
  }
}

/// [v] as the person reads it: "34:30" for minutes, else up to one decimal.
String retestValueWords(double v, RetestMeasure measure) {
  if (measure == RetestMeasure.minutes) {
    final int seconds = (v * 60).round();
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }
  final String n = v == v.roundToDouble()
      ? '${v.round()}'
      : v.toStringAsFixed(1);
  return '$n ${measure.unit}';
}
