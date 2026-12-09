import 'package:tracker/data/day.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/coach/coach_state.dart';

/// What a commitment counts, in words: "2 of 3 sessions".
String commitmentProgressWords(Commitment c, int have) {
  final String unit = switch (c.measure) {
    CommitMeasure.sessions => c.target == 1 ? 'session' : 'sessions',
    CommitMeasure.workouts => c.target == 1 ? 'workout' : 'workouts',
    CommitMeasure.minutes => 'min',
    CommitMeasure.km => 'km',
  };
  return '${have.clamp(0, 100000)} of ${c.target} $unit';
}

/// When a commitment is due, in words: "by today", "by Sunday", "by 3 Jan".
String commitmentByWords(DateTime by, DateTime today) {
  final int ahead = daysBetween(today, by);
  if (ahead == 0) return 'by today';
  if (ahead == 1) return 'by tomorrow';
  if (ahead > 1 && ahead < 7) return 'by ${dayWord(by, today)}';
  return 'by ${formatShortDay(by)}';
}
