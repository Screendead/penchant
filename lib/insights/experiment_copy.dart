import 'dart:math';

import 'package:intl/intl.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/insights/daily_series.dart' show lateUseCutoffHour;
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/what_follows.dart';

/// Words for the plan screen, Today's strip, the suggestion and the result
/// cards. [units] says a "less" plan's limit; the other kinds name none.
class ExperimentWords {
  ExperimentWords(this.metricId, this.locale) : copy = metricCopy(metricId)!;

  final String metricId;
  final String locale;
  final MetricCopy copy;

  static String button(int weeks) => 'Test this for $weeks weeks';
  static const String suggestionHeading = 'An experiment to try';
  static const String planIt = 'Plan it';
  static const String notNow = 'Not now';
  static const String buttonNote =
      'The app picks the days at random, so a busy week or a late night '
      'can’t explain the result.';
  static const String newTag = 'New';
  static const String howLong = 'How long';
  static const String daysHeading = 'Days';
  static const String starts = 'Starts';
  static const String ends = 'Ends';
  static String daysLabel(ExperimentKind kind) =>
      kind == ExperimentKind.none ? 'None days' : 'Test days';
  static const String balance =
      'Every week has 3 or 4 of each, so weekends land on both sides.';
  static const String tellMe = 'Tell me each day';
  static const String notification = 'Notification';
  static const String notificationNote =
      'It says “Experiment, day 9 of 42” and what kind of day it is, never the '
      'habit or an amount. Turning this on asks for notifications if you '
      'haven’t allowed them for the daily reminder.';
  static const String start = 'Start experiment';
  static const String stop = 'Stop experiment';
  static const String stopTitle = 'Stop this experiment?';
  static const String stopBody =
      'The plan and its notifications are removed, and no result is worked '
      'out.';
  static const String keepGoing = 'Keep going';
  static const String resultHeading = 'Your experiment';
  static const String runOn = 'Run it 4 more weeks';
  static const String permissionDenied =
      'Notifications are off for Penchant. Turn them on in the system '
      'Settings, then try again.';
  static const String noSpread =
      'Penchant needs two weeks of this measure to say how sure each length '
      'would be.';
  static const String startsTomorrow = 'Experiment starts tomorrow';
  static const String asUsualToday = 'As usual today';
  static const String usualLegend = 'as usual';

  bool get night => copy.night;
  String get name => copy.name;
  String get nights => night ? 'nights' : 'days';
  String get swing => night ? 'night-to-night' : 'day-to-day';

  static String hour(int h) => '${h.toString().padLeft(2, '0')}:00';

  String title(String habit) => 'Test $habit and $name';

  static String _limit(ExperimentRule r, UnitWords units) =>
      units.label(r.limit ?? 0);

  /// "no Wine after 18:00", "at most 2 drinks of Wine".
  static String rule(String habit, ExperimentRule r, UnitWords units) =>
      r.kind == ExperimentKind.less
      ? 'at most ${_limit(r, units)} of $habit'
      : 'no $habit after ${experimentClock(r.fromMinutes)}';

  /// "none after 18:00", "at most 2 drinks": a test day in the legend.
  static String testLegend(ExperimentRule r, UnitWords units) =>
      r.kind == ExperimentKind.less
      ? 'at most ${_limit(r, units)}'
      : 'none after ${experimentClock(r.fromMinutes)}';

  /// Around the bold [rule].
  ({String before, String after}) body(String habit) => (
    before: 'On days chosen at random, have ',
    after:
        '. On the others, do as you normally would. Penchant compares your '
        '$name on the two kinds of ${night ? 'night' : 'day after'}.',
  );

  String bodyNote(String habit, ExperimentRule r, UnitWords units) {
    final String day = r.kind == ExperimentKind.none ? 'none day' : 'test day';
    final String broken = r.kind == ExperimentKind.less
        ? 'more than ${_limit(r, units)} of $habit on a $day'
        : 'a $habit entry after ${experimentClock(r.fromMinutes)} on a $day';
    return 'It reads what you log: $broken counts as a missed day, not a '
        'failure. You can stop at any time.';
  }

  String plusMinus(double halfWidth) => '±${_number(halfWidth, copy.decimals)}';

  String get _unitWords => copy.unit == 'min' ? 'minutes' : copy.unit;

  /// Under the length chips: how sure each would be, and what the chosen one
  /// would likely tell of the difference to expect ([finding],
  /// [ExperimentIdea.expected]).
  String spreadNote({
    required double spread,
    required double finding,
    required int weeks,
    double coverage = 1,
  }) {
    final double chosen = expectedPower(
      finding,
      spread,
      weeks,
      coverage: coverage,
    );
    final double shortest = expectedPower(
      finding,
      spread,
      experimentLengths.first,
      coverage: coverage,
    );
    final String told = chances(chosen);
    final String two = weeks != experimentLengths.first && shortest < 0.4
        ? '; ${experimentLengths.first} weeks seldom would'
        : '';
    return 'How sure the answer will be, in $_unitWords either way, from how '
        'much your $name already varies $swing '
        '(${measureAmount(spread, copy, copy.decimals, locale)}). $_expect '
        '${measureAmount(finding, copy, copy.decimals, locale)} '
        '${copy.direction(finding)} after a test day: '
        '$weeks weeks $told$two.';
  }

  // What [ExperimentIdea.expected] allows for, before its amount.
  static const String _expect =
      'Allowing for chance in what your journal found, the days the rule '
      'changes and test days not kept, expect about';

  /// How often a plan that likely would tell a difference from none.
  static String chances(double power) => power >= 0.7
      ? 'would usually tell that from no difference'
      : power >= 0.4
      ? 'would tell that from no difference about half the time'
      : power >= experimentSuggestMinPower
      ? 'would tell that from no difference about one time in three'
      : 'would seldom tell that from no difference';

  String noneOf(ExperimentPlan plan) => '${plan.noneDays} of ${plan.days}';

  String stripTitle(
    String habit,
    bool? none,
    ExperimentRule r,
    UnitWords units,
  ) => switch (none) {
    true => '${_capital(rule(habit, r, units))} today',
    false => asUsualToday,
    null => startsTomorrow,
  };

  static String _capital(String s) =>
      s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

  String stripLine(String habit, int? day, int of) => day == null
      ? '$habit and $name · $of days'
      : '$habit and $name · day $day of $of';

  String header(String habit, DateTime finished) =>
      '$habit · $name · finished ${DateFormat.MMMd(locale).format(finished)}';

  String _amount(double v) => measureAmount(v, copy, copy.decimals, locale);

  String _number(double v, int decimals) => NumberFormat.decimalPatternDigits(
    locale: locale,
    decimalDigits: decimals,
  ).format(v.abs() * copy.scale);

  // "you had no Wine after 18:00", "you kept Wine to at most 2 drinks".
  static String _kept(String habit, ExperimentRule r, UnitWords units) =>
      r.kind == ExperimentKind.less
      ? 'you kept $habit to at most ${_limit(r, units)}'
      : 'you had no $habit after ${experimentClock(r.fromMinutes)}';

  String sentence(
    String habit,
    ExperimentResult r,
    ExperimentRule rule,
    UnitWords units,
  ) {
    final String amount = _amount(r.difference);
    final String dir = copy.direction(r.difference);
    final String kept = _kept(habit, rule, units);
    if (r.clear) {
      return night
          ? 'On the nights $kept, your $name was $amount $dir than on the '
                'other nights.'
          : 'On the days after $kept, your $name was $amount $dir than after '
                'the other days.';
    }
    return night
        ? 'Can’t tell: on the nights $kept, your $name was $amount $dir, '
              'inside your usual $swing swing.'
        : 'Can’t tell: on the days after $kept, your $name was $amount $dir, '
              'inside your usual $swing swing.';
  }

  /// "Range: 2 to 22 min more", or across zero "Range: 10 min less to 22 min
  /// more".
  String range(double low, double high) {
    if (low < 0 && high > 0) {
      return 'Range: ${_amount(low)} ${copy.direction(low)} to '
          '${_amount(high)} ${copy.direction(high)}';
    }
    final bool down = high <= 0;
    final double near = down ? high : low, far = down ? low : high;
    return 'Range: ${_number(near, copy.decimals)} to ${_amount(far)} '
        '${copy.direction(down ? -1 : 1)}';
  }

  String basis(ExperimentResult r, MetricFamily? family) {
    final String each = r.noneValues == r.usualValues
        ? '${r.noneValues} of each'
        : '${r.noneValues} after test days and ${r.usualValues} as usual';
    final String gap = r.missing == 0
        ? ''
        : ' (${r.missing} had no ${family?.label ?? 'Health'} data)';
    return 'From ${r.values} $nights, $each$gap';
  }

  String shortBasis(ExperimentResult r) => 'From ${r.values} $nights';

  String kept(
    String habit,
    ExperimentResult r,
    ExperimentRule rule,
    UnitWords units,
  ) {
    if (r.missed == 0) return 'Plan kept on all ${r.days.length} days';
    final String day = rule.kind == ExperimentKind.none ? 'none' : 'test';
    final String days = r.missed == 1 ? '$day day' : '$day days';
    final String broke = rule.kind == ExperimentKind.less
        ? '$habit went over ${_limit(rule, units)}'
        : '$habit was logged after ${experimentClock(rule.fromMinutes)}';
    return 'Plan kept on ${r.kept} of ${r.days.length} days: $broke on '
        '${r.missed} $days, counted where they were planned';
  }

  static String missedLegend(String habit, ExperimentKind kind) =>
      kind == ExperimentKind.none ? '$habit on a none day' : 'rule not kept';

  /// The link tested, turned to the experiment's direction (after test days
  /// less after as-usual ones).
  String before(ExperimentPlan plan) {
    final double effect = -plan.finding.effect;
    final double a = -plan.finding.high, b = -plan.finding.low;
    final double lo = min(a, b), hi = max(a, b);
    final String range = lo < 0 && hi > 0
        ? '${_amount(lo)} ${copy.direction(lo)} to ${_amount(hi)} '
              '${copy.direction(hi)}'
        : '${_number(a.abs() < b.abs() ? a : b, copy.decimals)} to '
              '${_number(a.abs() < b.abs() ? b : a, copy.decimals)}';
    return 'Before the experiment your journal pointed to ${_amount(effect)} '
        '${copy.direction(effect)} ($range). Because the days were picked at '
        'random, this one is the stronger evidence.';
  }

  static const String tooFew =
      'Too few nights with Health data on one side to compare.';

  /// The suggestion's headline: "No Coffee after 14:00 on 21 of the next 42
  /// days".
  String suggestionTitle(
    String habit,
    ExperimentRule r,
    UnitWords units,
    int weeks,
  ) =>
      '${_capital(rule(habit, r, units))} on ${weeks * 7 ~/ 2} of the next '
      '${weeks * 7} days';

  static const String suggestionDays =
      'Penchant picks the days at random, about half of them, and shows each '
      'day’s rule on Today. On the others, do as you normally would.';

  /// What the plan would settle, and how likely it is to.
  String suggestionLearn(
    String habit,
    ExperimentIdea idea,
    UnitWords units,
    int weeks,
    double power,
  ) {
    final String side = switch (idea.source?.kind) {
      InsightKind.doseLine when idea.source?.cut != null =>
        'days with ${units.label(idea.source!.cut!)} or more of $habit',
      InsightKind.lastUseLine when idea.source?.cut != null =>
        'days with $habit at or after '
            '${experimentClock(idea.source!.cut!.round())}',
      InsightKind.dose => 'days with more $habit',
      InsightKind.lastUse => 'days with $habit later',
      _ => 'days with $habit',
    };
    final String after = night ? 'after' : 'the day after';
    return 'You’d learn whether it changes your $name. Your journal shows '
        '${_amount(idea.effect)} ${copy.direction(idea.effect)} $name $after '
        '$side. $_expect ${_amount(idea.expected)} '
        '${copy.direction(idea.expected)} after a test day; $weeks weeks '
        '${chances(power)}.';
  }

  /// Under a run-on's result: why its range is wider than the first look's.
  static String stricter(ExperimentResult r) =>
      'Judged more strictly because it ran on: its range is '
      '${_percent(r.level)} sure rather than ${_percent(experimentLevel)}, so '
      'running on can’t make chance look like a result.';

  static String _percent(double level) {
    final double p = level * 100;
    return p == p.roundToDouble()
        ? '${p.round()}%'
        : '${p.toStringAsFixed(1)}%';
  }
}

/// Why a finding card offers no plan, and what the top of Insights says when
/// it suggests none.
class ExperimentWhyNot {
  static const String _prefix = 'Can’t be tested: ';
  static const String _prefixNow = 'Can’t be tested now: ';

  static String _measure(String metricId) =>
      metricCopy(metricId)?.name ?? 'this measure';

  static const int _recentWeeks = experimentRecentDays ~/ 7;

  /// The line under a finding card that offers no plan, for [block] on
  /// [habit]'s link with [metricId]; [kind] is the plan that would test it.
  static String card(
    ExperimentBlock block,
    String habit,
    String metricId, {
    ExperimentKind? kind,
  }) =>
      switch (block) {
        ExperimentBlock.running || ExperimentBlock.putOff => _prefixNow,
        _ => _prefix,
      } +
      switch ((block, kind)) {
        // "None from 18:00" changes a day only when all of it is from then.
        (ExperimentBlock.changesNothing, ExperimentKind.none) =>
          'none of the last $experimentWindowDays days had $habit only from '
              '${experimentClock(experimentFromHour * 60)}, so “none from '
              '${experimentClock(experimentFromHour * 60)}” would change none',
        (ExperimentBlock.notLately, ExperimentKind.none) =>
          'none of the last $_recentWeeks weeks had $habit only from '
              '${experimentClock(experimentFromHour * 60)}',
        _ => _one(block, habit, metricId),
      };

  static String _one(ExperimentBlock block, String habit, String metricId) =>
      switch (block) {
        ExperimentBlock.sameDay => 'it’s about the same day',
        ExperimentBlock.otherMeasure =>
          'experiments measure sleep, heart and activity, not '
              '${_measure(metricId)}',
        ExperimentBlock.inWords => 'it’s about a measure shown in words',
        ExperimentBlock.noUnit =>
          'experiments can’t measure ${_measure(metricId)} yet',
        ExperimentBlock.withRecovery =>
          'it’s shown with the recovery after heavy days',
        ExperimentBlock.noKey =>
          'experiments need the journal key on this phone',
        ExperimentBlock.running => 'an experiment is already running',
        ExperimentBlock.tooFewDays =>
          '$habit was on under $experimentMinUseDays of the last '
              '$experimentWindowDays days, too few to draw test days from',
        ExperimentBlock.tooLate =>
          'a cut-off for $habit would fall at '
              '${experimentClock(lateUseCutoffHour * 60)} or later, too late '
              'to keep',
        ExperimentBlock.tooLittle =>
          'half a usual day of $habit rounds down to none',
        ExperimentBlock.changesNothing =>
          'the rule would change none of the last $experimentWindowDays days',
        ExperimentBlock.notLately =>
          'the rule would change none of the last $_recentWeeks weeks',
        ExperimentBlock.putOff => 'you put this experiment off',
        ExperimentBlock.tooFewValues =>
          'under $experimentSpreadMinValues values of ${_measure(metricId)} '
              'in the last $experimentWindowDays days',
        ExperimentBlock.notRecorded =>
          'no ${_measure(metricId)} recorded in the last $_recentWeeks weeks',
        ExperimentBlock.tooWeak =>
          'under ${(experimentSuggestMinPower * 100).round()}% chance of a '
              'clear answer in ${experimentLengths.last} weeks',
      };

  // [block] said of every finding at once.
  static String _all(ExperimentBlock block) => switch (block) {
    ExperimentBlock.sameDay => 'each is about the same day',
    ExperimentBlock.otherMeasure =>
      'each is about a measure other than sleep, heart or activity',
    ExperimentBlock.inWords => 'each is about a measure shown in words',
    ExperimentBlock.noUnit =>
      'each is about a measure experiments can’t measure yet',
    ExperimentBlock.withRecovery =>
      'each is shown with the recovery after heavy days',
    ExperimentBlock.tooFewDays =>
      'each habit was on under $experimentMinUseDays of the last '
          '$experimentWindowDays days',
    ExperimentBlock.tooLate =>
      'each cut-off would fall at '
          '${experimentClock(lateUseCutoffHour * 60)} or later',
    ExperimentBlock.tooLittle =>
      'half a usual day of each habit rounds down to none',
    ExperimentBlock.changesNothing =>
      'no rule would change any of the last $experimentWindowDays days',
    ExperimentBlock.notLately =>
      'no rule would change any of the last $_recentWeeks weeks',
    _ => _one(block, 'the habit', ''),
  };

  /// The top of Insights with no suggestion: why, in one line; null when
  /// [outlook] has a suggestion. [nameOf] names a habit.
  static String? top(
    ExperimentOutlook outlook, {
    required String Function(String habitId) nameOf,
    required String locale,
  }) {
    if (outlook.suggestion != null) return null;
    final ExperimentBlock? block = outlook.block;
    if (block == ExperimentBlock.noKey) {
      return 'No experiment yet: experiments need the journal key on this '
          'phone.';
    }
    if (block == ExperimentBlock.running) {
      return 'No new experiment while one is running.';
    }
    if (outlook.findings == 0) return 'No findings to test yet.';
    if (outlook.testable == 0) {
      return block == null
          ? 'None of your findings can be tested yet; each card says why.'
          : 'None of your findings can be tested yet: ${_all(block)}.';
    }
    return switch (block) {
      ExperimentBlock.putOff =>
        'The experiment you put off can be suggested again on '
            '${DateFormat.MMMd(locale).format(outlook.until!)}.',
      ExperimentBlock.tooFewValues =>
        'No experiment yet: what your findings measure has under '
            '$experimentSpreadMinValues values in the last '
            '$experimentWindowDays days.',
      ExperimentBlock.notRecorded =>
        'No experiment yet: nothing your findings measure was recorded in '
            'the last $_recentWeeks weeks.',
      _ => switch (outlook.lead) {
        final ({ExperimentIdea idea, int? weeks}) lead =>
          'No experiment worth running yet: your strongest lead, '
              '${nameOf(lead.idea.habitId)} and ${_measure(lead.idea.metricId)}, '
              'would need ${_weeks(lead.weeks)} for even a '
              '${(experimentSuggestMinPower * 100).round()}% chance of a '
              'clear answer.',
        null => 'No experiment worth running yet.',
      },
    };
  }

  static String _weeks(int? weeks) => switch (weeks) {
    null => 'more than ${experimentLeadMaxWeeks ~/ 52} years',
    final int w => 'about $w weeks',
  };

  /// "12 findings shown · 3 could be tested".
  static String count(ExperimentOutlook outlook) =>
      '${outlook.findings} finding${outlook.findings == 1 ? '' : 's'} shown · '
      '${outlook.testable} could be tested';
}
