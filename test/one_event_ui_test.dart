// What the eye cannot see on the screens of "one event, logged once": the
// answer a food's question sends, what is ticked before it, and which call
// each step makes. The screens themselves are one_event_render_test.dart.

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/one_event/one_event.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/ui/count_edits.dart';
import 'package:tracker/train/food/ui/counts_sheet.dart';
import 'package:tracker/train/food/ui/event_flow.dart';
import 'package:tracker/train/food/ui/food_sheet.dart';
import 'package:tracker/train/intake/intake_store.dart';

import 'fakes.dart';
import 'one_event_fixtures.dart';
import 'one_event_fixtures.dart' as fixture;
import 'train_food_ui_fixtures.dart' show foodOverrides;

class _Saving extends FakeOneEvent {
  _Saving(this.result);

  final IntakeSave result;
  FoodCounts? counts;
  Usual? usualSet;

  @override
  Future<IntakeSave> answer(
    Food food, {
    required FoodCounts counts,
    required Set<String> usual,
    required Set<String> unshared,
    Object? meal,
  }) async {
    this.counts = counts;
    return result;
  }

  @override
  Future<IntakeSave> setUsual(String habit, Usual? usual) async {
    usualSet = usual;
    return result;
  }
}

Future<void> _host(WidgetTester tester, Widget home, {OneEvent? events}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        ...foodOverrides(log: mealsOfDay(), state: eventState()),
        ...habitOverrides(habits),
        if (events != null) oneEventProvider.overrideWithValue(events),
      ],
      child: MaterialApp(home: Scaffold(body: home)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('one drink is not ticked as two habits of a kind', () {
    Set<String> ticked(Food f, List<Vice> of, {String? tapped}) =>
        tickedFor(f, of, tapped: tapped).habits;
    expect(ticked(drinkFood, habits), <String>{'energy'});
    expect(ticked(flatWhite, habits), isEmpty);
    expect(ticked(flatWhite, <Vice>[coffee, alcohol]), <String>{'coffee'});
    expect(ticked(flatWhite, habits, tapped: 'coffee'), <String>{'coffee'});
    expect(ticked(wrap, habits), isEmpty);
  });

  test('only the habit that led to a food starts with it as its usual', () {
    Set<String> usual(Food f, {String? tapped, CoachState? state}) =>
        CountsAnswer.of(
          state ?? const CoachState(),
          f,
          ticked: tickedFor(f, habits, tapped: tapped),
        ).usual;
    expect(usual(drinkFood), <String>{'energy'});
    expect(tickedFor(drinkFood, habits, tapped: 'junk').habits, <String>{
      'junk',
      'energy',
    });
    expect(usual(drinkFood, tapped: 'junk'), <String>{'junk'});
    expect(
      usual(
        drinkFood,
        state: eventState(
          usuals: <String, Usual>{'energy': fixture.usual(countedFlatWhite)},
        ),
      ),
      isEmpty,
    );
  });

  testWidgets('changing how much is one keeps each habit’s share of it', (
    WidgetTester tester,
  ) async {
    CountsAnswer? saved;
    await _host(
      tester,
      SingleChildScrollView(
        child: CountsSheet(
          title: 'Wine',
          figures: '',
          unit: FoodUnit.ml,
          habits: habits,
          initial: const CountsAnswer(
            size: 350,
            habits: <HabitAmount>[
              HabitAmount('alcohol', 2),
              HabitAmount('junk', 1),
            ],
          ),
          onSave: (CountsAnswer a) => saved = a,
        ),
      ),
    );
    expect(find.text('175'), findsOneWidget);
    await tester.enterText(find.byKey(CountsSheet.sizeKey), '200');
    await tester.pump();
    final Finder save = find.text(CountsSheet.save);
    await tester.ensureVisible(save);
    await tester.tap(save);
    expect(saved!.size, 200);
    expect(
      <String, double>{
        for (final HabitAmount h in saved!.habits) h.habit: h.amount,
      },
      <String, double>{'alcohol': 1, 'junk': 0.5},
    );
  });

  test('a usual counts as its habit too, and is kept offline', () async {
    final _Saving events = _Saving(IntakeSave.offline);
    final IntakeSave saved = await setHabitUsual(
      events,
      eventState(),
      'alcohol',
      (food: countedDrink, amount: 250, unit: AmountUnit.ml),
    );
    expect(saved, IntakeSave.offline);
    expect(events.counts!.habits.last.habit, 'alcohol');
    expect(events.counts!.habits.last.amount, 2);
    expect(events.counts!.habits, hasLength(3));
    expect(events.usualSet!.amount, 250);
  });

  testWidgets('a food had before is logged in one tap, and undone in one', (
    WidgetTester tester,
  ) async {
    await withClock(Clock.fixed(at(15, 30)), () async {
      final FakeOneEvent events = FakeOneEvent(logged: drinkMeal());
      await _host(
        tester,
        Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () => showFoodSheet(context),
            child: const Text('open'),
          ),
        ),
        events: events,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Energy drink'));
      for (int i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(events.calls, <String>['pick Energy drink 1.0 serving']);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(events.event.undone, isTrue);
    });
  });
}
