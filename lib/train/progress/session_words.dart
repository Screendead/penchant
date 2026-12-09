import 'package:tracker/formats.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/progress/set_fix_sheet.dart';

// The words a logged session is told in, on its detail and its history row.

/// "Wed 9 Dec".
String sessionDayWords(DateTime day) =>
    '${formatWeekdayShort(day)} ${formatShortDay(day)}';

String outcomeWords(SessionOutcome outcome) => switch (outcome) {
  SessionOutcome.done => 'Done',
  SessionOutcome.partial => 'Ended early',
  SessionOutcome.skipped => 'Skipped',
};

/// "45 s", "5 min", "1 h 10 min".
String lengthWords(Duration d) {
  if (d.inSeconds < 90 && d.inSeconds % 60 != 0) return '${d.inSeconds} s';
  final int minutes = (d.inSeconds / 60).round();
  if (minutes < 60) return '$minutes min';
  return minutes % 60 == 0
      ? '${minutes ~/ 60} h'
      : '${minutes ~/ 60} h ${minutes % 60} min';
}

/// Whether a step's reps are a hold in seconds ("20–40 s").
bool isHold(String? reps) =>
    reps != null &&
    repsPattern.firstMatch(reps.split(' each').first)?[3] != null;

/// The count a set starts from when none was logged: the top of the step's
/// range; null for "AMRAP".
int? plannedCount(String? reps) {
  if (reps == null) return null;
  final RegExpMatch? m = repsPattern.firstMatch(reps.split(' each').first);
  if (m == null || m[1] == null) return null;
  return int.parse(m[2] ?? m[1]!);
}

/// One set: "10 reps at 12.5 kg", "8 reps", "40 s".
String setWords(SetLog set, {required bool pounds}) {
  if (set.seconds case final int s) return '$s s';
  final int reps = set.reps ?? 0;
  final String count = '$reps ${pluralWord(reps, one: 'rep', other: 'reps')}';
  return set.kg == null
      ? count
      : '$count at ${loadWords(set.kg!, pounds: pounds)} '
            '${pounds ? 'lb' : 'kg'}';
}

/// An exercise's sets on one line: "10 · 10 · 10 at 12.5 kg", with each
/// set's own load when they differ, "40 s · 40 s · 35 s" for holds.
String setsLine(
  List<SetLog> sets, {
  required bool pounds,
  bool eachSide = false,
}) {
  if (sets.isEmpty) return 'No sets logged';
  final String unit = pounds ? 'lb' : 'kg';
  String count(SetLog s) => s.seconds != null ? '${s.seconds} s' : '${s.reps}';
  final Set<String?> loads = <String?>{
    for (final SetLog s in sets)
      s.kg == null ? null : loadWords(s.kg!, pounds: pounds),
  };
  final String side = eachSide ? ' each side' : '';
  if (loads.length == 1) {
    final String all = sets.map(count).join(' · ');
    return loads.single == null
        ? '$all$side'
        : '$all at ${loads.single} $unit$side';
  }
  return '${<String>[for (final SetLog s in sets) s.kg == null ? count(s) : '${count(s)} at ${loadWords(s.kg!, pounds: pounds)}'].join(' · ')} $unit$side';
}

String stepFeelWords(StepFeel feel) => switch (feel) {
  StepFeel.easy => 'Easy',
  StepFeel.right => 'Right',
  StepFeel.hard => 'Hard',
  StepFeel.pain => 'Hurt',
};

String loadFeelWords(LoadFeel feel) => switch (feel) {
  LoadFeel.easy => 'Load: easy',
  LoadFeel.right => 'Load: about right',
  LoadFeel.hard => 'Load: hard',
};

String painWords(PainArea area) => switch (area) {
  PainArea.neck => 'neck',
  PainArea.shoulder => 'shoulder',
  PainArea.elbow => 'elbow',
  PainArea.wrist => 'wrist',
  PainArea.upperBack => 'upper back',
  PainArea.lowerBack => 'lower back',
  PainArea.hip => 'hip',
  PainArea.knee => 'knee',
  PainArea.ankle => 'ankle',
  PainArea.foot => 'foot',
};

String blockerWords(Blocker blocker) => switch (blocker) {
  Blocker.time => 'short on time',
  Blocker.energy => 'low energy',
  Blocker.sleep => 'poor sleep',
  Blocker.stress => 'stress',
  Blocker.kit => 'the kit',
  Blocker.space => 'the space',
  Blocker.motivation => 'motivation',
  Blocker.soreness => 'soreness',
  Blocker.illness => 'feeling ill',
  Blocker.weather => 'the weather',
};

String nextWishWords(NextWish wish) => switch (wish) {
  NextWish.more => 'Next time: more',
  NextWish.same => 'Next time: the same',
  NextWish.less => 'Next time: less',
};

String feltWords(Felt felt) => switch (felt) {
  Felt.good => 'good',
  Felt.fine => 'fine',
  Felt.drained => 'drained',
  Felt.worse => 'worse',
};

/// What the verdict told the person to do, after "to": "rest longer".
String verdictWords(BreachVerdict verdict) => switch (verdict) {
  BreachVerdict.carryOn => 'carry on',
  BreachVerdict.rest => 'rest longer',
  BreachVerdict.ease => 'ease off',
  BreachVerdict.push => 'push harder',
  BreachVerdict.skip => 'skip the step',
  BreachVerdict.cooldown => 'go to the cool-down',
  BreachVerdict.end => 'end the session',
};

/// A broken bound's headline; [at] is the clock time when the moment is
/// known.
String breachTitle(BreachKind kind, {String? at}) {
  final String what = switch (kind) {
    BreachKind.hrHigh => 'Over your heart-rate range',
    BreachKind.hrLow => 'Under your heart-rate range',
    BreachKind.hrStop => 'Reached the session’s ceiling',
    BreachKind.kgHigh => 'Heavier than the range',
    BreachKind.kgLow => 'Lighter than the range',
    BreachKind.repsHigh => 'More reps than the range',
    BreachKind.repsLow => 'Fewer reps than the range',
  };
  return at == null ? what : '$what, at $at';
}

/// What was measured, what the range was where the log still says, and what
/// was decided and by whom. [step] is the step's name; [low] and [high] the
/// range in beats a minute for a heart-rate bound; [stop] the session's
/// ceiling.
String breachBody(
  BreachRecord breach, {
  required String step,
  required bool pounds,
  double? low,
  double? high,
  double? stop,
}) {
  final String measured = switch (breach.kind) {
    BreachKind.hrHigh ||
    BreachKind.hrLow ||
    BreachKind.hrStop => '${breach.value.round()} bpm',
    BreachKind.kgHigh || BreachKind.kgLow =>
      '${loadWords(breach.value.toDouble(), pounds: pounds)} '
          '${pounds ? 'lb' : 'kg'}',
    BreachKind.repsHigh || BreachKind.repsLow =>
      '${breach.value.round()} '
          '${pluralWord(breach.value.round(), one: 'rep', other: 'reps')}',
  };
  final String against = switch (breach.kind) {
    BreachKind.hrStop when stop != null =>
      ', at the ceiling of ${stop.round()} set for this session',
    BreachKind.hrHigh when high != null =>
      ', above its range of '
          '${low == null ? 'up to ${high.round()}' : '${low.round()} to ${high.round()}'}',
    BreachKind.hrLow when low != null =>
      ', below its range of '
          '${high == null ? '${low.round()} or more' : '${low.round()} to ${high.round()}'}',
    _ => '',
  };
  final String decided = switch (breach.by) {
    BreachBy.coach => 'Your coach said to ${verdictWords(breach.verdict)}.',
    BreachBy.device =>
      'The session’s own rule decided: ${verdictWords(breach.verdict)}.',
  };
  return '$measured in $step$against. $decided';
}

/// The coach's message that followed [log]: the first it wrote after a
/// session once the log was saved, unless another session was logged in
/// between (the message then answers that one). [logs] is every log;
/// [messages] in any order.
CoachMessage? debriefOf(
  SessionLog log,
  List<SessionLog> logs,
  List<CoachMessage> messages,
) {
  final DateTime? saved = log.loggedAt;
  if (saved == null) return null;
  CoachMessage? first;
  for (final CoachMessage m in messages) {
    if (m.role != MessageRole.coach ||
        m.trigger != CoachTrigger.afterSession ||
        m.at.isBefore(saved)) {
      continue;
    }
    if (first == null || m.at.isBefore(first.at)) first = m;
  }
  if (first == null) return null;
  final DateTime at = first.at;
  final bool later = logs.any(
    (SessionLog l) =>
        l.id != log.id &&
        l.loggedAt != null &&
        l.loggedAt!.isAfter(saved) &&
        !l.loggedAt!.isAfter(at),
  );
  return later ? null : first;
}
