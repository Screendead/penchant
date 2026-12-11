// Body fat, only ever an estimate (docs/fitness/evidence.md, §8.1): the US
// Navy tape formula from a weigh-in's measurements, and what a scale wrote to
// Health. Neither is a measurement; a scan or underwater weighing is.

import 'dart:math' as math;

import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';

/// The sex the Navy formula is fitted for; another answer, or none, has no
/// formula.
enum NavySex { male, female }

NavySex? navySexOf(IntakeState intake) => switch (intakeChoice(
  intake,
  sexId,
)) {
  sexMale => NavySex.male,
  sexFemale => NavySex.female,
  _ => null,
};

/// The intake's height in centimetres, when answered.
double? heightCmOf(IntakeState intake) =>
    intakeNumber(intake, 'body.height')?.toDouble();

/// The tape measurements the formula takes for [sex].
List<Tape> navyTapes(NavySex sex) => switch (sex) {
  NavySex.male => const <Tape>[Tape.waist, Tape.neck],
  NavySex.female => const <Tape>[Tape.waist, Tape.hips, Tape.neck],
};

const double _cmPerInch = 2.54;

/// Hodgdon and Beckett's formulas (Naval Health Research Center reports
/// 84-11 and 84-29, 1984), in inches as DoD Instruction 1308.3 gives them:
/// men's abdomen at the navel less the neck, women's natural waist plus hips
/// less the neck. Null where a circumference or the height is missing, the
/// logarithm's argument is not positive, or the result is outside 2 to 60.
double? navyBodyFat({
  required NavySex sex,
  required double heightCm,
  required double? waistCm,
  required double? neckCm,
  double? hipsCm,
}) {
  if (waistCm == null || neckCm == null || heightCm <= 0) return null;
  final double h = heightCm / _cmPerInch;
  final double pct;
  switch (sex) {
    case NavySex.male:
      final double girth = (waistCm - neckCm) / _cmPerInch;
      if (girth <= 0) return null;
      pct = 86.010 * _log10(girth) - 70.041 * _log10(h) + 36.76;
    case NavySex.female:
      if (hipsCm == null) return null;
      final double girth = (waistCm + hipsCm - neckCm) / _cmPerInch;
      if (girth <= 0) return null;
      pct = 163.205 * _log10(girth) - 97.684 * _log10(h) - 78.387;
  }
  return pct.isFinite && pct >= 2 && pct <= 60 ? pct : null;
}

double _log10(double x) => math.log(x) / math.ln10;

enum BodyFatMethod {
  /// The Navy formula from a weigh-in's tape measurements.
  tape,

  /// A smart scale's reading, as written to Health.
  scale,
}

class BodyFatEstimate {
  const BodyFatEstimate({
    required this.pct,
    required this.at,
    required this.method,
  });

  final double pct;
  final DateTime at;
  final BodyFatMethod method;
}

/// Each weigh-in in [newestFirst] that the formula can read, newest first.
List<BodyFatEstimate> tapeEstimates(
  List<LoggedWeighIn> newestFirst, {
  required NavySex? sex,
  required double? heightCm,
}) {
  if (sex == null || heightCm == null) return const <BodyFatEstimate>[];
  return <BodyFatEstimate>[
    for (final LoggedWeighIn w in newestFirst)
      if (navyBodyFat(
            sex: sex,
            heightCm: heightCm,
            waistCm: w.entry.waistCm,
            neckCm: w.entry.neckCm,
            hipsCm: w.entry.hipsCm,
          )
          case final double pct)
        BodyFatEstimate(pct: pct, at: w.at, method: BodyFatMethod.tape),
  ];
}
