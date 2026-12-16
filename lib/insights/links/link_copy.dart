// The streams family's shared words: the section, a refusal's reason, the
// page's comparisons a run without Health left out, and the line tying a
// link to the page's finding on the same thing. A test's own sentences are
// its own ([LinkTest.words]).

import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_family.dart';
import 'package:tracker/insights/what_follows.dart';

abstract final class StreamsWords {
  static const String heading = 'Mood, food, training and urges';
  static const String emptyTitle = 'Nothing to show yet';
  static const String emptyBody =
      'This will show what goes with each habit among your mood, meals, '
      'training, weight, urges and check-ins, once there are enough days of '
      'each to tell.';
  static const String whyNot = 'What isn’t shown, and why';
  static const String refusedHeading = 'Not enough to say';
  static const String unavailableHeading = 'Needs Apple Health';
  static const String journalOnly =
      'Running on your journal alone. Sleep, heart and activity comparisons '
      'need Apple Health.';
  static const String foot =
      'Each of these is judged among the others here, apart from the rest of '
      'Insights. They say what goes together, never why.';
}

/// Why [link] is not shown, as the clause after what was compared. [need] is
/// how many of [unit] the test asks for, for a refusal on too few.
String linkRefusalReason(
  Link link, {
  required int need,
  String unit = 'days',
}) => switch (link.refusal) {
  null => '',
  LinkRefusal.tooFewDays => 'too few $unit yet: ${link.units} of $need',
  LinkRefusal.uneven =>
    'logged too unevenly over these months to tell it from a drift',
  LinkRefusal.steady => 'too steady from day to day to compare',
  LinkRefusal.entangled =>
    'moves too closely with something else to tell them apart',
  LinkRefusal.withinNoise => 'within the noise, no clear difference',
  LinkRefusal.oneDay => 'rests on a single day',
  LinkRefusal.notHeld =>
    'the weekday could not be held fixed on these days yet',
  LinkRefusal.needsHealth => 'needs Apple Health',
  LinkRefusal.chance => 'could be chance, one of many comparisons',
  LinkRefusal.tooSmall => 'too small to matter',
};

/// What the page calls a comparison of its own family that a run without
/// Health values left out.
String unavailableLabel(Unavailable u) => switch (u.comparison) {
  'dayAfter' => 'What follows each habit the next day',
  'hoursAfter' => 'The hours after a use',
  'beforeUse' => 'Sleep and heart before a day’s use',
  'hourBefore' => 'Heart rate in the hour before a use',
  'recovery' => 'The nights after a heavy day',
  'payoff' => 'Sleep and heart since a habit fell',
  'shifts' => 'Measures that changed and stayed changed',
  _ => u.comparison,
};

String unavailableReason(Unavailable u) => switch (u.need) {
  HealthNeed.dailyValues =>
    'Needs Apple Health’s daily values: sleep, heart, activity and State of '
        'Mind.',
  HealthNeed.heartRateAndWaking =>
    'Needs heart rate from Apple Health, and when you woke.',
};

/// For a found [link] whose test names an outcome of the page's family that
/// measures the same thing ([LinkTest.echoes]): whether the page shows a
/// finding for the same habit there, and which way it runs. Null when the
/// page shows none.
String? linkEchoLine(Link link, LinkTest test, InsightsReport report) {
  final double? effect = link.effect;
  if (!link.found || effect == null || effect == 0) return null;
  for (final LinkEcho echo in test.echoes) {
    if (echo.subject != link.subject) continue;
    for (final HabitFinding f in report.findings) {
      if (f.habitId != link.habitId ||
          f.metricId != echo.metricId ||
          f.kind != echo.kind ||
          f.lagDays != insightsLagDays ||
          f.effect == 0) {
        continue;
      }
      return f.effect.sign == effect.sign
          ? 'The same shows in ${echo.source}.'
          : 'It runs the other way in ${echo.source}.';
    }
  }
  return null;
}
