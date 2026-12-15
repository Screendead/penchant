// One exercise over months, opened from its trend on Progress or the list
// of lifts: its strength estimate (or, with no load, its most reps in a set
// or its longest hold) session by session over a chosen range, the best set
// marked, how the figure is worked out, and every session of it, each
// opening its detail.

import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/progress/progress_data.dart';
import 'package:tracker/train/progress/session_detail_page.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/chart_text.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/widgets/chart_look.dart';

/// How much of an exercise's history the page shows.
enum LiftRange {
  quarter('3 months', 3),
  half('6 months', 6),
  year('1 year', 12),
  all('All', null);

  const LiftRange(this.label, this.months);

  final String label;
  final int? months;

  /// The first day shown, for a page on [today]; null for all.
  DateTime? from(DateTime today) => months == null
      ? null
      : DateTime(today.year, today.month - months!, today.day);
}

class LiftWords {
  static String eyebrow(LiftMeasure m) => switch (m) {
    LiftMeasure.load => 'Estimated strength',
    LiftMeasure.reps => 'Most reps in a set',
    LiftMeasure.hold => 'Longest hold',
  };
  static const String sessions = 'Sessions';
  static const String earlier = 'Earlier sessions';
  static String how(LiftMeasure m) => switch (m) {
    LiftMeasure.load => _howLoad,
    LiftMeasure.reps =>
      'Each session’s best set: the most reps you did in one set. A harder '
          'version of the exercise has a page of its own.',
    LiftMeasure.hold =>
      'Each session’s longest hold, in seconds. A harder version of the '
          'exercise has a page of its own.',
  };
  static const String _howLoad =
      'How it’s worked out: each session’s best set goes through the Epley '
      'formula, load × (1 + reps ÷ 30), for roughly the most you could lift '
      'once. With the same dumbbells it rises as your reps do, through 20 and '
      'beyond. Past about 15 reps it overstates a true one-rep max, so read '
      'it as a yardstick for your own progress, not a weight to try.';
  static const String noneTitle = 'Nothing logged yet';
  static const String noneBody =
      'Sessions where you log sets of this exercise show here.';
  static const String loadFailed = 'Your sessions didn’t load';
  static const String loadFailedBody =
      'Check your connection and open this page again.';
  static String fewIn(LiftRange range) =>
      'Fewer than two sessions in the last ${range.label}. Choose a longer '
      'range for the line.';
}

class LiftPage extends ConsumerStatefulWidget {
  const LiftPage({super.key, required this.variant, required this.name});

  /// The exercise's menu id.
  final String variant;
  final String name;

  static const String route = '/train/progress/lift';

  @override
  ConsumerState<LiftPage> createState() => _LiftPageState();
}

class _LiftPageState extends ConsumerState<LiftPage> {
  LiftRange _range = LiftRange.quarter;
  bool _everyOne = false;

  /// Sessions listed before "Earlier sessions".
  static const int _listed = 12;

  void _open(String id) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (BuildContext context) => SessionDetailPage(logId: id),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final DateTime today = ref.watch(todayProvider);
    final bool pounds =
        ref.watch(trainingProfileProvider).value?.liftsInPounds ?? false;
    final AsyncValue<List<SessionLog>> logs = ref.watch(
      everySessionLogProvider,
    );
    final List<SessionLog>? all = logs.value;
    final List<LiftSession> history = all == null
        ? const <LiftSession>[]
        : liftHistory(all, widget.variant);
    final DateTime? from = _range.from(today);
    final List<LiftSession> shown = <LiftSession>[
      for (final LiftSession s in history)
        if (from == null || !s.day.isBefore(from)) s,
    ];
    final LiftMeasure measure = history.isEmpty
        ? LiftMeasure.load
        : history.first.measure;
    final TrainHue hue = TrainColors.of(context).flare;
    final TextStyle small = DialTypeScale.bodyS.copyWith(
      color: DialColors.of(context).muted,
    );

    final List<Widget> body;
    if (all == null) {
      body = <Widget>[
        if (logs.hasError)
          const TrainNotice(
            title: LiftWords.loadFailed,
            body: LiftWords.loadFailedBody,
            icon: StrokeIcon(DialGlyph.cloudOff),
          )
        else
          const Padding(
            padding: EdgeInsets.symmetric(vertical: DialSpace.xl),
            child: Center(child: CircularProgressIndicator.adaptive()),
          ),
      ];
    } else if (history.isEmpty) {
      body = const <Widget>[
        TrainNotice(
          title: LiftWords.noneTitle,
          body: LiftWords.noneBody,
          icon: TrainIcon(TrainGlyph.flag),
        ),
      ];
    } else {
      final LiftSession latest = history.last;
      final LiftSession? best = shown.isEmpty
          ? null
          : shown.reduce(
              (LiftSession a, LiftSession b) =>
                  // The first time the best was reached.
                  b.value > a.value ? b : a,
            );
      final String? summary = liftSummary(shown, pounds: pounds);
      final List<LiftSession> listed = history.reversed
          .take(_everyOne ? history.length : _listed)
          .toList();
      body = <Widget>[
        TrainCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TrainChoiceChips<LiftRange>(
                dense: true,
                hue: hue,
                options: <(LiftRange, String)>[
                  for (final LiftRange r in LiftRange.values) (r, r.label),
                ],
                selected: <LiftRange>{_range},
                onTap: (LiftRange r) => setState(() => _range = r),
              ),
              const SizedBox(height: DialSpace.m),
              Text(
                LiftWords.eyebrow(measure).toUpperCase(),
                style: TrainTypeScale.eyebrow.copyWith(color: hue.ink),
              ),
              const SizedBox(height: DialSpace.xxs),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TrainNumeral(
                  valueNumber(latest, pounds: pounds),
                  unit: valueUnit(
                    measure,
                    pounds: pounds,
                    count: latest.value.round(),
                  ),
                  semanticsLabel: measure == LiftMeasure.load
                      ? 'About ${valueNumber(latest, pounds: pounds)} '
                            '${valueUnit(measure, pounds: pounds, spoken: true)}'
                            ', an estimate'
                      : '${valueNumber(latest)} '
                            '${valueUnit(measure, spoken: true, count: latest.value.round())}',
                ),
              ),
              Text(
                'Latest ${bestWords(latest, pounds: pounds)}, '
                '${_dayWords(latest.day, today)}',
                style: small,
              ),
              if (summary != null) ...<Widget>[
                const SizedBox(height: DialSpace.xs),
                Text(
                  summary,
                  style: DialTypeScale.body.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
              const SizedBox(height: DialSpace.l),
              if (shown.length >= 2) ...<Widget>[
                // A new range has other sessions, so the line fades across
                // rather than moving its points.
                AnimatedSwitcher(
                  duration: trainDuration(context, DialMotion.chartMorph),
                  switchInCurve: DialMotion.enter,
                  switchOutCurve: DialMotion.enter,
                  child: LiftChart(
                    key: ValueKey<LiftRange>(_range),
                    sessions: shown,
                    best: best,
                    pounds: pounds,
                    range: _range,
                    name: widget.name,
                  ),
                ),
                const SizedBox(height: DialSpace.s),
                _Key(
                  measure: measure,
                  best: best,
                  pounds: pounds,
                  today: today,
                ),
              ] else
                Text(LiftWords.fewIn(_range), style: small),
              const SizedBox(height: DialSpace.m),
              Text(LiftWords.how(measure), style: small),
            ],
          ),
        ),
        const SizedBox(height: DialSpace.xl),
        TrainSectionLabel(
          LiftWords.sessions,
          trailing: Text(formatCount(history.length), style: small),
        ),
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: TrainRows(
            inset: 16,
            children: <Widget>[
              for (final LiftSession s in listed)
                _SessionRow(
                  session: s,
                  today: today,
                  pounds: pounds,
                  onTap: () => _open(s.log.id),
                ),
            ],
          ),
        ),
        if (!_everyOne && history.length > _listed) ...<Widget>[
          const SizedBox(height: DialSpace.xs),
          Center(
            child: TrainButton(
              label: LiftWords.earlier,
              kind: TrainButtonKind.quiet,
              expand: false,
              onPressed: () => setState(() => _everyOne = true),
            ),
          ),
        ],
      ];
    }

    return TrainRoute(
      title: widget.name,
      children: <Widget>[
        ...body,
        const SizedBox(height: DialSpace.xl),
      ],
    );
  }
}

/// "Wed 9 Dec", or "9 Dec 2025" in another year.
String _dayWords(DateTime day, DateTime today) => day.year == today.year
    ? '${formatWeekdayShort(day)} ${formatShortDay(day)}'
    : DateFormat.yMMMd(formatLocale).format(day);

/// What the chart's marks are, and the best set in the range.
class _Key extends StatelessWidget {
  const _Key({
    required this.measure,
    required this.best,
    required this.pounds,
    required this.today,
  });

  final LiftMeasure measure;
  final LiftSession? best;
  final bool pounds;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final TextStyle style = DialTypeScale.bodyS.copyWith(
      color: DialColors.of(context).muted,
    );
    Widget item(Widget mark, String words) => Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        // On the first line's middle, however the words wrap.
        SizedBox(
          height:
              style.fontSize! *
              (style.height ?? 1.2) *
              MediaQuery.textScalerOf(context).scale(1),
          child: Center(child: mark),
        ),
        const SizedBox(width: 6),
        Flexible(child: Text(words, style: style)),
      ],
    );
    return Wrap(
      spacing: DialSpace.m,
      runSpacing: 4,
      children: <Widget>[
        item(
          Container(width: 16, height: 2.5, color: train.flare.fill),
          LiftWords.eyebrow(measure),
        ),
        if (best case final LiftSession b)
          item(
            Container(
              width: 11,
              height: 11,
              decoration: BoxDecoration(
                shape: Skin.of(context).disc,
                color: train.sun.fill,
                border: Border.all(
                  color: Theme.of(context).colorScheme.onSurface,
                  width: 1.5,
                ),
              ),
            ),
            'Best ${bestWords(b, pounds: pounds)}, first on '
            '${_dayWords(b.day, today)}',
          ),
      ],
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({
    required this.session,
    required this.today,
    required this.pounds,
    required this.onTap,
  });

  final LiftSession session;
  final DateTime today;
  final bool pounds;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final bool large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final String title = session.log.served?.spec.title ?? 'Session';
    final String detail = <String>[
      _dayWords(session.day, today),
      title,
      '${session.sets}\u00A0${pluralWord(session.sets, one: 'set', other: 'sets')}',
    ].join('\u00A0· ');
    final bool loaded = session.measure == LiftMeasure.load;
    final String best = bestWords(session, pounds: pounds);
    final String estimate =
        '~${estimateNumber(session.value, pounds: pounds)}\u00A0'
        '${loadUnit(pounds: pounds)}';
    final TextStyle muted = DialTypeScale.bodyS.copyWith(color: dial.muted);
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          best,
          style: DialTypeScale.label.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        Text(detail, style: muted),
        if (large && loaded) Text('Estimate $estimate', style: muted),
      ],
    );
    return Semantics(
      button: true,
      label:
          'Best set $best, $detail'
          '${loaded ? ', estimate $estimate' : ''}. Opens the session',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: <Widget>[
              Expanded(child: words),
              if (!large && loaded) ...<Widget>[
                const SizedBox(width: 8),
                Text(estimate, style: muted),
              ],
              const SizedBox(width: 8),
              StrokeIcon(DialGlyph.right, size: 18, color: dial.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// The lift's figure against time: a dot for each session where it falls in
/// time, a line through them, and the best set ringed.
class LiftChart extends StatelessWidget {
  const LiftChart({
    super.key,
    required this.sessions,
    required this.best,
    required this.pounds,
    required this.range,
    required this.name,
  });

  /// Oldest first, all of one measure; at least two.
  final List<LiftSession> sessions;
  final LiftSession? best;
  final bool pounds;
  final LiftRange range;
  final String name;

  static const double plotHeight = 200;
  static const double _gap = 8;

  double _x(DateTime day) =>
      day.difference(sessions.first.day).inMinutes / Duration.minutesPerDay;

  double _y(LiftSession s) =>
      s.measure == LiftMeasure.load && pounds ? s.value / kgPerPound : s.value;

  bool get _counted => sessions.first.measure != LiftMeasure.load;

  @override
  Widget build(BuildContext context) {
    final DialColors dial = DialColors.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TrainColors train = TrainColors.of(context);
    final TrainHue hue = train.flare;
    final TextStyle axis = DialType.of(
      context,
    ).monoS.copyWith(color: dial.muted);

    final List<double> ys = <double>[
      for (final LiftSession s in sessions) _y(s),
    ];
    final double low = ys.reduce(math.min);
    final double high = ys.reduce(math.max);
    final double raw = chartStep(math.max(high - low, 1) / 3);
    // Reps and seconds come whole.
    final double step = _counted ? math.max(raw, 1) : raw;
    final double minY = (low / step).floor() * step;
    final double maxY = math.max((high / step).ceil() * step, minY + step);

    final double lastX = math.max(_x(sessions.last.day), 1);
    final DateFormat dates = range == LiftRange.quarter
        ? DateFormat.MMMd(formatLocale)
        : DateFormat.yMMM(formatLocale);
    String yLabel(double v) => v.toStringAsFixed(step < 1 ? 1 : 0);
    final double left =
        <double>[
          for (double v = minY; v <= maxY + step / 2; v += step)
            chartLabelSize(context, yLabel(v), axis).width,
        ].reduce(math.max) +
        _gap;
    final double foot = chartLabelSize(context, '0', axis).height + _gap;
    final LiftMeasure measure = sessions.first.measure;
    final String unit = valueUnit(measure, pounds: pounds, spoken: true);
    String spoken(LiftSession s) => measure == LiftMeasure.load
        ? 'about ${valueNumber(s, pounds: pounds)} $unit'
        : '${valueNumber(s)} $unit';
    final LiftSession first = sessions.first;
    final LiftSession last = sessions.last;

    return Semantics(
      container: true,
      label:
          '$name, ${LiftWords.eyebrow(measure).toLowerCase()} over '
          '${range == LiftRange.all ? 'every session' : 'the last ${range.label}'}: '
          'from ${spoken(first)} on ${formatShortDay(first.day)} to '
          '${spoken(last)} on ${formatShortDay(last.day)}.'
          '${best == null ? '' : ' Best set ${bestWords(best!, pounds: pounds)} on ${formatShortDay(best!.day)}.'}',
      excludeSemantics: true,
      child: SizedBox(
        // Taller at large text, where the axis labels take more of it.
        height:
            plotHeight *
            MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.6),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints box) {
            final double width = math.max(1, box.maxWidth - left);
            final double dateWidth = chartLabelSize(
              context,
              dates.format(last.day),
              axis,
            ).width;
            final int labels = math.max(
              2,
              math.min(4, width ~/ (dateWidth * 1.6)),
            );
            final double every = lastX / (labels - 1);
            final bool many = sessions.length > 60;
            return LineChart(
              duration: Duration.zero,
              LineChartData(
                minX: 0,
                maxX: lastX,
                minY: minY,
                maxY: maxY,
                lineTouchData: const LineTouchData(enabled: false),
                borderData: FlBorderData(show: false),
                clipData: const FlClipData.none(),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: step,
                  getDrawingHorizontalLine: (double _) => chartLook(
                    context,
                  ).grid(FlLine(color: dial.line, strokeWidth: 1)),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: left,
                      interval: step,
                      getTitlesWidget: (double v, TitleMeta _) => Padding(
                        padding: const EdgeInsets.only(right: _gap),
                        child: Text(
                          yLabel(v),
                          style: axis,
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: foot,
                      interval: every,
                      getTitlesWidget: (double v, TitleMeta meta) =>
                          ((v / every) - (v / every).round()).abs() > 0.01
                          ? const SizedBox.shrink()
                          : SideTitleWidget(
                              meta: meta,
                              fitInside: SideTitleFitInsideData.fromTitleMeta(
                                meta,
                                distanceFromEdge: 0,
                              ),
                              child: Text(
                                dates.format(
                                  first.day.add(
                                    Duration(
                                      minutes: (v * Duration.minutesPerDay)
                                          .round(),
                                    ),
                                  ),
                                ),
                                style: axis,
                                maxLines: 1,
                                softWrap: false,
                              ),
                            ),
                    ),
                  ),
                ),
                lineBarsData: <LineChartBarData>[
                  LineChartBarData(
                    spots: <FlSpot>[
                      for (final LiftSession s in sessions)
                        FlSpot(_x(s.day), _y(s)),
                    ],
                    barWidth: 2.5,
                    isStrokeCapRound: chartLook(context).roundCap(true),
                    color: hue.fill,
                    dotData: FlDotData(
                      getDotPainter:
                          (FlSpot _, double _, LineChartBarData _, int i) =>
                              chartLook(context).dot(
                                FlDotCirclePainter(
                                  radius: many ? 2 : 3,
                                  color: hue.fill,
                                  strokeWidth: 0,
                                ),
                              ),
                    ),
                  ),
                  if (best case final LiftSession b)
                    LineChartBarData(
                      spots: <FlSpot>[FlSpot(_x(b.day), _y(b))],
                      barWidth: 0,
                      color: Colors.transparent,
                      dotData: FlDotData(
                        getDotPainter:
                            (FlSpot _, double _, LineChartBarData _, int _) =>
                                chartLook(context).dot(
                                  FlDotCirclePainter(
                                    radius: 6,
                                    color: train.sun.fill,
                                    strokeColor: scheme.onSurface,
                                    strokeWidth: 2,
                                  ),
                                ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
