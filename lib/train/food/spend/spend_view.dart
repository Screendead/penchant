// The Food page's Spend tab: this week's food shopping and the four weeks
// before it, against the weekly budget when one is set, and each shop.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/train/food/spend/food_spend.dart';
import 'package:tracker/train/food/spend/food_spend_store.dart';
import 'package:tracker/train/kitchen/food_budget_provider.dart';
import 'package:tracker/train/food/spend/shop_sheet.dart';
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/design/skins/skin_shape.dart';

class SpendWords {
  static const String log = 'Log a shop';
  static const String thisWeek = 'This week';
  static const String weeks = 'The four weeks before';
  static const String shops = 'Shops';
  static const String failed = 'Your shops didn’t load';
  static const String emptyTitle = 'No shops yet';
  static const String emptyBody =
      'Log a food shop’s total, typed or read from a photo of the receipt, '
      'and each week’s spend shows here.';
  static String shopCount(int n) => n == 1 ? '1 shop' : '$n shops';
  static String weekOf(DateTime monday) => 'Week of ${formatShortDay(monday)}';
  static String ofBudget(String budget) => 'of $budget budget';
  static String left(String money) => '$money left';
  static String over(String money) => '$money over';
  static String otherCurrency(int n) =>
      '${n == 1 ? 'One shop is' : '$n shops are'} in another currency and '
      'not in these totals.';
}

class SpendView extends ConsumerWidget {
  const SpendView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<LoggedFoodSpend>> all = ref.watch(foodSpendProvider);
    final bool locked = ref.watch(sealerProvider) == null;
    final DateTime today = ref.watch(todayProvider);
    final double? setBudget = ref.watch(weeklyFoodBudgetProvider);
    final String? budgetCurrency = ref.watch(weeklyFoodBudgetCurrencyProvider);
    final Widget log = TrainButton(
      key: const ValueKey<String>('spend-log'),
      label: SpendWords.log,
      icon: const TrainIcon(TrainGlyph.basket),
      onPressed: () => unawaited(showShopSheet(context)),
    );

    final List<Widget> body;
    if (all case AsyncError<List<LoggedFoodSpend>>(:final Object error)) {
      body = <Widget>[
        TrainNotice(
          title: SpendWords.failed,
          body: firestoreErrorMessage(error),
        ),
      ];
    } else if (locked || !all.hasValue) {
      body = const <Widget>[
        Padding(
          padding: EdgeInsets.only(top: 96),
          child: Center(child: CircularProgressIndicator.adaptive()),
        ),
      ];
    } else if (all.requireValue.isEmpty) {
      body = <Widget>[
        TrainEmpty(
          art: InkArt.receipt,
          hue: TrainColors.of(context).sun,
          title: SpendWords.emptyTitle,
          body: SpendWords.emptyBody,
          action: SpendWords.log,
          onAction: () => unawaited(showShopSheet(context)),
        ),
      ];
    } else {
      final List<LoggedFoodSpend> shops = all.requireValue;
      final String currency = spendCurrency(shops, deviceCurrency());
      final List<SpendWeek> weeks = spendWeeks(
        shops,
        today: today,
        currency: currency,
      );
      final int other = otherCurrencyShops(
        shops,
        today: today,
        currency: currency,
      );
      final DateTime from = weeks.first.weekStart;
      final List<LoggedFoodSpend> recent = <LoggedFoodSpend>[
        for (final LoggedFoodSpend s in shops)
          if (!s.at.isBefore(from)) s,
      ];
      String money(double v) => formatMoney(v, currency);
      // A budget set in another currency is not this spend's.
      final double? budget =
          budgetCurrency == null || budgetCurrency == currency
          ? setBudget
          : null;
      body = <Widget>[
        log,
        const SizedBox(height: DialSpace.l),
        _ThisWeek(week: weeks.last, budget: budget, money: money),
        const SizedBox(height: DialSpace.l),
        const TrainSectionLabel(SpendWords.weeks),
        TrainCard(
          padding: const EdgeInsets.symmetric(
            horizontal: DialSpace.m,
            vertical: DialSpace.s,
          ),
          child: _WeekBars(
            weeks: weeks.sublist(0, weeks.length - 1).reversed.toList(),
            budget: budget,
            money: money,
          ),
        ),
        if (other > 0) FoodFoot(SpendWords.otherCurrency(other)),
        if (recent.isNotEmpty) ...<Widget>[
          const SizedBox(height: DialSpace.l),
          const TrainSectionLabel(SpendWords.shops),
          TrainCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TrainRows(
              children: <Widget>[
                for (final LoggedFoodSpend s in recent)
                  TrainInboxRow(
                    icon: TrainIcon(
                      s.entry.via == SpendVia.receipt
                          ? TrainGlyph.photo
                          : TrainGlyph.basket,
                    ),
                    title: formatMoney(s.entry.total, s.entry.currency),
                    // The shop and the day on lines of their own, so large
                    // text breaks neither.
                    detail: <String>[
                      ?s.entry.shop,
                      '${dayWord(s.at, today)}, ${formatShortDay(s.at)}',
                    ].join('\n'),
                    onTap: () => unawaited(showShopSheet(context, editing: s)),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: DialSpace.xl),
      ];
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: body,
    );
  }
}

class _ThisWeek extends StatelessWidget {
  const _ThisWeek({
    required this.week,
    required this.budget,
    required this.money,
  });

  final SpendWeek week;
  final double? budget;
  final String Function(double) money;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final double? b = budget;
    final double rest = b == null ? 0 : b - week.total;
    return TrainCard(
      child: Semantics(
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              SpendWords.thisWeek,
              style: DialTypeScale.bodyS.copyWith(color: colors.muted),
            ),
            const SizedBox(height: 4),
            Text(
              money(week.total),
              key: const ValueKey<String>('spend-this-week'),
              style: DialTypeScale.displayM.copyWith(color: scheme.onSurface),
            ),
            const SizedBox(height: 4),
            Text(
              <String>[
                SpendWords.shopCount(week.shops),
                if (b != null) SpendWords.ofBudget(money(b)),
                if (b != null)
                  rest >= 0
                      ? SpendWords.left(money(rest))
                      : SpendWords.over(money(-rest)),
              ].join(' · '),
              style: DialTypeScale.body.copyWith(color: colors.muted),
            ),
            if (b != null && b > 0) ...<Widget>[
              const SizedBox(height: DialSpace.s),
              _Bar(share: week.total / b, over: rest < 0),
            ],
          ],
        ),
      ),
    );
  }
}

class _WeekBars extends StatelessWidget {
  const _WeekBars({
    required this.weeks,
    required this.budget,
    required this.money,
  });

  /// Newest first.
  final List<SpendWeek> weeks;
  final double? budget;
  final String Function(double) money;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final double top = <double>[
      ?budget,
      for (final SpendWeek w in weeks) w.total,
    ].fold(0, (double a, double b) => a > b ? a : b);
    return Column(
      children: <Widget>[
        for (final SpendWeek w in weeks)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: DialSpace.xs),
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: DialSpace.s,
                    children: <Widget>[
                      Text(
                        SpendWords.weekOf(w.weekStart),
                        style: DialTypeScale.body.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                      Text(
                        money(w.total),
                        style: DialTypeScale.body.copyWith(
                          color: scheme.onSurface,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  _Bar(
                    share: top == 0 ? 0 : w.total / top,
                    over: budget != null && w.total > budget!,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.share, required this.over});

  final double share;
  final bool over;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    return ExcludeSemantics(
      child: SizedBox(
        height: 6,
        child: SkinProgress(
          value: share.clamp(0, 1),
          color: over ? scheme.error : scheme.onSurface,
          child: ClipRRect(
            borderRadius: skinRadius(context, 3),
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                ColoredBox(color: colors.line),
                FractionallySizedBox(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: share.clamp(0, 1),
                  child: ColoredBox(
                    color: over ? scheme.error : scheme.onSurface,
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
