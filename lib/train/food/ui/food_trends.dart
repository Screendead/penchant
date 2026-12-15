import 'dart:async';
import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/chart_scale.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/food/reference_intakes.dart';
import 'package:tracker/train/food/ui/day_nutrients.dart';
import 'package:tracker/train/food/ui/food_day.dart';
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/nutrition.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/chart_text.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/widgets/chart_look.dart';

/// What a trend is drawn against: a range, or one amount with no [high].
typedef FoodAim = ({double low, double? high, String words});

/// The meal guide's range for protein, else the day's reference intake.
FoodAim? aimFor(Nutrient n, FoodPerson person, NutritionGuide? guide) {
  if (n == Nutrient.proteinG) {
    return guide == null
        ? null
        : (
            low: guide.proteinAimLowG.toDouble(),
            high: guide.proteinAimHighG.toDouble(),
            words: 'Aim, ${guide.proteinAimLowG}–${guide.proteinAimHighG} g',
          );
  }
  final ReferenceIntake? ref = referenceIntake(
    n,
    age: person.age,
    sex: person.sex,
    dairyFree: person.dairyFree,
  );
  return ref == null
      ? null
      : (
          low: ref.amount,
          high: null,
          words: ref.limit
              ? 'At most ${referenceWords(n, ref.amount)}'
              : 'Reference intake, ${referenceWords(n, ref.amount)}',
        );
}

/// One nutrient a day over 7, 30 or 90 days.
class FoodTrendsView extends StatefulWidget {
  const FoodTrendsView({
    super.key,
    required this.log,
    required this.today,
    required this.nutrient,
    required this.person,
    required this.guide,
    required this.onNutrient,
    required this.onOpenDay,
  });

  final List<LoggedMeal> log;
  final DateTime today;
  final Nutrient nutrient;
  final FoodPerson person;
  final NutritionGuide? guide;
  final ValueChanged<Nutrient> onNutrient;
  final ValueChanged<DateTime> onOpenDay;

  static const List<int> spans = <int>[7, 30, 90];
  static const String change = 'Another nutrient';
  static const String pick = 'Show';

  @override
  State<FoodTrendsView> createState() => _FoodTrendsViewState();
}

class _FoodTrendsViewState extends State<FoodTrendsView> {
  int _days = 30;
  int? _shown;

  Set<Nutrient> get _among => <Nutrient>{
    Nutrient.kcal,
    Nutrient.proteinG,
    widget.nutrient,
    ...nutrientsIn(widget.log),
  };

  Future<void> _ask() async {
    final Nutrient? n = await askNutrient(
      context,
      title: FoodTrendsView.pick,
      among: _among,
      shown: widget.nutrient,
    );
    if (n != null) widget.onNutrient(n);
  }

  @override
  Widget build(BuildContext context) {
    final bool wide = trainIsWide(context);
    final Nutrient n = widget.nutrient;
    final FoodTrend trend = FoodTrend.of(
      widget.log,
      n,
      days: _days,
      today: widget.today,
    );
    final double? average = trend.average;
    final int shown = (_shown ?? trend.length - 1).clamp(0, trend.length - 1);
    final DateTime day = trend.dayAt(shown);
    final FoodAim? aim = aimFor(n, widget.person, widget.guide);

    return TrainColumns(
      main: <Widget>[
        TrainCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TrainChoiceChips<int>(
                dense: true,
                hue: TrainColors.of(context).sun,
                options: <(int, String)>[
                  for (final int d in FoodTrendsView.spans) (d, '$d days'),
                ],
                selected: <int>{_days},
                onTap: (int d) => setState(() {
                  _days = d;
                  _shown = null;
                }),
              ),
              const SizedBox(height: DialSpace.m),
              Text(
                n.label.toUpperCase(),
                style: TrainTypeScale.eyebrow.copyWith(
                  color: TrainColors.of(context).sun.ink,
                ),
              ),
              const SizedBox(height: DialSpace.xxs),
              if (average != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TrainNumeral(
                    figureNumber(n, average),
                    unit: '${n.unit} a day',
                  ),
                ),
              Text(trend.basis, style: foodSmall(context)),
              if (trend.knownDays > 0) ...<Widget>[
                const SizedBox(height: DialSpace.l),
                FoodTrendChart(
                  trend: trend,
                  today: widget.today,
                  aim: aim,
                  shown: shown,
                  onShow: (int i) => setState(() => _shown = i),
                ),
                const SizedBox(height: DialSpace.s),
                _Key(
                  aim: aim,
                  partial: <int>[
                    for (int i = 0; i < trend.length; i++)
                      if (trend.values[i] != null && trend.shares[i] < 1) i,
                  ].isNotEmpty,
                ),
              ],
              if (!wide)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Padding(
                    padding: const EdgeInsets.only(top: DialSpace.s),
                    child: TrainButton(
                      label: FoodTrendsView.change,
                      kind: TrainButtonKind.outline,
                      expand: false,
                      onPressed: () => unawaited(_ask()),
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (trend.logged[shown] && trend.knownDays > 0) ...<Widget>[
          const SizedBox(height: DialSpace.s),
          TrainCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TrainInboxRow(
              icon: const TrainIcon(TrainGlyph.food),
              hue: TrainColors.of(context).sun,
              title:
                  'Open ${dayWord(day, widget.today).toLowerCase() == 'today' ? 'today' : formatShortDay(day)}',
              detail: 'Its meals, and what was in them',
              onTap: () => widget.onOpenDay(day),
            ),
          ),
        ],
        const SizedBox(height: DialSpace.xl),
      ],
      side: <Widget>[
        if (wide)
          NutrientList(among: _among, shown: n, onPick: widget.onNutrient),
      ],
    );
  }
}

/// A bar a day. A day with no meal logged, or with none that gives the
/// figure, has none; a day whose figure is only part known is paler.
/// Dragging, the arrow keys or a screen reader's adjust choose a day, read
/// out above.
class FoodTrendChart extends StatelessWidget {
  const FoodTrendChart({
    super.key,
    required this.trend,
    required this.today,
    required this.aim,
    required this.shown,
    required this.onShow,
  });

  final FoodTrend trend;
  final DateTime today;
  final FoodAim? aim;
  final int shown;
  final ValueChanged<int> onShow;

  static const double plotHeight = 190;
  static const double _gap = 8;

  // roundScale works in whole numbers.
  static const int _fine = 100;

  String _day(int i) {
    final DateTime day = trend.dayAt(i);
    return day == today ? 'Today' : formatShortDay(day);
  }

  String _reads(int i) {
    final double? v = trend.values[i];
    if (!trend.logged[i]) return 'No meal logged';
    if (v == null) return notKnown;
    final double share = trend.shares[i];
    return <String>[
      figureWords(trend.nutrient, v),
      if (share < 1) '${(share * 100).round().clamp(1, 99)}% known',
    ].join(' · ');
  }

  String _spoken(int i) =>
      '${_day(i)}, ${spokenFigure(_reads(i).replaceAll(' · ', ', '))}';

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final int n = trend.length;
    final double? average = trend.average;
    final VoidCallback? earlier = shown > 0 ? () => onShow(shown - 1) : null;
    final VoidCallback? later = shown < n - 1 ? () => onShow(shown + 1) : null;

    return Semantics(
      container: true,
      label:
          '${trend.nutrient.label} over ${trend.length} days. '
          '${average == null ? '' : 'Average ${figureWords(trend.nutrient, average)} a day. '}'
          '${trend.basis}.${aim == null ? '' : ' ${aim!.words}.'}',
      value: _spoken(shown),
      decreasedValue: earlier == null ? null : _spoken(shown - 1),
      increasedValue: later == null ? null : _spoken(shown + 1),
      onDecrease: earlier,
      onIncrease: later,
      excludeSemantics: true,
      child: Focus(
        onKeyEvent: (FocusNode _, KeyEvent event) {
          if (event is KeyUpEvent) return KeyEventResult.ignored;
          final VoidCallback? move = switch (event.logicalKey) {
            LogicalKeyboardKey.arrowLeft => earlier,
            LogicalKeyboardKey.arrowRight => later,
            _ => null,
          };
          move?.call();
          return move == null ? KeyEventResult.ignored : KeyEventResult.handled;
        },
        child: Builder(
          builder: (BuildContext context) => DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: skinRadius(context, 12),
              border: Focus.of(context).hasPrimaryFocus
                  ? Border.all(
                      color: scheme.primary,
                      width: 2,
                      strokeAlign: BorderSide.strokeAlignOutside,
                    )
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: <Widget>[
                    Text(
                      _reads(shown),
                      style: foodTitle(
                        context,
                      ).copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(_day(shown), style: foodSmall(context)),
                  ],
                ),
                const SizedBox(height: DialSpace.xs),
                _plot(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _plot(BuildContext context) {
    final DialColors dial = DialColors.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TrainHue hue = TrainColors.of(context).sun;
    final TextStyle axis = DialType.of(
      context,
    ).monoS.copyWith(color: dial.muted);
    final int n = trend.length;
    final double? average = trend.average;
    final double highest = <double>[
      ...trend.values.whereType<double>(),
      ?aim?.low,
      ?aim?.high,
    ].reduce(math.max);
    final double numberHeight = chartLabelSize(context, '0', axis).height;
    final double foot = numberHeight + _gap;
    final ({int top, int step}) scale = roundScale(
      math.max(1, (highest * 1.08 * _fine).ceil()),
      math.max(1, math.min(4, (plotHeight - foot) ~/ (numberHeight + _gap))),
    );
    final double top = scale.top / _fine;
    String label(double v) => figureNumber(trend.nutrient, v);
    final double left =
        <double>[
          for (int at = 0; at <= scale.top; at += scale.step)
            chartLabelSize(context, label(at / _fine), axis).width,
        ].reduce(math.max) +
        _gap;
    final double dateWidth = <double>[
      for (int i = 0; i < n; i++) chartLabelSize(context, _day(i), axis).width,
    ].reduce(math.max);

    return SizedBox(
      height: plotHeight,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) {
          final double width = math.max(1, box.maxWidth - left);
          final double slot = width / n;
          final double bar = (slot * 0.68).clamp(2, 26);
          final Set<int> dated = labelIndices(
            n,
            labelsThatFit(width, dateWidth),
          ).toSet();
          void at(Offset p) => onShow(((p.dx - left) ~/ slot).clamp(0, n - 1));
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (TapDownDetails d) => at(d.localPosition),
            onHorizontalDragUpdate: (DragUpdateDetails d) =>
                at(d.localPosition),
            child: BarChart(
              duration: trainStill(context)
                  ? Duration.zero
                  : DialMotion.chartMorph,
              curve: DialMotion.travel,
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                minY: 0,
                maxY: top,
                barTouchData: const BarTouchData(enabled: false),
                borderData: FlBorderData(show: false),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: scale.step / _fine,
                  getDrawingHorizontalLine: (double _) => chartLook(
                    context,
                  ).grid(FlLine(color: dial.line, strokeWidth: 1)),
                ),
                rangeAnnotations: RangeAnnotations(
                  horizontalRangeAnnotations: <HorizontalRangeAnnotation>[
                    if (aim case (
                      :final double low,
                      :final double high?,
                      words: _,
                    ))
                      HorizontalRangeAnnotation(
                        y1: low,
                        y2: high,
                        color: hue.wash,
                      ),
                  ],
                ),
                extraLinesData: ExtraLinesData(
                  horizontalLines: <HorizontalLine>[
                    if (aim case (:final double low, high: null, words: _))
                      HorizontalLine(
                        y: low,
                        color: scheme.onSurface,
                        strokeWidth: 1.25,
                      ),
                    if (average != null)
                      HorizontalLine(
                        y: average,
                        color: scheme.onSurface,
                        strokeWidth: 1.5,
                        dashArray: const <int>[5, 4],
                      ),
                  ],
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: left,
                      interval: scale.step / _fine,
                      getTitlesWidget: (double v, TitleMeta _) => Padding(
                        padding: const EdgeInsets.only(right: _gap),
                        child: Text(
                          label(v),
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
                      getTitlesWidget: (double v, TitleMeta meta) =>
                          !dated.contains(v.round())
                          ? const SizedBox.shrink()
                          : SideTitleWidget(
                              meta: meta,
                              fitInside: SideTitleFitInsideData.fromTitleMeta(
                                meta,
                                distanceFromEdge: 0,
                              ),
                              child: Text(
                                _day(v.round()),
                                style: axis,
                                maxLines: 1,
                                softWrap: false,
                              ),
                            ),
                    ),
                  ),
                ),
                barGroups: <BarChartGroupData>[
                  for (int i = 0; i < n; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: <BarChartRodData>[
                        BarChartRodData(
                          // A day that came to nothing keeps a sliver: no
                          // bar at all means no figure.
                          toY: switch (trend.values[i]) {
                            final double v => math.max(v, top * 0.008),
                            null => 0,
                          },
                          width: bar,
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(
                              skinCorner(context, math.min(4, bar / 2)),
                            ),
                          ),
                          color: hue.fill.withValues(
                            alpha: trend.shares[i] < 1 ? 0.45 : 1,
                          ),
                          backDrawRodData: BackgroundBarChartRodData(
                            show: i == shown,
                            toY: top,
                            color: scheme.onSurface.withValues(alpha: 0.08),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// What the chart's lines and paler bars are.
class _Key extends StatelessWidget {
  const _Key({required this.aim, required this.partial});

  final FoodAim? aim;
  final bool partial;

  @override
  Widget build(BuildContext context) {
    final TrainHue hue = TrainColors.of(context).sun;
    final Color ink = Theme.of(context).colorScheme.onSurface;
    Widget line({bool dashed = false}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: dashed
          ? <Widget>[
              for (int i = 0; i < 2; i++)
                Padding(
                  padding: EdgeInsets.only(left: i == 0 ? 0 : 3),
                  child: ColoredBox(
                    color: ink,
                    child: const SizedBox(width: 6, height: 2),
                  ),
                ),
            ]
          : <Widget>[
              ColoredBox(
                color: ink,
                child: const SizedBox(width: 15, height: 1.5),
              ),
            ],
    );
    Widget block(Color color) => DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: skinRadius(context, 3),
      ),
      child: const SizedBox(width: 15, height: 11),
    );
    Widget entry(Widget mark, String words) => Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        mark,
        const SizedBox(width: 6),
        Flexible(child: Text(words, style: foodSmall(context))),
      ],
    );
    return ExcludeSemantics(
      child: Wrap(
        spacing: 16,
        runSpacing: 4,
        children: <Widget>[
          entry(line(dashed: true), 'Average'),
          if (aim case final FoodAim a)
            entry(a.high == null ? line() : block(hue.wash), a.words),
          if (partial)
            entry(block(hue.fill.withValues(alpha: 0.45)), 'Part known'),
        ],
      ),
    );
  }
}
