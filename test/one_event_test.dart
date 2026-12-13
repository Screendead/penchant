// One event, logged once (docs/fitness/one-event.md), as far as the eye
// cannot check it: what each row of the contract's tables leaves behind on a
// device and the server, two devices finishing one tap, undo and edits both
// ways, matching and its two corrections, what a request may hold, and the
// shared cases (functions/coach_talk_fixture.json, `train4`).

import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/activity_content.dart';
import 'package:tracker/data/category.dart';
import 'package:tracker/data/habit_strength.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/one_event/asking.dart';
import 'package:tracker/one_event/event_book.dart';
import 'package:tracker/one_event/event_change.dart';
import 'package:tracker/one_event/event_desk.dart';
import 'package:tracker/one_event/finishing.dart';
import 'package:tracker/one_event/one_event.dart';
import 'package:tracker/providers/log_zone_provider.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/apply.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/food_request.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart' show MealWrite;
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/writes/rejected_writes.dart';

import 'fake_writes.dart' show Write;
import 'one_event_world.dart';

final Map<String, Object?> _train4 =
    (jsonDecode(File('functions/coach_talk_fixture.json').readAsStringSync())
            as Map<String, Object?>)['train4']!
        as Map<String, Object?>;

List<Map<String, Object?>> _maps(Object? list) =>
    (list! as List<Object?>).cast<Map<String, Object?>>();

Object? _plain(Object? json) => jsonDecode(jsonEncode(json));

/// One reply applied as [CoachTalk] applies it, on [d].
Future<Applied> _reply(
  Device d,
  List<Map<String, Object?>> actions, {
  Map<String, LoggedMeal> meals = const <String, LoggedMeal>{},
  DateTime? when,
  String mealId = 'told',
  Iterable<String>? shared,
}) async {
  final DateTime t = when ?? now;
  final EventDesk Function() desk = await d.events.coachDesk(
    now: t,
    from: t.subtract(const Duration(days: 2)),
    to: t.add(const Duration(days: 1)),
    meals: meals.values,
  );
  Applied run() => applyActions(
    state: d.coach.state,
    actions: <CoachAction>[
      for (final Map<String, Object?> a in actions) CoachAction.read(a),
    ],
    menu: coachMenu(const <Equipment>{}),
    now: t,
    table: const <ScheduledSession>[],
    logs: const <SessionLog>[],
    newMessageId: () => 'message',
    newMealId: () => mealId,
    meals: meals,
    desk: desk(),
    shared: shared,
  );
  // A transaction may run it more than once.
  run();
  final Applied done = run();
  d.coach.set(done.state);
  await d.events.write(EventChange(entries: done.entries, meals: done.meals));
  await d.settle();
  return done;
}

Map<String, Object?> _told({
  String food = 'Energy drink',
  String time = '15:00',
  num amount = 1,
  String unit = 'pack',
  bool another = false,
}) => <String, Object?>{
  'type': 'log_meal',
  'day': '2026-12-09',
  'time': time,
  'text': 'What I had',
  'items': <Object?>[
    <String, Object?>{
      'food': food,
      'amount': amount,
      'unit': unit,
      if (another) 'another': true,
    },
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Server server;
  late Device phone;
  final List<Device> opened = <Device>[];

  Future<Device> device({
    CoachState? state,
    List<Vice>? habits,
    String name = 'phone',
  }) async {
    final Device d = Device(server, state: state, habits: habits, name: name);
    opened.add(d);
    await d.open();
    return d;
  }

  setUp(() async {
    LogZone.read = () async => null;
    server = Server();
    phone = await device();
  });

  tearDown(() {
    for (final Device d in opened) {
      d.dispose();
    }
    opened.clear();
  });

  Future<LoggedEvent> tapped(
    Device d, {
    Vice? vice,
    num amount = 1,
    DateTime? when,
    double? caffeineMg,
  }) => atTime(when ?? at(14, 10), () async {
    final LoggedEvent e = d.events.tap(
      vice: vice ?? energy,
      amount: amount,
      at: when ?? at(14, 10),
      via: LoggedVia.oneTap,
      caffeineMg: caffeineMg,
    );
    await d.settle();
    await d.settle();
    return e;
  });

  group('amounts', () {
    test('eating x of a food counts amount × x / size, to 2 decimals', () {
      final FoodCounts c = counts(500, <String, double>{'a': 1, 'b': 2});
      expect(c.of(330).map((HabitAmount h) => h.amount), <double>[0.66, 1.32]);
      expect(c.of(0.1).first.amount, leastCount);
    });

    test('a serving or a pack scales the counts, g or ml does not', () {
      MealItem of(double amount, AmountUnit unit) =>
          eatenOf(both, amount, unit)!;
      const List<ItemCount> one = <ItemCount>[
        ItemCount(habit: 'a', amount: 1, entry: 'e'),
      ];
      double after(MealItem was, MealItem now) =>
          rescaled(one, was, now, food: both).single.amount;
      expect(after(of(1, AmountUnit.pack), of(2, AmountUnit.pack)), 2);
      expect(after(of(1, AmountUnit.pack), of(330, AmountUnit.ml)), 1);
      expect(after(of(500, AmountUnit.ml), of(330, AmountUnit.ml)), 1);
      expect(after(of(250, AmountUnit.ml), of(1, AmountUnit.pack)), 2);
    });

    test('the strength of one comes from the item, or not at all', () {
      const HabitStrength mg = HabitStrength.caffeine();
      const HabitStrength pint = HabitStrength.alcohol(
        unit: StrengthUnit.ukUnit,
        servingMl: 330,
      );
      Nutrients n(Nutrient k, double v) => Nutrients(<Nutrient, double>{k: v});
      expect(strengthFrom(mg, n(Nutrient.caffeineMg, 320), 2), 160);
      // 10.56 g in 330 ml: 13.38 ml of pure alcohol.
      expect(strengthFrom(pint, n(Nutrient.alcoholG, 10.56), 1), 4.06);
      expect(strengthFrom(mg, n(Nutrient.kcal, 100), 1), isNull);
      expect(strengthFrom(mg, n(Nutrient.caffeineMg, 0), 1), isNull);
      expect(strengthFrom(pint, n(Nutrient.alcoholG, 5000), 1), isNull);
    });
  });

  group('what is stored', () {
    test('every reader takes anything, and drops only what will not read', () {
      for (final Object? junk in <Object?>[
        null,
        3,
        'x',
        <Object?>[],
        <String, Object?>{'size': -1, 'habits': 'x'},
        <String, Object?>{'food': 3, 'entry': null},
      ]) {
        expect(FoodCounts.fromJson(junk), isNull);
        expect(ItemCount.fromJson(junk), isNull);
        expect(Usual.fromJson(junk), isNull);
        expect(EntryChange.fromJson(junk), isNull);
      }
      final FoodCounts some = FoodCounts.fromJson(<String, Object?>{
        'size': 500,
        'habits': <Object?>[
          3,
          <String, Object?>{'habit': 'a', 'amount': 1},
          <String, Object?>{'habit': 'a', 'amount': 2},
          <String, Object?>{'habit': 'b', 'amount': 0},
          for (final String h in <String>['c', 'd', 'e', 'f'])
            <String, Object?>{'habit': h, 'amount': 1},
        ],
      })!;
      expect(
        <String>[for (final HabitAmount h in some.habits) h.habit],
        <String>['a', 'c', 'd', 'e'],
      );
      final CoachState s = CoachState.fromJson(<String, Object?>{
        'usuals': <String, Object?>{'a': 1, 'b': usual(both).toJson()},
        'unshared': <Object?>['c', 3],
      });
      expect(s.usuals.keys, <String>['b']);
      expect(s.unshared, <String>{'c'});
    });

    test('a state survives its JSON; one an older build wrote reads as none '
        'asked, and a newer one is never written', () {
      final CoachState s = joined(unshared: <String>{junk.id});
      final CoachState back = CoachState.fromJson(_plain(s.toJson()));
      expect(_plain(back.toJson()), _plain(s.toJson()));
      expect(back.version, coachStateVersion);

      final Map<String, Object?> old =
          (_plain(const CoachState(version: 3).toJson())!
                as Map<String, Object?>)
            ..['foods'] = <Object?>[drink().toJson()];
      final CoachState before = CoachState.fromJson(old);
      expect(before.writable, isTrue);
      expect(before.usuals, isEmpty);
      expect(before.foods.single.counts, isNull);
      expect(
        CoachState.fromJson(<String, Object?>{
          ...old,
          'v': coachStateVersion + 1,
        }).writable,
        isFalse,
      );
    });

    test('a usual whose food is gone is none, until the food is back', () {
      final CoachState s = joined();
      expect(s.usualOf(energy.id)!.food.name, both.name);
      final CoachState gone = s.copyWith(
        foods: withoutFood(s.foods, both.name),
      );
      expect(gone.usualOf(energy.id), isNull);
      expect(
        gone.copyWith(foods: withFood(gone.foods, both)).usualOf(energy.id),
        isNotNull,
      );
    });
  });

  group('a tap', () {
    test('with a usual is the entry, its meal and the other habit', () async {
      final LoggedEvent e = await tapped(phone);
      expect(phone.amounts(energy), <num>[1]);
      expect(phone.amounts(junk), <num>[1]);
      expect(phone.entries.keys, <String>{e.id, '${e.id}-junkFood'});
      expect(phone.of(e.id).caffeineMg, 160);
      final LoggedMeal m = phone.meals[e.id]!;
      expect(m.createdAt, at(14, 10));
      expect(m.entry.via, MealVia.tap);
      expect(m.entry.time, '14:10');
      expect(m.entry.totals.sum.kcal, 235);
      expect(m.entry.items.single.guess, isTrue);
      expect(e.also.single.habit, junk.id);
      expect(phone.book[e.id]!.item.name, 'Energy drink');
      expect(phone.book['${e.id}-junkFood']!.meal.id, e.id);
    });

    test('of two is two of the usual', () async {
      final LoggedEvent e = await tapped(phone, amount: 2);
      expect(phone.amounts(junk), <num>[2]);
      expect(phone.meals[e.id]!.entry.items.single.amount, 2);
      expect(phone.of(e.id).caffeineMg, 160);
    });

    test('on a habit with no usual, or whose food is gone, is the entry '
        'alone', () async {
      await tapped(phone, vice: junk);
      phone.coach.set(joined(foods: <Food>[crisps]));
      await phone.settle();
      await tapped(phone);
      expect(phone.entries, hasLength(2));
      expect(phone.meals, isEmpty);
    });

    test('gives an archived or deleted habit nothing', () async {
      final Device d = await device(
        habits: <Vice>[energy, habit(junk.id, archived: true)],
      );
      final LoggedEvent e = await tapped(d);
      expect(d.amounts(junk), isEmpty);
      expect(d.meals[e.id]!.entry.items.single.counts, hasLength(1));
      final Device alone = await device(habits: <Vice>[energy]);
      await tapped(alone);
      expect(alone.amounts(junk), isEmpty);
    });

    test('never replaces a strength the person typed with a guess', () async {
      final LoggedEvent e = await tapped(phone, caffeineMg: 300);
      expect(phone.of(e.id).caffeineMg, 300);
      // The food, once said, does.
      await phone.events.setFood(
        e.id,
        food: both,
        amount: 1,
        unit: AmountUnit.pack,
      );
      expect(phone.of(e.id).caffeineMg, 160);
    });

    test('undone takes back all three', () async {
      final LoggedEvent e = await tapped(phone);
      await e.undo();
      expect(phone.entries, isEmpty);
      expect(phone.meals, isEmpty);
      expect(server.meals, isEmpty);
    });

    test('refused by the server leaves no food behind', () async {
      phone.refuses = (write) => write.fields['viceID'] == energy.id
          ? FirebaseException(plugin: 'x', code: 'permission-denied')
          : null;
      final LoggedEvent e = await tapped(phone);
      await expectLater(e.sent!.done, throwsA(isA<FirebaseException>()));
      await phone.settle();
      await phone.settle();
      expect(phone.entries, isEmpty);
      expect(phone.meals, isEmpty);
    });

    test('whose other habit is refused keeps its food and says so', () async {
      phone.refuses = (write) => write.fields['viceID'] == junk.id
          ? FirebaseException(plugin: 'x', code: 'permission-denied')
          : null;
      final LoggedEvent e = await tapped(phone);
      await phone.settle();
      expect(phone.meals[e.id], isNotNull);
      expect(
        phone.container.read(rejectedWritesProvider).single.what,
        startsWith('Not saved: junkFoods, 1'),
      );
    });
  });

  group('finishing a tap made outside the app', () {
    test('only those made since the usual was set, in the last 7 days, with '
        'no food', () async {
      for (final ViceActivity a in <ViceActivity>[
        entryOf('widget', energy, at(14, 10)),
        entryOf('before', energy, DateTime(2026, 12, 1, 9)),
        entryOf('none', junk, at(12)),
      ]) {
        phone.entry(a.id, a);
      }
      await atTime(now, phone.events.complete);
      expect(phone.meals.keys, <String>['widget']);
      expect(phone.of('widget').caffeineMg, 160);
      expect(phone.of('widget').loggedVia, LoggedVia.widget);
      expect(phone.amounts(junk), <num>[1, 1]);
      // Said to have had none, or old: left as they are.
      phone.coach.set(
        joined(
          usuals: <String, Usual>{
            energy.id: usual(both, since: DateTime(2026, 11)),
          },
        ),
      );
      phone.meals.remove('widget');
      await phone.events.setFood('widget');
      expect(phone.meals['widget']!.entry.settled, isTrue);
      await atTime(now, phone.events.complete);
      expect(phone.meals.keys, <String>['widget']);
      expect(phone.meals['widget']!.entry.settled, isTrue);
    });

    test('an entry that came with a tap is never finished itself', () async {
      phone.coach.set(
        joined(
          usuals: <String, Usual>{
            energy.id: usual(both),
            junk.id: usual(crisps),
          },
        ),
      );
      phone
        ..entry('t', entryOf('t', energy, at(14, 10)))
        ..entry('t-junkFood', entryOf('t-junkFood', junk, at(14, 10)));
      await atTime(now, phone.events.complete);
      expect(phone.meals.keys, <String>['t']);
      expect(phone.entries, hasLength(2));
    });

    test('two devices finishing one make the same documents', () async {
      final Device mac = await device(name: 'mac');
      server.entries['t'] = entryOf('t', energy, at(14, 10));
      phone.sync();
      mac.sync();
      await atTime(now, () async {
        await Future.wait(<Future<void>>[
          phone.events.complete(),
          mac.events.complete(),
        ]);
      });
      expect(server.meals.keys, <String>['t']);
      expect(server.entries.keys, <String>{'t', 't-junkFood'});
      expect(
        _plain(phone.meals['t']!.entry.toJson()),
        _plain(mac.meals['t']!.entry.toJson()),
      );
      expect(phone.meals['t']!.createdAt, mac.meals['t']!.createdAt);
    });

    test('offline, only what this device is still sending', () async {
      final Device mac = await device(name: 'mac');
      server.entries['phones'] = entryOf('phones', energy, at(14, 10));
      mac
        ..sync()
        ..online = false
        ..entry('macs', entryOf('macs', energy, at(15)));
      await atTime(now, mac.events.complete);
      expect(mac.meals.keys, <String>['macs']);
      // The phone's was finished and corrected meanwhile: nothing undoes it.
      phone.sync();
      await atTime(now, phone.events.complete);
      await phone.events.setFood('phones');
      mac.connect();
      expect(server.meals['phones']!.entry.settled, isTrue);
      await atTime(now, mac.events.complete);
      expect(server.meals['phones']!.entry.settled, isTrue);
      expect(server.meals, hasLength(2));
    });

    test('a device behind asks the server before it finishes one', () async {
      final Device mac = await device(name: 'mac');
      server.entries['t'] = entryOf('t', energy, at(14, 10));
      mac.sync();
      phone.sync();
      await atTime(now, phone.events.complete);
      await phone.events.setFood(
        't',
        food: crisps,
        amount: 1,
        unit: AmountUnit.serving,
      );
      // The Mac still has the entry alone.
      mac.meals.clear();
      await atTime(now, mac.events.complete);
      expect(server.meals['t']!.entry.items.single.name, 'Crisps');
    });

    test('a guess whose entry was deleted elsewhere goes, with what came '
        'with it; a food somebody said stays', () async {
      final LoggedEvent e = await tapped(phone);
      server.entries.remove(e.id);
      phone.sync();
      await atTime(now, phone.events.complete);
      expect(server.meals, isEmpty);
      expect(server.entries, isEmpty);

      final LoggedEvent said = await tapped(phone);
      await phone.events.setFood(
        said.id,
        food: crisps,
        amount: 1,
        unit: AmountUnit.serving,
      );
      server.entries.remove(said.id);
      phone.sync();
      await atTime(now, phone.events.complete);
      expect(server.meals, hasLength(1));
    });
  });

  group('a food picked', () {
    test('is its meal and an entry for each habit, offline too', () async {
      phone.online = false;
      final LoggedEvent e = await atTime(
        at(16),
        () => phone.events.pickFood(both, 1, AmountUnit.pack),
      );
      await phone.settle();
      expect(phone.amounts(energy), <num>[1]);
      expect(phone.amounts(junk), <num>[1]);
      expect(
        phone.entries.values.map((ViceActivity a) => a.loggedVia),
        <LoggedVia>[LoggedVia.food, LoggedVia.food],
      );
      expect(phone.meals[e.id]!.entry.via, MealVia.food);
      expect(phone.meals[e.id]!.entry.items.single.guess, isFalse);
      expect(server.entries, isEmpty);
      phone.connect();
      expect(server.entries, hasLength(2));
      await e.undo();
      expect(server.entries, isEmpty);
      expect(server.meals, isEmpty);
    });

    test('of several things had again makes entries of its own, as their '
        'foods say or as they counted then', () async {
      final MealItem then = eatenOf(drink(name: 'Old'), 1, AmountUnit.pack)!
          .counting(<ItemCount>[
            ItemCount(habit: energy.id, amount: 1, entry: 'before'),
          ]);
      final LoggedEvent e = await atTime(
        at(16),
        () => phone.events.logAgain(
          MealEntry(
            day: at(0).subtract(const Duration(days: 1)),
            text: 'Lunch',
            items: <MealItem>[then, eatenOf(crisps, 2, AmountUnit.serving)!],
            at: at(0),
          ),
        ),
      );
      expect(phone.amounts(energy), <num>[1]);
      expect(phone.amounts(junk), <num>[2]);
      final MealEntry m = phone.meals[e.id]!.entry;
      expect(m.day, at(0));
      expect(m.time, '16:00');
      expect(m.via, MealVia.food);
      expect(m.items.first.counts!.single.entry, isNot('before'));
      await e.undo();
      expect(phone.entries, isEmpty);
      expect(phone.meals, isEmpty);
    });

    test('had again counts afresh, whatever it counted as then', () async {
      final LoggedEvent first = await atTime(
        at(9),
        () => phone.events.pickFood(both, 1, AmountUnit.pack),
      );
      await atTime(at(16), () => phone.events.logAgain(first.meal!.entry));
      expect(phone.amounts(energy), <num>[1, 1]);
      expect(phone.meals, hasLength(2));
    });
  });

  group('changing one changes the other', () {
    test('another food takes the entries only it counts as', () async {
      final LoggedEvent e = await tapped(phone);
      final EventEdit edit = (await phone.events.setFood(
        e.id,
        food: drink(name: 'Cola', as: counts(330, <String, double>{})),
        amount: 330,
        unit: AmountUnit.ml,
      ))!;
      expect(phone.entries.keys, <String>[e.id]);
      expect(phone.meals[e.id]!.entry.text, 'Cola');
      expect(phone.meals[e.id]!.entry.items.single.guess, isFalse);
      expect(phone.of(e.id).caffeineMg, 105.6);
      await edit.undo();
      expect(phone.amounts(junk), <num>[1]);
      expect(phone.of(e.id).caffeineMg, 160);
      expect(phone.meals[e.id]!.entry.items.single.guess, isTrue);
    });

    test(
      'no food keeps the entry, its own strength gone with the food',
      () async {
        final LoggedEvent e = await tapped(phone);
        await phone.events.setFood(e.id);
        expect(phone.entries.keys, <String>[e.id]);
        expect(phone.of(e.id).caffeineMg, isNull);
        expect(mealsOn(phone.meals.values, at(0)), isEmpty);
        expect(await phone.events.setFood('gone'), isNull);
      },
    );

    test('the item’s amount, by the pack and by the ml', () async {
      final LoggedEvent e = await tapped(phone);
      final EventEdit edit = (await phone.events.editItem(
        phone.meals[e.id]!,
        0,
        3,
      ))!;
      expect(phone.amounts(energy), <num>[3]);
      expect(phone.amounts(junk), <num>[3]);
      expect(phone.of(e.id).caffeineMg, 160);
      expect(edit.meal!.entry.items.single.guess, isFalse);
      await edit.undo();
      expect(phone.amounts(junk), <num>[1]);
      // Asked of a meal that has changed since.
      final LoggedMeal old = phone.meals[e.id]!;
      await phone.events.editItem(old, 0, 2);
      expect(await phone.events.editItem(old, 0, 5), isNull);
      expect(phone.amounts(energy), <num>[2]);
    });

    test('the entry’s amount and time; a meal the coach was told of keeps '
        'its own time', () async {
      final LoggedEvent e = await tapped(phone);
      phone.events.editEntry(phone.of(e.id), quantity: 2, createdAt: at(11));
      await phone.settle();
      await phone.settle();
      expect(phone.amounts(junk), <num>[2]);
      final LoggedMeal m = phone.meals[e.id]!;
      expect(m.entry.items.single.amount, 2);
      expect(m.entry.time, '11:00');
      expect(m.createdAt, at(14, 10));
      expect(phone.of('${e.id}-junkFood').createdAt.toDate(), at(11));

      await _reply(phone, <Map<String, Object?>>[_told(another: true)]);
      final LoggedMeal told = phone.meals['told']!;
      final String entry = told.entry.items.single.counts!.first.entry;
      phone.events.editEntry(phone.of(entry), createdAt: at(8));
      await phone.settle();
      await phone.settle();
      expect(phone.meals['told']!.entry.time, '15:00');
    });

    test(
      'deleting any of them takes the event, and one Undo puts it back',
      () async {
        final LoggedEvent e = await tapped(phone);
        final Object? entries = _plain(<Object?>[
          for (final ViceActivity a in phone.entries.values)
            EntryRecord.of(a).toJson(),
        ]);
        Future<void> check(Future<void> Function() undo) async {
          expect(phone.entries, isEmpty);
          expect(phone.meals, isEmpty);
          await undo();
          expect(phone.meals[e.id]!.createdAt, at(14, 10));
          final List<ViceActivity> back = phone.entries.values.toList()
            ..sort((ViceActivity a, ViceActivity b) => a.id.compareTo(b.id));
          expect(
            _plain(<Object?>[
              for (final ViceActivity a in back) EntryRecord.of(a).toJson(),
            ]),
            entries,
          );
        }

        final EventEdit meal = (await phone.events.deleteMeal(
          phone.meals[e.id]!,
        ))!;
        await check(meal.undo);
        final EventEdit item = (await phone.events.editItem(
          phone.meals[e.id]!,
          0,
          null,
        ))!;
        await check(item.undo);
        for (final String id in <String>[e.id, '${e.id}-junkFood']) {
          final ViceActivity was = phone.of(id);
          phone.writes.deleteActivity(id);
          final EventEdit rest = phone.events.deleteRest(id);
          await phone.settle();
          await phone.settle();
          await check(() async {
            phone.entry(id, was);
            await rest.undo();
          });
        }
      },
    );

    test('with no saved food left, and before the log has loaded, a meal is '
        'changed and deleted as it is stored, and one that is gone is never '
        'said to be', () async {
      final LoggedEvent e = await tapped(phone);
      phone.coach.set(joined(foods: const <Food>[]));
      await phone.settle();
      // The entry still says what it was.
      expect(phone.book[e.id]!.item.name, 'Energy drink');
      final Device cold = Device(server, state: joined());
      opened.add(cold);
      cold
        ..entries.addAll(server.entries)
        ..meals.addAll(server.meals);
      await cold.settle();
      expect(cold.book.meals, isEmpty);
      final LoggedMeal shown = cold.meals[e.id]!;
      final EventEdit edit = (await cold.events.editItem(shown, 0, 2))!;
      expect(cold.amounts(energy), <num>[2]);
      expect(cold.amounts(junk), <num>[2]);
      expect(await cold.events.editItem(shown, 0, 3), isNull);
      expect(await cold.events.deleteMeal(edit.meal!), isNotNull);
      expect(cold.entries, isEmpty);
      expect(server.meals, isEmpty);
      expect(await cold.events.deleteMeal(shown), isNull);
      expect(await cold.events.editItem(shown, 0, 3), isNull);
      expect(
        cold.writes.writes.where((Write w) => w.op == 'deleteActivity'),
        hasLength(2),
      );
    });

    test('taking an item out of a bigger meal leaves the rest', () async {
      await _reply(phone, <Map<String, Object?>>[
        <String, Object?>{
          ..._told(),
          'items': <Object?>[
            <String, Object?>{
              'food': 'Energy drink',
              'amount': 1,
              'unit': 'pack',
            },
            <String, Object?>{'food': 'Crisps', 'amount': 1, 'unit': 'serving'},
          ],
        },
      ]);
      expect(phone.amounts(junk), <num>[1, 1]);
      final LoggedMeal m = phone.meals['told']!;
      final String drinks = m.entry.items.first.counts!.first.entry;
      phone.writes.deleteActivity(drinks);
      phone.events.deleteRest(drinks);
      await phone.settle();
      await phone.settle();
      expect(phone.amounts(energy), isEmpty);
      expect(phone.amounts(junk), <num>[1]);
      expect(phone.meals['told']!.entry.items.single.name, 'Crisps');
    });
  });

  group('told to the coach', () {
    test('a saved food that counts is the meal and an entry each', () async {
      final Applied done = await _reply(phone, <Map<String, Object?>>[_told()]);
      expect(phone.amounts(energy), <num>[1]);
      expect(phone.amounts(junk), <num>[1]);
      final ViceActivity a = phone.entries.values.first;
      expect(a.createdAt.toDate(), at(15));
      expect(a.loggedVia, LoggedVia.coach);
      expect(a.caffeineMg, 160);
      expect(done.outcomes.single.matched, isEmpty);
    });

    test('after a tap takes the tap: nothing is counted twice, nothing of it '
        'is sent, and undo gives the tap its meal back', () async {
      final LoggedEvent e = await tapped(phone);
      final Applied done = await _reply(phone, <Map<String, Object?>>[_told()]);
      expect(phone.entries.keys, <String>{e.id, '${e.id}-junkFood'});
      expect(phone.amounts(energy), <num>[1]);
      expect(phone.meals.keys, <String>['told']);
      final ActionOutcome o = done.outcomes.single;
      expect(o.matched.single.entry, e.id);
      expect(o.matched.single.at, at(14, 10));
      expect(o.summary, isNot(contains('energyDrinks')));
      expect(
        ActionOutcome.fromJson(_plain(o.toJson()))!.matched.single,
        o.matched.single,
      );

      final UndoRecord u = UndoRecord.fromJson(
        _plain(phone.coach.state.undos.single.toJson()),
      )!;
      final EventDesk desk = (await phone.events.coachDesk(
        now: now,
        entries: <String>[for (final EntryChange c in u.meal!.entries) c.id],
      ))();
      final EventChange back = besideUndone(u.meal!, desk);
      await phone.events.write(
        EventChange(
          entries: back.entries,
          meals: <MealWrite>[
            ...back.meals,
            mealUndone(u.meal!, phone.meals['told']),
          ],
        ),
      );
      expect(phone.meals.keys, <String>[e.id]);
      expect(phone.meals[e.id]!.entry.items.single.guess, isTrue);
      expect(phone.amounts(junk), <num>[1]);
    });

    test('undo is refused once an entry it made has changed', () async {
      await _reply(phone, <Map<String, Object?>>[_told()]);
      final MealUndo u = phone.coach.state.undos.single.meal!;
      final String id = u.entries.first.id;
      phone.entry(id, entryOf(id, energy, at(15), amount: 4));
      final EventDesk desk = (await phone.events.coachDesk(
        now: now,
        entries: <String>[for (final EntryChange c in u.entries) c.id],
      ))();
      expect(
        () => besideUndone(u, desk),
        throwsA(
          isA<UndoRefused>().having(
            (UndoRefused e) => e.reason,
            'reason',
            'changed',
          ),
        ),
      );
    });

    test('the nearest within two hours; further away, said to be another, or '
        'with a food someone said, none', () async {
      phone
        ..entry('far', entryOf('far', energy, at(12, 59)))
        ..entry('near', entryOf('near', energy, at(16)))
        ..entry('nearer', entryOf('nearer', energy, at(14, 30)));
      await _reply(phone, <Map<String, Object?>>[_told()]);
      expect(
        phone.meals['told']!.entry.items.single.counts!.first.entry,
        'nearer',
      );

      server = Server();
      final Device other = await device();
      final LoggedEvent e = await tapped(other);
      await _reply(other, <Map<String, Object?>>[_told(another: true)]);
      expect(other.amounts(energy), <num>[1, 1]);
      expect(other.meals.keys, <String>{e.id, 'told'});

      server = Server();
      final Device said = await device();
      final LoggedEvent s = await tapped(said);
      await said.events.editItem(said.meals[s.id]!, 0, 2);
      await _reply(said, <Map<String, Object?>>[_told()]);
      expect(said.amounts(energy), <num>[2, 1]);
    });

    test('two taps of one are one item of two; one tap takes the item’s '
        'count', () async {
      phone
        ..entry('a', entryOf('a', energy, at(14)))
        ..entry('b', entryOf('b', energy, at(15, 30)));
      await _reply(phone, <Map<String, Object?>>[_told(amount: 2)]);
      expect(phone.amounts(energy), <num>[1, 1]);
      expect(phone.amounts(junk), <num>[2]);

      server = Server();
      final Device one = await device();
      final LoggedEvent e = await tapped(one);
      await _reply(one, <Map<String, Object?>>[_told(amount: 2)]);
      expect(one.amounts(energy), <num>[2]);
      expect(one.amounts(junk), <num>[2]);

      // "It was another" puts the tap back to one, with its meal.
      final EventEdit split = (await one.events.itWasAnother('told'))!;
      expect(one.of(e.id).measure, 1);
      expect(one.amounts(energy)..sort(), <num>[1, 2]);
      expect(one.amounts(junk)..sort(), <num>[1, 2]);
      expect(one.meals.keys, <String>{'told', e.id});
      expect(one.meals[e.id]!.entry.items.single.guess, isTrue);
      expect(await one.events.itWasAnother('told'), isNull);
      await split.undo();
      expect(one.amounts(energy), <num>[2]);
      expect(one.meals.keys, <String>['told']);
    });

    test('"It was another" works once the record of it is gone', () async {
      final LoggedEvent e = await tapped(phone);
      await _reply(phone, <Map<String, Object?>>[_told()]);
      phone.coach.set(joined());
      await phone.settle();
      await phone.events.itWasAnother('told');
      expect(phone.amounts(energy), <num>[1, 1]);
      expect(phone.amounts(junk), <num>[1, 1]);
      expect(phone.meals.keys, <String>{'told', e.id});
    });

    test(
      'a snack does not take the junk food that came with a drink',
      () async {
        final LoggedEvent e = await tapped(phone);
        await _reply(phone, <Map<String, Object?>>[
          _told(food: 'Crisps', unit: 'serving'),
        ]);
        expect(phone.amounts(junk), <num>[1, 1]);
        expect(phone.meals.keys, <String>{e.id, 'told'});
      },
    );

    test('for an earlier day with no time, any tap of that day', () async {
      final DateTime then = DateTime(2026, 12, 8, 21);
      phone.entry('t', entryOf('t', energy, then));
      await _reply(phone, <Map<String, Object?>>[
        <String, Object?>{..._told(), 'day': '2026-12-08'}..remove('time'),
      ]);
      expect(phone.amounts(energy), <num>[1]);
      expect(phone.meals['told']!.entry.items.single.counts!.first.entry, 't');
    });

    test('then tapped: the tap counts, and "Same one" takes it back', () async {
      await atTime(
        at(14),
        () => _reply(phone, <Map<String, Object?>>[
          _told(time: '13:50'),
        ], when: at(14)),
      );
      final LoggedEvent e = await tapped(phone);
      expect(phone.amounts(energy), <num>[1, 1]);
      final CoachHas has = (await e.coachHas)!;
      expect(has.at, at(13, 50));
      // A tap has answered the coach's by now.
      final LoggedEvent next = await tapped(phone, when: at(14, 20));
      expect(await next.coachHas, isNull);
      await next.undo();
      await phone.events.sameOne(e, has);
      expect(phone.amounts(energy), <num>[1]);
      expect(phone.amounts(junk), <num>[1]);
      expect(phone.meals.keys, <String>['told']);
      // Two hours on it is another.
      final LoggedEvent later = await tapped(phone, when: at(15, 51));
      expect(await later.coachHas, isNull);
    });

    test('moving or deleting a meal moves or deletes its entries', () async {
      await _reply(phone, <Map<String, Object?>>[_told()]);
      await _reply(
        phone,
        <Map<String, Object?>>[
          <String, Object?>{
            'type': 'fix_meal',
            'meal': 'e1',
            'day': '2026-12-08',
            'time': '09:00',
          },
        ],
        meals: <String, LoggedMeal>{'e1': phone.meals['told']!},
      );
      expect(
        <DateTime>{
          for (final ViceActivity a in phone.entries.values)
            a.createdAt.toDate(),
        },
        <DateTime>{DateTime(2026, 12, 8, 9)},
      );
      await _reply(
        phone,
        <Map<String, Object?>>[
          <String, Object?>{'type': 'fix_meal', 'meal': 'e1', 'remove': true},
        ],
        meals: <String, LoggedMeal>{'e1': phone.meals['told']!},
      );
      expect(phone.entries, isEmpty);
      expect(phone.meals, isEmpty);
    });

    test('a food saved again keeps what it counts as', () async {
      await _reply(phone, <Map<String, Object?>>[
        <String, Object?>{
          'type': 'save_food',
          'name': 'energy drink',
          'unit': 'ml',
          'basis': 100,
          'nutrients': <String, Object?>{'kcal': 48},
          'source': 'label',
          'pack': 500,
        },
      ]);
      expect(
        foodNamed(phone.coach.state.foods, 'Energy drink')!.counts!.habits,
        hasLength(2),
      );
    });
  });

  group('a habit entry from the coach', () {
    Map<String, Object?> logged({
      num amount = 2,
      String time = '15:00',
      bool another = false,
    }) => <String, Object?>{
      'type': 'log_habit',
      'habit': 'Beers',
      'amount': amount,
      'day': '2026-12-09',
      'time': time,
      if (another) 'another': true,
    };
    const List<String> shared = <String>['beers'];

    Future<Applied> told(Device d, Map<String, Object?> a) {
      d.coach.set(d.coach.state.copyWith(seesHabits: true));
      return _reply(d, <Map<String, Object?>>[a], shared: shared);
    }

    test('takes a tap within two hours, once; "It was another" splits it and '
        'Undo then takes back only its own', () async {
      final LoggedEvent e = await tapped(phone, vice: beer);
      final Applied done = await told(phone, logged());
      expect(phone.amounts(beer), <num>[2]);
      expect(done.outcomes.single.matched.single.entry, e.id);
      expect(phone.coach.state.undos.single.took, <String>[e.id]);

      // Told again without "another", it does not take the same tap twice.
      await told(phone, logged(amount: 1, time: '15:10'));
      expect(phone.amounts(beer)..sort(), <num>[1, 2]);

      final String undo = phone.coach.state.undos.first.id;
      expect(await phone.events.itWasAnotherEntry(undo), isNotNull);
      expect(phone.of(e.id).measure, 1);
      expect(phone.amounts(beer)..sort(), <num>[1, 1, 2]);
      expect(phone.coach.state.undos.first.took, isEmpty);
      expect(await phone.events.itWasAnotherEntry(undo), isNull);

      final UndoRecord u = phone.coach.state.undos.first;
      final EventDesk desk = (await phone.events.coachDesk(
        now: now,
        entries: <String>[for (final EntryChange c in u.logged.entries) c.id],
      ))();
      await phone.events.write(loggedUndone(u.logged, desk));
      expect(phone.amounts(beer)..sort(), <num>[1, 1]);
      expect(phone.entries.containsKey(e.id), isTrue);
    });

    test('said to be another, or with no tap near, is an entry of its own '
        'that is never finished with food', () async {
      await tapped(phone, vice: beer);
      await told(phone, logged(another: true));
      expect(phone.amounts(beer)..sort(), <num>[1, 2]);
      final ViceActivity mine = phone.entries.values.firstWhere(
        (ViceActivity a) => a.loggedVia == LoggedVia.coach,
      );
      expect(mine.createdAt.toDate(), at(15));
      expect(
        unfinished(
          phone.entries.values,
          EventBook(const <LoggedMeal>[]),
          phone.coach.state.copyWith(
            usuals: <String, Usual>{beer.id: usual(both)},
          ),
          now,
        ).map((ViceActivity a) => a.id),
        isNot(contains(mine.id)),
      );
    });

    test('of the amount tapped still takes the tap, once, and a split counts '
        'only the habit it took', () async {
      final LoggedEvent b = await tapped(phone, vice: beer);
      final Applied same = await told(phone, logged(amount: 1));
      expect(phone.amounts(beer), <num>[1]);
      expect(same.outcomes.single.matched.single.entry, b.id);
      expect(same.outcomes.single.undo, isNotNull);
      expect(phone.coach.state.undos.single.took, <String>[b.id]);

      // A drink whose usual counts junk food too: the split leaves both as
      // tapped and gives the coach's 2 an entry of its own.
      final LoggedEvent e = await tapped(phone);
      await _reply(
        phone,
        <Map<String, Object?>>[
          <String, Object?>{...logged(), 'habit': 'EnergyDrinks'},
        ],
        shared: const <String>['energyDrinks'],
      );
      expect(phone.amounts(energy), <num>[2]);
      expect(phone.amounts(junk), <num>[2]);
      await phone.events.itWasAnotherEntry(phone.coach.state.undos.last.id);
      expect(phone.of(e.id).measure, 1);
      expect(phone.amounts(energy)..sort(), <num>[1, 2]);
      expect(phone.amounts(junk), <num>[1]);
    });

    test(
      'a meal in the same reply that counted the habit refuses it',
      () async {
        await tapped(phone);
        phone.coach.set(phone.coach.state.copyWith(seesHabits: true));
        final Applied done = await _reply(
          phone,
          <Map<String, Object?>>[
            _told(),
            <String, Object?>{...logged(amount: 1), 'habit': 'energyDrinks'},
          ],
          shared: const <String>['energyDrinks'],
        );
        expect(done.outcomes.last.reason, 'counted');
        expect(phone.amounts(energy), <num>[1]);
      },
    );

    test('is refused while habits are not shared', () async {
      final Applied done = await _reply(phone, <Map<String, Object?>>[
        logged(),
      ], shared: shared);
      expect(done.outcomes.single.reason, 'no_habits');
      expect(phone.amounts(beer), isEmpty);
    });
  });

  group('the shared cases', () {
    for (final Map<String, Object?> c in _maps(_train4['cases'])) {
      test('${c['name']}', () {
        final List<Food> foods = <Food>[
          for (final Object? f in _train4['foods']! as List<Object?>)
            Food.fromJson(f)!,
        ];
        final Map<String, LoggedMeal> meals = <String, LoggedMeal>{
          for (final MapEntry<String, Object?> e
              in (_train4['meals']! as Map<String, Object?>).entries)
            e.key: LoggedMeal(
              MealEntry.fromJson(e.value)!,
              id: 'entry3',
              createdAt: at(14, 10),
            ),
        };
        int made = 0;
        final Applied done = applyActions(
          state: CoachState(foods: foods),
          actions: <CoachAction>[
            for (final Map<String, Object?> a in _maps(c['actions']))
              CoachAction.read(a),
          ],
          menu: coachMenu(const <Equipment>{}),
          now: now,
          table: const <ScheduledSession>[],
          logs: const <SessionLog>[],
          newMessageId: () => 'message',
          newMealId: () => 'new${made++}',
          meals: meals,
        );
        expect(<String?>[
          for (final ActionOutcome o in done.outcomes) o.reason,
        ], c['expect']);
        final List<Object?> want =
            (c['meals'] as List<Object?>?) ?? const <Object?>[];
        expect(done.meals, hasLength(want.length));
        for (final (int i, Object? m) in want.indexed) {
          final MealEntry got = done.meals[i].entry!;
          expect(<Object?>[
            for (final MealItem x in got.items)
              _plain(x.counting(null).toJson()),
          ], (m! as Map<String, Object?>)['items']);
          expect(<Object?>[
            for (final MealItem x in got.items)
              <Object?>[
                for (final ItemCount n in x.counts ?? const <ItemCount>[])
                  _plain(HabitAmount(n.habit, n.amount).toJson()),
              ],
          ], (c['counts']! as List<Object?>)[i]);
        }
      });
    }

    test('the request is made of what may be seen, new ones named', () {
      final Set<String> unshared = <String>{
        ...(_train4['unshared']! as List<Object?>).cast<String>(),
      };
      final CoachState state = CoachState(
        foods: <Food>[
          for (final Object? f in _train4['foods']! as List<Object?>)
            Food.fromJson(f)!,
        ],
        unshared: unshared,
      );
      DateTime time(Object? v) => DateTime.parse('$v'.replaceFirst(' ', 'T'));
      final List<LoggedMeal> log = <LoggedMeal>[
        for (final Map<String, Object?> m in _maps(_train4['log']))
          LoggedMeal(
            MealEntry.fromJson(<String, Object?>{
              ...m,
              'at': time(m['logged']).millisecondsSinceEpoch,
            })!,
            id: m['id']! as String,
            createdAt: time(m['logged']),
          ),
      ];
      final Object? food = _plain(
        foodRequest(state, log, now, spoke: time(_train4['spoke'])),
      );
      final Map<String, Object?> want =
          _train4['request']! as Map<String, Object?>;
      expect(food, want['food']);
      // The handle a reply names is the one the request gave.
      expect(
        <String?>[
          for (final (String _, LoggedMeal m) in requestMeals(
            log,
            now,
            unshared: unshared,
          ))
            m.id,
        ],
        <String>['entry1', 'meal1', 'entry3'],
      );
    });

    test('no unshared habit, count or id is ever in one', () async {
      await tapped(phone);
      await atTime(
        at(16),
        () => phone.events.pickFood(crisps, 1, AmountUnit.serving),
      );
      await _reply(phone, <Map<String, Object?>>[
        _told(food: 'Crisps', unit: 'serving', time: '08:00'),
      ]);
      final Map<String, Object?> food = foodRequest(
        phone.coach.state.copyWith(unshared: <String>{junk.id}),
        phone.meals.values.toList(),
        now,
      );
      // Told to the coach, so there; the tap and the pick are not.
      expect((food['meals']! as List<Object?>), hasLength(1));
      final Map<String, Object?> today = food['today']! as Map<String, Object?>;
      expect(today['partial'], isTrue);
      expect((today['totals']! as Map<String, Object?>)['kcal'], 156);
      final String sent = jsonEncode(food);
      for (final String never in <String>[
        junk.id,
        energy.id,
        'counts',
        'guess',
        'entry',
        'phone',
      ]) {
        expect(sent, isNot(contains('"$never')), reason: never);
      }
    });
  });

  group('asked once', () {
    test('a food never asked about is, and "none of these" is an answer', () {
      final MealItem x = eatenOf(drink(), 1, AmountUnit.pack)!;
      expect(unaskedFood(x, <Food>[drink()]), isNotNull);
      expect(
        unaskedFood(x, <Food>[
          drink(as: counts(500, const <String, double>{})),
        ]),
        isNull,
      );
      expect(unaskedFood(x, const <Food>[]), isNull);
    });

    test('a serving’s caffeine or alcohol offers its habits', () {
      final List<Vice> all = <Vice>[
        energy,
        junk,
        beer,
        habit('old', archived: true, category: energy.category),
      ];
      expect(likelyHabits(drink(), all), <Vice>[energy]);
      expect(likelyHabits(crisps, all), isEmpty);
    });

    test('the answer counts the meal just told, taking the tap it was, and is '
        'kept for next time', () async {
      phone.coach.set(
        joined(foods: <Food>[drink()], usuals: const <String, Usual>{}),
      );
      await phone.settle();
      phone.entry('t', entryOf('t', energy, at(14, 10)));
      await _reply(phone, <Map<String, Object?>>[_told()]);
      expect(phone.entries, hasLength(1));
      await atTime(
        now,
        () => phone.events.answer(
          drink(),
          counts: both.counts!,
          usual: <String>{energy.id},
          unshared: <String>{junk.id},
          meal: phone.meals['told'],
        ),
      );
      expect(phone.amounts(energy), <num>[1]);
      expect(phone.amounts(junk), <num>[1]);
      expect(phone.of('t').caffeineMg, 160);
      final CoachState s = phone.coach.state;
      expect(s.foods.single.counts!.habits, hasLength(2));
      expect(s.usuals[energy.id]!.unit, AmountUnit.pack);
      expect(s.unshared, <String>{junk.id});
      await phone.settle();
      await tapped(phone, when: at(17));
      expect(phone.amounts(junk), <num>[1, 1]);
    });

    test('lager the usual: a cider the coach logs counts once, saved or an '
        'estimate, and a later answer in Saved foods changes it', () async {
      final Food cider = Food(
        name: 'Cider',
        unit: FoodUnit.ml,
        per100: const Nutrients(<Nutrient, double>{
          Nutrient.kcal: 42,
          Nutrient.alcoholG: 3.6,
        }),
        pack: 500,
        source: FoodSource.label,
        at: DateTime(2026, 12),
      );
      final Food lager = drink(
        name: 'Lager',
        as: counts(330, <String, double>{beer.id: 1}),
      );
      phone.coach.set(
        joined(
          foods: <Food>[lager, cider],
          usuals: <String, Usual>{beer.id: usual(lager)},
        ),
      );
      await phone.settle();
      await _reply(phone, <Map<String, Object?>>[
        _told(food: 'Cider', time: '12:00'),
      ]);
      expect(phone.amounts(beer), <num>[1]);
      final ViceActivity saved = phone.entries.values.single;
      expect(saved.abv, 6.91);
      await _reply(phone, <Map<String, Object?>>[
        <String, Object?>{
          'type': 'log_meal',
          'day': '2026-12-09',
          'time': '16:30',
          'text': 'A pint of cider',
          'items': <Object?>[
            <String, Object?>{
              'name': 'Cider',
              'amount': 568,
              'unit': 'ml',
              'nutrients': <String, Object?>{
                'kcal': 240,
                'proteinG': 0,
                'carbG': 25,
                'fatG': 0,
                'alcoholG': 20,
              },
            },
          ],
        },
      ], mealId: 'pint');
      expect(phone.amounts(beer), <num>[1, 1]);
      expect(phone.meals['pint']!.entry.items.single.counts, hasLength(1));

      await atTime(
        now,
        () => phone.events.answer(
          foodNamed(phone.coach.state.foods, 'Cider')!,
          counts: counts(500, <String, double>{beer.id: 2}),
          usual: const <String>{},
          unshared: const <String>{},
        ),
      );
      await phone.settle();
      expect(phone.entries, hasLength(2));
      expect(phone.of(saved.id).measure, 2);
      expect(
        phone.meals['told']!.entry.items.single.counts!.single.entry,
        saved.id,
      );
    });

    test('two habits of one kind the name does not settle are asked on the '
        'chat row; a kind with one habit counts at once', () async {
      final Vice wine = habit('wines', category: ViceCategory.alcohol);
      final Device d = await device(habits: <Vice>[energy, junk, beer, wine]);
      Map<String, Object?> estimate(String name, Map<String, Object?> holds) =>
          <String, Object?>{
            'type': 'log_meal',
            'day': '2026-12-09',
            'time': '15:00',
            'text': name,
            'items': <Object?>[
              <String, Object?>{
                'name': name,
                'amount': 1,
                'unit': 'serving',
                'nutrients': <String, Object?>{
                  'kcal': 150,
                  'proteinG': 0,
                  'carbG': 10,
                  'fatG': 0,
                  ...holds,
                },
              },
            ],
          };
      await _reply(d, <Map<String, Object?>>[
        estimate('Cider', <String, Object?>{'alcoholG': 16}),
      ], mealId: 'cider');
      expect(d.entries, isEmpty);
      expect(d.meals['cider']!.entry.items.single.counts, isNull);
      await d.events.chooseFor(d.meals['cider']!, 0, beer.id);
      await d.settle();
      expect(d.amounts(beer), <num>[1]);

      await _reply(d, <Map<String, Object?>>[
        estimate('Red wine', <String, Object?>{'alcoholG': 14}),
      ], mealId: 'wine');
      expect(d.amounts(wine), <num>[1]);

      await _reply(d, <Map<String, Object?>>[
        estimate('Perry', <String, Object?>{'alcoholG': 14}),
      ], mealId: 'perry');
      await d.events.chooseFor(d.meals['perry']!, 0, null);
      await d.settle();
      expect(d.meals['perry']!.entry.items.single.counts, isEmpty);

      await _reply(d, <Map<String, Object?>>[
        estimate('Flat white', <String, Object?>{
          'kcal': 85,
          'fatG': 5,
          'caffeineMg': 130,
        }),
      ], mealId: 'coffee');
      expect(d.amounts(energy), <num>[1]);
      expect(d.entries, hasLength(3));
    });

    test('taking it off the usual leaves another food’s alone', () async {
      await phone.events.answer(
        crisps,
        counts: crisps.counts!,
        usual: <String>{junk.id},
        unshared: const <String>{},
      );
      await phone.events.answer(
        both,
        counts: both.counts!,
        usual: const <String>{},
        unshared: const <String>{},
      );
      expect(phone.coach.state.usuals.keys, <String>[junk.id]);
      await phone.events.setShared(junk.id, shared: false);
      expect(phone.coach.state.unshared, <String>{junk.id});
      await phone.events.setShared(junk.id, shared: true);
      await phone.events.setUsual(junk.id, null);
      expect(phone.coach.state.unshared, isEmpty);
      expect(phone.coach.state.usuals, isEmpty);
    });
  });
}
