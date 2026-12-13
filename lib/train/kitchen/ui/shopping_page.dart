// The shopping list (docs/fitness/coach-kitchen.md, "What the person sees"):
// what the plan's meals from today to the week's end need, less what the
// kitchen holds, with Share as plain text.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/food/ui/tell_coach.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/shopping.dart';
import 'package:tracker/train/kitchen/ui/meals_page.dart' show PlanWeek;
import 'package:tracker/train/kitchen/ui/plan_parts.dart';
import 'package:tracker/train/ui/train_ui.dart';

class ShoppingWords {
  static const String title = 'Shopping list';
  static const String buy = 'To buy';
  static const String check = 'Check there is enough';
  static const String share = 'Share list';
  static const String failed = 'Your shopping list didn’t load';
  static const String noPlanTitle = 'No meals planned';
  static const String noPlanBody =
      'The list comes from the meals your coach plans for the week, less '
      'what is in your kitchen.';
  static const String nothingLeft = 'Nothing left to cook this week';
  static const String nothingLeftBody =
      'The plan has no more meals to cook from today, so there is nothing to '
      'buy for it.';
  static const String allIn = 'Everything is in';
  static const String allInBody =
      'Your kitchen holds all the planned meals need for the rest of the '
      'week.';
  static String from(DateTime from, DateTime to) {
    final DateFormat day = DateFormat.EEEE(formatLocale);
    return from == to
        ? 'For ${day.format(from)}’s meals, less what your kitchen holds.'
        : 'For the meals from ${day.format(from)} to ${day.format(to)}, less '
              'what your kitchen holds.';
  }

  static String covered(int n) =>
      '${formatCount(n)} more ${pluralWord(n, one: 'thing is', other: 'things are')} '
      'in your kitchen already.';
}

class ShoppingPage extends ConsumerStatefulWidget {
  const ShoppingPage({super.key});

  static const String route = '/train/shopping';

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: route),
      builder: (_) => const ShoppingPage(),
    ),
  );

  @override
  ConsumerState<ShoppingPage> createState() => _ShoppingPageState();
}

class _ShoppingPageState extends ConsumerState<ShoppingPage> {
  PlanWeek? _week;

  @override
  Widget build(BuildContext context) {
    final DateTime today = ref.watch(todayProvider);
    final AsyncValue<List<LoggedMealPlan>> plans = ref.watch(mealPlansProvider);
    final AsyncValue<List<LoggedKitchenItem>> kitchen = ref.watch(
      kitchenItemsProvider,
    );
    final bool locked = ref.watch(sealerProvider) == null;
    final DateTime monday = mondayOfWeek(today);
    final Object? error = plans.error ?? kitchen.error;

    ShoppingList? list;
    final List<Widget> body;
    if (error != null) {
      body = <Widget>[
        TrainNotice(
          title: ShoppingWords.failed,
          body: firestoreErrorMessage(error),
        ),
      ];
    } else if (locked || !plans.hasValue || !kitchen.hasValue) {
      body = const <Widget>[
        Padding(
          padding: EdgeInsets.only(top: 96),
          child: Center(child: CircularProgressIndicator.adaptive()),
        ),
      ];
    } else {
      final MealPlan? thisWeek = planOfWeek(plans.requireValue, monday);
      final MealPlan? nextWeek = planOfWeek(
        plans.requireValue,
        addDays(monday, 7),
      );
      final PlanWeek week =
          _week ??
          (thisWeek == null && nextWeek != null
              ? PlanWeek.nextWeek
              : PlanWeek.thisWeek);
      final MealPlan? shown = week == PlanWeek.thisWeek ? thisWeek : nextWeek;
      list = shown == null
          ? null
          : shoppingList(shown, <KitchenItem>[
              for (final LoggedKitchenItem k in kitchen.requireValue) k.entry,
            ], today);
      body = <Widget>[
        if (nextWeek != null) ...<Widget>[
          TrainChoiceChips<PlanWeek>(
            even: true,
            hue: TrainColors.of(context).sun,
            options: <(PlanWeek, String)>[
              for (final PlanWeek w in PlanWeek.values) (w, w.label),
            ],
            selected: <PlanWeek>{week},
            onTap: (PlanWeek w) => setState(() => _week = w),
          ),
          const SizedBox(height: DialSpace.l),
        ],
        ..._listView(context, list),
      ];
    }

    final ShoppingList? shared = list;
    return TrainRoute(
      title: ShoppingWords.title,
      pinned: shared == null || shared.isEmpty
          ? null
          : Builder(
              builder: (BuildContext context) => TrainButton(
                label: ShoppingWords.share,
                large: true,
                icon: const TrainIcon(TrainGlyph.basket),
                onPressed: () => unawaited(_share(context, shared)),
              ),
            ),
      children: body,
    );
  }

  Future<void> _share(BuildContext context, ShoppingList list) async {
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        text: list.shareText(),
        subject: ShoppingWords.title,
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  List<Widget> _listView(BuildContext context, ShoppingList? list) {
    if (list == null) {
      return <Widget>[
        TrainNotice(
          icon: const TrainIcon(TrainGlyph.basket),
          title: ShoppingWords.noPlanTitle,
          body: ShoppingWords.noPlanBody,
          action: 'Ask your coach for a plan',
          onAction: () => tellCoach(Navigator.of(context), draft: askForPlan),
        ),
      ];
    }
    if (list.isEmpty && list.covered == 0) {
      return <Widget>[
        TrainNotice(
          icon: const TrainIcon(TrainGlyph.basket),
          title: ShoppingWords.nothingLeft,
          body: ShoppingWords.nothingLeftBody,
          action: 'Ask your coach for next week',
          onAction: () => tellCoach(Navigator.of(context), draft: askForPlan),
        ),
      ];
    }
    if (list.isEmpty) {
      return <Widget>[
        TrainNotice(
          icon: const TrainIcon(TrainGlyph.fridge),
          hue: TrainColors.of(context).leaf,
          title: ShoppingWords.allIn,
          body: ShoppingWords.allInBody,
        ),
      ];
    }
    return <Widget>[
      if (list.buy.isNotEmpty) ...<Widget>[
        TrainSectionLabel(
          ShoppingWords.buy,
          trailing: Text(
            formatCount(list.buy.length),
            style: foodSmall(context),
          ),
        ),
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: TrainRows(
            inset: DialSpace.m,
            children: <Widget>[
              for (final ShoppingLine l in list.buy)
                _LineRow(
                  name: l.name,
                  amount: l.buyWords,
                  detail: l.have > 0
                      ? 'needs ${l.needWords}, you have ${l.haveWords}'
                      : null,
                ),
            ],
          ),
        ),
        const SizedBox(height: DialSpace.l),
      ],
      if (list.check.isNotEmpty) ...<Widget>[
        const TrainSectionLabel(ShoppingWords.check),
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: TrainRows(
            inset: DialSpace.m,
            children: <Widget>[
              for (final ShoppingLine l in list.check)
                _LineRow(
                  name: l.name,
                  amount: l.needWords,
                  detail: 'Your kitchen has ${l.held}',
                ),
            ],
          ),
        ),
        const SizedBox(height: DialSpace.l),
      ],
      FoodFoot(ShoppingWords.from(list.from, list.to)),
      if (list.covered > 0) FoodFoot(ShoppingWords.covered(list.covered)),
    ];
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({required this.name, required this.amount, this.detail});

  final String name;
  final String amount;
  final String? detail;

  @override
  Widget build(BuildContext context) => Semantics(
    label: <String>[name, amount, ?detail].join(', '),
    excludeSemantics: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(DialSpace.m, 12, DialSpace.m, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(name, style: foodTitle(context)),
                if (detail != null) Text(detail!, style: foodSmall(context)),
              ],
            ),
          ),
          const SizedBox(width: DialSpace.s),
          Text(
            amount,
            style: DialTypeScale.label.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );
}
