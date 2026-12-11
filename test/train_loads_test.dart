// The loads a kit can be set to, and what a person says after a session
// (docs/fitness/coach-contract.md, "Loads" and "After a session").

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/loads.dart';

Object? _wire(Object? json) => jsonDecode(jsonEncode(json));

void main() {
  group('rackLoads', () {
    const PlateRack pair = PlateRack(
      handleKg: 2,
      handles: 2,
      plates: <Plates>[(kg: 1.25, count: 4), (kg: 2.5, count: 4)],
    );

    test('one handle may use every pair of plates, one each end', () {
      expect(rackLoads(pair), <double>[2, 4.5, 7, 9.5, 12, 14.5, 17]);
    });

    test('two at the same load share the plates, so each takes half', () {
      expect(rackLoads(pair, together: 2), <double>[2, 4.5, 7, 9.5]);
    });

    test('a plate without its partner stays off', () {
      const PlateRack odd = PlateRack(
        handleKg: 1.5,
        handles: 2,
        plates: <Plates>[(kg: 5, count: 3), (kg: 1, count: 1)],
      );
      expect(rackLoads(odd), <double>[1.5, 11.5]);
      // Two handles need four of a plate between them.
      expect(rackLoads(odd, together: 2), <double>[1.5]);
    });

    test('two together needs two of the implement', () {
      const PlateRack one = PlateRack(
        handleKg: 2,
        plates: <Plates>[(kg: 2.5, count: 8)],
      );
      expect(rackLoads(one), <double>[2, 7, 12, 17, 22]);
      expect(rackLoads(one, together: 2), isEmpty);
      expect(
        rackLoads(const ListRack(weights: <double>[8, 12]), together: 2),
        isEmpty,
      );
      expect(rackLoads(pair, together: 3), isEmpty);
    });

    test('a list is its weights, ascending and unique', () {
      const ListRack bells = ListRack(
        count: 2,
        weights: <double>[10, 5, 5, 7.5],
      );
      expect(rackLoads(bells), <double>[5, 7.5, 10]);
      expect(rackLoads(bells, together: 2), <double>[5, 7.5, 10]);
    });

    test('nothing heavier than the rack’s limit, and never a load of 0', () {
      const PlateRack heavy = PlateRack(
        handleKg: 0,
        plates: <Plates>[(kg: 25, count: 40)],
      );
      final List<double> loads = rackLoads(heavy);
      expect(loads.first, 50);
      expect(loads.last, maxRackKg);
    });
  });

  group('a rack’s stored form', () {
    test('round-trips both kinds', () {
      const KitLoads kit = KitLoads(
        db: PlateRack(
          handleKg: 2.27,
          handles: 2,
          plates: <Plates>[(kg: 1.13, count: 8), (kg: 2.27, count: 4)],
        ),
        kb: ListRack(weights: <double>[8, 12, 16]),
      );
      expect(_wire(kit.toJson()), <String, Object?>{
        'db': <String, Object?>{
          't': 'plates',
          'h': 2.27,
          'n': 2,
          'p': <Object?>[
            <Object?>[1.13, 8],
            <Object?>[2.27, 4],
          ],
        },
        'kb': <String, Object?>{
          't': 'list',
          'n': 1,
          'w': <Object?>[8.0, 12.0, 16.0],
        },
      });
      expect(
        _wire(KitLoads.fromJson(_wire(kit.toJson())).toJson()),
        _wire(kit.toJson()),
      );
    });

    test('a rack that will not read whole is absent, never half read', () {
      for (final Object? bad in <Object?>[
        null,
        'plates',
        <String, Object?>{'t': 'plates', 'h': 2, 'n': 3, 'p': <Object?>[]},
        <String, Object?>{'t': 'plates', 'h': -1, 'n': 1, 'p': <Object?>[]},
        <String, Object?>{
          't': 'plates',
          'h': 2,
          'n': 1,
          'p': <Object?>[
            <Object?>[2.5, 4],
            <Object?>[2.5, 41],
          ],
        },
        <String, Object?>{
          't': 'plates',
          'h': 2,
          'n': 1,
          'p': <Object?>[
            for (int i = 1; i <= 13; i++) <Object?>[i, 2],
          ],
        },
        <String, Object?>{
          't': 'list',
          'n': 1,
          'w': <Object?>[8, '12'],
        },
        <String, Object?>{
          't': 'list',
          'n': 1,
          'w': <Object?>[for (int i = 1; i <= 41; i++) i],
        },
        <String, Object?>{
          't': 'stack',
          'n': 1,
          'w': <Object?>[8],
        },
      ]) {
        expect(Rack.fromJson(bad), isNull, reason: '$bad');
      }
      final ListRack keptList =
          Rack.fromJson(<String, Object?>{
                't': 'list',
                'n': 2,
                'w': <Object?>[3, 4.5, 6],
                'r': <Object?>[6, 3, 1.5],
              })!
              as ListRack;
      expect(keptList.range, isNull);
      expect(rackLoads(keptList), <double>[3, 4.5, 6]);
      final KitLoads half = KitLoads.fromJson(<String, Object?>{
        'db': 7,
        'kb': <String, Object?>{
          't': 'list',
          'n': 2,
          'w': <Object?>[8],
        },
        'bar': <String, Object?>{},
      });
      expect(half.db, isNull);
      expect(rackLoads(half.kb!, together: 2), <double>[8]);
    });
  });

  group('the loads of an exercise', () {
    const KitLoads kit = KitLoads(
      db: PlateRack(
        handleKg: 2,
        handles: 2,
        plates: <Plates>[(kg: 1.25, count: 4), (kg: 2.5, count: 4)],
      ),
    );

    test('by how it is held; a bar, a machine or no rack steps freely', () {
      expect(loadsFor(LoadKind.db, kit), hasLength(7));
      expect(loadsFor(LoadKind.db2, kit), <double>[2, 4.5, 7, 9.5]);
      expect(loadsFor(LoadKind.kb, kit), isEmpty);
      expect(loadsFor(LoadKind.bar, kit), isEmpty);
      expect(loadsFor(LoadKind.machine, kit), isEmpty);
      expect(loadsFor(null, kit), isEmpty);
      expect(loadsFor(LoadKind.db, null), isEmpty);
    });

    test('the coach is told each list the kit makes, and no other', () {
      final CoachLoads told = coachLoads(kit)!;
      expect(_wire(told.toJson()), <String, Object?>{
        'db': <Object?>[2, 4.5, 7, 9.5, 12, 14.5, 17],
        'db2': <Object?>[2, 4.5, 7, 9.5],
      });
      expect(told.allows(LoadKind.db, 9.5), isTrue);
      expect(told.allows(LoadKind.db2, 12), isFalse);
      // Never set up: any load.
      expect(told.allows(LoadKind.kb, 13), isTrue);
      expect(told.allows(LoadKind.bar, 61.25), isTrue);
      expect(coachLoads(null), isNull);
      expect(coachLoads(const KitLoads()), isNull);
      // One dumbbell cannot make a pair: the list is sent empty, so no
      // load is allowed, where an absent list would allow any.
      final CoachLoads single = coachLoads(
        const KitLoads(db: ListRack(weights: <double>[10])),
      )!;
      expect(single[LoadKind.db2], isEmpty);
      expect(single.allows(LoadKind.db2, 10), isFalse);
    });

    test('a long list is thinned to 40 within 0.5 to 200 kg, ends kept', () {
      final List<double> sent = coachLoads(
        const KitLoads(
          db: PlateRack(
            handleKg: 0.25,
            plates: <Plates>[
              (kg: 0.5, count: 40),
              (kg: 1.25, count: 40),
              (kg: 5, count: 40),
            ],
          ),
        ),
      )![LoadKind.db]!;
      expect(sent, hasLength(maxCoachLoads));
      expect(sent.first, 1.25);
      expect(sent.last, lessThanOrEqualTo(maxCoachLoadKg));
      expect(sent.last, greaterThan(190));
      for (int i = 1; i < sent.length; i++) {
        expect(sent[i], greaterThan(sent[i - 1]));
      }
    });

    test('the nearest loads, and the next one up or down', () {
      const List<double> loads = <double>[2, 4.5, 7, 9.5];
      expect(nearestLoads(loads, 8), <double>[7, 9.5]);
      expect(nearestLoads(loads, 1), <double>[2, 4.5]);
      expect(nearestLoads(const <double>[5], 20), <double>[5]);
      expect(nearestLoad(loads, 5.75), 4.5);
      expect(nextLoad(loads, 4.5, up: true), 7);
      expect(nextLoad(loads, 5, up: false), 4.5);
      expect(nextLoad(loads, 9.5, up: true), isNull);
      expect(nextLoad(loads, 2, up: false), isNull);
      expect(startingLoad(loads, stepKg: 7, lastKg: 4.5), 7);
      expect(startingLoad(loads, stepKg: 8.4, lastKg: 4.5), 9.5);
      expect(startingLoad(const <double>[], stepKg: 8.4), 8.4);
      expect(startingLoad(loads, lastKg: 10), 9.5);
      expect(startingLoad(const <double>[], lastKg: 10), 10);
      expect(startingLoad(loads), isNull);
    });
  });

  group('SessionFeedback', () {
    const SessionFeedback said = SessionFeedback(
      enjoy: 4,
      load: LoadFeel.hard,
      steps: <StepFeedback>[
        (step: 2, feel: StepFeel.pain),
        (step: 5, feel: StepFeel.easy),
      ],
      pain: <PainArea>[PainArea.lowerBack, PainArea.knee],
      blockers: <Blocker>[Blocker.sleep],
      next: NextWish.less,
    );

    test('is stored under short keys and reads back', () {
      final Object? stored = _wire(said.toStored());
      expect(stored, <String, Object?>{
        'e': 4,
        'l': 'hard',
        's': <Object?>[
          <Object?>[2, 'pain'],
          <Object?>[5, 'easy'],
        ],
        'p': <Object?>['lowerBack', 'knee'],
        'b': <Object?>['sleep'],
        'n': 'less',
      });
      expect(
        _wire(SessionFeedback.fromStored(stored)!.toRequest()),
        _wire(said.toRequest()),
      );
    });

    test('goes to the coach under the contract’s keys', () {
      expect(_wire(said.toRequest()), <String, Object?>{
        'enjoy': 4,
        'load': 'hard',
        'steps': <Object?>[
          <String, Object?>{'step': 2, 'feel': 'pain'},
          <String, Object?>{'step': 5, 'feel': 'easy'},
        ],
        'pain': <Object?>['lowerBack', 'knee'],
        'blockers': <Object?>['sleep'],
        'next': 'less',
      });
    });

    test('a part that will not read is absent; nothing read is no '
        'feedback', () {
      final SessionFeedback some = SessionFeedback.fromStored(<String, Object?>{
        'e': 9,
        'l': 'brutal',
        's': <Object?>[
          <Object?>[2, 'hard'],
          <Object?>[40, 'hard'],
          'x',
        ],
        'p': <Object?>['knee', 'toe'],
        'n': 3,
        'later': true,
      })!;
      expect(_wire(some.toRequest()), <String, Object?>{
        'steps': <Object?>[
          <String, Object?>{'step': 2, 'feel': 'hard'},
        ],
        'pain': <Object?>['knee'],
      });
      expect(SessionFeedback.fromStored(null), isNull);
      expect(SessionFeedback.fromStored(<String, Object?>{'e': 0}), isNull);
    });
  });
}
