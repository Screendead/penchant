import 'dart:convert';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/category.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/habit_strength.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/diagnostics/insights_capture.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/health_source.dart' as hs;
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_copy.dart';
import 'package:tracker/insights/links/link_family.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/links/link_week.dart';
import 'package:tracker/insights/links/streams_from.dart';
import 'package:tracker/insights/report_codec.dart';
import 'package:tracker/insights/stats.dart';
import 'package:tracker/insights/what_follows.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/insights_session.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/nutrients.dart';

import '../../fakes.dart';
import '../../insights_harness.dart';
import 'planted.dart';
import 'synthetic_person.dart';

Link _link(
  String habit, {
  double? p,
  double effect = 1,
  double? shown,
  double floor = 0.5,
  LinkRefusal? refusal,
}) => Link(
  test: 't',
  habitId: habit,
  subject: 's',
  direction: LinkDirection.sameDay,
  units: 40,
  exposed: 20,
  effect: p == null ? null : effect,
  shown: shown,
  interval: p == null ? null : const Interval(0.2, 1.8),
  pValue: p,
  floor: floor,
  refusal: refusal,
);

Mood _mood(String id, DateTime at, Map<String, Object?> content) => Mood(
  id: id,
  ownerID: 'u',
  createdAt: Timestamp.fromDate(at),
  content: MoodContent.read(content),
);

Map<String, Object?> _feeling(String family) => <String, Object?>{
  feelingFamilyField: family,
};

void main() {
  group('the family step', () {
    test('judges its links alone: chance, then the floor, both ways the card '
        'could state it', () {
      final ({List<Link> links, double? cutoff}) judged = judgeLinks(<Link>[
        _link('clear', p: 0.001),
        _link('small', p: 0.002, effect: 0.3),
        _link('statedSmall', p: 0.002, shown: 0.2),
        _link('statedOtherWay', p: 0.002, shown: -2),
        _link('noise', p: 0.4, refusal: LinkRefusal.withinNoise),
        _link('thin', refusal: LinkRefusal.tooFewDays),
        for (int i = 0; i < 20; i++) _link('filler$i', p: 0.5 + i / 50),
        _link('lone', p: 0.04),
      ]);
      LinkRefusal? of(String habit) =>
          judged.links.singleWhere((Link l) => l.habitId == habit).refusal;
      expect(of('clear'), isNull);
      expect(of('small'), LinkRefusal.tooSmall);
      expect(of('statedSmall'), LinkRefusal.tooSmall);
      expect(of('statedOtherWay'), LinkRefusal.tooSmall);
      // Fitted and refused for its noise: it stays so, and counts.
      expect(of('noise'), LinkRefusal.withinNoise);
      expect(of('thin'), LinkRefusal.tooFewDays);
      // Clear at 5% alone, not among 26.
      expect(of('lone'), LinkRefusal.chance);
      expect(judged.cutoff, closeTo(4 * 0.1 / 26, 1e-12));
    });

    test('an archived habit is never reported on or counted', () {
      final SyntheticPerson person = syntheticPerson(Random(1), days: 30);
      final StreamsReport report = streamsReport(
        contextFor(person, skip: const <String>{'wine'}),
        tests: const <LinkTest>[plantedTest],
      );
      expect(report.links.map((Link l) => l.habitId).toSet(), <String>{
        'coffee',
        'snack',
      });
      expect(report.tested, 2);
      expect(report.unavailable, needsHealth);
    });
  });

  test('the week joins the page’s machinery as a column on a made-up '
      'person, and a finding that did not hold it is refused', () {
    final SyntheticPerson person = syntheticPerson(Random(6));
    // A planted link: mood is lower the day after Wine.
    final DailyHabitSeries habits = DailyHabitSeries.fromUses(person.uses);
    final List<MoodMoment> moods = <MoodMoment>[
      for (final MoodMoment m in person.streams.moods)
        habits.lateDayTotal('wine', addDays(m.day, -1)) > 0
            ? (
                at: m.at,
                day: m.day,
                valence: m.valence - 0.5,
                energy: m.energy,
                source: m.source,
                overall: m.overall,
                habitId: m.habitId,
                odds: m.odds,
                promptedAt: m.promptedAt,
              )
            : m,
    ];
    final Map<DateTime, double> valence = moodDays(
      drawnMoods(moods, through: person.through),
    ).valence;
    final OutcomeSeries outcomes = OutcomeSeries.fromOutcomes(<DailyOutcome>[
      for (final MapEntry<DateTime, double> d in valence.entries)
        DailyOutcome(date: d.key, metricId: 'v', value: d.value),
    ]);
    final HabitInsight wine = whatFollows(
      habits: habits,
      outcomes: outcomes,
      metricId: 'v',
      from: personStart,
      through: person.through,
      conditions: <DayCondition>[
        usualOnWeekday(valence, from: personStart, through: person.through),
      ],
    ).firstWhere((HabitInsight i) => i.habitId == 'wine');
    expect(wine, isA<HabitFinding>());
    expect((wine as HabitFinding).heldFixed, contains(weekdayConditionId));
    Link as({required Set<String> mustHold}) => linkOfInsight(
      wine,
      test: 'mood.after.use',
      subject: 'valence',
      direction: LinkDirection.afterHabit,
      floor: 0.1,
      mustHold: mustHold,
    );
    expect(as(mustHold: const <String>{weekdayConditionId}).found, isTrue);
    final Link unheld = as(mustHold: const <String>{'somethingElse'});
    expect(unheld.refusal, LinkRefusal.notHeld);
    expect(unheld.pValue, isNotNull);
    expect(unheld.checks.single.pass, isFalse);
  });

  test('a habit that is itself alcohol or caffeine is named, so a meal’s '
      'figure for the same substance is not set against it', () {
    final ({List<String> alcohol, List<String> caffeine}) got =
        habitSubstances(<Vice>[
          fakeVice('wine', name: 'Wine'),
          fakeVice('walk', name: 'Walk'),
          Vice(
            id: 'flat-white',
            name: 'Flat white',
            unit: Unit.item,
            ownerID: 'u',
            createdAt: Timestamp.fromMillisecondsSinceEpoch(0),
            archived: false,
            category: ViceCategory.caffeine,
          ),
          Vice(
            id: 'nightcap',
            name: 'Nightcap',
            unit: Unit.item,
            ownerID: 'u',
            createdAt: Timestamp.fromMillisecondsSinceEpoch(0),
            archived: false,
            strength: const HabitStrength.alcohol(
              unit: StrengthUnit.ukUnit,
              servingMl: 50,
            ),
          ),
        ]);
    expect(got.caffeine, <String>['flat-white']);
    expect(got.alcohol, contains('nightcap'));
    expect(got.alcohol.contains('walk'), isFalse);
  });

  test('a result of the page’s machinery becomes a link sized as the page '
      'sizes it', () {
    const HabitFinding dose = HabitFinding(
      habitId: 'wine',
      metricId: 'private',
      lagDays: 1,
      usableDays: 40,
      exposedDays: 40,
      raw: null,
      kind: InsightKind.dose,
      step: 2,
      effect: -0.1,
      interval: Interval(-0.16, -0.04),
      standardized: 0.4,
      pValue: 0.002,
      spread: 3,
    );
    final Link link = linkOfInsight(
      dose,
      test: 'mood.after.amount',
      subject: 'valence',
      direction: LinkDirection.afterHabit,
      floor: 0.1,
    );
    // Across the habit's interquartile range of days, as typicalEffect.
    expect(link.effect, closeTo(typicalEffect(dose), 1e-12));
    expect(link.interval!.low, closeTo(-0.24, 1e-12));
    expect(link.size, closeTo(1.5, 1e-12));
    expect(link.found, isTrue);
    final Link refused = linkOfInsight(
      const HabitRefusal(
        habitId: 'wine',
        metricId: 'private',
        lagDays: 1,
        usableDays: 9,
        exposedDays: 2,
        raw: null,
        reason: RefusalReason.tooFewDays,
      ),
      test: 'mood.after.use',
      subject: 'valence',
      direction: LinkDirection.afterHabit,
      floor: 0.1,
    );
    expect(refused.refusal, LinkRefusal.tooFewDays);
    expect(refused.pValue, isNull);
    expect(refused.units, 9);
  });

  test('a report keeps its streams family through the codec, and a link’s '
      'card says whether the page’s own measure agrees', () {
    final ({List<ViceActivity> activities, List<hs.DailyOutcome> health}) j =
        insightsJournal();
    final InsightsReport report = computeInsights(
      InsightsInput.from(
        activities: j.activities,
        health: j.health,
        today: insightsToday,
        streams: const InsightStreams(),
      ),
      tests: const <LinkTest>[plantedTest],
    );
    InsightsView view(InsightsReport r) => (
      health: HealthReady(j.health),
      result: InsightsComputed(r),
      hoursPending: false,
      updating: false,
    );
    final List<int> bytes = encodeInsightsView(view(report))!;
    final InsightsReport back =
        (decodeInsightsView(bytes)!.result! as InsightsComputed).report;
    expect(encodeInsightsView(view(back)), bytes);
    final Link coffee = back.streams!.links.firstWhere(
      (Link l) => l.habitId == 'coffee' && l.found,
    );
    expect(coffee.figures, const <String, double>{
      'withMean': 5,
      'withoutMean': 3,
    });
    expect(coffee.interval!.low, 1);
    // Coffee costs deep sleep in this journal; the planted link runs up.
    expect(
      report.findings.any(
        (f) => f.habitId == 'coffee' && f.metricId == 'sleepDeep',
      ),
      isTrue,
    );
    expect(
      linkEchoLine(coffee, plantedTest, back),
      'It runs the other way in the planted echo.',
    );
    final Link tea = back.streams!.links.firstWhere(
      (Link l) => l.habitId == 'tea' && l.found,
    );
    expect(linkEchoLine(tea, plantedTest, back), isNull);
  });

  test('a Full bundle carries the streams the engine read, and reads back a '
      'bundle from before them', () {
    final SyntheticPerson person = syntheticPerson(Random(2), days: 20);
    final EngineInputs inputs = EngineInputs(
      activities: insightsJournal().activities,
      health: insightsJournal().health,
      samples: const {},
      today: insightsToday,
      archived: '',
      events: const [],
      streams: person.streams,
    );
    final Object? json = jsonDecode(jsonEncode(engineInputsOut(inputs)));
    expect(engineInputsIn(json), inputs);
    final Map<String, Object?> before = <String, Object?>{
      ...json! as Map<String, Object?>,
      'format': 1,
    }..remove('streams');
    expect(engineInputsIn(before).streams, isNull);
  });

  group('the app’s records as streams', () {
    test('a mood log is placed by how it came to be made', () {
      final DateTime late = DateTime(2026, 12, 2, 1, 30);
      final ViceActivity entry = fakeActivity(
        'coffee',
        1,
        DateTime(2026, 12, 1, 19),
      );
      final List<MoodMoment> got = moodMomentsFrom(
        <Mood>[
          _mood('self', DateTime(2026, 12, 1, 10), <String, Object?>{
            moodFeelingsField: <Object?>[_feeling('joy')],
          }),
          _mood('random', late, <String, Object?>{
            moodFeelingsField: <Object?>[_feeling('joy')],
            moodPromptedField: true,
            moodPromptKindField: 'checkIn',
            moodOddsField: 0.25,
            moodPromptedAtField: late
                .subtract(const Duration(minutes: 5))
                .millisecondsSinceEpoch,
          }),
          _mood('sheet', DateTime(2026, 12, 1, 19), <String, Object?>{
            moodFeelingsField: <Object?>[_feeling('joy')],
            moodViaField: 'entrySheet',
            moodActivityField: entry.id,
          }),
          _mood('asked', DateTime(2026, 12, 1, 20), <String, Object?>{
            moodFeelingsField: <Object?>[_feeling('joy')],
            moodPromptedField: true,
            moodPromptKindField: 'entry',
            moodAboutField: <Object?>[moodHabitTag('tea')],
          }),
          _mood('overall', DateTime(2026, 12, 2, 0, 20), <String, Object?>{
            moodFeelingsField: <Object?>[_feeling('joy')],
            moodSpanField: 'today',
            moodDayField: '2026-12-01',
          }),
          _mood('lateAnswer', DateTime(2026, 12, 1, 21), <String, Object?>{
            moodFeelingsField: <Object?>[_feeling('sadness')],
            moodPromptedField: true,
            moodPromptKindField: 'checkIn',
            moodPromptedAtField: DateTime(
              2026,
              12,
              1,
              10,
            ).millisecondsSinceEpoch,
          }),
          _mood('cantSay', DateTime(2026, 12, 1, 12), <String, Object?>{
            moodCantSayField: true,
          }),
          _mood('miss', DateTime(2026, 12, 1, 13), <String, Object?>{
            moodKindField: 'unanswered',
            moodPromptKindField: 'checkIn',
            moodPromptedAtField: 1,
            moodOddsField: 0.5,
          }),
          Mood(
            id: 'locked',
            ownerID: 'u',
            createdAt: Timestamp.fromDate(DateTime(2026, 12, 1, 14)),
          ),
        ],
        journal: <ViceActivity>[entry],
      );
      expect(got.map((MoodMoment m) => m.source), <MoodSource>[
        MoodSource.self,
        MoodSource.checkIn,
        MoodSource.entry,
        MoodSource.entry,
        MoodSource.self,
        MoodSource.checkIn,
      ]);
      // A feeling after midnight belongs to the evening before, as a use
      // does; a log about a day, to that day.
      expect(got[1].day, DateTime(2026, 12, 1));
      expect(got[1].odds, 0.25);
      expect(got[1].promptedAt, late.subtract(const Duration(minutes: 5)));
      expect(moodAtDrawnMoment(got[1]), isTrue);
      // Answered at 21:00 to a prompt that came at 10:00: a moment chosen.
      expect(got[5].source, MoodSource.checkIn);
      expect(moodAtDrawnMoment(got[5]), isFalse);
      expect(got[2].habitId, 'coffee');
      expect(got[3].habitId, 'tea');
      expect(got[4].overall, isTrue);
      expect(got[4].day, DateTime(2026, 12, 1));
      expect(got.every((MoodMoment m) => m.valence.abs() <= 1), isTrue);
      final ({Map<DateTime, double> valence, Map<DateTime, double> energy})
      days = moodDays(drawnMoods(got, through: DateTime(2026, 12, 1)));
      // Only the moment the app drew makes the day's series.
      expect(days.valence.keys, <DateTime>[DateTime(2026, 12, 1)]);
      expect(days.valence.values.single, got[1].valence);
    });

    test('a meal gives a row per item, says which habit an item is also an '
        'entry of, and keeps a meal with no items by its time', () {
      MealItem item(String name, Nutrients n, {List<ItemCount>? counts}) =>
          MealItem(
            name: name,
            amount: 1,
            unit: AmountUnit.serving,
            est: true,
            nutrients: n,
            counts: counts,
          );
      LoggedMeal meal(MealEntry e) => LoggedMeal(e, createdAt: e.at, id: 'm');
      final DateTime day = DateTime(2026, 12, 1);
      final List<FoodItem> got = foodItemsFrom(<LoggedMeal>[
        meal(
          MealEntry(
            day: day,
            time: '19:30',
            text: 'dinner',
            at: day,
            items: <MealItem>[
              item(
                'stew',
                const Nutrients(<Nutrient, double>{Nutrient.kcal: 600}),
              ),
              item(
                'glass',
                const Nutrients(<Nutrient, double>{Nutrient.alcoholG: 14}),
                counts: const <ItemCount>[
                  ItemCount(habit: 'wine', amount: 1, entry: 'e1'),
                ],
              ),
            ],
          ),
        ),
        meal(
          MealEntry(
            day: day,
            time: '08:05',
            text: 'toast',
            at: day,
            items: const [],
          ),
        ),
        meal(
          MealEntry(
            day: day,
            text: '',
            at: day,
            items: const [],
            via: MealVia.tap,
          ),
        ),
      ]);
      expect(got, hasLength(3));
      expect(got[0].minutes, 19 * 60 + 30);
      expect(got[0].kcal, 600);
      expect(got[0].alcoholG, isNull);
      expect(foodCountsAs(got[1], 'wine'), isTrue);
      expect(foodCountsAs(got[1], 'win'), isFalse);
      expect(foodCountsAs(got[0], 'wine'), isFalse);
      expect(got[2].minutes, 8 * 60 + 5);
      expect(got[2].kcal, isNull);
    });
  });
}
