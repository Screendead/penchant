import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/habit_line.dart';
import 'package:tracker/data/habit_strength.dart';
import 'package:tracker/data/trend_breakdowns.dart';
import 'package:tracker/data/urge.dart';
import 'package:tracker/data/usage_series.dart';
import 'package:tracker/providers/urge_provider.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/vice_activity_history_provider.dart';
import 'package:tracker/trends/hour_ring.dart';
import 'package:tracker/trends/pane_fill.dart';
import 'package:tracker/trends/trends_chart.dart';
import 'package:tracker/trends/trends_day.dart';
import 'package:tracker/trends/trigger_bars.dart';
import 'package:tracker/trends/weekday_grid.dart';
import 'package:tracker/widgets/bead_painter.dart';
import 'package:tracker/widgets/circle_button.dart';
import 'package:tracker/widgets/info_box.dart';
import 'package:tracker/widgets/pill_toggle.dart';

// What the chart counts: the habit's own amounts, their cost at its price, or
// its strength's units.
enum TrendsView { count, spend, units }

typedef TrendsSelection = ({
  String? viceID,
  int rangeDays,
  int stepDays,
  int pickedWindow,
  bool comparing,
  List<String> compared,
  TrendsView view,
  bool healthOn,
  String? healthMetric,
});

// What the chart shows for one habit and range, once its entries are in.
typedef TrendsSeries = ({
  UsageRange range,
  List<ViceActivity> activities,
  List<double> totals,
  List<double> smoothed,
  int window,
  UsageStats stats,
  HourProfile hours,
  WeekdayHours week,
  TriggerShares triggers,
});

// A sheet controller's moves, passed on outside a build. The sheet resets its
// extent while it builds when its peek size changes (a resized window, a new
// text size), and widgets beside or above it may not be marked dirty then.
class SheetPosition extends ChangeNotifier {
  SheetPosition(this.controller) {
    controller.addListener(_moved);
  }

  final DraggableScrollableController controller;
  bool _scheduled = false;
  bool _disposed = false;

  void _moved() {
    final SchedulerBinding binding = SchedulerBinding.instance;
    if (binding.schedulerPhase != SchedulerPhase.persistentCallbacks) {
      notifyListeners();
      return;
    }
    if (_scheduled) {
      return;
    }
    _scheduled = true;
    binding.addPostFrameCallback((_) {
      _scheduled = false;
      if (!_disposed) {
        notifyListeners();
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    controller.removeListener(_moved);
    super.dispose();
  }
}

// Trends: a sheet over Today that rises from its strip at the end of the page
// (TrendsStrip), a sparkline of the chosen habit, to one habit's totals over
// a range; Today takes it away once it is back down. Beside Today in the
// split view it is a pane, always open, and a day picked on its chart goes to
// Today's dial instead of opening in the pane. All three keep their selection
// in the same page storage, so a resize across the split keeps it.
class TrendsSheet extends ConsumerStatefulWidget {
  static const Key dayGrowKey = ValueKey<String>('trendsDayGrow');

  const TrendsSheet({
    super.key,
    required DraggableScrollableController this.controller,
    required this.minSize,
    required this.habits,
    required this.marks,
    this.rises = true,
    this.focusClose = false,
  }) : onOpenDay = null;

  const TrendsSheet.pane({
    super.key,
    required this.habits,
    required this.marks,
    required ValueChanged<DateTime> this.onOpenDay,
  }) : controller = null,
       minSize = 1,
       rises = false,
       focusClose = false;

  // Opens as soon as it is there; not while a finger is pulling it up.
  final bool rises;
  // Opened from the keyboard, so Close takes the focus.
  final bool focusClose;
  // Null for the pane.
  final DraggableScrollableController? controller;
  // The peek, as a share of the height the sheet can take.
  final double minSize;
  // Every habit in chip order: in use first, then archived, each oldest first.
  final List<Vice> habits;
  final Map<String, HabitMark> marks;
  // The pane's way to show a day.
  final ValueChanged<DateTime>? onOpenDay;

  static const String title = 'Trends';
  static const String openHint = 'Opens Trends';
  static const String closeLabel = 'Close Trends';
  static const String spentWeek = 'Spent, last 7 days';
  static const String spentRange = 'Spent in all';
  static String unitsWeek(HabitStrength strength) =>
      '${_capital(strength.noun)}, last 7 days';
  static String unitsRange(HabitStrength strength) =>
      '${_capital(strength.noun)} in all';
  static String _capital(String words) =>
      '${words[0].toUpperCase()}${words.substring(1)}';
  static const String shorterAverage = 'Shorter average';
  static const String longerAverage = 'Longer average';
  static const List<int> ranges = <int>[7, 30, 90, 365];
  static const Duration _move = Duration(milliseconds: 320);

  // The mock-up's peek: 127 pt at the default text size, padded 16 above and
  // 22 at the sides, the sparkline 44 tall from 58 down, and 25 below it. The
  // home indicator overlaps those 25, as it does in the mock-up.
  static const double peekTop = DialSpace.m;
  static const double _peekSide = 22;
  static const double _sparkGap = 1;
  static const double sparkHeight = 44;
  static const double _peekBottom = 25;
  // A wide pane centres its content at this width: wide enough for a
  // fullscreen window's chart, narrow enough that its days still read across.
  static const double paneContentWidth = 1100;

  // The pane's chart takes the height its other content leaves, up to this.
  static const double paneChartMax = 640;

  // The peek's height: its two lines of text at the device's text size and
  // the sparkline under them.
  static double peekHeight(BuildContext context) {
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    return peekTop +
        // The taller column: the 17 pt number on a 25 pt line, 4, a 12 pt
        // caption.
        scaler.scale(25) +
        4 +
        scaler.scale(12).ceilToDouble() +
        _sparkGap +
        sparkHeight +
        _peekBottom;
  }

  // What was last chosen, kept for as long as the session.
  static TrendsSelection? selection(BuildContext context) =>
      PageStorage.maybeOf(context)?.readState(context, identifier: _storageID)
          as TrendsSelection?;
  static const String _storageID = 'TrendsSheet.selection';

  static Vice chosen(List<Vice> habits, String? viceID) => habits.firstWhere(
    (Vice v) => v.id == viceID,
    orElse: () =>
        habits.firstWhere((Vice v) => !v.archived, orElse: () => habits.first),
  );

  // 0 at the peek, 1 fully open.
  static double openness(DraggableScrollableController c, double minSize) =>
      c.isAttached && minSize < 1
      ? ((c.size - minSize) / (1 - minSize)).clamp(0.0, 1.0)
      : 0;

  static Future<void> moveTo(
    BuildContext context,
    DraggableScrollableController c,
    double size,
  ) async {
    if (!c.isAttached) {
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      c.jumpTo(size);
      await WidgetsBinding.instance.endOfFrame;
    } else {
      await c.animateTo(size, duration: _move, curve: DialMotion.enter);
    }
  }

  static String rangeLabel(int days) => days == 365 ? '1Y' : '${days}D';

  static String rangeSpoken(int days) =>
      days == 365 ? '1 year' : '${formatCount(days)} days';

  static String chipLabel(Vice vice) =>
      vice.archived ? '${vice.name}, archived' : vice.name;

  static String averageLabel(int window, int stepDays) => window > 1
      ? 'Average over ${formatCount(window)} '
            '${stepDays == 1 ? 'days' : 'weeks'}'
      : 'No average line';

  static String peekLabel(Vice vice, int days, double? perDay) =>
      '$title. ${vice.name}, last ${formatCount(days)} days'
      '${perDay == null ? '' : ': ${formatAverage(perDay)} ${vice.units.plural} a day'}';

  // In the pane a tapped day moves Today's dial beside it.
  static String hint(int stepDays, {bool pane = false}) => stepDays != 1
      ? 'Drag across the chart to read a week.'
      : pane
      ? 'Drag across the chart to read a day. Tap a day to show it on the dial.'
      : 'Drag across the chart to read a day. Tap a day to open its dial.';

  // Said when the pane hands a day to Today's dial, which a screen reader's
  // focus on the chart does not reach.
  static String shownOnDial(DateTime day) => 'The dial shows ${formatDay(day)}';

  static String whenTitle(
    HourProfile p, {
    required bool alwaysUse24HourFormat,
  }) {
    String at(int hour) => formatTime(
      DateTime(2000, 1, 1, hour),
      alwaysUse24HourFormat: alwaysUse24HourFormat,
    );
    return 'Mostly ${at(p.busiestStart)}–${at((p.busiestStart + 3) % 24)}';
  }

  static String whenBody(Vice vice, UsageRange range, HourProfile p) {
    final int days = min(range.days, hourProfileMaxDays);
    return 'When ${vice.name} happens, over the last ${formatCount(days)} '
        'days. ${p.beforeNoonPercent}% of it before noon.';
  }

  static const String compareLabel = 'Compare';
  static const String healthLabel = 'Health';
  static const String countLabel = 'Count';
  static const String spendLabel = 'Spend';
  static const String unitsLabel = 'Units';

  // Under the Units tiles when some entries in the range could not count.
  static String noStrength(int entries) =>
      '${formatCount(entries)} ${pluralWord(entries, one: 'entry', other: 'entries')} '
      'had no strength, so ${entries == 1 ? 'it counts' : 'they count'} '
      'nothing here. Set a usual strength on the habit, or one on the entry.';

  // Under a chart whose buckets are not the line's period.
  static String lineElsewhere(HabitLine line) =>
      'Your line, ${line.short}, shows in the by-'
      '${line.period.name} view.';
  static const String triggersTitle = 'What set it off';

  static String healthNote(HealthState? state) => switch (state) {
    null => 'Reading Health…',
    HealthReady() => 'Health has nothing for this range.',
    HealthNotConnected() => 'Connect Health in Insights to draw it here.',
    HealthLocked() => 'Health is locked until this iPhone is unlocked.',
    _ => 'Health could not be read.',
  };

  static String triggersBody(Vice vice) =>
      'Entries of ${vice.name} you tagged, split by area.';

  // The Health measures Trends can draw: each with a name and a level it can
  // print. Mood is said in words, never numbers, so it is left out.
  static List<String> healthMetrics(Iterable<DailyOutcome> values) {
    final Set<String> there = <String>{for (final v in values) v.metricId};
    return <String>[
      for (final HealthMetric m in HealthMetric.values)
        if (there.contains(m.id) && !(metricCopy(m.id)?.inWords ?? true)) m.id,
    ];
  }

  static String healthName(String metricId) {
    final String name = metricCopy(metricId)!.name;
    return '${name[0].toUpperCase()}${name.substring(1)}';
  }

  static String Function(double) healthFormat(String metricId) {
    final MetricCopy c = metricCopy(metricId)!;
    final NumberFormat f = NumberFormat.decimalPatternDigits(
      locale: formatLocale,
      decimalDigits: c.decimals,
    );
    final String unit = c.scale == 100 ? '%' : c.unit;
    return (double v) => unit.isEmpty
        ? f.format(v * c.scale)
        : unit == '%'
        ? '${f.format(v * c.scale)}%'
        : '${f.format(v * c.scale)} $unit';
  }

  // Each compared habit is another range query.
  static const int maxCompared = 3;

  static String compareChipLabel(Vice vice) =>
      'Compare with ${chipLabel(vice)}';

  static String weekTitle(WeekdayHours w) =>
      'Most on ${DateFormat.EEEE(formatLocale).format(DateTime(2024, 1, 1 + w.busiestDay))}s';

  static String weekBody(Vice vice, UsageRange range) =>
      'An average week of ${vice.name}, by day and hour, over the last '
      '${formatCount(min(range.days, hourProfileMaxDays))} days.';

  static const String whenEmptyTitle = 'Nothing in this range';
  static const String whenEmptyBody = 'Entries show here by hour of day.';

  @override
  ConsumerState<TrendsSheet> createState() => _TrendsSheetState();
}

class _TrendsSheetState extends ConsumerState<TrendsSheet> {
  String? viceID;
  int rangeDays = 30;
  int stepDays = 1;
  int pickedWindow = defaultWindow(1);
  bool comparing = false;
  TrendsView view = TrendsView.count;
  bool healthOn = false;
  String? healthMetric;
  // Habits drawn over the chosen one, in the order picked.
  List<String> compared = const <String>[];
  // The bucket the readout describes; null is the newest.
  int? cursor;
  DateTime? openDay;
  // Where in the panel the opened day grows from: its point's place on the
  // chart's x axis, near the chart's height.
  Alignment _dayOrigin = Alignment.center;

  List<ViceActivity>? _bucketed;
  UsageRange? _bucketedRange;
  List<double> _totals = const <double>[];
  // The last series shown, kept on screen while another range of the same
  // habit loads: a new range is a new query, which starts with no value, and
  // a spinner in the chart's place would end the morph into it.
  ({String viceID, TrendsSeries series, List<TrendsOverlay> overlays})? _shown;
  final Map<
    String,
    ({List<ViceActivity> activities, UsageRange range, List<double> totals})
  >
  _overlayTotals =
      <
        String,
        ({List<ViceActivity> activities, UsageRange range, List<double> totals})
      >{};

  @override
  void initState() {
    super.initState();
    if (TrendsSheet.selection(context) case final TrendsSelection saved) {
      viceID = saved.viceID;
      rangeDays = saved.rangeDays;
      stepDays = saved.stepDays;
      pickedWindow = saved.pickedWindow;
      comparing = saved.comparing;
      compared = saved.compared;
      view = saved.view;
      healthOn = saved.healthOn;
      healthMetric = saved.healthMetric;
    }
    if (widget.rises) {
      SchedulerBinding.instance.addPostFrameCallback((_) => _open());
    }
  }

  void _update(VoidCallback change) {
    setState(change);
    final TrendsSelection selection = (
      viceID: viceID,
      rangeDays: rangeDays,
      stepDays: stepDays,
      pickedWindow: pickedWindow,
      comparing: comparing,
      compared: compared,
      view: view,
      healthOn: healthOn,
      healthMetric: healthMetric,
    );
    PageStorage.maybeOf(
      context,
    )?.writeState(context, selection, identifier: TrendsSheet._storageID);
  }

  // Keyboard focus follows the sheet: to Close as it opens from the keys;
  // Today takes it back when the sheet goes.
  final FocusNode _sheetFocus = FocusNode(
    debugLabel: 'Trends sheet',
    canRequestFocus: false,
    skipTraversal: true,
  );
  final FocusNode _closeFocus = FocusNode(debugLabel: 'Close Trends');
  // And between the chart and a day it opens.
  final FocusNode _chartFocus = FocusNode(debugLabel: TrendsChart.focusLabel);
  final FocusNode _backFocus = FocusNode(debugLabel: TrendsDay.backLabel);

  @override
  void dispose() {
    _sheetFocus.dispose();
    _closeFocus.dispose();
    _chartFocus.dispose();
    _backFocus.dispose();
    super.dispose();
  }

  // Moves focus from [from] to [to] once [change] has built [to], if a
  // keyboard had it on [from].
  void _handOver(FocusNode from, FocusNode to, VoidCallback change) {
    final bool fromKeys = from.hasFocus;
    setState(change);
    if (fromKeys) {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          to.requestFocus();
        }
      });
    }
  }

  Future<void> _open() async {
    if (!mounted) return;
    await TrendsSheet.moveTo(context, widget.controller!, 1);
    if (widget.focusClose && mounted) {
      _closeFocus.requestFocus();
    }
  }

  Future<void> _close() =>
      TrendsSheet.moveTo(context, widget.controller!, widget.minSize);

  TrendsSeries _series(UsageRange range, List<ViceActivity> activities) {
    if (!identical(activities, _bucketed) || range != _bucketedRange) {
      _bucketed = activities;
      _bucketedRange = range;
      _totals = bucketTotals(range, activities);
    }
    final int window = effectiveWindow(pickedWindow, range.bucketCount);
    return (
      range: range,
      activities: activities,
      totals: _totals,
      smoothed: movingAverage(_totals, window),
      window: window,
      stats: usageStats(range, _totals),
      hours: hourProfile(range, activities),
      week: weekdayHours(range, activities),
      triggers: triggerShares(range, activities),
    );
  }

  // The compared habits whose entries for [series]' range are in.
  List<TrendsOverlay> _overlays(Vice vice, TrendsSeries series) {
    final UsageRange range = series.range;
    final List<TrendsOverlay> out = <TrendsOverlay>[];
    if (!comparing) {
      return out;
    }
    for (final String id in compared) {
      final Vice? other = widget.habits
          .where((Vice v) => v.id == id && id != vice.id)
          .firstOrNull;
      if (other == null) {
        continue;
      }
      final List<ViceActivity>? activities = ref
          .watch(
            viceActivityGraphProvider((
              viceID: id,
              start: range.start,
              end: range.end,
            )),
          )
          .value;
      if (activities == null) {
        continue;
      }
      var cached = _overlayTotals[id];
      if (cached == null ||
          !identical(cached.activities, activities) ||
          cached.range != range) {
        cached = (
          activities: activities,
          range: range,
          totals: bucketTotals(range, activities),
        );
        _overlayTotals[id] = cached;
      }
      out.add((
        vice: other,
        mark: widget.marks[id] ?? const HabitMark(0),
        totals: cached.totals,
        line: movingAverage(cached.totals, series.window),
      ));
    }
    return out;
  }

  // A day opens as a container transform from its chart point; under Reduce
  // motion, and for the panel coming back, it is a plain fade.
  Widget _dayTransition(Widget child, Animation<double> animation) {
    if (child is! TrendsDay || MediaQuery.disableAnimationsOf(context)) {
      return FadeTransition(opacity: animation, child: child);
    }
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (BuildContext context, Widget? child) {
        final double t = animation.value;
        return Opacity(
          opacity: const Interval(0, 0.3).transform(t),
          child: Transform.scale(
            key: TrendsSheet.dayGrowKey,
            scale: 0.2 + 0.8 * t,
            alignment: _dayOrigin,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(DialRadius.card),
              child: child,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final Vice vice = TrendsSheet.chosen(widget.habits, viceID);
    final HabitMark mark = widget.marks[vice.id] ?? const HabitMark(0);
    final DateTime today = ref.watch(todayProvider);
    final UsageRange range = usageRange(today, rangeDays, stepDays);
    final AsyncValue<List<ViceActivity>> value = ref.watch(
      viceActivityGraphProvider((
        viceID: vice.id,
        start: range.start,
        end: range.end,
      )),
    );
    // The compared habits load alongside the chosen one.
    if (comparing) {
      for (final String id in compared) {
        ref.watch(
          viceActivityGraphProvider((
            viceID: id,
            start: range.start,
            end: range.end,
          )),
        );
      }
    }
    // One query over every habit's urges in the range; a failed one (an index
    // not yet deployed, say) shows no marks rather than no chart.
    final List<Urge> urges = <Urge>[
      for (final Urge u
          in ref
                  .watch(urgesProvider((start: range.start, end: range.end)))
                  .value ??
              const <Urge>[])
        if (u.viceID == vice.id) u,
    ];
    final Object? error = value.error;
    final List<ViceActivity>? activities = error == null ? value.value : null;
    TrendsSeries? series = activities == null
        ? null
        : _series(range, activities);
    List<TrendsOverlay> overlays = const <TrendsOverlay>[];
    if (series != null) {
      overlays = _overlays(vice, series);
      _shown = (viceID: vice.id, series: series, overlays: overlays);
    } else if (error == null && _shown?.viceID == vice.id) {
      series = _shown!.series;
      overlays = comparing ? _shown!.overlays : const <TrendsOverlay>[];
    }
    // The range the series on screen covers.
    final UsageRange shown = series?.range ?? range;
    final bool healthHere = defaultTargetPlatform == TargetPlatform.iOS;
    // Watched only once asked for: it reads Health.
    final HealthState? healthState = healthHere && healthOn
        ? ref.watch(healthStateProvider).value
        : null;
    List<String> healthMetrics = const <String>[];
    TrendsHealth? health;
    if (healthState case HealthReady(:final List<DailyOutcome> values)) {
      final List<DailyOutcome> inRange = <DailyOutcome>[
        for (final DailyOutcome v in values)
          if (shown.bucketOf(v.date) != null) v,
      ];
      healthMetrics = TrendsSheet.healthMetrics(inRange);
      final String? metric = healthMetrics.contains(healthMetric)
          ? healthMetric
          : healthMetrics.firstOrNull;
      if (metric != null && series != null) {
        health = (
          name: TrendsSheet.healthName(metric),
          format: TrendsSheet.healthFormat(metric),
          values: bucketHealth(shown, inRange, metric),
        );
      }
      if (metric != null && metric != healthMetric) {
        healthMetric = metric;
      }
    }

    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final double peek = TrendsSheet.peekHeight(context);
    final double bottomInset = MediaQuery.paddingOf(context).bottom;
    final DraggableScrollableController? controller = widget.controller;
    final ValueChanged<DateTime>? showDay = widget.onOpenDay;
    final DateTime? day = controller == null ? null : openDay;

    Widget content({bool fill = false}) => day != null
        ? TrendsDay(
            key: ValueKey<DateTime>(day),
            day: day,
            today: today,
            vice: vice,
            habits: widget.habits,
            marks: widget.marks,
            backFocus: _backFocus,
            onBack: () =>
                _handOver(_backFocus, _chartFocus, () => openDay = null),
          )
        : _TrendsPanel(
            key: const ValueKey<String>('panel'),
            fill: fill,
            habits: widget.habits,
            marks: widget.marks,
            vice: vice,
            mark: mark,
            rangeDays: rangeDays,
            stepDays: stepDays,
            range: shown,
            series: series,
            urges: urges,
            overlays: overlays,
            comparing: comparing,
            compared: compared,
            view: switch (view) {
              TrendsView.spend when vice.costPerUnit != null =>
                TrendsView.spend,
              TrendsView.units when vice.strength != null => TrendsView.units,
              _ => TrendsView.count,
            },
            healthShown: healthHere,
            healthOn: healthHere && healthOn,
            healthState: healthState,
            healthMetrics: healthMetrics,
            healthMetric: healthMetric,
            health: health,
            error: error,
            cursor: cursor,
            onClose: controller == null ? null : _close,
            closeFocus: _closeFocus,
            chartFocus: _chartFocus,
            onHabit: (Vice v) => _update(() {
              viceID = v.id;
              compared = <String>[
                for (final String id in compared)
                  if (id != v.id) id,
              ];
              cursor = null;
            }),
            onCompare: () => _update(() => comparing = !comparing),
            onView: (TrendsView picked) => _update(() => view = picked),
            onHealth: () => _update(() => healthOn = !healthOn),
            onHealthMetric: (String id) => _update(() => healthMetric = id),
            onCompared: (Vice v) => _update(
              () => compared = compared.contains(v.id)
                  ? <String>[
                      for (final String id in compared)
                        if (id != v.id) id,
                    ]
                  : <String>[...compared, v.id],
            ),
            onRange: (int days) => _update(() {
              rangeDays = days;
              cursor = null;
            }),
            onStep: (int step) => _update(() {
              if (step != stepDays) {
                stepDays = step;
                pickedWindow = defaultWindow(step);
                cursor = null;
              }
            }),
            onWindow: (int window) => _update(() => pickedWindow = window),
            onCursor: (int index) => setState(() => cursor = index),
            onOpenDay: stepDays != 1
                ? null
                : showDay != null
                ? (int index) {
                    final DateTime picked = shown.bucketStart(index);
                    showDay(picked);
                    unawaited(
                      SemanticsService.sendAnnouncement(
                        View.of(context),
                        TrendsSheet.shownOnDial(picked),
                        Directionality.of(context),
                      ),
                    );
                  }
                : (int index) => _handOver(_chartFocus, _backFocus, () {
                    final int last = shown.bucketCount - 1;
                    _dayOrigin = Alignment(
                      last <= 0 ? 0 : -1 + 2 * index / last,
                      -0.4,
                    );
                    openDay = shown.bucketStart(index);
                  }),
            onRetry: () => ref.invalidate(
              viceActivityGraphForUserProvider,
              asReload: true,
            ),
          );

    if (controller == null) {
      return Material(
        color: scheme.surfaceContainerLow,
        shape: BorderDirectional(start: BorderSide(color: colors.line)),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints box) {
            final EdgeInsets padding = EdgeInsets.fromLTRB(
              DialSpace.gutter,
              DialSpace.xl + MediaQuery.paddingOf(context).top,
              DialSpace.gutter + MediaQuery.paddingOf(context).right,
              DialSpace.xl + bottomInset,
            );
            return SingleChildScrollView(
              padding: padding,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: TrendsSheet.paneContentWidth,
                  ),
                  child: PaneFill(
                    height: box.maxHeight - padding.vertical,
                    minSlot: TrendsChart.plotHeight,
                    maxSlot: TrendsSheet.paneChartMax,
                    child: content(fill: true),
                  ),
                ),
              ),
            );
          },
        ),
      );
    }

    return DraggableScrollableSheet(
      controller: controller,
      initialChildSize: widget.minSize,
      minChildSize: widget.minSize,
      maxChildSize: 1,
      snap: true,
      builder: (BuildContext context, ScrollController scroll) {
        // The sheet's edge is its 1 px rim, and in light shadow-sheet.
        return SkinChrome(
          part: SkinPart.sheet,
          radius: DialRadius.sheet,
          interactive: false,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(DialRadius.sheet),
              ),
              boxShadow: DialShadows.sheet(Theme.of(context).brightness),
            ),
            child: Material(
              color: scheme.surfaceContainerLow,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(DialRadius.sheet),
                ),
                side: BorderSide(color: colors.line),
              ),
              child: CallbackShortcuts(
                bindings: <ShortcutActivator, VoidCallback>{
                  const SingleActivator(LogicalKeyboardKey.escape): _close,
                },
                child: Focus(
                  focusNode: _sheetFocus,
                  child: SingleChildScrollView(
                    controller: scroll,
                    child: Stack(
                      children: <Widget>[
                        ListenableBuilder(
                          listenable: controller,
                          builder: (BuildContext context, Widget? child) {
                            final double p = TrendsSheet.openness(
                              controller,
                              widget.minSize,
                            );
                            // Built only once the sheet moves off its peek.
                            if (p <= 0) {
                              return SizedBox(height: peek);
                            }
                            final bool open = p > 0.9;
                            return Opacity(
                              opacity: ((p - 0.25) / 0.6).clamp(0.0, 1.0),
                              child: IgnorePointer(
                                ignoring: !open,
                                child: ExcludeFocus(
                                  excluding: !open,
                                  child: ExcludeSemantics(
                                    excluding: !open,
                                    child: child,
                                  ),
                                ),
                              ),
                            );
                          },
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              DialSpace.gutter,
                              DialSpace.xl,
                              DialSpace.gutter,
                              DialSpace.xl + bottomInset,
                            ),
                            child: AnimatedSwitcher(
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? DialMotion.reducedFade
                                  : DialMotion.containerTransform,
                              switchInCurve: DialMotion.travel,
                              switchOutCurve: DialMotion.travel,
                              transitionBuilder: _dayTransition,
                              child: content(),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: peek,
                          child: ListenableBuilder(
                            listenable: controller,
                            builder: (BuildContext context, Widget? child) {
                              final double p = TrendsSheet.openness(
                                controller,
                                widget.minSize,
                              );
                              return IgnorePointer(
                                child: ExcludeSemantics(
                                  child: Opacity(
                                    opacity: (1 - p * 3).clamp(0.0, 1.0),
                                    child: child,
                                  ),
                                ),
                              );
                            },
                            child: _Peek(
                              vice: vice,
                              mark: mark,
                              range: shown,
                              totals: series?.totals,
                            ),
                          ),
                        ),
                        Positioned(
                          top: DialSpace.xs,
                          left: 0,
                          right: 0,
                          child: const Center(child: _Handle()),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Trends at the end of Today: the chosen habit's last days as a card with
/// the sheet's handle, which a tap, or a pull up once the page has reached
/// its end, opens as the sheet.
class TrendsStrip extends ConsumerWidget {
  const TrendsStrip({
    super.key,
    required this.habits,
    required this.marks,
    required this.focusNode,
    required this.onOpen,
    required this.atEnd,
    required this.onPull,
    required this.onPulled,
  });

  final List<Vice> habits;
  final Map<String, HabitMark> marks;
  final FocusNode focusNode;
  final VoidCallback onOpen;
  // Whether the page can scroll no further, so that a pull up is the sheet's.
  final bool Function() atEnd;
  // A pull's movement, in points down the screen, and its end with the speed.
  final ValueChanged<double> onPull;
  final ValueChanged<double> onPulled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TrendsSelection? saved = TrendsSheet.selection(context);
    final Vice vice = TrendsSheet.chosen(habits, saved?.viceID);
    final UsageRange range = usageRange(
      ref.watch(todayProvider),
      saved?.rangeDays ?? 30,
      saved?.stepDays ?? 1,
    );
    final List<ViceActivity>? activities = ref
        .watch(
          viceActivityGraphProvider((
            viceID: vice.id,
            start: range.start,
            end: range.end,
          )),
        )
        .value;
    final List<double>? totals = activities == null
        ? null
        : bucketTotals(range, activities);
    final DialColors colors = DialColors.of(context);
    final BorderRadius radius = BorderRadius.circular(DialRadius.sheet);

    return RawGestureDetector(
      gestures: <Type, GestureRecognizerFactory>{
        _PullUp: GestureRecognizerFactoryWithHandlers<_PullUp>(
          () => _PullUp(atEnd),
          (_PullUp pull) => pull
            ..onUpdate = ((DragUpdateDetails d) => onPull(d.delta.dy))
            ..onEnd = ((DragEndDetails d) => onPulled(d.primaryVelocity ?? 0)),
        ),
      },
      child: SkinChrome(
        part: SkinPart.strip,
        radius: DialRadius.sheet,
        onTap: true,
        child: Material(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(color: colors.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: MergeSemantics(
            child: Semantics(
              label: TrendsSheet.peekLabel(
                vice,
                range.days,
                totals == null ? null : _perDay(range, totals),
              ),
              hint: TrendsSheet.openHint,
              child: TextButton(
                focusNode: focusNode,
                onPressed: onOpen,
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(borderRadius: radius),
                ),
                child: ExcludeSemantics(
                  child: SizedBox(
                    height: TrendsSheet.peekHeight(context),
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        _Peek(
                          vice: vice,
                          mark: marks[vice.id] ?? const HabitMark(0),
                          range: range,
                          totals: totals,
                        ),
                        const Positioned(
                          top: DialSpace.xs,
                          left: 0,
                          right: 0,
                          child: Center(child: _Handle()),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

double _perDay(UsageRange range, List<double> totals) =>
    usageStats(range, totals).total / range.days;

// Takes a drag from the page only when it goes up and the page has no more
// to show; any other scrolls it.
class _PullUp extends VerticalDragGestureRecognizer {
  _PullUp(this.atEnd);

  final bool Function() atEnd;

  @override
  bool hasSufficientGlobalDistanceToAccept(
    PointerDeviceKind pointerDeviceKind,
    double? deviceTouchSlop,
  ) =>
      globalDistanceMoved < 0 &&
      atEnd() &&
      super.hasSufficientGlobalDistanceToAccept(
        pointerDeviceKind,
        deviceTouchSlop,
      );
}

class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) => Container(
    width: 38,
    height: 5,
    decoration: ShapeDecoration(
      color: Theme.of(context).colorScheme.outline,
      shape: const StadiumBorder(),
    ),
  );
}

// The strip's words and sparkline, which the sheet starts from and fades as
// it rises.
class _Peek extends StatelessWidget {
  const _Peek({
    required this.vice,
    required this.mark,
    required this.range,
    required this.totals,
  });

  final Vice vice;
  final HabitMark mark;
  final UsageRange range;
  // Null while they load.
  final List<double>? totals;

  @override
  Widget build(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final List<double>? t = totals;
    final double? perDay = t == null ? null : _perDay(range, t);
    final TextStyle small = DialTypeScale.bodyS.copyWith(
      color: colors.muted,
      fontSize: 12,
      height: 1,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        TrendsSheet._peekSide,
        TrendsSheet.peekTop,
        TrendsSheet._peekSide,
        TrendsSheet._peekBottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      TrendsSheet.title,
                      style: type.displayM.copyWith(fontSize: 15, height: 1),
                      maxLines: 1,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${vice.name} · last ${formatCount(range.days)} days',
                      style: small.copyWith(fontSize: 12.5),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (perDay != null) ...<Widget>[
                const SizedBox(width: DialSpace.s),
                Flexible(
                  flex: 2,
                  // Holds the number against the right edge.
                  child: Align(
                    alignment: AlignmentDirectional.topEnd,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        Text(
                          formatAverage(perDay),
                          style: type.monoM.copyWith(
                            fontSize: 17,
                            height: 25 / 17,
                            color: colors.habitInk(mark),
                          ),
                          maxLines: 1,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${vice.units.plural} a day',
                          style: small,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: TrendsSheet._sparkGap),
          SizedBox(
            height: TrendsSheet.sparkHeight,
            child: t == null
                ? null
                : CustomPaint(
                    painter: _SparklinePainter(
                      totals: t,
                      smoothed: movingAverage(
                        t,
                        effectiveWindow(
                          defaultWindow(range.stepDays),
                          range.bucketCount,
                        ),
                      ),
                      ink: colors.habitInk(mark),
                      raw: sparkRaw(context, mark),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// The sparkline's daily series: lighter than its average, as in the
// mock-up, but held to 3:1 on the sheet (contrast-pairs.json): the hue halfway
// to its ink in light, the hue at 70% in dark.
Color sparkRaw(BuildContext context, HabitMark mark) {
  final DialColors colors = DialColors.of(context);
  final Color hue = colors.habit(mark);
  return Theme.of(context).brightness == Brightness.dark
      ? hue.withValues(alpha: 0.7)
      : Color.lerp(hue, colors.habitInk(mark), 0.5)!;
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter({
    required this.totals,
    required this.smoothed,
    required this.ink,
    required this.raw,
  });

  final List<double> totals;
  final List<double> smoothed;
  final Color ink;
  final Color raw;

  @override
  void paint(Canvas canvas, Size size) {
    final int n = totals.length;
    if (n == 0) {
      return;
    }
    final double most = totals.fold<double>(1, max);
    Offset at(int i, double v) => Offset(
      n == 1 ? size.width / 2 : i / (n - 1) * size.width,
      size.height - 3 - v / most * (size.height - 8),
    );
    Path line(List<double> values) {
      final Path path = Path()
        ..moveTo(at(0, values[0]).dx, at(0, values[0]).dy);
      for (int i = 1; i < values.length; i++) {
        final Offset p = at(i, values[i]);
        path.lineTo(p.dx, p.dy);
      }
      return path;
    }

    canvas
      ..drawPath(
        line(totals),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeJoin = StrokeJoin.round
          ..color = raw,
      )
      ..drawPath(
        line(smoothed),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = ink,
      );
  }

  @override
  bool shouldRepaint(_SparklinePainter old) =>
      old.totals != totals ||
      old.smoothed != smoothed ||
      old.ink != ink ||
      old.raw != raw;
}

class _TrendsPanel extends StatelessWidget {
  const _TrendsPanel({
    super.key,
    required this.habits,
    required this.marks,
    required this.vice,
    required this.mark,
    required this.rangeDays,
    required this.stepDays,
    required this.range,
    required this.series,
    required this.overlays,
    required this.comparing,
    required this.compared,
    required this.view,
    required this.healthShown,
    required this.healthOn,
    required this.healthState,
    required this.healthMetrics,
    required this.healthMetric,
    required this.health,
    this.urges = const <Urge>[],
    required this.error,
    required this.cursor,
    required this.onClose,
    required this.closeFocus,
    required this.chartFocus,
    required this.onHabit,
    required this.onCompare,
    required this.onView,
    required this.onHealth,
    required this.onHealthMetric,
    required this.onCompared,
    required this.onRange,
    required this.onStep,
    required this.onWindow,
    required this.onCursor,
    required this.onOpenDay,
    required this.onRetry,
    this.fill = false,
  });

  // In the pane: the chart takes the height a [PaneFill] gives it.
  final bool fill;
  final List<Vice> habits;
  final Map<String, HabitMark> marks;
  final Vice vice;
  final HabitMark mark;
  // The range picked, which [range] may round down to whole weeks.
  final int rangeDays;
  final int stepDays;
  // The range [series] covers, which trails the one picked while it loads.
  final UsageRange range;
  final TrendsSeries? series;
  final List<TrendsOverlay> overlays;
  final bool comparing;
  final List<String> compared;
  // Spend only for a habit with a price, units only for one with a
  // strength.
  final TrendsView view;
  // Health can be drawn here (iOS).
  final bool healthShown;
  final bool healthOn;
  final HealthState? healthState;
  // The measures Health has for the range, and the one drawn.
  final List<String> healthMetrics;
  final String? healthMetric;
  final TrendsHealth? health;
  final List<Urge> urges;
  final Object? error;
  final int? cursor;
  // Null in the pane, which has no Close.
  final VoidCallback? onClose;
  final FocusNode closeFocus;
  final FocusNode chartFocus;
  final ValueChanged<Vice> onHabit;
  final VoidCallback onCompare;
  final ValueChanged<TrendsView> onView;
  final VoidCallback onHealth;
  final ValueChanged<String> onHealthMetric;
  final ValueChanged<Vice> onCompared;
  final ValueChanged<int> onRange;
  final ValueChanged<int> onStep;
  final ValueChanged<int> onWindow;
  final ValueChanged<int> onCursor;
  final ValueChanged<int>? onOpenDay;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final DialType type = DialType.of(context);
    final DialColors colors = DialColors.of(context);
    final ThemeData theme = Theme.of(context);
    final TrendsSeries? s = series;
    // The pane wraps its chips; the sheet scrolls them sideways.
    Widget chips(List<Widget> children) => onClose == null
        ? Wrap(
            spacing: DialSpace.xs,
            runSpacing: DialSpace.xs,
            children: children,
          )
        : SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            child: Row(
              children: <Widget>[
                for (int i = 0; i < children.length; i++) ...<Widget>[
                  if (i > 0) const SizedBox(width: DialSpace.xs),
                  children[i],
                ],
              ],
            ),
          );
    Widget chartBox(Widget child) => fill
        ? Expanded(child: PaneFillSlot(child: child))
        : SizedBox(height: TrendsChart.plotHeight, child: child);

    final List<Widget> body;
    if (error case final Object e) {
      body = <Widget>[
        const SizedBox(height: DialSpace.l),
        InfoBox(
          message: loadErrorMessage('${vice.name} for this range', e),
          isError: true,
          onRetry: onRetry,
        ),
      ];
    } else if (s == null) {
      body = <Widget>[
        chartBox(const Center(child: CircularProgressIndicator())),
      ];
    } else {
      final int limit = smoothingLimit(range.bucketCount);
      final bool empty = s.stats.total == 0;
      final double? price = view == TrendsView.spend ? vice.costPerUnit : null;
      final HabitStrength? strength = vice.strength;
      final UnitTotals? units = strength == null
          ? null
          : bucketUnits(range, s.activities, strength);
      final TrendsScale? scale = switch (view) {
        TrendsView.spend when price != null => moneyScale(vice.currency),
        TrendsView.units when strength != null => strengthScale(strength),
        _ => null,
      };
      // A count, so only on the count; and only over buckets of its period.
      final HabitLine? kept = scale == null ? vice.line : null;
      final HabitLine? line =
          kept != null &&
              (kept.period == LinePeriod.day) == (range.stepDays == 1)
          ? kept
          : null;
      // Units vary entry by entry, so their average is taken afresh.
      final ({List<double> totals, List<double> smoothed}) values =
          view == TrendsView.units && units != null
          ? (
              totals: units.totals,
              smoothed: movingAverage(units.totals, s.window),
            )
          : price != null
          ? (
              totals: <double>[for (final double v in s.totals) v * price],
              smoothed: <double>[for (final double v in s.smoothed) v * price],
            )
          : (totals: s.totals, smoothed: s.smoothed);
      Widget chart() => TrendsChart(
        key: ValueKey<String>('chart-${vice.id}'),
        vice: vice,
        mark: mark,
        range: range,
        totals: values.totals,
        smoothed: values.smoothed,
        window: s.window,
        cursor: cursor ?? s.totals.length - 1,
        onCursor: onCursor,
        onOpenBucket: onOpenDay,
        focusNode: chartFocus,
        fill: fill,
        // Compared habits keep their own units and prices, so they are left
        // out of spend and units.
        overlays: scale == null ? overlays : const <TrendsOverlay>[],
        health: health,
        scale: scale,
        line: line,
        urges: urges,
      );
      body = <Widget>[
        const SizedBox(height: DialSpace.s),
        _Stats(
          vice: vice,
          range: range,
          stats: s.stats,
          totals: s.totals,
          line: line,
        ),
        if (vice.costPerUnit != null) ...<Widget>[
          const SizedBox(height: DialSpace.xs),
          _Spend(vice: vice, range: range, stats: s.stats, totals: s.totals),
        ],
        if ((strength, units) case (
          final HabitStrength strength,
          final UnitTotals units,
        )) ...<Widget>[
          const SizedBox(height: DialSpace.xs),
          _Units(strength: strength, range: range, units: units),
        ],
        const SizedBox(height: DialSpace.s),
        if (empty)
          chartBox(
            Center(
              child: InfoBox(
                message: 'No entries for ${vice.name} in this range',
              ),
            ),
          )
        else if (fill)
          Expanded(child: chart())
        else
          chart(),
        if (kept != null && line == null) ...<Widget>[
          const SizedBox(height: DialSpace.xs),
          Text(
            TrendsSheet.lineElsewhere(kept),
            style: DialTypeScale.bodyS.copyWith(
              color: DialColors.of(context).muted,
            ),
          ),
        ],
        const SizedBox(height: DialSpace.s),
        _AverageStepper(
          window: s.window,
          limit: limit,
          stepDays: range.stepDays,
          onWindow: onWindow,
        ),
        const SizedBox(height: DialSpace.s),
        _WhenCard(vice: vice, mark: mark, range: range, profile: s.hours),
        if (s.week.total > 0) ...<Widget>[
          const SizedBox(height: DialSpace.s),
          _WeekCard(vice: vice, mark: mark, range: range, week: s.week),
        ],
        if (s.triggers.areas.isNotEmpty) ...<Widget>[
          const SizedBox(height: DialSpace.s),
          _TriggerCard(
            vice: vice,
            mark: mark,
            range: range,
            shares: s.triggers,
            cursor: cursor ?? s.totals.length - 1,
            onCursor: onCursor,
          ),
        ],
        const SizedBox(height: DialSpace.s),
        Text(
          TrendsSheet.hint(range.stepDays, pane: onClose == null),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
        ),
      ];
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Semantics(
                header: true,
                headingLevel: 1,
                child: Text(TrendsSheet.title, style: type.displayL),
              ),
            ),
            if (onClose == null) const SyncPill(),
            if (onClose case final VoidCallback close)
              CircleButton(
                icon: DialGlyph.down,
                tooltip: TrendsSheet.closeLabel,
                focusNode: closeFocus,
                onPressed: close,
              ),
          ],
        ),
        const SizedBox(height: DialSpace.s),
        chips(<Widget>[
          for (final Vice v in habits)
            _HabitChip(
              vice: v,
              mark: marks[v.id] ?? const HabitMark(0),
              selected: v.id == vice.id,
              onPressed: () => onHabit(v),
            ),
          if (habits.length > 1)
            _ToggleChip(
              label: TrendsSheet.compareLabel,
              selected: comparing,
              onPressed: onCompare,
            ),
          if (healthShown)
            _ToggleChip(
              label: TrendsSheet.healthLabel,
              selected: healthOn,
              onPressed: onHealth,
            ),
        ]),
        if (healthOn) ...<Widget>[
          const SizedBox(height: DialSpace.xs),
          if (healthMetrics.isEmpty)
            Text(
              TrendsSheet.healthNote(healthState),
              style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
            )
          else
            chips(<Widget>[
              for (final String id in healthMetrics)
                PillToggle(
                  selected: id == healthMetric,
                  onPressed: () => onHealthMetric(id),
                  color: colors.surface2,
                  selectedColor: colors.surface2,
                  selectedSide: BorderSide(
                    color: theme.colorScheme.outline,
                    width: 1.5,
                  ),
                  restForeground: theme.colorScheme.onSurface,
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 12,
                  ),
                  child: Text(TrendsSheet.healthName(id)),
                ),
            ]),
        ],
        if (comparing && habits.length > 1) ...<Widget>[
          const SizedBox(height: DialSpace.xs),
          chips(<Widget>[
            for (final Vice v in habits)
              if (v.id != vice.id)
                _HabitChip(
                  vice: v,
                  mark: marks[v.id] ?? const HabitMark(0),
                  selected: compared.contains(v.id),
                  compare: true,
                  onPressed:
                      compared.contains(v.id) ||
                          compared.length < TrendsSheet.maxCompared
                      ? () => onCompared(v)
                      : null,
                ),
          ]),
        ],
        const SizedBox(height: DialSpace.s),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: DialSpace.s,
          runSpacing: DialSpace.xs,
          children: <Widget>[
            PillSegments<int>(
              segments: <({int value, String label, String spoken})>[
                for (final int days in TrendsSheet.ranges)
                  (
                    value: days,
                    label: TrendsSheet.rangeLabel(days),
                    spoken: TrendsSheet.rangeSpoken(days),
                  ),
              ],
              selected: rangeDays,
              onChanged: onRange,
            ),
            PillSegments<int>(
              segments: const <({int value, String label, String spoken})>[
                (value: 1, label: 'Day', spoken: 'By day'),
                (value: 7, label: 'Week', spoken: 'By week'),
              ],
              selected: stepDays,
              onChanged: onStep,
            ),
            if (vice.costPerUnit != null || vice.strength != null)
              PillSegments<TrendsView>(
                segments: <({TrendsView value, String label, String spoken})>[
                  (
                    value: TrendsView.count,
                    label: TrendsSheet.countLabel,
                    spoken: 'Chart the amount',
                  ),
                  if (vice.costPerUnit != null)
                    (
                      value: TrendsView.spend,
                      label: TrendsSheet.spendLabel,
                      spoken: 'Chart the spend',
                    ),
                  if (vice.strength case final HabitStrength strength)
                    (
                      value: TrendsView.units,
                      label: TrendsSheet.unitsLabel,
                      spoken: 'Chart the ${strength.noun}',
                    ),
                ],
                selected: view,
                onChanged: onView,
              ),
          ],
        ),
        ...body,
      ],
    );
  }
}

class _HabitChip extends StatelessWidget {
  const _HabitChip({
    required this.vice,
    required this.mark,
    required this.selected,
    required this.onPressed,
    this.compare = false,
  });

  final Vice vice;
  final HabitMark mark;
  final bool selected;
  // Null when no more habits can be compared.
  final VoidCallback? onPressed;
  // One of several drawn over the chosen habit, rather than the one chosen.
  final bool compare;

  @override
  Widget build(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color surface = scheme.surfaceContainerLow;

    return PillToggle(
      selected: selected,
      onPressed: onPressed,
      color: colors.surface2,
      selectedColor: Color.alphaBlend(
        colors.habit(mark).withValues(alpha: 0.18),
        surface,
      ),
      selectedSide: BorderSide(color: colors.habitInk(mark), width: 1.5),
      restForeground: scheme.onSurface,
      exclusive: !compare,
      semanticsLabel: compare
          ? TrendsSheet.compareChipLabel(vice)
          : TrendsSheet.chipLabel(vice),
      padding: const EdgeInsetsDirectional.only(start: 11, end: 14),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          HabitPip(mark: mark),
          const SizedBox(width: 7),
          Flexible(
            child: Text(
              vice.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (vice.archived)
            Text(
              ' · archived',
              style: TextStyle(
                color: colors.muted,
                fontWeight: FontWeight.w500,
              ),
            ),
        ],
      ),
    );
  }
}

// What the habit's entries cost at its price: the last 7 days, and the
// whole range when it is longer.
class _Spend extends StatelessWidget {
  const _Spend({
    required this.vice,
    required this.range,
    required this.stats,
    required this.totals,
  });

  final Vice vice;
  final UsageRange range;
  final UsageStats stats;
  final List<double> totals;

  @override
  Widget build(BuildContext context) {
    final double? week = lastSevenDaysTotal(range, totals);
    final String? currency = vice.currency;
    final String perUnit =
        '${formatMoney(vice.costPerUnit!, currency)} per ${vice.units.singular}';
    return Semantics(
      container: true,
      child: Row(
        children: <Widget>[
          if (week != null)
            Expanded(
              child: _StatTile(
                label: TrendsSheet.spentWeek,
                value: formatMoney(vice.spendOf(week)!, currency),
                detail: perUnit,
              ),
            ),
          if (range.days > 7) ...<Widget>[
            const SizedBox(width: DialSpace.xs),
            Expanded(
              child: _StatTile(
                label: TrendsSheet.spentRange,
                value: formatMoney(vice.spendOf(stats.total)!, currency),
                detail: 'last ${formatCount(range.days)} days',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// The habit's entries in its strength's unit: the last 7 days, the whole
// range when it is longer, and how many entries had no strength to count.
class _Units extends StatelessWidget {
  const _Units({
    required this.strength,
    required this.range,
    required this.units,
  });

  final HabitStrength strength;
  final UsageRange range;
  final UnitTotals units;

  @override
  Widget build(BuildContext context) {
    final double? week = lastSevenDaysTotal(range, units.totals);
    final double all = units.totals.fold<double>(0, (a, b) => a + b);
    return Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (week != null)
                Expanded(
                  child: _StatTile(
                    label: TrendsSheet.unitsWeek(strength),
                    value: strength.number(week),
                    unit: strength.word(week),
                    detail: strength.describe,
                  ),
                ),
              if (range.days > 7) ...<Widget>[
                const SizedBox(width: DialSpace.xs),
                Expanded(
                  child: _StatTile(
                    label: TrendsSheet.unitsRange(strength),
                    value: strength.number(all),
                    unit: strength.word(all),
                    detail: 'last ${formatCount(range.days)} days',
                  ),
                ),
              ],
            ],
          ),
          if (units.without > 0) ...<Widget>[
            const SizedBox(height: DialSpace.xs),
            Text(
              TrendsSheet.noStrength(units.without),
              style: DialTypeScale.bodyS.copyWith(
                color: DialColors.of(context).muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({
    required this.vice,
    required this.range,
    required this.stats,
    required this.totals,
    this.line,
  });

  final Vice vice;
  final UsageRange range;
  final UsageStats stats;
  final List<double> totals;
  // Drawn on the chart, it takes the peak's place.
  final HabitLine? line;

  @override
  Widget build(BuildContext context) {
    final double total = stats.total;
    final HabitLine? line = this.line;
    final double peak = totals[stats.peakIndex];
    final bool daily = range.stepDays == 1;
    final DateTime peakStart = range.bucketStart(stats.peakIndex);
    final List<Widget> tiles = <Widget>[
      _StatTile(
        label: 'Total',
        value: formatCount(total),
        unit: vice.units.nameFor(total),
        detail: 'last ${formatCount(range.days)} days',
      ),
      _StatTile(
        label: 'Average',
        value: formatAverage(stats.average),
        detail: daily ? 'per day' : 'per week',
      ),
      if (line != null)
        _StatTile(
          label: 'Over your line',
          value: formatCount(TrendsChart.overLine(totals, line)),
          unit: pluralWord(
            TrendsChart.overLine(totals, line),
            one: daily ? 'day' : 'week',
            other: daily ? 'days' : 'weeks',
          ),
          detail: 'line ${line.short}',
        )
      else
        _StatTile(
          label: 'Peak',
          value: formatCount(peak),
          detail: total == 0
              ? 'none yet'
              : daily
              ? TrendsChart.readoutLabel(
                  range,
                  stats.peakIndex,
                  addDays(range.end, -1),
                )
              : 'week of ${formatShortDay(peakStart)}',
        ),
    ];
    // Three across stop fitting at large text sizes; stacked, each has the
    // width.
    if (MediaQuery.textScalerOf(context).scale(10) > 15) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final Widget tile in tiles) ...<Widget>[
            if (tile != tiles.first) const SizedBox(height: DialSpace.xs),
            tile,
          ],
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final Widget tile in tiles) ...<Widget>[
            if (tile != tiles.first) const SizedBox(width: DialSpace.xs),
            Expanded(child: tile),
          ],
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.detail,
    this.unit,
  });

  final String label;
  final String value;
  final String? unit;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final TextStyle small = DialTypeScale.bodyS.copyWith(
      color: colors.muted,
      fontSize: 11.5,
      height: 1.3,
    );

    return MergeSemantics(
      child: SkinChrome(
        part: SkinPart.tile,
        radius: DialRadius.tile,
        onTap: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surface2,
            borderRadius: BorderRadius.circular(DialRadius.tile),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(label, style: small),
                const SizedBox(height: 5),
                Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(
                        text: value,
                        style: type.monoL.copyWith(fontSize: 21),
                      ),
                      if (unit != null) TextSpan(text: ' $unit', style: small),
                    ],
                  ),
                ),
                const SizedBox(height: 3),
                Text(detail, style: small),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AverageStepper extends StatelessWidget {
  const _AverageStepper({
    required this.window,
    required this.limit,
    required this.stepDays,
    required this.onWindow,
  });

  final int window;
  final int limit;
  final int stepDays;
  final ValueChanged<int> onWindow;

  @override
  Widget build(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;

    Widget step(IconData icon, String tooltip, VoidCallback? onPressed) =>
        IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          icon: Icon(icon, size: 16),
          style: IconButton.styleFrom(
            fixedSize: const Size.square(34),
            minimumSize: const Size.square(34),
            tapTargetSize: MaterialTapTargetSize.padded,
            backgroundColor: scheme.surfaceContainerLow,
            disabledBackgroundColor: scheme.surfaceContainerLow.withValues(
              alpha: 0.35,
            ),
            foregroundColor: scheme.onSurface,
            disabledForegroundColor: colors.muted,
          ),
        );

    return DecoratedBox(
      decoration: ShapeDecoration(
        color: colors.surface2,
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: DialSpace.m),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  TrendsSheet.averageLabel(window, stepDays),
                  style: DialTypeScale.bodyL.copyWith(
                    fontSize: 14,
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ),
            step(
              Icons.remove,
              TrendsSheet.shorterAverage,
              window > 1 ? () => onWindow(window - 1) : null,
            ),
            step(
              Icons.add,
              TrendsSheet.longerAverage,
              window < limit ? () => onWindow(window + 1) : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _WhenCard extends StatelessWidget {
  const _WhenCard({
    required this.vice,
    required this.mark,
    required this.range,
    required this.profile,
  });

  final Vice vice;
  final HabitMark mark;
  final UsageRange range;
  final HourProfile profile;

  @override
  Widget build(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final ThemeData theme = Theme.of(context);
    final bool empty = profile.total == 0;

    return MergeSemantics(
      child: SkinChrome(
        part: SkinPart.card,
        radius: 22,
        onTap: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surface2,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: <Widget>[
                HourRing(hours: profile.hours, mark: mark),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        empty
                            ? TrendsSheet.whenEmptyTitle
                            : TrendsSheet.whenTitle(
                                profile,
                                alwaysUse24HourFormat:
                                    MediaQuery.alwaysUse24HourFormatOf(context),
                              ),
                        style: DialTypeScale.label.copyWith(
                          fontSize: 14,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        empty
                            ? TrendsSheet.whenEmptyBody
                            : TrendsSheet.whenBody(vice, range, profile),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ToggleChip extends StatelessWidget {
  const _ToggleChip({
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return PillToggle(
      selected: selected,
      onPressed: onPressed,
      exclusive: false,
      color: colors.surface2,
      selectedColor: colors.surface2,
      selectedSide: BorderSide(color: scheme.onSurface, width: 1.5),
      restForeground: scheme.onSurface,
      padding: const EdgeInsetsDirectional.only(start: 11, end: 14),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(selected ? Icons.remove : Icons.add, size: 16),
          const SizedBox(width: 5),
          Text(label),
        ],
      ),
    );
  }
}

class _WeekCard extends StatelessWidget {
  const _WeekCard({
    required this.vice,
    required this.mark,
    required this.range,
    required this.week,
  });

  final Vice vice;
  final HabitMark mark;
  final UsageRange range;
  final WeekdayHours week;

  @override
  Widget build(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final ThemeData theme = Theme.of(context);

    return MergeSemantics(
      child: SkinChrome(
        part: SkinPart.card,
        radius: 22,
        onTap: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surface2,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  TrendsSheet.weekTitle(week),
                  style: DialTypeScale.label.copyWith(
                    fontSize: 14,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  TrendsSheet.weekBody(vice, range),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.muted,
                  ),
                ),
                const SizedBox(height: DialSpace.s),
                WeekdayGrid(cells: week.cells, mark: mark),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TriggerCard extends StatelessWidget {
  const _TriggerCard({
    required this.vice,
    required this.mark,
    required this.range,
    required this.shares,
    required this.cursor,
    required this.onCursor,
  });

  final Vice vice;
  final HabitMark mark;
  final UsageRange range;
  final TriggerShares shares;
  final int cursor;
  final ValueChanged<int> onCursor;

  @override
  Widget build(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final ThemeData theme = Theme.of(context);

    return SkinChrome(
      part: SkinPart.card,
      radius: 22,
      onTap: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface2,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                TrendsSheet.triggersTitle,
                style: DialTypeScale.label.copyWith(
                  fontSize: 14,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              ExcludeSemantics(
                child: Text(
                  TrendsSheet.triggersBody(vice),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.muted,
                  ),
                ),
              ),
              const SizedBox(height: DialSpace.s),
              TriggerBars(
                vice: vice,
                mark: mark,
                range: range,
                shares: shares,
                cursor: cursor,
                onCursor: onCursor,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
