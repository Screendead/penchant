import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/nutrition.dart';

final DateTime _now = DateTime(2026, 12, 8);

TrainingProfile _profile({double? kg = 80, int born = 1990}) => TrainingProfile(
  weekSetAt: _now,
  startedOn: _now,
  birthYear: born,
  startWeek: 1,
  bodyKg: kg,
);

IntakeState _said({
  List<String> goals = const <String>[],
  int? meals,
  String? way,
  String? pregnancy,
  String? menopause,
  num? heightCm,
}) => IntakeState(
  answers: <String, IntakeAnswer>{
    if (goals.isNotEmpty) 'goals.look': IntakeAnswer(at: _now, choices: goals),
    'diet.meals': ?(meals == null
        ? null
        : IntakeAnswer(at: _now, number: meals)),
    'diet.way': ?(way == null
        ? null
        : IntakeAnswer(at: _now, choices: <String>[way])),
    pregnancyId: ?(pregnancy == null
        ? null
        : IntakeAnswer(at: _now, choices: <String>[pregnancy])),
    menopauseId: ?(menopause == null
        ? null
        : IntakeAnswer(at: _now, choices: <String>[menopause])),
    'body.height': ?(heightCm == null
        ? null
        : IntakeAnswer(at: _now, number: heightCm)),
  },
);

NutritionGuide _guide(IntakeState? intake, {TrainingProfile? profile}) =>
    nutritionFor(
      profile ?? _profile(),
      strengthDay: true,
      intake: intake,
      now: _now,
    );

void main() {
  test('protein by goal, in g/kg of the body weight', () {
    // Building muscle: 1.6 floor, aim 1.85–2.15 (80 kg: 128, 150–170).
    final NutritionGuide gain = _guide(_said(goals: <String>[goalBuildMuscle]));
    expect(gain.goal, NutritionGoal.gain);
    expect(
      (gain.proteinLowG, gain.proteinAimLowG, gain.proteinAimHighG),
      (128, 150, 170),
    );
    // Losing fat while lifting: a small deficit, the same protein.
    expect(
      _guide(_said(goals: <String>[goalLoseFat, goalStronger])).goal,
      NutritionGoal.loseSlowly,
    );
    // Losing fat with obesity (BMI 30 or more): 1.2–1.6.
    final NutritionGuide obese = _guide(
      _said(goals: <String>[goalLoseFat], heightCm: 160),
    );
    expect(
      (obese.proteinLowG, obese.proteinAimLowG, obese.proteinAimHighG),
      (96, 95, 130),
    );
    // With a strength goal beside it too.
    expect(
      _guide(
        _said(goals: <String>[goalLoseFat, goalStronger], heightCm: 160),
      ).proteinAimHighG,
      130,
    );
    // No goal: 1.4–2.0 for anyone exercising; over 65, 1.2–1.6.
    expect(_guide(null).goal, NutritionGoal.keep);
    expect(_guide(null).proteinLowG, 112);
    expect(_guide(null, profile: _profile(born: 1955)).proteinLowG, 96);
    // Menopause pulls the top toward 2.2; late pregnancy sets 1.5 at least.
    expect(_guide(_said(menopause: menopauseIn)).proteinAimHighG, 175);
    expect(_guide(_said(pregnancy: pregnantThird)).proteinLowG, 120);
  });

  test('the day\'s total is split over the meals they eat', () {
    final NutritionGuide three = _guide(
      _said(goals: <String>[goalBuildMuscle], meals: 3),
    );
    expect(three.lines[1], 'Over 3 meals, about 50–55 g in each.');
    expect(three.caveat, isNull);
    final NutritionGuide one = _guide(
      _said(goals: <String>[goalBuildMuscle], meals: 1),
    );
    expect(one.lines[1], contains('one meal'));
    expect(one.caveat, isNotNull);
  });

  test('pregnancy: no deficit, no weight target, no creatine', () {
    final NutritionGuide g = _guide(
      _said(goals: <String>[goalLoseFat], pregnancy: pregnantFirst),
    );
    expect(g.lines, contains(contains('no deficit')));
    expect(g.lines.where((String l) => l.contains('kg a week')), isEmpty);
    expect(g.lines.where((String l) => l.contains('Creatine')), isEmpty);
  });

  test('every guide fits the coach request: 10 lines of 300 at most', () {
    for (final List<String> goals in <List<String>>[
      const <String>[],
      <String>[goalBuildMuscle],
      <String>[goalLoseFat],
      <String>[goalLoseFat, goalBuildMuscle],
    ]) {
      for (final String? pregnancy in <String?>[
        null,
        pregnantSecond,
        hadBaby,
      ]) {
        for (final double? kg in <double?>[null, 120]) {
          final NutritionGuide g = _guide(
            _said(goals: goals, meals: 4, way: 'Vegan', pregnancy: pregnancy),
            profile: _profile(kg: kg),
          );
          expect(g.lines.length, lessThanOrEqualTo(10));
          for (final String l in g.lines) {
            expect(l.length, lessThanOrEqualTo(300));
          }
        }
      }
    }
  });
}
