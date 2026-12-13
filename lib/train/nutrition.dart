// The meal guide (docs/fitness/evidence.md §6), by the goal, body, meals,
// way of eating, pregnancy and breastfeeding the intake gives, for any number
// of meals. Each item says what to do, why for this person with their own
// figures, what it does and does not do, and how strong the evidence is.
// Grams of specific foods were not sourced, so the guide names sources and
// leaves the counting to labels.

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

/// What an item is about, for the screens that pick one out.
enum GuideTopic {
  protein,
  meals,
  sources,
  b12,
  energy,
  feedingAsk,
  breastfeeding,
  dairyFree,
  caffeine,
  creatine,
  afterLifting,
  weight,
  weightAsk,
}

/// One recommendation and the reasons for it. Every text is at most 300
/// characters, as the coach's request takes.
class GuideItem {
  const GuideItem(
    this.topic,
    this.what, {
    this.why,
    this.does,
    this.wont,
    this.evidence,
    this.taken,
  });

  final GuideTopic topic;

  /// What to do, in one sentence.
  final String what;

  /// Why for this person, with the figures it was worked from.
  final String? why;

  /// What they will notice, or what it does.
  final String? does;

  /// What it will not do.
  final String? wont;

  /// How strong the evidence is, in plain words.
  final String? evidence;

  /// The nutrient a dose of this supplement is logged as
  /// (coach-food-photos.md, "Supplements").
  final Nutrient? taken;

  /// As the coach's request carries it (coach-contract.md, `meals.items`):
  /// `text`, since an outcome's `what` must never appear in a request.
  Map<String, Object?> toJson() => <String, Object?>{
    'text': what,
    'why': ?why,
    'does': ?does,
    'wont': ?wont,
    'evidence': ?evidence,
  };
}

class NutritionGuide {
  const NutritionGuide({
    required this.goal,
    required this.proteinLowG,
    required this.proteinAimLowG,
    required this.proteinAimHighG,
    required this.fatLowG,
    required this.fatHighG,
    required this.items,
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

  /// The guide in reading order, the protein total first. At most 10, as
  /// the coach's request takes.
  final List<GuideItem> items;

  /// How thin the evidence under this guide is, when it is.
  final String? caveat;

  /// Each item's sentence.
  List<String> get lines => <String>[for (final GuideItem i in items) i.what];

  /// The items, by index, that suggest a supplement, with the nutrient a
  /// dose of it is logged as.
  Map<int, Nutrient> get taken => <int, Nutrient>{
    for (final (int i, GuideItem item) in items.indexed)
      if (item.taken case final Nutrient n) i: n,
  };

  GuideItem get protein => items.first;
}

/// Without a body weight, a 65 kg default (judgement), and an item asks
/// for the real one.
const double _fallbackKg = 65;

/// Protein in g/kg a day: (floor, aim low, aim high), and what the range is
/// for, in the person's words.
typedef _Protein = (double, double, double, String);

/// Building muscle, getting stronger or losing fat while lifting: Morton
/// 2018's 1.6 level-off as the floor, under its 2.2 ceiling.
const String _muscle = 'building and keeping muscle';
const _Protein _training = (1.6, 1.85, 2.15, _muscle);

/// A health or maintenance goal: 1.2–1.6 (Phillips 2016), not the athletes'
/// 1.4–2.0.
const _Protein _health = (1.2, 1.2, 1.6, 'health');

/// Over 65 with no muscle goal: 1.2 when active (Bauer 2013), with the
/// benefit Nunes 2022 found up to about 1.6.
const _Protein _older = (1.2, 1.2, 1.6, 'keeping muscle after 65');

/// Losing fat with obesity: 1.2–1.6 (Mozaffarian 2025).
const _Protein _obesity = (1.2, 1.2, 1.6, 'losing fat');

/// Losing fat while breastfeeding with no muscle or strength goal: the
/// deficit is capped small, so the health range plus the milk's share
/// (judgement; Leidy 2015 puts 1.2–1.6 as the useful range for weight loss).
const _Protein _feedingLoss = (1.2, 1.2, 1.6, 'losing fat gently');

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
/// what [intake] says of goal, height, meals, way of eating, pregnancy,
/// breastfeeding and menopause.
NutritionGuide nutritionFor(
  TrainingProfile profile, {
  required bool strengthDay,
  IntakeState? intake,
  DateTime? now,
  double? bodyKg,
}) {
  final DateTime today = now ?? clock.now();
  final double? given = bodyKg ?? profile.bodyKg;
  final bool known = given != null && given > 0;
  final double kg = known ? given : _fallbackKg;
  final String kgWords = known
      ? 'your ${_kg(kg)} kg'
      : '65 kg (a stand-in until you add your weight)';
  final int age = today.year - profile.birthYear;
  final IntakeState state = intake ?? const IntakeState();
  final NutritionGoal goal = nutritionGoalOf(state);
  final int? trimester = intakeTrimester(state);
  final bool pregnant = trimester != null;

  // A baby in the last year with no answer on feeding leaves creatine out
  // and asks.
  final Feeding? feeding = intakeFeeding(state);
  final bool feeds = feeding == Feeding.only || feeding == Feeding.partly;
  final bool feedingUnknown = intakeHadBaby(state) && feeding == null;
  // Cut out dairy for the baby: milk-free sources, and calcium and iodine
  // the guide sets.
  final bool dairyFree = feeds && intakeDairyFree(state);
  final int? babyWeeks = intakeBabyWeeks(state, today);
  // An unknown age counts as the first six months: the larger allowance is
  // the safer error for milk (judgement).
  final bool firstSix = babyWeeks == null || babyWeeks < 26;
  // Partly breast milk: about half the milk, so half the extra (judgement).
  final int extraProtein = !feeds
      ? 0
      : feeding == Feeding.partly
      ? 10
      : firstSix
      ? 20
      : 15;
  final int extraKcal = !feeds
      ? 0
      : feeding == Feeding.partly
      ? 250
      : firstSix
      ? 500
      : 400;
  final String milk = feeding == Feeding.partly
      ? 'the milk you make alongside formula or food'
      : firstSix
      ? 'the milk you make in the first six months'
      : 'the milk you make after six months';

  final num? cm = intakeNumber(state, 'body.height');
  final bool obese =
      known && cm != null && cm > 0 && kg / ((cm / 100) * (cm / 100)) >= 30;
  final bool training =
      goal != NutritionGoal.keep ||
      intakeChoices(state, 'goals.look').contains(goalStronger);
  _Protein p = switch (goal) {
    NutritionGoal.lose || NutritionGoal.loseSlowly when obese => _obesity,
    NutritionGoal.lose when feeds => _feedingLoss,
    _ when training => _training,
    _ when age >= 65 => _older,
    _ => _health,
  };
  // Peri- and postmenopause: toward 2.2 (Sims 2023).
  final bool menopause = intakeMenopause(state);
  if (menopause) p = (p.$1, p.$2, 2.2, p.$4);
  // Pregnancy: about 1.22 to week 20, 1.52 late (Stephens 2015).
  final double least = trimester == 3 ? 1.5 : 1.2;
  if (pregnant && p.$1 < least) {
    p = (least, p.$2 < least ? least : p.$2, p.$3, p.$4);
  }
  // Breastfeeding: the lactation reference intake, 1.3, as the floor.
  final double floorPerKg = feeds && p.$1 < 1.3 ? 1.3 : p.$1;

  final int floor = (floorPerKg * kg).round();
  // Rounding to 5 g must not put the aim under the floor.
  final int aimLow = _toFive(p.$2 * kg + extraProtein) < floor
      ? (floor + 4) ~/ 5 * 5
      : _toFive(p.$2 * kg + extraProtein);
  final int aimHigh = _toFive(p.$3 * kg + extraProtein);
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
  final bool plant = way == 'Vegan' || way == 'Vegetarian';
  const String weigh = 'Weigh yourself weekly under the same conditions';
  // Losing weight while breastfeeding waits until about 6 weeks (judgement;
  // the trials began at 4–8 weeks).
  final bool tooSoon = feeds && babyWeeks != null && babyWeeks < 6;
  final bool losing =
      goal == NutritionGoal.lose || goal == NutritionGoal.loseSlowly;

  final GuideItem protein = GuideItem(
    GuideTopic.protein,
    'Protein: at least $floor g a day, aiming for $aimLow–$aimHigh g.',
    why: <String>[
      '${_g(p.$2)}–${_g(p.$3)} g per kg for ${p.$4} × $kgWords',
      if (extraProtein > 0) ', plus $extraProtein g for $milk',
      if (pregnant) ', and at least $least g per kg in this trimester',
      if (menopause) ', up to 2.2 around the menopause',
      '. ',
      if (feeds)
        'The floor is 1.3 g per kg, the reference intake while '
            'breastfeeding. ',
      'Anywhere in the range is fine.',
    ].join(),
    does: feeds
        ? 'Keeps you fuller on the same food, helps you keep the muscle you '
              'have and recover between sessions, and covers the protein your '
              'milk carries.'
        : p.$4 == _muscle
        ? 'With your lifting, it lets muscle grow and recover; in a deficit '
              'it keeps the muscle you have while the fat goes.'
        : 'Keeps you fuller on the same food, and helps you keep your muscle '
              'and recover between sessions.',
    wont: goal == NutritionGoal.gain
        ? 'Protein builds nothing alone: the muscle comes from lifting, and '
              'the size from eating a little more than you burn for months.'
        : 'It won’t make you bigger: muscle grows only with lifting plus '
              'eating more than you burn. At your intake, lifting makes you '
              'stronger and firmer, not bulkier.',
    evidence: feeds
        ? 'The range rests on reviews of many trials. The extra for '
              'breastfeeding is an official reference value worked out from '
              'the protein in milk; no trial has tested protein with training '
              'while breastfeeding.'
        : pregnant
        ? 'One small study measured what pregnant women need (29 women); the '
              'rest rests on reviews.'
        : p.$4 == _muscle
        ? 'Good: in a meta-analysis of 49 trials gains levelled off around 1.6 '
              'g per kg, though where exactly is uncertain.'
        : 'Good: an expert review of many trials, a step above the basic '
              'reference intake of 0.8 g per kg.',
  );

  final List<GuideItem> items = <GuideItem>[
    protein,
    switch (meals) {
      1 => const GuideItem(
        GuideTopic.meals,
        'You eat one meal, so all of it goes in that one.',
        evidence:
            'The day’s total matters most; no trial has tested one meal a '
            'day for muscle.',
      ),
      final int n? => GuideItem(
        GuideTopic.meals,
        'Over $n meals, about ${_toFive(aimLow / n)}–'
        '${_toFive(aimHigh / n)} g in each.',
        why: 'Your $aimLow–$aimHigh g over the $n meals you eat.',
        does:
            'Even amounts through the day build a little more muscle protein '
            'than most of it at dinner.',
        evidence:
            'Small studies; the daily total is better supported than the '
            'split.',
      ),
      null => const GuideItem(
        GuideTopic.meals,
        'Split it over the meals you eat: fewer meals means bigger portions.',
        evidence: 'The day’s total matters most.',
      ),
    },
    GuideItem(
      GuideTopic.sources,
      switch (way) {
        _ when dairyFree && way != 'Vegan' =>
          'Use two or more sources, such as ${way == 'Vegetarian' ? 'eggs' : 'meat or fish, eggs'}, '
              'tofu and beans, with no dairy while you cut it out. Add it up '
              'from the labels.',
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
      why: way.isEmpty || way == 'Anything'
          ? null
          : 'Picked for how you eat: ${way.toLowerCase()}.',
      evidence: way == 'Vegan'
          ? 'Soya matched whey for muscle gain in a trial at the same '
                'protein.'
          : null,
    ),
    if (way == 'Vegan' || (feeds && plant))
      GuideItem(
        GuideTopic.b12,
        way == 'Vegan'
            ? 'Take vitamin B12: a planned vegan diet covers the rest.'
            : 'Take vitamin B12 while you breastfeed, as a vegetarian.',
        why: feeds
            ? 'Your baby gets B12 only through your milk, and a '
                  '${way.toLowerCase()} diet gives little of it.'
            : 'Plants don’t provide it.',
        does: feeds
            ? 'Prevents a deficiency that builds slowly and can harm a '
                  'breastfed baby’s development.'
            : 'Prevents a deficiency that builds slowly over years.',
        evidence: 'Official guidance.',
        taken: Nutrient.b12Ug,
      ),
    _energy(
      goal: goal,
      pregnant: pregnant,
      extraKcal: extraKcal,
      milk: milk,
      tooSoon: tooSoon,
      babyWeeks: babyWeeks,
      fatLow: fatLow,
      fatHigh: fatHigh,
    ),
    if (feedingUnknown)
      const GuideItem(
        GuideTopic.feedingAsk,
        'Say whether you are feeding your baby breast milk, and the guide '
        'fits your energy, protein and supplements to it.',
        why:
            'You had a baby in the last year. Breastfeeding takes about 500 '
            'kcal a day more and more protein, and changes what is worth '
            'taking.',
        does: 'Until then, creatine is left out.',
      ),
    if (feeds) _feedingSupplements(plant: plant),
    if (dairyFree)
      const GuideItem(
        GuideTopic.dairyFree,
        'While you cut out dairy: about 1,250 mg of calcium and 200 µg of '
        'iodine a day, from fortified plant drinks and yoghurts, tinned fish '
        'with bones, calcium-set tofu, eggs and white fish, with your '
        'breastfeeding vitamin.',
        why:
            'Milk is where most calcium and iodine in a UK diet come from, '
            'and your milk passes iodine to your baby.',
        does:
            'A breastfeeding vitamin gives about 150 µg of iodine and some '
            'calcium; food makes up the rest. The coach plans your meals '
            'milk-free and the food page counts both.',
        wont:
            'Organic plant drinks are often not fortified: check the label '
            'says calcium and iodine.',
        evidence:
            'NHS dietitians’ guidance for breastfeeding mothers avoiding '
            'cow’s milk (UH Sussex, Cambridge University Hospitals).',
        taken: Nutrient.calciumMg,
      ),
    if (feeds || pregnant)
      GuideItem(
        GuideTopic.caffeine,
        'Caffeine: at most 200 mg a day from everything (a mug of coffee is '
        'about 90, tea 55, a can of energy drink 80). No pre-workout or '
        'fat-burner products.',
        why: feeds
            ? 'Caffeine passes into your milk, and babies clear it slowly, '
                  'newborns most of all.'
            : 'The limit for pregnancy.',
        wont: 'You don’t need to cut it out.',
        evidence: feeds
            ? 'Official UK guidance; studies in babies are small, with '
                  'fussiness reported at very high intakes.'
            : 'Official UK guidance.',
      ),
    if (!pregnant && !feeds && !feedingUnknown)
      const GuideItem(
        GuideTopic.creatine,
        'Creatine: 3–5 g a day, if you like. It adds a little scale weight.',
        why: 'You lift: it adds a little to what training builds.',
        does:
            'A few more reps at the same weight over weeks. The scale rises '
            'a kilo or so, water held in muscle.',
        wont:
            'It builds nothing without the lifting, and it is not a '
            'stimulant or a hormone.',
        evidence: 'Strong: many trials, and safe long term in adults.',
        taken: Nutrient.creatineG,
      ),
    if (strengthDay)
      GuideItem(
        GuideTopic.afterLifting,
        'If you like, $feedLow–$feedHigh g of protein, such as '
        '${way == 'Vegan' ? 'soya or pea' : 'whey or soya'}, within 2 hours '
        'after lifting. It probably helps a little; it is not essential.',
        why: '0.4–0.55 g per kg × $kgWords, counted in the day’s total.',
        evidence: 'Trials point both ways; the day’s total matters more.',
      ),
    if (!pregnant)
      switch (goal) {
        _ when losing && tooSoon => const GuideItem(
          GuideTopic.weight,
          '$weigh: holding steady is the aim until about 6 weeks after the '
          'birth.',
          why: 'Feeding is still settling in.',
        ),
        _ when losing && feeds => const GuideItem(
          GuideTopic.weight,
          '$weigh: lose at most 0.5 kg a week.',
          why:
              'The pace a trial of breastfeeding mothers lost at, with their '
              'babies growing just the same.',
          wont:
              'Faster isn’t better here: if your supply drops or you are '
              'unusually tired, eat what you burn again.',
          evidence:
              'One trial, in overweight mothers feeding only breast milk: it '
              'showed this pace safe, not that faster harms. Leaner mothers '
              'should lose more slowly (judgement).',
        ),
        NutritionGoal.gain => GuideItem(
          GuideTopic.weight,
          '$weigh: aim to gain ${perWeek(0.0025, 0.005)} kg a week.',
          why: '0.25–0.5 % of $kgWords a week.',
          wont: 'Faster mostly adds fat, not muscle.',
          evidence: 'Expert review of lifters’ trials.',
        ),
        NutritionGoal.lose => GuideItem(
          GuideTopic.weight,
          '$weigh: aim to lose ${perWeek(0.005, 0.01)} kg a week.',
          why: '0.5–1 % of $kgWords a week.',
          does: 'Keeps the most muscle while the fat goes.',
          evidence: 'Expert review of trials.',
        ),
        NutritionGoal.loseSlowly => GuideItem(
          GuideTopic.weight,
          '$weigh: aim to lose ${perWeek(0.005, 0.007)} kg a week.',
          why: '0.5–0.7 % of $kgWords a week, slow enough to keep strength.',
          evidence: 'A trial in lifting athletes.',
        ),
        NutritionGoal.keep => const GuideItem(
          GuideTopic.weight,
          '$weigh: holding steady is the aim.',
          why: 'The weekly average shows whether you eat what you burn.',
        ),
      },
    if (!known)
      const GuideItem(
        GuideTopic.weightAsk,
        'Add your weight under About you in Train’s settings to fit these '
        'numbers to you.',
        why: 'Until then the numbers use 65 kg.',
      ),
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
    items: items,
  );
}

GuideItem _energy({
  required NutritionGoal goal,
  required bool pregnant,
  required int extraKcal,
  required String milk,
  required bool tooSoon,
  required int? babyWeeks,
  required int fatLow,
  required int fatHigh,
}) {
  if (pregnant) {
    return const GuideItem(
      GuideTopic.energy,
      'Eat to your appetite: no deficit while you are pregnant.',
    );
  }
  if (extraKcal > 0) {
    final String plus = 'plus about $extraKcal kcal for your milk';
    final String source = extraKcal == 500
        ? 'An official reference value: the EU’s 500 kcal for the first six '
              'months of feeding only breast milk.'
        : extraKcal == 400
        ? 'An official reference value: the US figure after six months.'
        : 'About half the full figure, a judgement for feeding partly.';
    return switch (goal) {
      NutritionGoal.lose || NutritionGoal.loseSlowly when tooSoon => GuideItem(
        GuideTopic.energy,
        'Eat what you burn $plus for now: a deficit waits until about 6 '
        'weeks after the birth.',
        why: 'Feeding is still settling in.',
        evidence:
            'The trials of losing weight while breastfeeding began at 4–8 '
            'weeks.',
      ),
      NutritionGoal.lose || NutritionGoal.loseSlowly => GuideItem(
        GuideTopic.energy,
        'Eat up to 500 kcal a day under what you burn $plus, with fat at '
        '$fatLow g or more'
        '${babyWeeks == null ? ', from 6 weeks after the birth' : ''}.',
        why:
            'Making milk burns about $extraKcal kcal a day: count it, then '
            'take at most 500 off.',
        does: 'About 0.5 kg a week, with your supply kept.',
        wont: 'No crash diet: a bigger deficit risks your supply.',
        evidence:
            'Official reference values for the milk; in two small trials milk '
            'and babies’ growth held at this deficit.',
      ),
      NutritionGoal.gain => GuideItem(
        GuideTopic.energy,
        'Let fat ($fatLow–$fatHigh g) and carbohydrate make the day about a '
        'tenth more than you burn, $plus.',
        why: 'Building muscle needs a small surplus, and $milk needs its own.',
        evidence: source,
      ),
      NutritionGoal.keep => GuideItem(
        GuideTopic.energy,
        'Eat about what you burn $plus, with fat at $fatLow–$fatHigh g and '
        'carbohydrate for the rest.',
        why: 'Making milk burns about $extraKcal kcal a day.',
        does: 'Keeps your energy and supply up while your weight holds.',
        evidence: source,
      ),
    };
  }
  return switch (goal) {
    NutritionGoal.gain => GuideItem(
      GuideTopic.energy,
      'Let fat ($fatLow–$fatHigh g) and carbohydrate make the day about a '
      'tenth more than you burn.',
      why: 'Muscle grows a little faster with a small surplus.',
      wont: 'A bigger surplus mostly adds fat.',
      evidence: 'Expert review; one small trial.',
    ),
    NutritionGoal.lose => GuideItem(
      GuideTopic.energy,
      'Eat less than you burn, enough to lose the amount below, with fat at '
      '$fatLow g or more.',
      why: 'Fat goes only when you eat less than you burn.',
    ),
    NutritionGoal.loseSlowly => GuideItem(
      GuideTopic.energy,
      'Eat a little less than you burn: a small deficit keeps your strength. '
      'Keep fat at $fatLow g or more.',
      why: 'You want to lose fat and get stronger at once.',
      evidence: 'A trial in lifting athletes.',
    ),
    NutritionGoal.keep => GuideItem(
      GuideTopic.energy,
      'Eat about what you burn, with fat at $fatLow–$fatHigh g and '
      'carbohydrate for the rest.',
      why: 'Your goal doesn’t need your weight to change.',
    ),
  };
}

GuideItem _feedingSupplements({required bool plant}) => GuideItem(
  GuideTopic.breastfeeding,
  'While you breastfeed: vitamin D 10 µg a day, iodine 150 µg a day, and '
  'oily fish once or twice a week or an algae or fish oil with about 250–375 '
  'mg of DHA and EPA.',
  why: plant
      ? 'Your milk carries what you eat, and these run short most often, '
            'iodine and DHA most of all without fish.'
      : 'Your milk carries what you eat, and these are what breastfeeding '
            'mothers most often run short of.',
  does:
      'Iodine and DHA reach your baby through your milk; vitamin D is for '
      'your own bones. Your baby needs vitamin D drops of their own.',
  wont:
      'Creatine is left out while you breastfeed: no one has measured how '
      'much reaches breast milk, and the breastfeeding drug database advises '
      'waiting.',
  evidence:
      'Official guidance (UK, US and the American Thyroid Association) and '
      'LactMed, the US breastfeeding drug database.',
);

String _kg(double kg) =>
    kg == kg.roundToDouble() ? kg.toStringAsFixed(0) : kg.toStringAsFixed(1);

String _g(double perKg) => '$perKg';

int _toFive(double grams) => (grams / 5).round() * 5;
