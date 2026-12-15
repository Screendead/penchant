// Weight over time on Progress: the weigh-ins and Health's body mass as
// points, their smoothed trend, body fat as estimates, and every weigh-in to
// change.

import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/body/body_fat.dart';
import 'package:tracker/train/body/body_health.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_sheet.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/body/weight_trend.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/chart_text.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/widgets/chart_look.dart';

/// How much of the history the graph shows.
enum WeightRange {
  month('1 month', 1),
  quarter('3 months', 3),
  year('1 year', 12),
  all('All', null);

  const WeightRange(this.label, this.months);

  final String label;
  final int? months;

  /// The first moment shown, for a graph ending [today]; null for all.
  DateTime? from(DateTime today) => months == null
      ? null
      : DateTime(today.year, today.month - months!, today.day);
}

class WeightWords {
  static const String title = 'Weight';
  static const String log = 'Log a weigh-in';
  static const String none = 'No weigh-ins yet';
  static const String noneBody =
      'Log one from the Log button, the weekly notification or here. Weight '
      'from Apple Health shows here too.';
  static const String trend = 'Trend';
  static const String weighIn = 'Weigh-in';
  static const String fromHealth = 'From Health';
  static const String bodyFat = 'Body fat, estimated';
  static const String tapeMethod = 'Tape measure, US Navy formula';
  static const String scaleMethod = 'Scale, from Apple Health';
  static const String accuracy =
      'Both are estimates, not measurements. The Navy formula is within about '
      '3 to 4 points of a lab test; a scale’s reading moves with how much '
      'water you hold.';
  static const String noFat =
      'Add waist and neck measurements to a weigh-in (and hips, for women) for '
      'an estimate from the US Navy formula. A scale that writes body fat to '
      'Apple Health shows here too.';
  static const String all = 'Every weigh-in';
  static const String tapeShort = 'tape';
  static const String earlier = 'Earlier weigh-ins';
}

class WeightPage extends ConsumerStatefulWidget {
  const WeightPage({super.key, required this.today});

  final DateTime today;

  static const String route = '/train/weight';

  @override
  ConsumerState<WeightPage> createState() => _WeightPageState();
}

class _WeightPageState extends ConsumerState<WeightPage> {
  WeightRange _range = WeightRange.quarter;
  bool _everyOne = false;

  /// Weigh-ins listed before "Earlier weigh-ins".
  static const int _listed = 10;

  @override
  Widget build(BuildContext context) {
    final bool pounds =
        ref.watch(trainingProfileProvider).value?.liftsInPounds ?? false;
    final AsyncValue<List<LoggedWeighIn>> loaded = ref.watch(weighInsProvider);
    final List<LoggedWeighIn> weighIns =
        loaded.value ?? const <LoggedWeighIn>[];
    final BodyHealth health =
        ref.watch(bodyHealthProvider).value ?? BodyHealth.none;
    final IntakeState intake =
        ref.watch(coachStateProvider).value?.intake ?? const IntakeState();
    final List<WeightPoint> series = weightSeries(weighIns, health.kg);
    final List<double> trend = weightTrend(series);
    final DateTime? from = _range.from(widget.today);
    final List<int> shown = <int>[
      for (int i = 0; i < series.length; i++)
        if (from == null || !series[i].at.isBefore(from)) i,
    ];
    final BodyFatEstimate? tape = tapeEstimates(
      weighIns,
      sex: navySexOf(intake),
      heightCm: heightCmOf(intake),
    ).firstOrNull;
    final BodyFatEstimate? scale = health.latestFat;
    final TrainHue hue = TrainColors.of(context).tide;

    return TrainRoute(
      title: WeightWords.title,
      pinned: TrainButton(
        label: WeightWords.log,
        large: true,
        onPressed: () => unawaited(showWeighInSheet(context)),
      ),
      children: <Widget>[
        if (loaded.isLoading && !loaded.hasValue)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: DialSpace.xl),
            child: Center(child: CircularProgressIndicator.adaptive()),
          )
        else if (series.isEmpty)
          TrainEmpty(
            art: InkArt.scale,
            hue: TrainColors.of(context).tide,
            title: WeightWords.none,
            body: WeightWords.noneBody,
          )
        else
          TrainCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TrainChoiceChips<WeightRange>(
                  dense: true,
                  hue: hue,
                  options: <(WeightRange, String)>[
                    for (final WeightRange r in WeightRange.values)
                      (r, r.label),
                  ],
                  selected: <WeightRange>{_range},
                  onTap: (WeightRange r) => setState(() => _range = r),
                ),
                const SizedBox(height: DialSpace.m),
                Text(
                  WeightWords.trend.toUpperCase(),
                  style: TrainTypeScale.eyebrow.copyWith(color: hue.ink),
                ),
                const SizedBox(height: DialSpace.xxs),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TrainNumeral(
                    weighNumber(trend.last, pounds: pounds),
                    unit: pounds ? 'lb' : 'kg',
                  ),
                ),
                Text(
                  _latestWords(series.last, widget.today, pounds),
                  style: DialTypeScale.bodyS.copyWith(
                    color: DialColors.of(context).muted,
                  ),
                ),
                if (shown.isNotEmpty) ...<Widget>[
                  const SizedBox(height: DialSpace.l),
                  WeightChart(
                    points: <WeightPoint>[for (final int i in shown) series[i]],
                    trend: <double>[for (final int i in shown) trend[i]],
                    pounds: pounds,
                    range: _range,
                  ),
                  const SizedBox(height: DialSpace.s),
                  _Key(health: shown.any((int i) => series[i].health)),
                ],
              ],
            ),
          ),
        const SizedBox(height: DialSpace.xl),
        const TrainSectionLabel(WeightWords.bodyFat),
        TrainCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (tape == null && scale == null)
                Text(WeightWords.noFat, style: DialTypeScale.body)
              else ...<Widget>[
                for (final BodyFatEstimate e in <BodyFatEstimate>[
                  ?tape,
                  ?scale,
                ])
                  _FatRow(estimate: e, today: widget.today),
                const SizedBox(height: DialSpace.xs),
                Text(
                  WeightWords.accuracy,
                  style: DialTypeScale.bodyS.copyWith(
                    color: DialColors.of(context).muted,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (weighIns.isNotEmpty) ...<Widget>[
          const SizedBox(height: DialSpace.xl),
          const TrainSectionLabel(WeightWords.all),
          TrainCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TrainRows(
              inset: 16,
              children: <Widget>[
                for (final LoggedWeighIn w in weighIns.take(
                  _everyOne ? weighIns.length : _listed,
                ))
                  _WeighInRow(weighIn: w, today: widget.today, pounds: pounds),
              ],
            ),
          ),
          if (!_everyOne && weighIns.length > _listed) ...<Widget>[
            const SizedBox(height: DialSpace.xs),
            Center(
              child: TrainButton(
                label: WeightWords.earlier,
                kind: TrainButtonKind.quiet,
                expand: false,
                onPressed: () => setState(() => _everyOne = true),
              ),
            ),
          ],
        ],
        const SizedBox(height: DialSpace.xl),
      ],
    );
  }

  static String _latestWords(WeightPoint p, DateTime today, bool pounds) =>
      'Last ${p.health ? 'from Health' : 'weighed'} '
      '${weighWords(p.kg, pounds: pounds)}, '
      '${dayWord(p.at, today).toLowerCase() == 'today' ? 'today' : formatShortDay(p.at)}';
}

String _when(DateTime at, DateTime today) =>
    switch (daysBetween(startOfDay(at), today)) {
      0 => 'Today',
      1 => 'Yesterday',
      _ when at.year == today.year => DateFormat.MMMEd(formatLocale).format(at),
      _ => formatDate(at),
    };

class _FatRow extends StatelessWidget {
  const _FatRow({required this.estimate, required this.today});

  final BodyFatEstimate estimate;
  final DateTime today;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: DialSpace.s),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        TrainNumeral(
          '~${estimate.pct.round()}',
          size: TrainNumeralSize.m,
          unit: '%',
          semanticsLabel: 'About ${estimate.pct.round()} percent, an estimate',
        ),
        const SizedBox(width: DialSpace.s),
        Expanded(
          child: Text(
            '${estimate.method == BodyFatMethod.tape ? WeightWords.tapeMethod : WeightWords.scaleMethod}'
            ' · ${_when(estimate.at, today)}',
            style: DialTypeScale.bodyS.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ],
    ),
  );
}

class _WeighInRow extends StatelessWidget {
  const _WeighInRow({
    required this.weighIn,
    required this.today,
    required this.pounds,
  });

  final LoggedWeighIn weighIn;
  final DateTime today;
  final bool pounds;

  @override
  Widget build(BuildContext context) {
    final bool use24 = MediaQuery.alwaysUse24HourFormatOf(context);
    return TrainInboxRow(
      icon: const TrainIcon(TrainGlyph.scale),
      title: weighWords(weighIn.kg, pounds: pounds),
      detail: <String>[
        '${_when(weighIn.at, today)}, '
            '${formatTime(weighIn.at, alwaysUse24HourFormat: use24)}',
        if (weighIn.entry.measured) WeightWords.tapeShort,
      ].join(' · '),
      onTap: () => unawaited(showWeighInSheet(context, editing: weighIn)),
    );
  }
}

/// What the chart's marks are.
class _Key extends StatelessWidget {
  const _Key({required this.health});

  final bool health;

  @override
  Widget build(BuildContext context) {
    final TrainHue hue = TrainColors.of(context).tide;
    final TextStyle style = DialTypeScale.bodyS.copyWith(
      color: DialColors.of(context).muted,
    );
    Widget item(Widget mark, String words) => Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        mark,
        const SizedBox(width: 6),
        Text(words, style: style),
      ],
    );
    Widget dot({required bool hollow}) => Container(
      width: 9,
      height: 9,
      decoration: BoxDecoration(
        shape: Skin.of(context).disc,
        color: hollow ? null : hue.fill,
        border: hollow ? Border.all(color: hue.fill, width: 1.5) : null,
      ),
    );
    return Wrap(
      spacing: DialSpace.m,
      runSpacing: 4,
      children: <Widget>[
        item(
          Container(
            width: 16,
            height: 2.5,
            color: Theme.of(context).colorScheme.onSurface,
          ),
          WeightWords.trend,
        ),
        item(dot(hollow: false), WeightWords.weighIn),
        if (health) item(dot(hollow: true), WeightWords.fromHealth),
      ],
    );
  }
}

/// Weight against time: each point where it falls in time, the trend as a
/// line through them.
class WeightChart extends StatelessWidget {
  const WeightChart({
    super.key,
    required this.points,
    required this.trend,
    required this.pounds,
    required this.range,
  });

  /// Oldest first, with [trend] beside each.
  final List<WeightPoint> points;
  final List<double> trend;
  final bool pounds;
  final WeightRange range;

  static const double plotHeight = 200;
  static const double _gap = 8;

  // Days from the first point: fl_chart labels multiples of the interval
  // from 0, so from the first point they fall where they are meant to.
  double _x(DateTime at) =>
      at.difference(points.first.at).inMinutes / Duration.minutesPerDay;

  double _y(double kg) => pounds ? kg / kgPerPound : kg;

  @override
  Widget build(BuildContext context) {
    final DialColors dial = DialColors.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TrainHue hue = TrainColors.of(context).tide;
    final TextStyle axis = DialType.of(
      context,
    ).monoS.copyWith(color: dial.muted);

    final List<double> ys = <double>[
      for (final WeightPoint p in points) _y(p.kg),
      for (final double t in trend) _y(t),
    ];
    final double low = ys.reduce(math.min);
    final double high = ys.reduce(math.max);
    final double step = chartStep(math.max(high - low, 1) / 3);
    final double minY = (low / step).floor() * step;
    final double maxY = math.max((high / step).ceil() * step, minY + step);

    const double firstX = 0;
    final double lastX = math.max(_x(points.last.at), 1);
    final DateFormat dates =
        range == WeightRange.month || range == WeightRange.quarter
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

    final WeightPoint last = points.last;
    return Semantics(
      container: true,
      label:
          'Weight over ${range == WeightRange.all ? 'all your weigh-ins' : range.label}: '
          'from ${weighWords(points.first.kg, pounds: pounds)} on '
          '${formatShortDay(points.first.at)} to '
          '${weighWords(last.kg, pounds: pounds)} on ${formatShortDay(last.at)}. '
          'Trend ${weighWords(trend.last, pounds: pounds)}.',
      excludeSemantics: true,
      child: SizedBox(
        height: plotHeight,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints box) {
            final double width = math.max(1, box.maxWidth - left);
            final double dateWidth = chartLabelSize(
              context,
              dates.format(last.at),
              axis,
            ).width;
            final int labels = math.max(
              2,
              math.min(4, width ~/ (dateWidth * 1.6)),
            );
            final double span = lastX - firstX;
            final double every = span / (labels - 1);
            return LineChart(
              duration: trainStill(context)
                  ? Duration.zero
                  : DialMotion.chartMorph,
              curve: DialMotion.travel,
              LineChartData(
                minX: firstX,
                maxX: lastX,
                minY: minY,
                maxY: maxY,
                lineTouchData: const LineTouchData(enabled: false),
                borderData: FlBorderData(show: false),
                clipData: const FlClipData.all(),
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
                                  points.first.at.add(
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
                  for (final bool fromHealth in <bool>[true, false])
                    LineChartBarData(
                      spots: <FlSpot>[
                        for (final WeightPoint p in points)
                          if (p.health == fromHealth)
                            FlSpot(_x(p.at), _y(p.kg)),
                      ],
                      barWidth: 0,
                      color: Colors.transparent,
                      dotData: FlDotData(
                        getDotPainter:
                            (FlSpot _, double _, LineChartBarData _, int _) =>
                                chartLook(context).dot(
                                  FlDotCirclePainter(
                                    radius: points.length > 120 ? 2.5 : 3.5,
                                    color: fromHealth
                                        ? scheme.surface
                                        : hue.fill,
                                    strokeColor: hue.fill,
                                    strokeWidth: fromHealth ? 1.5 : 0,
                                  ),
                                ),
                      ),
                    ),
                  LineChartBarData(
                    spots: <FlSpot>[
                      for (final (int i, WeightPoint p) in points.indexed)
                        FlSpot(_x(p.at), _y(trend[i])),
                    ],
                    barWidth: 2.5,
                    isStrokeCapRound: chartLook(context).roundCap(true),
                    color: scheme.onSurface,
                    dotData: const FlDotData(show: false),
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

/// Progress's way in: the latest weight, or a first weigh-in to log.
class WeightCard extends ConsumerWidget {
  const WeightCard({super.key, required this.today});

  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool pounds =
        ref.watch(trainingProfileProvider).value?.liftsInPounds ?? false;
    final LoggedWeighIn? latest = ref
        .watch(weighInsProvider)
        .value
        ?.firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(bottom: DialSpace.xl),
      child: TrainCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: TrainInboxRow(
          icon: const TrainIcon(TrainGlyph.scale),
          hue: TrainColors.of(context).tide,
          title: WeightWords.title,
          detail: latest == null
              ? 'Weigh-ins over time, and body fat as an estimate'
              : '${weighWords(latest.kg, pounds: pounds)} · '
                    '${_when(latest.at, today)}',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              settings: const RouteSettings(name: WeightPage.route),
              builder: (_) => WeightPage(today: today),
            ),
          ),
        ),
      ),
    );
  }
}
