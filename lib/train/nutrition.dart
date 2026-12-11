// The meal guide (docs/fitness/evidence.md §6), by the goal, body, meals and
// way of eating the intake gives, for any number of meals. Grams of specific
// foods were not sourced, so the guide names sources and leaves the counting
// to labels.

import 'package:clock/clock.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/model.dart';

/// What the guide aims the person's weight at.
enum NutritionGoal {
  /// Building muscle: about a tenth above maintenance, gaining 0.25–0.5 % of
  /// body weight a week (Iraki 2019).
  gain,

  /// Losing fat: 0.5–1 % a week (Helms 2014a).
  lose,

  /// Losing fat while getting stronger or building muscle: a small deficit,
  /// 0.5–0.7 % a week (Garthe 2011; evidence.md §6.3).
  loseSlowly,

  /// Anything else, or no answer: about maintenance.
  keep,
}

class NutritionGuide {
  const NutritionGuide({
    required this.goal,
    required this.proteinLowG,
    required this.proteinAimLowG,
    required this.proteinAimHighG,
    required this.fatLowG,
    required this.fatHighG,
    required this.lines,
    this.taken = const <int, Nutrient>{},
    this.caveat,
  });

  final NutritionGoal goal;

  /// The daily floor.
  final int proteinLowG;

  /// The daily aim.
  final int proteinAimLowG;
  final int proteinAimHighG;

  /// 0.5–1.5 g/kg a day (Iraki 2019).
  final int fatLowG;
  final int fatHighG;

  /// The guide in plain sentences, in reading order, the protein total
  /// first. At most 10, as the coach's request takes.
  final List<String> lines;

  /// The lines, by index, that suggest a supplement, with the nutrient a
  /// dose of it is logged as (coach-food-photos.md, "Supplements").
  final Map<int, Nutrient> taken;

  /// How thin the evidence under this guide is, when it is.
  final String? caveat;
}

/// Without a body weight, a 65 kg default (judgement), and a line asks
/// for the real one.
const double _fallbackKg = 65;

/// Protein in g/kg a day: (floor, aim low, aim high).
typedef _Protein = (double, double, double);

/// Building muscle, getting stronger or losing fat while lifting: Morton
/// 2018's 1.6 plateau as the floor, under its 2.2 ceiling.
const _Protein _training = (1.6, 1.85, 2.15);

/// Anyone else who exercises: Jäger 2017's 1.4–2.0.
const _Protein _exercising = (1.4, 1.6, 2.0);

/// Over 65 with no muscle goal: 1.2 when active (Bauer 2013), with the
/// benefit Nunes 2022 found up to about 1.6.
const _Protein _older = (1.2, 1.2, 1.6);

/// Losing fat with obesity: 1.2–1.6 (Mozaffarian 2025).
const _Protein _obesity = (1.2, 1.2, 1.6);

/// The goal the intake's answers ask for; [NutritionGoal.keep] without one.
NutritionGoal nutritionGoalOf(IntakeState? intake) {
  final List<String> look = intakeChoices(
    intake ?? const IntakeState(),
    'goals.look',
  );
  final bool lose = look.contains(goalLoseFat);
  final bool build =
      look.contains(goalBuildMuscle) || look.contains(goalStronger);
  if (lose) return build ? NutritionGoal.loseSlowly : NutritionGoal.lose;
  if (look.contains(goalBuildMuscle)) return NutritionGoal.gain;
  return NutritionGoal.keep;
}

/// The guide for [profile]'s age and the weight [bodyKg] (the latest
/// weigh-in, bodyKgProvider; else the profile's number) and, when given,
/// what [intake] says of goal, height, meals, way of eating, pregnancy and
/// menopause.
NutritionGuide nutritionFor(
  TrainingProfile profile, {
  required bool strengthDay,
  IntakeState? intake,
  DateTime? now,
  double? bodyKg,
}) {
  final double? given = bodyKg ?? profile.bodyKg;
  final bool known = given != null && given > 0;
  final double kg = known ? given : _fallbackKg;
  final int age = (now ?? clock.now()).year - profile.birthYear;
  final IntakeState state = intake ?? const IntakeState();
  final NutritionGoal goal = nutritionGoalOf(state);
  final int? trimester = intakeTrimester(state);
  final bool pregnant = trimester != null;

  final num? cm = intakeNumber(state, 'body.height');
  final bool obese =
      known && cm != null && cm > 0 && kg / ((cm / 100) * (cm / 100)) >= 30;
  final bool training =
      goal != NutritionGoal.keep ||
      intakeChoices(state, 'goals.look').contains(goalStronger);
  _Protein p = switch (goal) {
    NutritionGoal.lose || NutritionGoal.loseSlowly when obese => _obesity,
    _ when training => _training,
    _ when age >= 65 => _older,
    _ => _exercising,
  };
  // Peri- and postmenopause: toward 2.2 (Sims 2023).
  if (intakeMenopause(state)) p = (p.$1, p.$2, 2.2);
  // Pregnancy: about 1.22 to week 20, 1.52 late (Stephens 2015).
  if (trimester != null) {
    final double least = trimester == 3 ? 1.5 : 1.2;
    if (p.$1 < least) p = (least, p.$2 < least ? least : p.$2, p.$3);
  }

  final int floor = (p.$1 * kg).round();
  final int aimLow = _toFive(p.$2 * kg);
  final int aimHigh = _toFive(p.$3 * kg);
  final int fatLow = (0.5 * kg).round();
  final int fatHigh = (1.5 * kg).round();
  final int feedLow = (0.4 * kg).round();
  final int feedHigh = (0.55 * kg).round();
  String perWeek(double low, double high) =>
      '${(low * kg).toStringAsFixed(2)}–${(high * kg).toStringAsFixed(2)}';

  final int? meals = switch (intakeNumber(state, 'diet.meals')) {
    final num n when n >= 1 && n <= 8 => n.round(),
    _ => null,
  };
  final String way = intakeChoice(state, 'diet.way') ?? '';
  const String weigh = 'Weigh yourself weekly under the same conditions';

  final List<String> lines = <String>[
    'Protein: at least $floor g a day, aiming for $aimLow–$aimHigh g.',
    switch (meals) {
      1 => 'You eat one meal, so all of it goes in that one.',
      final int n? =>
        'Over $n meals, about ${_toFive(p.$2 * kg / n)}–'
            '${_toFive(p.$3 * kg / n)} g in each.',
      null =>
        'Split it over the meals you eat: fewer meals means bigger '
            'portions.',
    },
    switch (way) {
      'Vegan' =>
        'Use two or more sources, such as tofu, tempeh, soya milk, lentils '
            'and beans. Add it up from the labels.',
      'Vegetarian' =>
        'Use two or more sources, such as eggs, skyr, Greek yoghurt or '
            'milk, tofu and beans. Add it up from the labels.',
      'Pescatarian' =>
        'Use two or more sources, such as fish, eggs, and skyr, Greek '
            'yoghurt or milk. Add it up from the labels.',
      _ =>
        'Use two or more sources, such as meat or fish, eggs, and skyr, '
            'Greek yoghurt or milk. Add it up from the labels.',
    },
    if (way == 'Vegan') _b12,
    if (pregnant)
      'Eat to your appetite: no deficit while you are pregnant.'
    else
      switch (goal) {
        NutritionGoal.gain =>
          'Let fat ($fatLow–$fatHigh g) and carbohydrate make the day about '
              'a tenth more than you burn.',
        NutritionGoal.lose =>
          'Eat less than you burn, enough to lose the amount below, with '
              'fat at $fatLow g or more.',
        NutritionGoal.loseSlowly =>
          'Eat a little less than you burn: a small deficit keeps your '
              'strength. Keep fat at $fatLow g or more.',
        NutritionGoal.keep =>
          'Eat about what you burn, with fat at $fatLow–$fatHigh g and '
              'carbohydrate for the rest.',
      },
    if (intakeHadBaby(state))
      'Feeding a baby yourself takes about 300–500 kcal a day more: count '
          'it in what you burn.',
    if (!pregnant) _creatine,
    if (strengthDay)
      'If you like, $feedLow–$feedHigh g of protein, such as '
          '${way == 'Vegan' ? 'soya or pea' : 'whey or soya'}, within 2 '
          'hours after lifting. It probably helps a little; it is not '
          'essential.',
    if (!pregnant)
      switch (goal) {
        NutritionGoal.gain =>
          '$weigh: aim to gain ${perWeek(0.0025, 0.005)} kg a week.',
        NutritionGoal.lose =>
          '$weigh: aim to lose ${perWeek(0.005, 0.01)} kg a week.',
        NutritionGoal.loseSlowly =>
          '$weigh: aim to lose ${perWeek(0.005, 0.007)} kg a week.',
        NutritionGoal.keep => '$weigh: holding steady is the aim.',
      },
    if (!known)
      'Add your weight under About you in Train’s settings to fit these '
          'numbers to you.',
  ];

  return NutritionGuide(
    goal: goal,
    proteinLowG: floor,
    proteinAimLowG: aimLow,
    proteinAimHighG: aimHigh,
    fatLowG: fatLow,
    fatHighG: fatHigh,
    caveat:
        meals == 1 &&
            (goal == NutritionGoal.gain || goal == NutritionGoal.loseSlowly)
        ? 'No trial has tested one meal a day while building muscle, so this '
              'is the best reading of thin evidence.'
        : null,
    lines: lines,
    taken: <int, Nutrient>{
      for (final (int i, String line) in lines.indexed)
        if (line == _creatine)
          i: Nutrient.creatineG
        else if (line == _b12)
          i: Nutrient.b12Ug,
    },
  );
}

const String _creatine =
    'Creatine: 3–5 g a day, if you like. It adds a little scale weight.';
const String _b12 = 'Take vitamin B12: a planned vegan diet covers the rest.';

int _toFive(double grams) => (grams / 5).round() * 5;
