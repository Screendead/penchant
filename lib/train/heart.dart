// Heart-rate arithmetic (docs/fitness/evidence.md §2).

import 'package:tracker/train/model.dart';

/// Tanaka 2001: 208 − 0.7 × age. Only the birth year is known, so age is the
/// age reached this calendar year: up to a year older than true, which lowers
/// the estimate by under a beat, the safe side.
int hrMax(int birthYear, DateTime now) {
  final int age = now.year - birthYear;
  return (208 - 0.7 * (age < 0 ? 0 : age)).round();
}

/// A heart-rate target in beats per minute. Only for [TargetType.hrPctMax];
/// any other target is a caller's mistake.
({int low, int high}) bpmFor(Target target, int hrMax) {
  if (target.type != TargetType.hrPctMax) {
    throw ArgumentError.value(target.type, 'target', 'not a heart-rate target');
  }
  return (
    low: (target.low * hrMax).round(),
    high: (target.high * hrMax).round(),
  );
}
