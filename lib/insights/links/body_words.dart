// The food, training and weight comparisons in words
// (docs/design/mood/stage-2.md, 5.2). A same-day card states two plain
// shares and claims no order; a day-after card states the difference with
// the week, the month and the other habits held fixed. Sleep onset is never
// shown: the last-meal card gives shares and counts of days alone.

import 'package:intl/intl.dart';
import 'package:tracker/insights/links/body_judge.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_copy.dart';
import 'package:tracker/insights/what_follows.dart' show InsightGates;

const String foodDayCaffeineId = 'food.day.caffeine';
const String foodDayAlcoholId = 'food.day.alcohol';
const String foodDayEnergyId = 'food.day.energy';
const String foodDayLastMealId = 'food.day.lastMeal';
const String foodAfterEnergyId = 'food.after.energy';
const String trainingDaySessionId = 'training.day.session';
const String trainingDayEffortId = 'training.day.effort';
const String trainingAfterEffortId = 'training.after.effort';
const String weightDayTrendId = 'weight.day.trend';
const String weightAfterScaleId = 'weight.after.scale';

/// How many items counted as the habit judged were left out of its figures.
const String leftOutFigure = 'leftOut';

const InsightGates _gates = InsightGates();

String _percent(double share, String locale) =>
    NumberFormat.percentPattern(locale).format(share);

String _number(double v, String locale, {String pattern = '#,##0.#'}) =>
    NumberFormat(pattern, locale).format(v);

// To the nearest 10: a day's energy from logged meals is not known closer.
String _kcal(double v, String locale) =>
    '${_number((v / 10).round() * 10.0, locale)} kcal';

String _whole(double? v) => (v ?? 0).round().toString();

// A same-day comparison's own phrases. Each reads after "days":
// "62% of days [high]", "too few days [more] yet".
typedef _DayCopy = ({
  /// What was compared, before "and <habit>".
  String pair,

  /// The side stated for, after "on 62% of ".
  String high,

  /// The other side, after "against 41% of ".
  String rest,

  /// The detail's opening, without its full stop.
  String basis,

  /// The rows, for a refusal on too few of them.
  String rows,

  /// The stream, for a refusal on too little of it.
  String stream,

  /// Each side, for a refusal on too few of one.
  String more,
  String less,
});

_DayCopy _dayCopy(Link link, String locale) {
  final double cut = link.figures[cutFigure] ?? 0;
  final int n = link.units, high = link.exposed;
  final String least = _number(link.figures[leastFigure] ?? cut, locale);
  String amount(String what, String unit) => cut > 0
      ? 'days with over ${_number(cut, locale)} $unit of $what in your meals'
      : 'days with $what in your meals';
  String amountBasis(String what, String unit) =>
      'Over $n days with a meal logged, $high of them with '
      '${cut > 0 ? 'over ${_number(cut, locale)} $unit' : what}';
  return switch (link.test) {
    foodDayCaffeineId => (
      pair: 'Caffeine with meals',
      high: amount('caffeine', 'mg'),
      rest: 'the others',
      basis: amountBasis('caffeine', 'mg'),
      rows: 'days with a meal logged',
      stream: 'days with caffeine logged',
      more: 'days with more caffeine',
      less: 'days with less caffeine',
    ),
    foodDayAlcoholId => (
      pair: 'Alcohol with meals',
      high: amount('alcohol', 'g'),
      rest: 'the others',
      basis: amountBasis('alcohol', 'g'),
      rows: 'days with a meal logged',
      stream: 'days with alcohol logged',
      more: 'days with more alcohol',
      less: 'days with less alcohol',
    ),
    foodDayEnergyId => (
      pair: 'A day’s kcal',
      high: 'days when your meals came to over ${_kcal(cut, locale)}',
      rest: 'the others',
      basis:
          'Over $n days with kcal logged, $high of them over '
          '${_kcal(cut, locale)}',
      rows: 'days with kcal logged',
      stream: 'days with kcal logged',
      more: 'days with more kcal',
      less: 'days with fewer kcal',
    ),
    foodDayLastMealId => (
      pair: 'A late last meal',
      high: 'days when your last meal was closer to bed than usual',
      rest: 'the others',
      basis:
          'Over $n days with a meal time and a night from Apple Health, '
          '$high of them closer to bed',
      rows: 'days with a meal time and a night from Apple Health',
      stream: 'days with a meal time',
      more: 'days with a later last meal',
      less: 'days with an earlier last meal',
    ),
    trainingDaySessionId => (
      pair: 'Training days',
      high: 'days with a session done',
      rest: 'the other days',
      basis:
          'Over $n days since your first logged session, $high of them with '
          'a session done',
      rows: 'days since your first logged session',
      stream: 'days with a session done',
      more: 'days with a session done',
      less: 'days without a session',
    ),
    trainingDayEffortId => (
      pair: 'Session effort',
      high: 'days you trained at effort $least or above',
      rest: 'your other training days',
      basis:
          'Over $n days with a session done and its effort, $high of them at '
          '$least or above',
      rows: 'days with a session done and its effort',
      stream: 'days with a session done and its effort',
      more: 'harder sessions',
      less: 'easier sessions',
    ),
    _ => (
      pair: 'Weight trend',
      high: 'days when your weight trend was higher than a week before',
      rest: 'the others',
      basis:
          'Over $n days with a weight trend, $high of them higher than a '
          'week before',
      rows: 'days with a weight trend',
      stream: 'weigh-ins',
      more: 'days with your weight trending up',
      less: 'days with your weight not trending up',
    ),
  };
}

String _few(String what, Link link) =>
    'too few $what yet: ${_whole(link.figures[haveFigure])} of '
    '${_whole(link.figures[needFigure])}';

LinkWords _dayWords(Link link, LinkNames names) {
  final _DayCopy copy = _dayCopy(link, names.locale);
  final double? high = link.figures[highShareFigure];
  final double? rest = link.figures[restShareFigure];
  if (link.found && high != null && rest != null) {
    final bool leftOut = (link.figures[leftOutFigure] ?? 0) > 0;
    return LinkWords(
      headline:
          'You logged ${names.habit} on ${_percent(high, names.locale)} of '
          '${copy.high}, against ${_percent(rest, names.locale)} of '
          '${copy.rest}.',
      detail:
          '${copy.basis}'
          '${leftOut ? ', not counting what you also logged as '
                    '${names.habit}' : ''}. '
          'Compared within the same weekday and month, allowing for whether '
          'you logged ${names.habit} the day before.',
    );
  }
  final double? short = link.figures[shortFigure];
  final double? use = link.figures[useShareFigure];
  return LinkWords(
    headline: '${copy.pair} and ${names.habit}',
    detail: switch (link.refusal) {
      LinkRefusal.tooFewDays when short == BodyShort.days => _few(
        copy.rows,
        link,
      ),
      LinkRefusal.tooFewDays when short == BodyShort.stream => _few(
        copy.stream,
        link,
      ),
      LinkRefusal.tooFewDays when short == BodyShort.high => _few(
        copy.more,
        link,
      ),
      LinkRefusal.tooFewDays when short == BodyShort.rest => _few(
        copy.less,
        link,
      ),
      LinkRefusal.tooFewDays =>
        'too few ${copy.rows} yet to hold the weekday and month fixed',
      LinkRefusal.steady when use != null && use >= 1 =>
        'you logged ${names.habit} on every one of these days',
      LinkRefusal.steady when use != null && use <= 0 =>
        'you logged ${names.habit} on none of these days',
      LinkRefusal.entangled =>
        'too tied to the weekday to tell apart from it yet',
      LinkRefusal.needsHealth =>
        'needs when you fell asleep, from Apple Health',
      _ => linkRefusalReason(link, need: _gates.minDays),
    },
  );
}

// A day-after comparison's own phrases.
typedef _AfterCopy = ({
  /// What was compared, before "after <habit>".
  String pair,

  /// The days compared, for the detail and for a refusal on too few.
  String rows,

  /// The finding, given the habit and the difference without its sign.
  String Function(String habit, bool more, double size) headline,

  /// The detail's close, or empty.
  String basis,
});

_AfterCopy _afterCopy(Link link, String locale) => switch (link.test) {
  foodAfterEnergyId => (
    pair: 'The next day’s kcal',
    rows: 'days with kcal logged',
    headline: (String habit, bool more, double size) =>
        'The day after $habit you logged about ${_kcal(size, locale)} '
        '${more ? 'more' : 'less'} in meals.',
    basis: '',
  ),
  trainingAfterEffortId => (
    pair: 'The next day’s session effort',
    rows: 'sessions with an effort',
    headline: (String habit, bool more, double size) {
      final String points = _number(size, locale);
      return 'The day after $habit your session felt about $points '
          '${points == '1' ? 'point' : 'points'} '
          '${more ? 'harder' : 'easier'}.';
    },
    basis: ', on the 6 to 20 effort scale',
  ),
  _ => (
    pair: 'The next morning’s weigh-in',
    rows: 'morning weigh-ins',
    headline: (String habit, bool more, double size) =>
        'The morning after $habit the scale read about '
        '${_number(size, locale, pattern: '0.0')} kg '
        '${more ? 'higher' : 'lower'} than after a day without.',
    basis: ', each set against your weight trend before it',
  ),
};

LinkWords _afterWords(Link link, LinkNames names) {
  final _AfterCopy copy = _afterCopy(link, names.locale);
  final double? effect = link.effect;
  if (link.found && effect != null) {
    return LinkWords(
      headline: copy.headline(names.habit, effect > 0, effect.abs()),
      detail:
          'Over ${link.units} ${copy.rows}, ${link.exposed} of them the day '
          'after ${names.habit}${copy.basis}. Compared within the same '
          'weekday and month, with your other habits held fixed.',
    );
  }
  final int without = link.units - link.exposed;
  return LinkWords(
    headline: '${copy.pair} after ${names.habit}',
    detail: switch (link.refusal) {
      LinkRefusal.tooFewDays when link.figures.containsKey(shortFigure) => _few(
        copy.rows,
        link,
      ),
      LinkRefusal.tooFewDays when link.units < _gates.minDays =>
        'too few ${copy.rows} yet: ${link.units} of ${_gates.minDays}',
      LinkRefusal.tooFewDays when link.exposed < _gates.minExposedDays =>
        'too few ${copy.rows} the day after ${names.habit} yet: '
            '${link.exposed} of ${_gates.minExposedDays}',
      LinkRefusal.tooFewDays when without < _gates.minUnexposedDays =>
        'too few ${copy.rows} after a day without ${names.habit} yet: '
            '$without of ${_gates.minUnexposedDays}',
      LinkRefusal.tooFewDays =>
        'too few ${copy.rows} yet to hold the weekday and month fixed',
      LinkRefusal.steady => 'the same every day, so nothing to compare',
      _ => linkRefusalReason(link, need: _gates.minDays),
    },
  );
}

/// The words of every food, training and weight comparison.
LinkWords bodyWords(Link link, LinkNames names) =>
    link.direction == LinkDirection.afterHabit
    ? _afterWords(link, names)
    : _dayWords(link, names);
