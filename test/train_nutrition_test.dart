import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/food/nutrients.dart';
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
  String? feeding,
  int? babyMonths,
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
    feedingId: ?(feeding == null
        ? null
        : IntakeAnswer(at: _now, choices: <String>[feeding])),
    babyMonthsId: ?(babyMonths == null
        ? null
        : IntakeAnswer(at: _now, number: babyMonths)),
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
      (96, 100, 130),
    );
    // With a strength goal beside it too.
    expect(
      _guide(
        _said(goals: <String>[goalLoseFat, goalStronger], heightCm: 160),
      ).proteinAimHighG,
      130,
    );
    // No goal: health's 1.2–1.6, not the athletes' 1.4–2.0; over 65 too.
    expect(_guide(null).goal, NutritionGoal.keep);
    expect(_guide(null).proteinLowG, 96);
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

  // Personas from the breastfeeding review (docs/fitness/diet-evidence-2026-12.md).
  Iterable<GuideTopic> topics(NutritionGuide g) =>
      g.items.map((GuideItem i) => i.topic);
  bool suggestsCreatine(NutritionGuide g) =>
      topics(g).contains(GuideTopic.creatine) ||
      g.taken.containsValue(Nutrient.creatineG) ||
      g.lines.any((String l) => l.contains('Creatine'));
  GuideItem item(NutritionGuide g, GuideTopic t) =>
      g.items.firstWhere((GuideItem i) => i.topic == t);

  test('breastfeeding only, month 3, a health goal: health range plus the '
      'milk, the sums shown, no creatine', () {
    final NutritionGuide g = _guide(
      _said(
        goals: <String>['More energy'],
        pregnancy: hadBaby,
        feeding: feedingOnly,
        babyMonths: 3,
        meals: 3,
      ),
      profile: _profile(kg: 62),
    );
    // Floor 1.3 × 62; aim 1.2–1.6 × 62 + 20.
    expect((g.proteinLowG, g.proteinAimLowG, g.proteinAimHighG), (81, 95, 120));
    expect(suggestsCreatine(g), isFalse);
    final GuideItem p = g.protein;
    expect(p.why, contains('1.2–1.6 g per kg for health × your 62 kg'));
    expect(p.why, contains('plus 20 g'));
    expect(p.wont, contains('won’t make you bigger'));
    expect(p.evidence, isNotNull);
    expect(item(g, GuideTopic.energy).what, contains('500 kcal'));
    expect(item(g, GuideTopic.breastfeeding).wont, contains('Creatine'));
    expect(item(g, GuideTopic.caffeine).what, contains('200 mg'));
    expect(topics(g), isNot(contains(GuideTopic.feedingAsk)));
  });

  test('breastfeeding, losing fat: a gentle deficit, 0.5 kg a week at most, '
      'and not before 6 weeks', () {
    IntakeState said({int? months}) => _said(
      goals: <String>[goalLoseFat],
      pregnancy: hadBaby,
      feeding: feedingOnly,
      babyMonths: months,
    );
    final NutritionGuide g = _guide(said(months: 3), profile: _profile(kg: 70));
    // Not the lifters' 1.85–2.15: 1.2–1.6 × 70 + 20.
    expect(
      (g.proteinLowG, g.proteinAimLowG, g.proteinAimHighG),
      (91, 105, 130),
    );
    expect(item(g, GuideTopic.energy).what, contains('up to 500 kcal'));
    expect(item(g, GuideTopic.weight).what, contains('at most 0.5 kg'));
    expect(suggestsCreatine(g), isFalse);
    // A newborn: no deficit yet.
    final NutritionGuide early = _guide(
      said(months: 0),
      profile: _profile(kg: 70),
    );
    expect(item(early, GuideTopic.energy).what, contains('waits until'));
    expect(item(early, GuideTopic.weight).what, contains('holding steady'));
    // Past six months the milk's share falls to 15 g and 400 kcal.
    final NutritionGuide later = _guide(
      _said(pregnancy: hadBaby, feeding: feedingOnly, babyMonths: 8),
      profile: _profile(kg: 70),
    );
    expect(later.proteinAimLowG, 100);
    expect(item(later, GuideTopic.energy).what, contains('400 kcal'));
  });

  test('a baby in the last year, feeding not said: it asks, and leaves '
      'creatine out', () {
    final NutritionGuide g = _guide(_said(pregnancy: hadBaby));
    expect(topics(g), contains(GuideTopic.feedingAsk));
    expect(suggestsCreatine(g), isFalse);
    final NutritionGuide not = _guide(
      _said(pregnancy: hadBaby, feeding: feedingNo),
    );
    expect(suggestsCreatine(not), isTrue);
    expect(not.proteinAimLowG, _guide(null).proteinAimLowG);
  });

  test('a vegan man building muscle: the training range, B12, creatine', () {
    final NutritionGuide g = _guide(
      _said(goals: <String>[goalBuildMuscle], way: 'Vegan'),
      profile: _profile(kg: 75),
    );
    expect(
      (g.proteinLowG, g.proteinAimLowG, g.proteinAimHighG),
      (120, 140, 160),
    );
    expect(g.protein.why, contains('1.85–2.15 g per kg'));
    expect(g.protein.wont, contains('builds nothing alone'));
    expect(
      topics(g),
      containsAll(<GuideTopic>[GuideTopic.b12, GuideTopic.creatine]),
    );
    expect(item(g, GuideTopic.afterLifting).what, contains('soya or pea'));
  });

  test('no weight: 65 kg, said in every sum, and an item asks for it', () {
    final NutritionGuide g = _guide(null, profile: _profile(kg: null));
    expect(g.proteinLowG, 78);
    expect(g.protein.why, contains('65 kg (a stand-in'));
    expect(topics(g).last, GuideTopic.weightAsk);
  });

  test('pregnancy, third trimester: 1.5 at least, no deficit, no weight '
      'target, no creatine, caffeine capped', () {
    final NutritionGuide g = _guide(
      _said(goals: <String>[goalLoseFat], pregnancy: pregnantThird),
    );
    // Losing fat while lifting keeps 1.6, above the trimester's 1.5.
    expect(g.proteinLowG, 128);
    expect(g.protein.why, contains('at least 1.5 g per kg in this trimester'));
    expect(g.lines, contains(contains('no deficit')));
    expect(topics(g), isNot(contains(GuideTopic.weight)));
    expect(suggestsCreatine(g), isFalse);
    expect(item(g, GuideTopic.caffeine).what, contains('200 mg'));
  });

  test('every guide fits the coach request: 10 items, texts of 300 at '
      'most', () {
    for (final List<String> goals in <List<String>>[
      const <String>[],
      <String>[goalBuildMuscle],
      <String>[goalLoseFat],
      <String>[goalLoseFat, goalBuildMuscle],
    ]) {
      for (final (String?, String?) baby in <(String?, String?)>[
        (null, null),
        (pregnantSecond, null),
        (hadBaby, null),
        (hadBaby, feedingOnly),
        (hadBaby, feedingPartly),
      ]) {
        for (final double? kg in <double?>[null, 72, 120]) {
          final NutritionGuide g = _guide(
            _said(
              goals: goals,
              meals: 4,
              way: 'Vegan',
              pregnancy: baby.$1,
              feeding: baby.$2,
              menopause: menopauseIn,
            ),
            profile: _profile(kg: kg),
          );
          expect(g.items.length, lessThanOrEqualTo(10));
          expect(g.proteinAimLowG, greaterThanOrEqualTo(g.proteinLowG));
          for (final GuideItem i in g.items) {
            for (final String? t in <String?>[
              i.what,
              i.why,
              i.does,
              i.wont,
              i.evidence,
            ]) {
              expect(t?.length ?? 0, lessThanOrEqualTo(300), reason: t);
            }
          }
        }
      }
    }
  });
}
