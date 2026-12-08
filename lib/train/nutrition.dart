// The one-meal guide (docs/fitness/evidence.md §6.2). Grams of specific foods
// were not sourced, so the guide names sources and leaves the counting to
// labels.

import 'package:tracker/train/model.dart';

class NutritionGuide {
  const NutritionGuide({
    required this.proteinLowG,
    required this.proteinAimLowG,
    required this.proteinAimHighG,
    required this.fatLowG,
    required this.fatHighG,
    required this.lines,
  });

  /// The daily floor, 1.6 g/kg (Morton 2018).
  final int proteinLowG;

  /// The aim, about 1.85–2.15 g/kg, under Morton's 2.2 g/kg ceiling.
  final int proteinAimLowG;
  final int proteinAimHighG;

  /// 0.5–1.5 g/kg a day (Iraki 2019).
  final int fatLowG;
  final int fatHighG;

  /// The guide in plain sentences, in reading order.
  final List<String> lines;
}

/// Without a body weight, a 65 kg default (judgement), and a line asks
/// for the real one.
const double _fallbackKg = 65;

NutritionGuide nutritionFor(
  TrainingProfile profile, {
  required bool strengthDay,
}) {
  final double? given = profile.bodyKg;
  final bool known = given != null && given > 0;
  final double kg = known ? given : _fallbackKg;

  final int floor = (1.6 * kg).round();
  final int aimLow = _toFive(1.85 * kg);
  final int aimHigh = _toFive(2.15 * kg);
  final int fatLow = (0.5 * kg).round();
  final int fatHigh = (1.5 * kg).round();
  final int feedLow = (0.4 * kg).round();
  final int feedHigh = (0.55 * kg).round();
  final String gainLow = (0.0025 * kg).toStringAsFixed(2);
  final String gainHigh = (0.005 * kg).toStringAsFixed(2);

  return NutritionGuide(
    proteinLowG: floor,
    proteinAimLowG: aimLow,
    proteinAimHighG: aimHigh,
    fatLowG: fatLow,
    fatHighG: fatHigh,
    lines: <String>[
      'Your meal: at least $floor g of protein, aiming for $aimLow–$aimHigh g.',
      'Use two or more sources, such as meat or fish, eggs, and skyr, Greek '
          'yoghurt or milk. Add it up from the labels.',
      'Let fat ($fatLow–$fatHigh g) and carbohydrate make the meal about a '
          'tenth more than you burn.',
      'Creatine: 3–5 g a day, with the meal.',
      if (strengthDay)
        'If you like, $feedLow–$feedHigh g of protein, such as whey, within 2 '
            'hours after lifting. It probably helps a little; it is not '
            'essential.',
      'Weigh yourself weekly under the same conditions: aim to gain '
          '$gainLow–$gainHigh kg a week.',
      if (!known) 'Add your weight in setup to fit these numbers to you.',
    ],
  );
}

int _toFive(double grams) => (grams / 5).round() * 5;
