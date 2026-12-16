import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/body_judge.dart';
import 'package:tracker/insights/links/body_links.dart';
import 'package:tracker/insights/links/body_words.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_family.dart';
import 'package:tracker/insights/stats.dart';

import 'body_support.dart';
import 'synthetic_person.dart';

// Each food, training and weight card and refusal as the page shows it.

const LinkNames _wine = (
  habit: 'Wine',
  unit: Unit.drink,
  locale: 'en_GB',
  hour24: true,
);
const LinkNames _coffee = (
  habit: 'Coffee',
  unit: Unit.item,
  locale: 'en_GB',
  hour24: true,
);

const String _dayBasis =
    'Compared within the same weekday and month, allowing for whether you '
    'logged Wine the day before.';
const String _afterBasis =
    'Compared within the same weekday and month, with your other habits '
    'held fixed.';

Link _day(
  String test, {
  int units = 88,
  int exposed = 40,
  Map<String, double> figures = const <String, double>{},
  LinkRefusal? refusal,
}) => Link(
  test: test,
  habitId: 'wine',
  subject: 's',
  direction: LinkDirection.sameDay,
  units: units,
  exposed: exposed,
  effect: 0.2,
  shown: 0.21,
  interval: const Interval(0.05, 0.35),
  pValue: 0.004,
  floor: bodyDayFloor,
  figures: <String, double>{
    highShareFigure: 0.62,
    restShareFigure: 0.41,
    ...figures,
  },
  refusal: refusal,
);

Link _after(
  String test,
  double effect, {
  int units = 88,
  int exposed = 40,
  Map<String, double> figures = const <String, double>{},
  LinkRefusal? refusal,
}) => Link(
  test: test,
  habitId: 'wine',
  subject: 's',
  direction: LinkDirection.afterHabit,
  units: units,
  exposed: exposed,
  effect: effect,
  interval: const Interval(0.05, 0.35),
  pValue: 0.004,
  floor: 0.1,
  figures: figures,
  refusal: refusal,
);

void main() {
  test('a same-day card states two shares, what they rest on and what was '
      'held fixed', () {
    LinkWords words = bodyWords(
      _day(
        foodDayCaffeineId,
        figures: <String, double>{cutFigure: 160, leftOutFigure: 3},
      ),
      _wine,
    );
    expect(
      words.headline,
      'You logged Wine on 62% of days with over 160 mg of caffeine in your '
      'meals, against 41% of the others.',
    );
    expect(
      words.detail,
      'Over 88 days with a meal logged, 40 of them with over 160 mg, not '
      'counting what you also logged as Wine. $_dayBasis',
    );

    words = bodyWords(
      _day(foodDayAlcoholId, figures: <String, double>{cutFigure: 0}),
      _wine,
    );
    expect(
      words.headline,
      'You logged Wine on 62% of days with alcohol in your meals, against '
      '41% of the others.',
    );
    expect(
      words.detail,
      'Over 88 days with a meal logged, 40 of them with alcohol. $_dayBasis',
    );

    words = bodyWords(
      _day(foodDayEnergyId, figures: <String, double>{cutFigure: 1847.3}),
      _wine,
    );
    expect(
      words.headline,
      'You logged Wine on 62% of days when your meals came to over 1,850 '
      'kcal, against 41% of the others.',
    );
    expect(
      words.detail,
      'Over 88 days with kcal logged, 40 of them over 1,850 kcal. $_dayBasis',
    );

    words = bodyWords(_day(foodDayLastMealId, units: 60, exposed: 29), _wine);
    expect(
      words.headline,
      'You logged Wine on 62% of days when your last meal was closer to bed '
      'than usual, against 41% of the others.',
    );
    expect(
      words.detail,
      'Over 60 days with a meal time and a night from Apple Health, 29 of '
      'them closer to bed. $_dayBasis',
    );

    words = bodyWords(
      _day(trainingDaySessionId, units: 120, exposed: 45),
      _wine,
    );
    expect(
      words.headline,
      'You logged Wine on 62% of days with a session done, against 41% of '
      'the other days.',
    );
    expect(
      words.detail,
      'Over 120 days since your first logged session, 45 of them with a '
      'session done. $_dayBasis',
    );

    words = bodyWords(
      _day(
        trainingDayEffortId,
        units: 48,
        exposed: 22,
        figures: <String, double>{cutFigure: 13.5, leastFigure: 14},
      ),
      _wine,
    );
    expect(
      words.headline,
      'You logged Wine on 62% of days you trained at effort 14 or above, '
      'against 41% of your other training days.',
    );
    expect(
      words.detail,
      'Over 48 days with a session done and its effort, 22 of them at 14 or '
      'above. $_dayBasis',
    );

    words = bodyWords(_day(weightDayTrendId, units: 150, exposed: 70), _wine);
    expect(
      words.headline,
      'You logged Wine on 62% of days when your weight trend was higher '
      'than a week before, against 41% of the others.',
    );
    expect(
      words.detail,
      'Over 150 days with a weight trend, 70 of them higher than a week '
      'before. $_dayBasis',
    );
  });

  test('a day-after card states the difference, which way, and what it '
      'rests on', () {
    LinkWords words = bodyWords(_after(foodAfterEnergyId, 243), _wine);
    expect(
      words.headline,
      'The day after Wine you logged about 240 kcal more in meals.',
    );
    expect(
      words.detail,
      'Over 88 days with kcal logged, 40 of them the day after Wine. '
      '$_afterBasis',
    );
    expect(
      bodyWords(_after(foodAfterEnergyId, -1238), _wine).headline,
      'The day after Wine you logged about 1,240 kcal less in meals.',
    );

    words = bodyWords(
      _after(trainingAfterEffortId, 1.46, units: 40, exposed: 14),
      _wine,
    );
    expect(
      words.headline,
      'The day after Wine your session felt about 1.5 points harder.',
    );
    expect(
      words.detail,
      'Over 40 sessions with an effort, 14 of them the day after Wine, on '
      'the 6 to 20 effort scale. $_afterBasis',
    );
    expect(
      bodyWords(_after(trainingAfterEffortId, -1.04), _wine).headline,
      'The day after Wine your session felt about 1 point easier.',
    );

    words = bodyWords(
      _after(weightAfterScaleId, 0.42, units: 90, exposed: 35),
      _wine,
    );
    expect(
      words.headline,
      'The morning after Wine the scale read about 0.4 kg higher than after '
      'a day without.',
    );
    expect(
      words.detail,
      'Over 90 morning weigh-ins, 35 of them the day after Wine, each set '
      'against your weight trend before it. $_afterBasis',
    );
    expect(
      bodyWords(_after(weightAfterScaleId, -1), _wine).headline,
      'The morning after Wine the scale read about 1.0 kg lower than after '
      'a day without.',
    );
  });

  test('a refusal names what was compared and says what is short', () {
    String line(Link link, [LinkNames names = _wine]) {
      final LinkWords w = bodyWords(link, names);
      return '${w.headline}: ${w.detail}';
    }

    Map<String, double> short(double which, int have, int need) =>
        <String, double>{
          shortFigure: which,
          haveFigure: have.toDouble(),
          needFigure: need.toDouble(),
        };
    const LinkRefusal few = LinkRefusal.tooFewDays;

    expect(
      line(
        _day(
          foodDayCaffeineId,
          units: 12,
          figures: short(BodyShort.days, 12, 21),
          refusal: few,
        ),
      ),
      'Caffeine with meals and Wine: too few days with a meal logged yet: 12 '
      'of 21',
    );
    expect(
      line(
        _day(
          foodDayAlcoholId,
          figures: short(BodyShort.stream, 5, 14),
          refusal: few,
        ),
      ),
      'Alcohol with meals and Wine: too few days with alcohol logged yet: 5 '
      'of 14',
    );
    expect(
      line(
        _day(
          foodDayEnergyId,
          figures: short(BodyShort.model, 6, 10),
          refusal: few,
        ),
      ),
      'A day’s kcal and Wine: too few days with kcal logged yet to hold the '
      'weekday and month fixed',
    );
    expect(
      line(
        _day(
          trainingDayEffortId,
          figures: short(BodyShort.high, 3, 7),
          refusal: few,
        ),
      ),
      'Session effort and Wine: too few harder sessions yet: 3 of 7',
    );
    expect(
      line(
        _day(
          weightDayTrendId,
          figures: short(BodyShort.rest, 4, 7),
          refusal: few,
        ),
      ),
      'Weight trend and Wine: too few days with your weight not trending up '
      'yet: 4 of 7',
    );
    expect(
      line(
        _day(
          foodDayEnergyId,
          figures: <String, double>{useShareFigure: 1},
          refusal: LinkRefusal.steady,
        ),
        _coffee,
      ),
      'A day’s kcal and Coffee: you logged Coffee on every one of these days',
    );
    expect(
      line(
        const Link(
          test: foodDayLastMealId,
          habitId: 'wine',
          subject: 'lastMeal',
          direction: LinkDirection.sameDay,
          units: 0,
          exposed: 0,
          refusal: LinkRefusal.needsHealth,
        ),
      ),
      'A late last meal and Wine: needs when you fell asleep, from Apple '
      'Health',
    );
    expect(
      line(_day(trainingDaySessionId, refusal: LinkRefusal.withinNoise)),
      'Training days and Wine: within the noise, no clear difference',
    );
    expect(
      line(_day(trainingDaySessionId, refusal: LinkRefusal.entangled)),
      'Training days and Wine: too tied to the weekday to tell apart from it '
      'yet',
    );
    expect(
      line(_day(weightDayTrendId, refusal: LinkRefusal.uneven)),
      'Weight trend and Wine: logged too unevenly over these months to tell '
      'it from a drift',
    );

    expect(
      line(
        _after(
          foodAfterEnergyId,
          0,
          units: 9,
          exposed: 0,
          figures: short(BodyShort.stream, 9, 14),
          refusal: few,
        ),
      ),
      'The next day’s kcal after Wine: too few days with kcal logged yet: 9 '
      'of 14',
    );
    expect(
      line(
        _after(trainingAfterEffortId, 0, units: 18, exposed: 6, refusal: few),
      ),
      'The next day’s session effort after Wine: too few sessions with an '
      'effort yet: 18 of 21',
    );
    expect(
      line(_after(weightAfterScaleId, 0, units: 60, exposed: 3, refusal: few)),
      'The next morning’s weigh-in after Wine: too few morning weigh-ins the '
      'day after Wine yet: 3 of 7',
    );
    expect(
      line(
        _after(foodAfterEnergyId, 0, units: 150, exposed: 150, refusal: few),
        _coffee,
      ),
      'The next day’s kcal after Coffee: too few days with kcal logged after '
      'a day without Coffee yet: 0 of 7',
    );
    expect(
      line(_after(weightAfterScaleId, 0.3, refusal: LinkRefusal.notHeld)),
      'The next morning’s weigh-in after Wine: the weekday could not be held '
      'fixed on these days yet',
    );
    expect(
      line(_after(foodAfterEnergyId, 90, refusal: LinkRefusal.tooSmall)),
      'The next day’s kcal after Wine: too small to matter',
    );
  });

  // Every link a made-up person gives, and every one a person with almost
  // nothing gives, has words: none empty, none claiming a cause, and none
  // with a number of the night.
  test('every link of a real run reads as a sentence and claims no cause', () {
    final Random r = Random(5);
    final Set<String> seen = <String>{};
    for (final int days in <int>[12, 40, 180]) {
      final SyntheticPerson person = syntheticPerson(r, days: days);
      for (final List<DailyOutcome> onsets in <List<DailyOutcome>>[
        const <DailyOutcome>[],
        nights(person, r),
      ]) {
        final StreamsReport report = streamsReport(
          contextFor(person, outcomes: onsets),
          tests: bodyLinkTests,
        );
        for (final Link link in report.links) {
          final LinkWords w = bodyTest(link.test).words(link, (
            habit: 'Wine',
            unit: Unit.drink,
            locale: 'en_GB',
            hour24: true,
          ));
          final String text = '${w.headline}: ${w.detail}';
          seen.add('${link.test} ${link.refusal?.name ?? 'found'}');
          expect(w.headline, isNotEmpty, reason: link.test);
          expect(w.detail, isNotEmpty, reason: link.test);
          expect(
            text,
            isNot(matches(RegExp('caus|because|leads to|null|NaN|Infinity'))),
            reason: text,
          );
          expect(text, isNot(contains('  ')), reason: text);
        }
      }
    }
    expect(seen.length, greaterThan(15));
  });
}
