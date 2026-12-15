// The shopping list (docs/fitness/coach-kitchen.md, "What the person sees"):
// what the plan's meals from today to the week's end need, less what the
// kitchen holds, with Share as plain text. A tick marks a line bought and
// puts it in the kitchen; both are plain writes, so they queue offline. In a
// household the kitchen changes only in a transaction, so the tick carries
// its kitchen change in the ticks and household_ticks.dart applies it once
// there is a connection.

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/household/household_kitchen.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/household_ticks.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/store.dart' show CoachStateRefused;
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/food/ui/tell_coach.dart';
import 'package:tracker/train/kitchen/food_budget_provider.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/shopping.dart';
import 'package:tracker/train/kitchen/shopping_ticks.dart';
import 'package:tracker/train/kitchen/supermarket.dart';
import 'package:tracker/train/kitchen/ui/cost_line.dart';
import 'package:tracker/train/kitchen/ui/supermarket_page.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/settings_widgets.dart' show pushSettings;
import 'package:tracker/train/kitchen/ui/meals_page.dart' show PlanWeek;
import 'package:tracker/train/kitchen/ui/plan_parts.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/undo_bar.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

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

  static const String ticks =
      'Tick what you buy and it goes into your kitchen; untick it to take it '
      'back out.';
  static const String noKey =
      'Ticks need your journal key on this device. Unlock your journal and '
      'try again.';
  static const String notInKitchen = 'Not in your kitchen';
  static const String noShop = 'Search a supermarket from each line:';
  static const String pickShop = 'Pick one';
  static const String changeShop = 'Change';
  static String shop(Supermarket s) => 'Supermarket: ${s.label} ·';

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

  // Ticks and kitchen items this page wrote, until the listeners bring them
  // back: a second tap is worked out from the first, not from a stale copy.
  final Map<String, ShoppingTicks> _ticksWritten = <String, ShoppingTicks>{};
  final Map<String, LoggedKitchenItem?> _itemsWritten =
      <String, LoggedKitchenItem?>{};
  Future<void> _queue = Future<void>.value();

  ShoppingTicks _ticksOf(LoggedMealPlan logged) {
    final ShoppingTicks stored = logged.ticks;
    final ShoppingTicks? mine = _ticksWritten[logged.id];
    if (mine == null || mine.planAt != stored.planAt) return stored;
    if (_sameTicks(mine, stored)) {
      _ticksWritten.remove(logged.id);
      return stored;
    }
    return mine;
  }

  static bool _sameTicks(ShoppingTicks a, ShoppingTicks b) =>
      a.lines.length == b.lines.length &&
      a.lines.entries.every(
        (MapEntry<String, ShopTick> e) =>
            b.lines[e.key]?.item == e.value.item &&
            b.lines[e.key]?.added == e.value.added &&
            b.lines[e.key]?.unit == e.value.unit,
      );

  List<LoggedKitchenItem> _kitchenOf(List<LoggedKitchenItem> stored) {
    final Map<String, LoggedKitchenItem> byId = <String, LoggedKitchenItem>{
      for (final LoggedKitchenItem k in stored) k.id: k,
    };
    for (final MapEntry<String, LoggedKitchenItem?> w
        in _itemsWritten.entries.toList()) {
      final LoggedKitchenItem? there = byId[w.key];
      if (there?.entry == w.value?.entry) {
        _itemsWritten.remove(w.key);
      } else if (w.value case final LoggedKitchenItem k) {
        byId[w.key] = k;
      } else {
        byId.remove(w.key);
      }
    }
    return byId.values.toList();
  }

  @override
  Widget build(BuildContext context) {
    final DateTime today = ref.watch(todayProvider);
    final AsyncValue<List<LoggedMealPlan>> plans = ref.watch(mealPlansProvider);
    final AsyncValue<List<LoggedKitchenItem>> kitchen = ref.watch(
      kitchenItemsProvider,
    );
    final bool locked = ref.watch(sealerProvider) == null;
    final DateTime monday = mondayOfWeek(today);
    LoggedMealPlan? shownPlan;
    ShoppingTicks? ticks;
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
      final LoggedMealPlan? thisWeek = _loggedOfWeek(
        plans.requireValue,
        monday,
      );
      final LoggedMealPlan? nextWeek = _loggedOfWeek(
        plans.requireValue,
        addDays(monday, 7),
      );
      final PlanWeek week =
          _week ??
          (thisWeek == null && nextWeek != null
              ? PlanWeek.nextWeek
              : PlanWeek.thisWeek);
      final LoggedMealPlan? shown = week == PlanWeek.thisWeek
          ? thisWeek
          : nextWeek;
      shownPlan = shown;
      if (shown != null) {
        final ShoppingTicks t = _ticksOf(shown);
        ticks = t;
        list = shoppingList(
          shown.plan,
          kitchenBeforeTicks(
            kitchenWithPending(_kitchenOf(kitchen.requireValue), t.pending),
            t,
          ),
          today,
        );
      }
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
        ..._listView(
          context,
          list,
          ticks,
          shownPlan == null
              ? null
              : (ShoppingLine l) => _toggle(shownPlan!, l, today),
        ),
      ];
    }

    final ShoppingList? shared = list;
    final ShoppingTicks? sharedTicks = ticks;
    final bool anyLeft =
        shared != null &&
        <ShoppingLine>[
          ...shared.buy,
          ...shared.check,
        ].any((ShoppingLine l) => !(sharedTicks?.ticked(l.key) ?? false));
    return TrainRoute(
      title: ShoppingWords.title,
      pinned: !anyLeft
          ? null
          : Builder(
              builder: (BuildContext context) => TrainButton(
                label: ShoppingWords.share,
                large: true,
                icon: const TrainIcon(TrainGlyph.basket),
                onPressed: () =>
                    unawaited(_share(context, shared, sharedTicks)),
              ),
            ),
      children: body,
    );
  }

  LoggedMealPlan? _loggedOfWeek(List<LoggedMealPlan> plans, DateTime monday) =>
      plans
          .where((LoggedMealPlan p) => p.weekStart == startOfDay(monday))
          .firstOrNull;

  // One at a time, each from what the one before it wrote.
  void _toggle(LoggedMealPlan logged, ShoppingLine line, DateTime today) {
    _queue = _queue.then((_) => _tick(logged, line)).catchError((
      Object e,
      StackTrace stack,
    ) {
      reportError(e, stack, context: 'while ticking a shopping line');
    });
  }

  Future<void> _tick(LoggedMealPlan logged, ShoppingLine line) async {
    final String? uid = ref.read(userProvider).value?.uid;
    final List<LoggedKitchenItem>? stored = ref
        .read(kitchenItemsProvider)
        .value;
    if (uid == null || stored == null || !mounted) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final KitchenStore kitchenStore = ref.read(kitchenStoreProvider);
    final MealPlanStore planStore = ref.read(mealPlanStoreProvider);
    final RejectedWrites rejected = ref.read(rejectedWritesProvider.notifier);
    final ShoppingTicks was = _ticksOf(logged);
    final List<LoggedKitchenItem> kitchen = kitchenWithPending(
      _kitchenOf(stored),
      was.pending,
    );
    final ShopTick? had = was.lines[line.key];
    final HouseholdOpen? household = switch (planStore) {
      final HouseholdMealPlanStore h => h.household,
      _ => null,
    };
    final HouseholdTicks? applier = household == null
        ? null
        : ref.read(householdTicksProvider);

    KitchenWrite? change;
    ShoppingTicks next;
    if (had == null) {
      final t = tickInto(
        kitchen,
        name: line.name,
        amount: line.tickAmount,
        unit: line.measure.kitchen,
        newId: kitchenStore.newId(),
      );
      change = KitchenWrite(
        t.id,
        createdAt: t.createdAt,
        creates: t.creates,
        entry: t.entry,
      );
      next = was.withTick(line.key, t.tick);
      if (!next.fits) return;
    } else {
      final LoggedKitchenItem? item = kitchen
          .where((LoggedKitchenItem k) => k.id == had.item)
          .firstOrNull;
      if (item != null) {
        final KitchenItem? left = untickedItem(item.entry, had);
        if (!identical(left, item.entry)) {
          change = KitchenWrite(
            item.id,
            createdAt: item.createdAt,
            creates: false,
            entry: left?.copyWith(at: clock.now(), via: KitchenVia.person),
          );
        }
      }
      next = was.without(line.key);
    }

    if (household != null) {
      // The kitchen change waits in the ticks, which carry it to whichever
      // phone applies it first.
      final KitchenWrite? c = change;
      final KitchenItem? entry = c?.entry;
      final ShopTick? tick = had ?? next.lines[line.key];
      final LoggedKitchenItem? item = kitchen
          .where((LoggedKitchenItem k) => k.id == c?.id)
          .firstOrNull;
      final String? name = entry?.name ?? item?.name;
      final KitchenPlace? place = entry?.place ?? item?.place;
      if (c != null && tick != null && name != null && place != null) {
        next = next.withPending(
          PendingKitchen(
            id: PendingKitchen.newId(),
            item: c.id,
            take: had != null,
            name: name,
            place: place,
            added: tick.added,
            unit: tick.unit,
          ),
        );
        if (!next.fits) return;
      }
      change = null;
    }

    // The ticks and the kitchen change show together, so the line never
    // reads one without the other while the writes are sealed and the
    // listeners catch up. Overlays go once the listeners match them; one
    // the server later refuses stays until the page closes.
    final KitchenWrite? itemChange = change;
    final bool hadItemOverlay =
        itemChange != null && _itemsWritten.containsKey(itemChange.id);
    final LoggedKitchenItem? itemWas = itemChange == null
        ? null
        : _itemsWritten[itemChange.id];
    setState(() {
      _ticksWritten[logged.id] = next;
      if (itemChange != null) {
        final KitchenItem? entry = itemChange.entry;
        _itemsWritten[itemChange.id] = entry == null
            ? null
            : LoggedKitchenItem(
                entry,
                id: itemChange.id,
                createdAt: itemChange.createdAt,
              );
      }
    });
    try {
      if (itemChange != null) {
        final SentWrite sent = await kitchenStore.write(uid, itemChange);
        unawaited(settleKitchen(rejected, sent, itemChange));
      }
      final SentWrite sent = await planStore.writeTicks(logged.id, next);
      unawaited(settleTicks(rejected, sent));
      if (household != null && applier != null && next.pending.isNotEmpty) {
        unawaited(applier.apply(household, logged.id));
      }
    } on CoachStateRefused {
      if (mounted) {
        setState(() {
          _ticksWritten[logged.id] = was;
          if (itemChange != null) {
            if (hadItemOverlay) {
              _itemsWritten[itemChange.id] = itemWas;
            } else {
              _itemsWritten.remove(itemChange.id);
            }
          }
        });
      }
      showUndoBar(messenger, const TextSpan(text: ShoppingWords.noKey));
    }
  }

  Future<void> _share(
    BuildContext context,
    ShoppingList list,
    ShoppingTicks? ticks,
  ) async {
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        text: list.shareText(ticks),
        subject: ShoppingWords.title,
        sharePositionOrigin: box == null
            ? null
            : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  List<Widget> _listView(
    BuildContext context,
    ShoppingList? list,
    ShoppingTicks? ticks,
    void Function(ShoppingLine)? onTick,
  ) {
    bool ticked(ShoppingLine l) => ticks?.ticked(l.key) ?? false;
    final Supermarket? shop = ref
        .watch(trainingProfileProvider)
        .value
        ?.supermarket;
    final Future<bool> Function(Uri) open = ref.read(openLinkProvider);
    VoidCallback? search(ShoppingLine l) =>
        shop == null ? null : () => unawaited(open(shop.search(l.name)));
    VoidCallback? tap(ShoppingLine l) =>
        onTick == null ? null : () => onTick(l);
    if (list == null) {
      return <Widget>[
        TrainEmpty(
          art: InkArt.basket,
          hue: TrainColors.of(context).sun,
          title: ShoppingWords.noPlanTitle,
          body: ShoppingWords.noPlanBody,
          action: 'Ask your coach for a plan',
          onAction: () => tellCoach(Navigator.of(context), draft: askForPlan),
        ),
      ];
    }
    if (list.isEmpty && list.covered == 0) {
      return <Widget>[
        TrainEmpty(
          art: InkArt.basket,
          hue: TrainColors.of(context).sun,
          title: ShoppingWords.nothingLeft,
          body: ShoppingWords.nothingLeftBody,
          action: 'Ask your coach for next week',
          onAction: () => tellCoach(Navigator.of(context), draft: askForPlan),
        ),
      ];
    }
    if (list.isEmpty) {
      return <Widget>[
        TrainEmpty(
          art: InkArt.basket,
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
                  price: switch (l.price) {
                    final double p => CostWords.est(p, list.currency),
                    null => null,
                  },
                  detail: l.have > 0
                      ? 'needs ${l.needWords}, you have ${l.haveWords}'
                      : null,
                  ticked: ticked(l),
                  onTap: tap(l),
                  shop: shop,
                  onSearch: search(l),
                ),
            ],
          ),
        ),
        if (list.estimatedCost case final double total) ...<Widget>[
          const SizedBox(height: DialSpace.s),
          CostLine(
            total: total,
            currency: list.currency,
            budget: ref.watch(foodBudgetProvider),
          ),
        ],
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
                  detail: switch (l.held) {
                    final String held => 'Your kitchen has $held',
                    null => ShoppingWords.notInKitchen,
                  },
                  ticked: ticked(l),
                  onTap: tap(l),
                  shop: shop,
                  onSearch: search(l),
                ),
            ],
          ),
        ),
        const SizedBox(height: DialSpace.l),
      ],
      FoodFoot(ShoppingWords.from(list.from, list.to)),
      const FoodFoot(ShoppingWords.ticks),
      if (list.covered > 0) FoodFoot(ShoppingWords.covered(list.covered)),
      if (list.estimatedCost != null) const FoodFoot(CostWords.note),
      const _ShopFoot(),
    ];
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({
    required this.name,
    required this.amount,
    required this.ticked,
    this.detail,
    this.price,
    this.onTap,
    this.shop,
    this.onSearch,
  });

  final String name;
  final String amount;
  final String? detail;
  final bool ticked;
  final VoidCallback? onTap;

  /// "£1.50 est."
  final String? price;

  /// Where [onSearch] looks for [name]; with neither, no link.
  final Supermarket? shop;
  final VoidCallback? onSearch;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextStyle title = foodTitle(context);
    final Supermarket? shop = this.shop;
    return Row(
      children: <Widget>[
        Expanded(
          child: Semantics(
            label: <String>[name, amount, ?price, ?detail].join(', '),
            checked: ticked,
            onTap: onTap,
            excludeSemantics: true,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  4,
                  4,
                  shop == null ? DialSpace.m : 0,
                  4,
                ),
                child: Row(
                  children: <Widget>[
                    Checkbox(
                      value: ticked,
                      onChanged: onTap == null ? null : (_) => onTap!(),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              name,
                              style: ticked
                                  ? title.copyWith(
                                      decoration: TextDecoration.lineThrough,
                                      color: scheme.onSurfaceVariant,
                                    )
                                  : title,
                            ),
                            if (detail != null)
                              Text(detail!, style: foodSmall(context)),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: DialSpace.s),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        Text(
                          amount,
                          style: DialTypeScale.label.copyWith(
                            color: ticked
                                ? scheme.onSurfaceVariant
                                : scheme.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (price != null)
                          Text(price!, style: foodSmall(context)),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (shop != null)
          IconButton(
            tooltip: SupermarketWords.searchFor(shop, name),
            onPressed: onSearch,
            icon: Icon(Icons.open_in_new, size: 20, color: scheme.primary),
          ),
      ],
    );
  }
}

/// Which supermarket the lines search, with a way to change it; the same
/// choice as Settings > Food. Nothing until the training profile is in.
class _ShopFoot extends ConsumerWidget {
  const _ShopFoot();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TrainingProfile? p = ref.watch(trainingProfileProvider).value;
    if (p == null) return const SizedBox.shrink();
    final Supermarket? shop = p.supermarket;
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Row(
        children: <Widget>[
          Flexible(
            child: Text(
              shop == null ? ShoppingWords.noShop : ShoppingWords.shop(shop),
              style: foodSmall(context),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(
              textStyle: foodSmall(
                context,
              ).copyWith(fontWeight: FontWeight.w700),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: const Size(48, 48),
            ),
            onPressed: () =>
                pushSettings<void>(context, const SupermarketPage()),
            child: Text(
              shop == null ? ShoppingWords.pickShop : ShoppingWords.changeShop,
            ),
          ),
        ],
      ),
    );
  }
}
