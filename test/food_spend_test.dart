import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/label/label_source.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/food/spend/food_spend.dart';
import 'package:tracker/train/food/spend/food_spend_store.dart';
import 'package:tracker/train/food/spend/receipt_reading.dart';
import 'package:tracker/train/food/spend/shop_sheet.dart';
import 'package:tracker/train/food/spend/spend_view.dart';
import 'package:tracker/train/food/ui/food_list.dart';
import 'package:tracker/train/food/ui/food_sheet_view.dart';
import 'package:tracker/writes/queued_write_journal.dart';
import 'package:tracker/writes/tracker_writes.dart';

import 'fake_sealer.dart';
import 'fakes.dart';
import 'insights_harness.dart' show FixedToday;

// A Wednesday.
final DateTime _today = DateTime(2026, 12, 9);

LoggedFoodSpend _shop(
  String id,
  DateTime at,
  double total, {
  String currency = 'GBP',
  String? shop,
}) => LoggedFoodSpend(
  FoodSpend(at: at, total: total, currency: currency, shop: shop),
  id: id,
  createdAt: at,
);

class _Store implements FoodSpendStore {
  final List<FoodSpendWrite> writes = <FoodSpendWrite>[];

  @override
  Stream<List<LoggedFoodSpend>> watch(String uid) =>
      const Stream<List<LoggedFoodSpend>>.empty();

  @override
  String newId() => 'new';

  @override
  Future<SentWrite> write(String uid, FoodSpendWrite change) async {
    writes.add(change);
    return SentWrite(
      Future<void>.value(),
      collection: foodSpendCollection,
      id: change.id,
      op: change.creates ? WriteOp.create : WriteOp.update,
    );
  }
}

class _Receipt implements LabelSource {
  _Receipt(this.lines);

  final List<String> lines;

  @override
  Future<LabelScan> scan(LabelPhoto from) async =>
      (status: LabelScanStatus.read, lines: lines);
}

void main() {
  group('a shop', () {
    test('round-trips, and its total is bounded to two places', () {
      final FoodSpend s = FoodSpend(
        at: DateTime(2026, 12, 8, 18, 5),
        total: 42.1,
        currency: 'GBP',
        shop: '  Tesco ',
        via: SpendVia.receipt,
      );
      final Map<String, Object?> json = s.toJson();
      expect(json['shop'], 'Tesco');
      expect(json.containsKey('note'), isFalse);
      expect(FoodSpend.fromJson(json)!.shop, 'Tesco');
      expect(FoodSpend.fromJson(json)!.via, SpendVia.receipt);
      expect(boundedTotal(12.345), 12.35);
      expect(boundedTotal(0), isNull);
      expect(boundedTotal(10000.01), isNull);
      expect(
        FoodSpend.fromJson(<String, Object?>{...json, 'total': -1}),
        isNull,
      );
      expect(
        FoodSpend.fromJson(<String, Object?>{...json, 'currency': 'pounds'}),
        isNull,
      );
    });

    test('weeks are Monday weeks, in one currency, oldest first', () {
      final List<LoggedFoodSpend> all = <LoggedFoodSpend>[
        _shop('a', DateTime(2026, 12, 7, 9), 20.10),
        _shop('b', DateTime(2026, 12, 9, 18), 3.35),
        _shop('c', DateTime(2026, 12, 6, 23), 50),
        _shop('d', DateTime(2026, 11, 9, 10), 61.4),
        _shop('e', DateTime(2026, 11, 8, 10), 99),
        _shop('f', DateTime(2026, 12, 8, 10), 10, currency: 'EUR'),
      ];
      final List<SpendWeek> weeks = spendWeeks(
        all,
        today: _today,
        currency: 'GBP',
      );
      expect(
        <DateTime>[for (final SpendWeek w in weeks) w.weekStart],
        <DateTime>[
          DateTime(2026, 11, 9),
          DateTime(2026, 11, 16),
          DateTime(2026, 11, 23),
          DateTime(2026, 11, 30),
          DateTime(2026, 12, 7),
        ],
      );
      expect(
        <double>[for (final SpendWeek w in weeks) w.total],
        <double>[61.4, 0, 0, 50, 23.45],
      );
      expect(weeks.last.shops, 2);
      expect(otherCurrencyShops(all, today: _today, currency: 'GBP'), 1);
    });

    test('the coach is told weekly numbers only, and nothing with no shop', () {
      final Map<String, Object?> json = coachSpendJson(
        <LoggedFoodSpend>[
          _shop('a', DateTime(2026, 12, 8), 23.45, shop: 'Tesco'),
          _shop('b', DateTime(2026, 11, 30), 72.9),
        ],
        today: _today,
        fallbackCurrency: 'USD',
        budget: 60,
      )!;
      expect(json, <String, Object?>{
        'currency': 'GBP',
        'weeks': <Map<String, Object?>>[
          <String, Object?>{'weekStart': '2026-11-09', 'total': 0.0},
          <String, Object?>{'weekStart': '2026-11-16', 'total': 0.0},
          <String, Object?>{'weekStart': '2026-11-23', 'total': 0.0},
          <String, Object?>{'weekStart': '2026-11-30', 'total': 72.9},
        ],
        'thisWeek': 23.45,
        'budget': 60.0,
      });
      expect(
        coachSpendJson(
          <LoggedFoodSpend>[_shop('a', DateTime(2026, 10, 1), 5)],
          today: _today,
          fallbackCurrency: 'GBP',
        ),
        isNull,
      );
    });
  });

  group('a receipt', () {
    test('proposes the total when every line naming one agrees', () {
      final ReceiptReading r = readReceipt(<String>[
        'TESCO',
        'Bananas 1.10',
        'SUBTOTAL £24.10',
        'Savings -0.65',
        'TOTAL',
        '£23.45',
        'CARD 23.45',
        'BALANCE DUE 23.45',
        'CHANGE DUE 0.00',
        'VAT TOTAL 1.20',
      ]);
      expect(r.choices, <double>[23.45]);
      expect(r.proposed, 23.45);
    });

    test('offers each figure when they disagree, and none when absent', () {
      final ReceiptReading r = readReceipt(<String>[
        'Total 30,00',
        'Amount due 28,50',
      ]);
      expect(r.choices, <double>[30, 28.5]);
      expect(r.proposed, isNull);
      expect(readReceipt(<String>['Milk 1.20', 'Bread 1.45']).found, isFalse);
    });
  });

  group('the sheet and the tab', () {
    late _Store store;

    List<Override> overrides({
      List<LoggedFoodSpend> shops = const <LoggedFoodSpend>[],
      LabelSource? source,
      double? budget,
    }) => <Override>[
      userProvider.overrideWith((ref) => Stream.value(FakeUser('u'))),
      memoryJournal(),
      todayProvider.overrideWith(() => FixedToday(_today)),
      sealerProvider.overrideWithValue(FakeSealer()),
      foodSpendStoreProvider.overrideWithValue(store),
      foodSpendProvider.overrideWithValue(
        AsyncData<List<LoggedFoodSpend>>(shops),
      ),
      labelSourceProvider.overrideWithValue(source),
      weeklyFoodBudgetProvider.overrideWithValue(budget),
    ];

    Future<void> openSheet(WidgetTester tester, List<Override> o) async {
      tester.view.physicalSize = const Size(390, 1200) * 3;
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: o,
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            home: Consumer(
              // Keeps the signed-in user loaded, as the app does.
              builder: (BuildContext c, WidgetRef ref, _) {
                ref.watch(userProvider);
                return Scaffold(
                  body: TextButton(
                    onPressed: () => showShopSheet(c),
                    child: const Text('open'),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    setUp(() => store = _Store());

    testWidgets('the food sheet offers Log a shop', (
      WidgetTester tester,
    ) async {
      int shop = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(Brightness.light),
          home: Scaffold(
            body: SingleChildScrollView(
              child: FoodSheetView(
                foods: const <FoodChoice>[],
                onPhoto: () {},
                onShop: () => shop++,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey<String>('food-sheet-shop')));
      expect(shop, 1);
    });

    testWidgets('a typed total is saved as typed, in the shops\' currency', (
      WidgetTester tester,
    ) async {
      await withClock(Clock.fixed(DateTime(2026, 12, 9, 18, 30)), () async {
        await openSheet(
          tester,
          overrides(
            shops: <LoggedFoodSpend>[
              _shop('a', DateTime(2026, 12, 1), 5, currency: 'EUR'),
            ],
          ),
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('shop-total')),
          '41.6',
        );
        await tester.enterText(
          find.byKey(const ValueKey<String>('shop-name')),
          'Lidl',
        );
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey<String>('shop-save')));
        await tester.pumpAndSettle();
        final FoodSpend saved = store.writes.single.entry!;
        expect(saved.total, 41.6);
        expect(saved.currency, 'EUR');
        expect(saved.shop, 'Lidl');
        expect(saved.via, SpendVia.typed);
        expect(saved.at, DateTime(2026, 12, 9, 18, 30));
        expect(find.text(ShopWords.saved), findsOneWidget);
      });
    });

    testWidgets('a receipt fills in its total for the person to check', (
      WidgetTester tester,
    ) async {
      await openSheet(
        tester,
        overrides(source: _Receipt(<String>['TOTAL', '23.45'])),
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('shop-receipt-library')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('From the receipt'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('shop-save')));
      await tester.pumpAndSettle();
      expect(store.writes.single.entry!.total, 23.45);
      expect(store.writes.single.entry!.via, SpendVia.receipt);
    });

    testWidgets('the tab shows this week against the budget, and the weeks', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(
            budget: 60,
            shops: <LoggedFoodSpend>[
              _shop('a', DateTime(2026, 12, 8), 23.45, shop: 'Tesco'),
              _shop('b', DateTime(2026, 11, 30), 72.9),
            ],
          ),
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            home: const Scaffold(
              body: SingleChildScrollView(child: SpendView()),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('£23.45'), findsWidgets);
      expect(find.textContaining('of £60.00 budget'), findsOneWidget);
      expect(find.textContaining('£36.55 left'), findsOneWidget);
      expect(
        find.text('Week of ${formatShortDay(DateTime(2026, 11, 30))}'),
        findsOneWidget,
      );
      expect(find.textContaining('Tesco'), findsOneWidget);
    });

    testWidgets('with no budget, no budget is named', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides(
            shops: <LoggedFoodSpend>[_shop('a', DateTime(2026, 12, 8), 9)],
          ),
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            home: const Scaffold(
              body: SingleChildScrollView(child: SpendView()),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.textContaining('budget'), findsNothing);
    });
  });
}
