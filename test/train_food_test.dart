// Photos and food in Train's coach (docs/fitness/coach-food-photos.md), as
// far as the eye cannot check it: the shared fixture's actions and totals
// (functions/coach_talk_fixture.json, `train3`, which functions/ runs too),
// undo, the turn's photos and the one re-ask, and what is stored.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show Blob;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/sealed.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/album.dart';
import 'package:tracker/train/coach/apply.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/food_request.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/food/reference_intakes.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/photos/photo_store.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/intake/intake_store.dart';
import 'package:tracker/writes/queued_write_journal.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

import 'fake_sealer.dart';
import 'fakes.dart';

final Map<String, Object?> _train3 =
    (jsonDecode(File('functions/coach_talk_fixture.json').readAsStringSync())
            as Map<String, Object?>)['train3']!
        as Map<String, Object?>;

final DateTime _now = DateTime(2026, 12, 9, 18);

CoachState _fixtureState() => CoachState(
  foods: <Food>[
    for (final Object? f in _train3['foods']! as List<Object?>)
      Food.fromJson(f)!,
  ],
  album: <AlbumPhoto>[
    for (final Object? p in _train3['album']! as List<Object?>)
      AlbumPhoto.fromJson(p)!,
  ],
  nextPhoto: 3,
);

Map<String, LoggedMeal> _fixtureMeals() => <String, LoggedMeal>{
  for (final MapEntry<String, Object?> e
      in (_train3['meals']! as Map<String, Object?>).entries)
    e.key: LoggedMeal(
      MealEntry.fromJson(e.value)!,
      id: 'doc-${e.key}',
      createdAt: DateTime(2026, 12, 8, 8),
    ),
};

Applied _run(
  List<Map<String, Object?>> actions, {
  CoachState? state,
  Map<String, LoggedMeal>? meals,
}) {
  int id = 0;
  return applyActions(
    state: state ?? _fixtureState(),
    actions: <CoachAction>[
      for (final Map<String, Object?> a in actions) CoachAction.read(a),
    ],
    menu: coachMenu(Equipment.values.toSet()),
    now: _now,
    table: const <ScheduledSession>[],
    logs: const <SessionLog>[],
    newMessageId: () => 'message',
    meals: meals ?? _fixtureMeals(),
    newMealId: () => 'meal${id++}',
  );
}

Map<String, Object?> _json(Object? v) =>
    jsonDecode(jsonEncode(v)) as Map<String, Object?>;

void _expectFigures(Object? got, Object? want, String reason) {
  final Map<String, Object?> g = _json(got);
  final Map<String, Object?> w = (want as Map<String, Object?>?) ?? g;
  expect(g.keys.toSet(), w.keys.toSet(), reason: reason);
  for (final String k in w.keys) {
    expect(g[k], closeTo(w[k]! as num, 1e-6), reason: '$reason $k');
  }
}

Food _food(String name) => Food(
  name: name,
  unit: FoodUnit.g,
  per100: const Nutrients(<Nutrient, double>{Nutrient.kcal: 100}),
  source: FoodSource.label,
  at: _now,
);

MealEntry _meal(DateTime day, {String text = 'Skyr', String? time}) =>
    MealEntry(
      day: day,
      time: time,
      text: text,
      items: const <MealItem>[],
      at: day,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the fixture’s actions', () {
    for (final Object? raw in _train3['cases']! as List<Object?>) {
      final Map<String, Object?> c = raw! as Map<String, Object?>;
      test('${c['name']}', () {
        final Applied done = _run(
          (c['actions']! as List<Object?>).cast<Map<String, Object?>>(),
        );
        expect(<String?>[
          for (final ActionOutcome o in done.outcomes) o.reason,
        ], c['expect']);
        if (c['summary'] != null) {
          expect(done.outcomes.last.summary, c['summary']);
        }
        if (c['hint'] != null) expect(done.outcomes.last.summary, c['hint']);
        final List<Object?> meals =
            (c['meals'] as List<Object?>?) ?? const <Object?>[];
        expect(done.meals, hasLength(meals.length));
        for (final (int i, Object? m) in meals.indexed) {
          final MealEntry? entry = done.meals[i].entry;
          if (m == null) {
            expect(entry, isNull);
            continue;
          }
          final Map<String, Object?> want = m as Map<String, Object?>;
          expect(dayKey(entry!.day), want['day']);
          expect(entry.time, want['time']);
          final List<Object?> items = want['items']! as List<Object?>;
          expect(entry.items, hasLength(items.length));
          for (final (int k, Object? x) in items.indexed) {
            final Map<String, Object?> item = x! as Map<String, Object?>;
            final Map<String, Object?> got = _json(entry.items[k].toJson());
            _expectFigures(got['nutrients'], item['nutrients'], 'item $k');
            expect(
              got..remove('nutrients'),
              <String, Object?>{...item}..remove('nutrients'),
            );
          }
          final NutrientTotals totals = entry.totals;
          _expectFigures(totals.sum.toJson(), want['totals'], 'totals');
          _expectFigures(
            <String, double>{
              for (final MapEntry<Nutrient, double> e in totals.known.entries)
                if (e.value < 1) e.key.name: e.value,
            },
            want['known'] ?? const <String, Object?>{},
            'known',
          );
        }
        for (final Object? f
            in (c['foods'] as List<Object?>?) ?? const <Object?>[]) {
          final Map<String, Object?> want = f! as Map<String, Object?>;
          final Iterable<Food> named = done.state.foods.where(
            (Food x) =>
                x.name.toLowerCase() == (want['name']! as String).toLowerCase(),
          );
          expect(named.single.name, want['name']);
          _expectFigures(named.single.per100.toJson(), want['per100'], 'food');
          // A batch's sizes and what went into it.
          final Map<String, Object?> got = _json(named.single.toJson());
          for (final String k in const <String>['serving', 'pack', 'batch']) {
            if (want.containsKey(k)) expect(got[k], want[k], reason: k);
          }
        }
        if (c['album'] case final Map<String, Object?> want) {
          final AlbumPhoto p = done.state.album.singleWhere(
            (AlbumPhoto p) => p.id == want['id'],
          );
          expect(p.kind?.name, want['kind']);
          expect(p.note, want['note']);
        }
      });
    }
  });

  test('in a household a batch goes to its shelf, not the state, and a '
      'portion of it logs from there', () {
    final Applied done = applyActions(
      state: _fixtureState(),
      actions: <CoachAction>[
        CoachAction.read(<String, Object?>{
          'type': 'save_batch',
          'name': 'Soup, 9 Dec',
          'items': <Object?>[
            <String, Object?>{'food': 'Skyr', 'amount': 450, 'unit': 'g'},
          ],
          'madeG': 900,
        }),
        CoachAction.read(<String, Object?>{
          'type': 'log_meal',
          'day': '2026-12-09',
          'text': 'Soup',
          'items': <Object?>[
            <String, Object?>{
              'food': 'Soup, 9 Dec',
              'amount': 300,
              'unit': 'g',
            },
            <String, Object?>{'food': 'Chilli', 'amount': 1, 'unit': 'pack'},
          ],
        }),
      ],
      menu: coachMenu(Equipment.values.toSet()),
      now: _now,
      table: const <ScheduledSession>[],
      logs: const <SessionLog>[],
      newMessageId: () => 'message',
      meals: _fixtureMeals(),
      newMealId: () => 'meal',
      householdFoods: <Food>[
        batchFood(
          name: 'Chilli',
          items: const <MealItem>[
            MealItem(
              name: 'Beans',
              amount: 400,
              unit: AmountUnit.g,
              est: true,
              nutrients: Nutrients(<Nutrient, double>{
                Nutrient.kcal: 400,
                Nutrient.proteinG: 28,
              }),
            ),
          ],
          madeG: 800,
          servings: null,
          at: _now,
        ),
      ],
    );
    expect(
      <String?>[for (final ActionOutcome o in done.outcomes) o.reason],
      <String?>[null, null],
    );
    expect(done.batches.single.name, 'Soup, 9 Dec');
    expect(
      done.state.foods.map((Food f) => f.name),
      isNot(contains('Soup, 9 Dec')),
    );
    expect(done.meals.single.entry!.totals.sum.kcal, closeTo(93 + 400, 1e-6));
  });

  group('undo', () {
    const Map<String, Object?> log = <String, Object?>{
      'type': 'log_meal',
      'day': '2026-12-09',
      'text': 'Skyr',
      'items': <Object?>[
        <String, Object?>{'food': 'Flapjack', 'amount': 45, 'unit': 'g'},
      ],
    };

    test('a logged meal is deleted, while it is as the coach left it', () {
      final Applied done = _run(<Map<String, Object?>>[log]);
      // The food moved to the end of the list, which is nothing to undo.
      expect(done.state.foods.last.name, 'Flapjack');
      final UndoRecord u = UndoRecord.fromJson(
        _json(done.state.undos.single.toJson()),
      )!;
      expect(u.changes, isEmpty);
      expect(u.until, _now.add(const Duration(days: 7)));
      expect(done.outcomes.single.undo, u.id);
      expect(done.outcomes.single.day, DateTime(2026, 12, 9));

      final LoggedMeal stored = LoggedMeal(
        done.meals.single.entry!,
        id: done.meals.single.id,
        createdAt: _now,
      );
      final MealWrite back = mealUndone(u.meal!, stored);
      expect(back.id, stored.id);
      expect(back.entry, isNull);
      expect(undoAction(done.state, u.id, _now).$1.undos, isEmpty);

      Matcher refused(String why) => throwsA(
        isA<UndoRefused>().having((UndoRefused e) => e.reason, 'reason', why),
      );
      expect(
        () => mealUndone(
          u.meal!,
          LoggedMeal(
            stored.entry.withItem(0, stored.entry.items.single.withAmount(60)),
            id: stored.id,
            createdAt: _now,
          ),
        ),
        refused('changed'),
      );
      expect(() => mealUndone(u.meal!, null), refused('changed'));
      expect(
        () => undoAction(done.state, u.id, _now.add(const Duration(days: 8))),
        refused('gone'),
      );
    });

    test('a fixed meal goes back, a deleted one returns at its own time', () {
      final LoggedMeal was = _fixtureMeals()['e1']!;
      final Applied fixed = _run(<Map<String, Object?>>[
        <String, Object?>{'type': 'fix_meal', 'meal': 'e1', 'time': '09:00'},
      ]);
      final MealUndo u = MealUndo.fromJson(
        _json(fixed.state.undos.single.meal!.toJson()),
      )!;
      final MealWrite back = mealUndone(
        u,
        LoggedMeal(
          fixed.meals.single.entry!,
          id: was.id,
          createdAt: was.createdAt,
        ),
      );
      expect(back.entry!.toJson(), was.entry.toJson());
      expect(back.creates, isFalse);

      final Applied gone = _run(<Map<String, Object?>>[
        <String, Object?>{'type': 'fix_meal', 'meal': 'e1', 'remove': true},
      ]);
      final MealWrite again = mealUndone(gone.state.undos.single.meal!, null);
      expect(again.creates, isTrue);
      expect(again.createdAt, was.createdAt);
      expect(again.entry!.toJson(), was.entry.toJson());
    });

    test('a food saved over another gives the other back', () {
      final Applied done = _run(<Map<String, Object?>>[
        <String, Object?>{
          'type': 'save_food',
          'name': 'SKYR',
          'unit': 'g',
          'basis': 100,
          'nutrients': <String, Object?>{'kcal': 70},
          'source': 'estimate',
        },
      ]);
      expect(foodNamed(done.state.foods, 'Skyr')!.per100.kcal, 70);
      final CoachState back = undoAction(
        done.state,
        done.state.undos.single.id,
        _now,
      ).$1;
      expect(foodNamed(back.foods, 'Skyr')!.per100.kcal, 62);
      expect(back.foods, hasLength(3));
    });
  });

  group('what is kept', () {
    test('the least recently used food goes first', () {
      List<Food> foods = <Food>[];
      for (int i = 0; i < maxFoods; i++) {
        foods = withFood(foods, _food('Food $i'));
      }
      foods = withFood(usedFood(foods, 'food 0'), _food('New'));
      expect(foods, hasLength(maxFoods));
      expect(foodNamed(foods, 'Food 0'), isNotNull);
      expect(foodNamed(foods, 'Food 1'), isNull);
    });

    test('a photo keeps its id, and a deleted one’s is never given again', () {
      final CoachState s = _fixtureState()
          .withPhotos(<String>['photo-two', 'three'], _now)
          .withPhotos(<String>['three'], _now);
      expect(
        <String>[for (final AlbumPhoto p in s.album) p.id],
        <String>['f1', 'f2', 'f3'],
      );
      final CoachState next = s.withoutPhoto('three').withPhotos(<String>[
        'four',
      ], _now);
      expect(next.album.last.id, 'f4');
      // Nor can an undo bring back a deleted photo, or its note.
      final CoachState noted = _run(<Map<String, Object?>>[
        <String, Object?>{
          'type': 'note_photo',
          'photo': 'f2',
          'kind': 'body',
          'note': 'Front',
        },
      ]).state;
      expect(noted.undos, hasLength(1));
      expect(
        jsonEncode(noted.withoutPhoto('photo-two').toJson()),
        isNot(contains('Front')),
      );
    });

    test('foods, album and undos at their bounds leave the state room', () {
      final Nutrients all = Nutrients(<Nutrient, double>{
        for (final Nutrient n in Nutrient.values) n: 12.345,
      });
      List<Food> foods = <Food>[];
      for (int i = 0; i < maxFoods; i++) {
        foods = withFood(
          foods,
          Food(
            name: '𝄞' * 28 + '$i',
            unit: FoodUnit.g,
            per100: all,
            source: FoodSource.label,
            at: _now,
          ),
        );
      }
      final LoggedMeal big = LoggedMeal(
        MealEntry(
          day: DateTime(2026, 12, 8),
          text: '𝄞' * 150,
          at: _now,
          items: <MealItem>[
            for (int i = 0; i < maxMealItems; i++)
              MealItem(
                name: '𝄞' * 30,
                amount: 1234.5,
                unit: AmountUnit.serving,
                est: true,
                nutrients: all,
              ),
          ],
        ),
        id: 'big',
        createdAt: _now,
      );
      expect(big.entry.fits, isTrue);
      CoachState s = CoachState(
        foods: foods,
        album: fittingAlbum(<AlbumPhoto>[
          for (int i = 1; i <= maxAlbum; i++)
            AlbumPhoto(
              id: 'f$i',
              doc: 'd' * 20,
              at: _now,
              kind: PhotoKind.body,
              note: '𝄞' * 60,
            ),
        ]),
      );
      for (int i = 0; i < maxUndos; i++) {
        s = _run(
          <Map<String, Object?>>[
            <String, Object?>{'type': 'fix_meal', 'meal': 'e1', 'remove': true},
          ],
          state: s,
          meals: <String, LoggedMeal>{'e1': big},
        ).state;
      }
      expect(s.undos, isNotEmpty);
      expect(encodeState(s).length, lessThanOrEqualTo(undoStateBytes));
    });

    test('state and message read back; a newer state is never written', () {
      final CoachState s = _fixtureState();
      expect(CoachState.fromJson(_json(s.toJson())).toJson(), s.toJson());
      expect(_json(s.toJson())['v'], coachStateVersion);
      expect(
        CoachState.fromJson(<String, Object?>{
          ..._json(s.toJson()),
          'v': coachStateVersion + 1,
        }).writable,
        isFalse,
      );
      final CoachMessage photosAlone = CoachMessage(
        role: MessageRole.person,
        at: _now,
        photos: const <String>['one', 'two'],
      );
      expect(
        CoachMessage.fromJson(_json(photosAlone.toJson()))!.photos,
        photosAlone.photos,
      );
      expect(
        CoachMessage.fromJson(<String, Object?>{
          'role': 'person',
          'at': _now.millisecondsSinceEpoch,
        }),
        isNull,
      );
      final CoachMessage long = fitMessage(
        CoachMessage(
          role: MessageRole.person,
          at: _now,
          text: '𝄞' * 2000,
          photos: const <String>['one'],
        ),
      );
      expect(long.photos, <String>['one']);
      expect(long.text!.length, lessThan(4000));
    });

    test('meals and photos open through the one opener', () async {
      final _Key key = _Key();
      final SealedOpener opener = SealedOpener(key.sealer);
      final MealEntry entry = _fixtureMeals()['e1']!.entry;
      final Map<String, Object?>? meal = await opener
          .open(mealsCollection, 'm1', <String, dynamic>{
            sealedField: Blob(
              await key.file(
                utf8.encode(jsonEncode(entry.toJson())),
                sealContext(mealsCollection, 'm1'),
              ),
            ),
          });
      expect(MealEntry.fromJson(meal)!.toJson(), entry.toJson());
      final Map<String, Object?>? photo = await opener.open(
        coachPhotosCollection,
        'p1',
        <String, dynamic>{
          sealedField: Blob(
            await key.file(_jpeg(1), sealContext(coachPhotosCollection, 'p1')),
          ),
        },
      );
      expect((photo![openedPhotoField]! as Blob).bytes, _jpeg(1));
    });
  });

  test('handles run oldest first, over a week, and count no older build’s '
      'meals', () {
    final DateTime today = startOfDay(_now);
    LoggedMeal m(String id, int back, {String? time}) => LoggedMeal(
      _meal(addDays(today, -back), time: time),
      id: id,
      createdAt: today,
    );
    final List<LoggedMeal> log = <LoggedMeal>[
      m('noon', 0, time: '12:00'),
      m('morning', 0, time: '08:00'),
      m('edge', 6),
      m('old', 7),
      LoggedMeal(_meal(today), createdAt: today),
    ];
    expect(
      <(String, String?)>[
        for (final (String h, LoggedMeal x) in requestMeals(log, _now))
          (h, x.id),
      ],
      <(String, String)>[('e1', 'edge'), ('e2', 'morning'), ('e3', 'noon')],
    );
  });

  test('the reference intakes are evidence.md’s table', () {
    final String md = File('docs/fitness/evidence.md').readAsStringSync();
    final String section = md.substring(
      md.indexOf('### 6.4 '),
      md.indexOf('\n## 7. '),
    );
    final Map<String, List<String>> rows = <String, List<String>>{
      for (final String line in section.split('\n'))
        if (line.startsWith('| ') && line.contains(', '))
          line.split('|')[1].split(',').first.trim(): <String>[
            for (final String cell in line.split('|').skip(2)) cell.trim(),
          ],
    };
    // "16.5; from 65, 15.5": the figure at an age.
    double at(String cell, int age) {
      final List<String> parts = cell.split('; from ');
      double v = double.parse(parts.first);
      for (final String p in parts.skip(1)) {
        final List<String> x = p.split(', ');
        if (age >= int.parse(x.first)) v = double.parse(x.last);
      }
      return v;
    }

    int checked = 0;
    for (final Nutrient n in Nutrient.values) {
      if (n.group != NutrientGroup.vitamin &&
          n.group != NutrientGroup.mineral) {
        continue;
      }
      if (n == Nutrient.cholineMg) {
        expect(referenceIntake(n, age: 40), isNull);
        continue;
      }
      final List<String> row = rows[n.label]!;
      final List<String> young = row[2].split(' / ');
      for (final int age in <int>[19, 50, 51, 64, 65, 74, 75]) {
        for (final (int i, ReferenceSex sex) in ReferenceSex.values.indexed) {
          final ReferenceIntake r = referenceIntake(n, age: age, sex: sex)!;
          expect(r.amount, at(row[i], age), reason: '${n.name} $age $sex');
          expect(r.source.name.toUpperCase(), row[3]);
        }
      }
      for (final (int i, ReferenceSex sex) in ReferenceSex.values.indexed) {
        expect(
          referenceIntake(n, age: 16, sex: sex)!.amount,
          double.parse(young[young.length == 1 ? 0 : i]),
          reason: '${n.name} 16 $sex',
        );
      }
      checked++;
    }
    expect(checked, 24);
    expect(referenceIntake(Nutrient.ironMg, age: 30)!.amount, 14.8);
    expect(referenceIntake(Nutrient.saltG, age: 30)!.limit, isTrue);
  });

  group('a turn', () {
    const Map<String, Object?> reply = <String, Object?>{
      'message': 'Seen.',
      'actions': <Object?>[],
    };

    test(
      'stores the photos, then the message naming them, then asks',
      () async {
        final _Rig rig = _Rig(<Object?>[
          <String, Object?>{'reason': 'ok', 'cost': 0.02, 'reply': reply},
        ]);
        final TalkResult r = await rig.turn(
          TurnAsk(
            triggers: const <CoachTrigger>[CoachTrigger.message],
            photos: <SentPhoto>[
              SentPhoto('a', _jpeg(1)),
              SentPhoto('b', _jpeg(2)),
            ],
          ),
        );
        expect(r.ok, isTrue);
        expect(rig.did, <String>['photo a', 'photo b', 'message', 'message']);
        expect(rig.store.messages.first.text, isNull);
        expect(rig.store.messages.first.photos, <String>['a', 'b']);
        final Map<String, Object?> sent = _json(rig.sent.single);
        expect(sent.containsKey('text'), isFalse);
        expect(sent.containsKey('again'), isFalse);
        expect(sent['photos'], <Object?>[
          <String, Object?>{
            'id': 'f1',
            'day': '2026-12-09',
            'data': base64Encode(_jpeg(1)),
          },
          <String, Object?>{
            'id': 'f2',
            'day': '2026-12-09',
            'data': base64Encode(_jpeg(2)),
          },
        ]);
        expect(
          ((sent['chat']! as List<Object?>).last!
              as Map<String, Object?>)['text'],
          '[Photos: f1, f2]',
        );
      },
    );

    test(
      'Try again writes nothing twice and leaves out a deleted one',
      () async {
        final _Rig rig = _Rig(<Object?>[
          <String, Object?>{'reason': 'error'},
          <String, Object?>{'reason': 'ok', 'reply': reply},
        ]);
        final TurnAsk ask = TurnAsk(
          triggers: const <CoachTrigger>[CoachTrigger.message],
          text: 'What is this?',
          photos: <SentPhoto>[
            SentPhoto('a', _jpeg(1)),
            SentPhoto('b', _jpeg(2)),
          ],
        );
        expect((await rig.turn(ask)).ok, isFalse);
        rig.photos.remove('a');
        // Not deleted, and its bytes are still in hand.
        rig.unreadable.add('b');
        rig.store.state = rig.store.state.withoutPhoto('a');
        expect((await rig.turn(ask, retryOf: CoachTrigger.message)).ok, isTrue);
        expect(rig.did, <String>['photo a', 'photo b', 'message', 'message']);
        expect(
          <Object?>[
            for (final Object? p in rig.sent.last['photos']! as List<Object?>)
              (p! as Map<String, Object?>)['id'],
          ],
          <String>['f2'],
        );
        expect(rig.store.state.album, hasLength(1));
      },
    );

    test('asked to see old photos, it sends them once more and adds up the '
        'cost', () async {
      final _Rig rig = _Rig(<Object?>[
        <String, Object?>{
          'reason': 'photos',
          'want': <Object?>['f1', 'f2', 'f9'],
          'cost': 0.01,
        },
        <String, Object?>{'reason': 'ok', 'cost': 0.02, 'reply': reply},
      ]);
      rig.store.state = const CoachState().withPhotos(<String>[
        'old',
        'lost',
      ], _now);
      rig.photos['old'] = _jpeg(3);
      final TalkResult r = await rig.turn(
        const TurnAsk(
          triggers: <CoachTrigger>[CoachTrigger.message],
          text: 'Compare with last month.',
        ),
      );
      expect(r.ok, isTrue);
      expect(rig.sent, hasLength(2));
      expect(rig.sent.first.containsKey('photos'), isFalse);
      expect(rig.sent.last['again'], isTrue);
      expect(_json(rig.sent.last)['photos'], <Object?>[
        <String, Object?>{
          'id': 'f1',
          'day': '2026-12-09',
          'data': base64Encode(_jpeg(3)),
        },
      ]);
      expect(rig.store.messages.last.cost, closeTo(0.03, 1e-9));
    });

    test('a second request for photos is a failure', () async {
      final _Rig rig = _Rig(<Object?>[
        <String, Object?>{
          'reason': 'photos',
          'want': <Object?>['f1'],
        },
        <String, Object?>{
          'reason': 'photos',
          'want': <Object?>['f1'],
        },
      ]);
      final TalkResult r = await rig.turn(
        const TurnAsk(
          triggers: <CoachTrigger>[CoachTrigger.message],
          text: 'Hm.',
        ),
      );
      expect(r.failure, TalkFailure.other);
      expect(rig.sent, hasLength(2));
    });

    test('a fix changes the meal as it is now, and its undo puts it back, '
        'once', () async {
      final _Rig rig = _Rig(<Object?>[
        <String, Object?>{
          'reason': 'ok',
          'reply': <String, Object?>{
            'message': 'Moved.',
            'actions': <Object?>[
              <String, Object?>{
                'type': 'fix_meal',
                'meal': 'e1',
                'time': '10:00',
              },
            ],
          },
        },
      ]);
      final MealEntry shown = _meal(DateTime(2026, 12, 9), time: '08:00');
      rig.followed = <LoggedMeal>[
        LoggedMeal(shown, id: 'doc', createdAt: _now),
      ];
      // The person changed its words after the request was built.
      final MealEntry edited = shown.copyWith(text: 'Skyr, honey');
      rig.meals['doc'] = LoggedMeal(edited, id: 'doc', createdAt: _now);
      final TalkResult r = await rig.turn(
        const TurnAsk(
          triggers: <CoachTrigger>[CoachTrigger.message],
          text: 'That was at ten.',
        ),
      );
      expect(r.outcomes.single.applied, isTrue);
      expect(rig.meals['doc']!.entry.text, 'Skyr, honey');
      expect(rig.meals['doc']!.entry.time, '10:00');

      final String undo = r.outcomes.single.undo!;
      expect(await rig.undo(undo), isNull);
      expect(rig.meals['doc']!.entry.toJson(), edited.toJson());
      expect(rig.store.state.undos, isEmpty);
      expect(await rig.undo(undo), 'gone');
    });

    test('an undo refuses a meal the person has changed since', () async {
      final _Rig rig = _Rig(<Object?>[
        <String, Object?>{
          'reason': 'ok',
          'reply': <String, Object?>{
            'message': 'Logged.',
            'actions': <Object?>[
              <String, Object?>{
                'type': 'log_meal',
                'day': '2026-12-09',
                'text': 'Toast',
                'kcal': 200,
              },
            ],
          },
        },
      ]);
      final TalkResult r = await rig.turn(
        const TurnAsk(
          triggers: <CoachTrigger>[CoachTrigger.message],
          text: 'Toast.',
        ),
      );
      expect(rig.store.state.meals, isEmpty);
      final LoggedMeal logged = rig.meals.values.single;
      rig.meals[logged.id!] = LoggedMeal(
        logged.entry.copyWith(time: '07:00'),
        id: logged.id,
        createdAt: logged.createdAt,
      );
      expect(await rig.undo(r.outcomes.single.undo!), 'changed');
      expect(rig.meals, hasLength(1));
      expect(rig.store.state.undos, hasLength(1));
    });

    test('a meal the coach logs and the server refuses is in the banner, by '
        'its day and never its food', () async {
      final _Rig rig = _Rig(<Object?>[
        <String, Object?>{
          'reason': 'ok',
          'reply': <String, Object?>{
            'message': 'Logged.',
            'actions': <Object?>[
              <String, Object?>{
                'type': 'log_meal',
                'day': '2026-12-09',
                'time': '07:30',
                'text': 'Toast',
                'kcal': 200,
              },
            ],
          },
        },
      ])..mealServer = _refuse;
      final TalkResult r = await rig.turn(
        const TurnAsk(
          triggers: <CoachTrigger>[CoachTrigger.message],
          text: 'Toast.',
        ),
      );
      expect(r.outcomes.single.meal, 'logged');
      expect(r.outcomes.single.est, isTrue);
      await pumpEventQueue();
      expect(
        rig.container.read(rejectedWritesProvider).single.what,
        'Not saved: a meal on Dec 9, 07:30',
      );
    });

    test('an edit held offline and then refused is in the banner; the one '
        'asked just now only answers', () async {
      final _Rig rig = _Rig(const <Object?>[]);
      await rig.container.read(userProvider.future);
      final IntakeStore store = rig.container.read(intakeStoreProvider);
      CoachState same(CoachState s) => s;
      rig.store.fail = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'unavailable',
      );
      expect(
        await store.update(same, what: 'Not saved: Skyr'),
        IntakeSave.offline,
      );
      expect(rig.container.read(rejectedWritesProvider), isEmpty);
      rig.store.fail = const CoachStateRefused('state_full');
      final List<IntakeSave> both = await Future.wait(<Future<IntakeSave>>[
        store.update(same, what: 'Not saved: Oats'),
        store.update(same, what: 'Not saved: Milk'),
      ]);
      expect(both, everyElement(IntakeSave.failed));
      final RejectedWrite shown = rig.container
          .read(rejectedWritesProvider)
          .single;
      expect(shown.what, 'Not saved: Skyr');
      expect(shown.reason, isNot(contains('server')));
    });
  });

  test('a meal’s outcome keeps which meal it was, inside the message’s '
      'limit', () {
    final ActionOutcome o = ActionOutcome(
      type: 'log_meal',
      applied: true,
      summary: 'x' * 160,
      day: DateTime(2026, 12, 9),
      meal: 'A' * 20,
      est: true,
    );
    final ActionOutcome back = ActionOutcome.fromJson(o.toJson())!;
    expect((back.meal, back.est), (o.meal, true));
    CoachMessage fitted(int outcomes) => fitMessage(
      CoachMessage(
        role: MessageRole.coach,
        at: _now,
        text: 'w' * 1500,
        outcomes: List<ActionOutcome>.filled(outcomes, o),
      ),
    );
    final CoachMessage some = fitted(12);
    expect(some.outcomes.first.summary, isNull);
    expect(some.outcomes.first.meal, o.meal);
    for (final int n in <int>[1, 12, 24]) {
      final CoachMessage m = fitted(n);
      expect(
        utf8.encode(jsonEncode(m.toJson())).length,
        lessThanOrEqualTo(maxMessageBytes),
      );
      expect(m.text, hasLength(1500));
    }
  });

  test('a long meal names the items that fit and counts the rest', () {
    final Applied done = _run(<Map<String, Object?>>[
      <String, Object?>{
        'type': 'log_meal',
        'day': '2026-12-09',
        'text': 'A buffet',
        'items': <Object?>[
          for (int i = 0; i < 8; i++)
            <String, Object?>{
              'name': 'Dish number $i from the long table',
              'amount': 1,
              'unit': 'serving',
              'nutrients': <String, Object?>{'kcal': 100},
            },
        ],
      },
    ]);
    final String said = done.outcomes.single.summary!;
    expect(said.length, lessThanOrEqualTo(160));
    expect(said, startsWith('Logged Dish number 0 from the long table, Dish'));
    expect(said, endsWith(' and 5 more: about 800 kcal'));
  });
}

// Late enough to be listened for, as a server's answer is.
Future<void> _refuse() async {
  await Future<void>.delayed(Duration.zero);
  throw FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied');
}

Uint8List _jpeg(int n) => Uint8List.fromList(<int>[0xFF, 0xD8, 0xFF, n]);

/// The app's envelopes under one key, both shapes.
class _Key {
  final FakeFileSealer files = FakeFileSealer();

  FieldSealer get sealer => _Both(files);

  Future<Uint8List> file(List<int> bytes, String context) =>
      files.sealFile(bytes, context: context);
}

class _Both extends FakeSealer implements FileSealer {
  _Both(this._files);

  final FakeFileSealer _files;

  @override
  Future<Uint8List> sealFile(List<int> bytes, {required String context}) =>
      _files.sealFile(bytes, context: context);

  @override
  Future<Uint8List> openFile(List<int> envelope, {required String context}) =>
      _files.openFile(envelope, context: context);
}

/// The coach's turns over fakes: [answers] in order, every store in memory.
class _Rig {
  _Rig(this.answers) {
    store = _Store(did);
    container = ProviderContainer(
      overrides: <Override>[
        userProvider.overrideWith(
          (Ref ref) => Stream<User?>.value(FakeUser('someone')),
        ),
        memoryJournal(),
        coachStoreProvider.overrideWithValue(store),
        coachStateProvider.overrideWith(
          (Ref ref) => AsyncData<CoachState?>(store.state),
        ),
        coachMessagesProvider.overrideWith(
          (Ref ref) => const AsyncData<List<StoredMessage>>(<StoredMessage>[]),
        ),
        trainingProfileProvider.overrideWithValue(
          AsyncData<TrainingProfile?>(
            TrainingProfile(
              weekSetAt: DateTime(2026, 11, 30),
              startedOn: DateTime(2026, 11, 30),
              birthYear: 1990,
              startWeek: 1,
            ),
          ),
        ),
        sessionLogsProvider.overrideWithValue(
          const AsyncData<List<SessionLog>>(<SessionLog>[]),
        ),
        everySessionLogProvider.overrideWithValue(
          const AsyncData<List<SessionLog>>(<SessionLog>[]),
        ),
        readinessProvider.overrideWithValue(const Readiness.unknown()),
        workoutDistanceSourceProvider.overrideWithValue(_NoDistance()),
        photoStoreProvider.overrideWithValue(_Photos(this)),
        mealStoreProvider.overrideWithValue(_Meals(this)),
        mealsProvider.overrideWith(
          (Ref ref) => AsyncData<List<LoggedMeal>>(followed),
        ),
        coachCallProvider.overrideWithValue((
          Map<String, Object?> data,
          Duration _,
        ) async {
          sent.add(data);
          return answers[sent.length - 1];
        }),
      ],
    );
    addTearDown(container.dispose);
    container.listen(userProvider, (_, _) {});
  }

  final List<Object?> answers;
  final List<String> did = <String>[];
  final List<Map<String, Object?>> sent = <Map<String, Object?>>[];
  final Map<String, Uint8List> photos = <String, Uint8List>{};
  final Set<String> unreadable = <String>{};
  final Map<String, LoggedMeal> meals = <String, LoggedMeal>{};
  List<LoggedMeal> followed = const <LoggedMeal>[];
  Future<void> Function() mealServer = () async {};
  late final _Store store;
  late final ProviderContainer container;

  Future<TalkResult> turn(TurnAsk ask, {CoachTrigger? retryOf}) async {
    await container.read(userProvider.future);
    container.invalidate(coachStateProvider);
    return withClock(
      Clock.fixed(_now),
      () => container.read(coachTalkProvider).turn(ask, retryOf: retryOf),
    );
  }

  Future<String?> undo(String id) => withClock(
    Clock.fixed(_now),
    () => container.read(coachTalkProvider).undo(id),
  );
}

class _NoDistance implements WorkoutDistanceSource {
  @override
  Future<double?> workoutKm(DateTime since) async => null;
}

class _Photos implements PhotoStore {
  _Photos(this.rig);
  final _Rig rig;

  @override
  String newId() => 'new';

  @override
  Future<void> add(String uid, String id, Uint8List jpeg) async {
    rig.did.add('photo $id');
    rig.photos[id] = jpeg;
  }

  @override
  Future<Uint8List?> read(String id) async => rig.unreadable.contains(id)
      ? throw const UnreadablePhoto()
      : rig.photos[id];

  @override
  Future<void> delete(String id) async => rig.photos.remove(id);
}

class _Meals implements MealStore {
  _Meals(this.rig);
  final _Rig rig;

  @override
  Stream<List<LoggedMeal>> watch(String uid, DateTime since) =>
      Stream<List<LoggedMeal>>.value(rig.followed);

  @override
  Future<LoggedMeal?> read(String id) async => rig.meals[id];

  @override
  String newId() => 'logged';

  @override
  Future<SentWrite> write(String uid, MealWrite change) async {
    if (change.entry case final MealEntry entry) {
      rig.meals[change.id] = LoggedMeal(
        entry,
        id: change.id,
        createdAt: change.createdAt,
      );
    } else {
      rig.meals.remove(change.id);
    }
    return SentWrite(
      rig.mealServer(),
      collection: 'meals',
      id: change.id,
      op: change.entry == null
          ? WriteOp.delete
          : change.creates
          ? WriteOp.create
          : WriteOp.update,
    );
  }
}

class _Store implements CoachStore {
  _Store(this.did);

  final List<String> did;
  CoachState state = const CoachState();
  Object? fail;
  final List<CoachMessage> messages = <CoachMessage>[];

  @override
  Stream<CoachState?> watchState(String uid) =>
      Stream<CoachState?>.value(state);

  @override
  Future<CoachState> update(
    String uid,
    CoachState Function(CoachState current) change,
  ) async {
    if (fail case final Object e) throw e;
    return state = change(state).copyWith(rev: state.rev + 1);
  }

  @override
  Stream<List<StoredMessage>> watchMessages(String uid, {int limit = 50}) =>
      Stream<List<StoredMessage>>.value(const <StoredMessage>[]);

  @override
  Future<CoachMessage?> readMessage(String id) async => null;

  @override
  String newMessageId() => 'm${messages.length}';

  @override
  Future<String> addMessage(
    String uid,
    CoachMessage message, {
    String? id,
  }) async {
    did.add('message');
    messages.add(message);
    return id ?? newMessageId();
  }

  @override
  Future<void> forget(String uid) async {}
}
