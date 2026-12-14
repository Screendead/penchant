import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/kitchen/plan_check.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';

final CoachMenu menu = CoachMenu(const <MenuItem>[
  MenuItem(
    id: 'goblet-squat-db',
    name: 'Goblet squat',
    variantClass: VariantClass.strength,
    needs: <Equipment>{Equipment.dumbbells},
    load: LoadKind.db,
  ),
  MenuItem(
    id: 'split-squat',
    name: 'Split squat',
    variantClass: VariantClass.strength,
    perSide: true,
  ),
  MenuItem(id: 'walk', name: 'Walking', variantClass: VariantClass.cardio),
  MenuItem(
    id: 'breathe',
    name: 'Breathing',
    variantClass: VariantClass.mobility,
  ),
]);

// A Tuesday.
final DateTime now = DateTime(2026, 12, 8, 18);

Map<String, Object?> strength() => <String, Object?>{
  'kind': 'strength',
  'title': 'Strength A',
  'warmup': <Object?>[
    <String, Object?>{'variant': 'walk', 'seconds': 300},
  ],
  'groups': <Object?>[
    <String, Object?>{
      'rounds': 1,
      'steps': <Object?>[
        <String, Object?>{
          'variant': 'goblet-squat-db',
          'sets': 3,
          'reps': '8–12',
          'restSec': 120,
          'zone': <String, Object?>{'type': 'rir', 'low': 1, 'high': 2},
        },
        <String, Object?>{'variant': 'split-squat', 'sets': 2, 'reps': '10'},
      ],
    },
  ],
};

Map<String, Object?> roundTrip(Map<String, Object?> json) =>
    jsonDecode(jsonEncode(json)) as Map<String, Object?>;

void main() {
  group('actions read and write back unchanged', () {
    final List<Map<String, Object?>> samples = <Map<String, Object?>>[
      <String, Object?>{
        'type': 'set_week',
        'weekStart': '2026-12-07',
        'sessions': <Object?>[
          <String, Object?>{'day': '2026-12-10', 'session': strength()},
        ],
        'why': 'Legs first this week.',
      },
      <String, Object?>{
        'type': 'move_session',
        'session': '2026-12-08/1',
        'to': '2026-12-09',
      },
      <String, Object?>{
        'type': 'skip_session',
        'session': '2026-12-08/1',
        'owed': true,
        'why': 'Skipped without a reason.',
      },
      <String, Object?>{
        'type': 'swap_exercise',
        'session': '2026-12-10/1',
        'from': 'goblet-squat-db',
        'to': 'split-squat',
      },
      <String, Object?>{
        'type': 'adjust_dose',
        'session': '2026-12-10/1',
        'step': 1,
        'sets': 4,
        'reps': '6–8',
      },
      <String, Object?>{
        'type': 'log_meal',
        'day': '2026-12-08',
        'time': '19:30',
        'text': 'Chicken and rice',
        'proteinG': 60,
      },
      <String, Object?>{
        'type': 'fix_meal',
        'meal': 'e3',
        'time': '20:00',
        'items': <Object?>[
          <String, Object?>{'food': 'Skyr', 'amount': 45, 'unit': 'g'},
          <String, Object?>{
            'name': 'Banana',
            'amount': 1,
            'unit': 'serving',
            'nutrients': <String, Object?>{'kcal': 105, 'potassiumMg': 422},
          },
        ],
      },
      <String, Object?>{
        'type': 'save_food',
        'name': 'Skyr',
        'brand': 'Isey',
        'unit': 'g',
        'basis': 150,
        'nutrients': <String, Object?>{'kcal': 93, 'proteinG': 16.5},
        'serving': 150,
        'pack': 450,
        'source': 'label',
        'photo': 'f1',
      },
      <String, Object?>{
        'type': 'save_batch',
        'name': 'Chilli, 14 Dec',
        'items': <Object?>[
          <String, Object?>{'food': 'Skyr', 'amount': 150, 'unit': 'g'},
          <String, Object?>{
            'name': 'Beef mince',
            'amount': 500,
            'unit': 'g',
            'nutrients': <String, Object?>{
              'kcal': 685,
              'proteinG': 105,
              'carbG': 0,
              'fatG': 25,
              'fibreG': 0,
            },
          },
        ],
        'madeG': 2100,
        'servings': 6,
      },
      <String, Object?>{
        'type': 'note_photo',
        'photo': 'f1',
        'kind': 'label',
        'note': 'Skyr tub, back label',
      },
      <String, Object?>{
        'type': 'remember',
        'note': 'Knee clicks on deep squats.',
        'topic': 'injury',
      },
      <String, Object?>{'type': 'forget', 'memory': 'm3'},
      <String, Object?>{
        'type': 'ask_intake',
        'section': 'diet',
        'kind': 'choice',
        'text': 'Do you eat breakfast?',
        'choices': <Object?>['Never', 'Sometimes', 'Daily'],
      },
      <String, Object?>{
        'type': 'commend',
        'title': 'No excuses',
        'text': 'You trained through a rotten week.',
      },
      <String, Object?>{
        'type': 'weekly_verdict',
        'week': '2026-11-30',
        'grade': 'C',
        'text': 'Two of four. Not good enough.',
      },
      <String, Object?>{
        'type': 'write_off_owed',
        'owed': '2026-12-01/1',
        'why': 'Ill all week.',
      },
      <String, Object?>{
        'type': 'suggest_purchase',
        'item': 'Adjustable dumbbells to 24 kg',
        'why': 'You top out every squat set.',
        'basis': 'Every goblet squat set at the top of its range.',
        'costLow': 150,
        'costHigh': 300,
        'currency': 'GBP',
        'url': 'https://shop.example.com/dumbbells-24',
        'price': 199.0,
      },
      <String, Object?>{
        'type': 'schedule_check_in',
        'at': '2026-12-09T08:00',
        'topic': 'session',
      },
      <String, Object?>{
        'type': 'notify',
        'at': '2026-12-09T08:00',
        'text': 'Strength A tonight. Load the bar.',
        'topic': 'session',
      },
      <String, Object?>{
        'type': 'credit_workout',
        'workout': 'w3',
        'bonus': true,
        'why': 'A long ride on a rest day.',
      },
      <String, Object?>{
        'type': 'commit',
        'what': 'Two runs before Sunday.',
        'by': '2026-12-13',
        'measure': 'workouts',
        'target': 2,
      },
      <String, Object?>{
        'type': 'set_block',
        'start': '2026-12-14',
        'weeks': 10,
        'goal': 'Run 5 km in under 30 minutes.',
        'phases': <Object?>[
          <String, Object?>{'weeks': 4, 'name': 'Base', 'focus': 'Easy miles.'},
          <String, Object?>{'weeks': 6, 'name': 'Build', 'focus': 'Intervals.'},
        ],
        'retests': <Object?>[
          <String, Object?>{
            'day': '2027-02-19',
            'title': 'Timed 5 km walk-run',
            'measure': 'minutes',
          },
        ],
        'why': 'Ten weeks to the goal.',
      },
      <String, Object?>{
        'type': 'record_retest',
        'retest': 't1',
        'day': '2026-12-08',
        'value': 34.5,
      },

      <String, Object?>{'type': 'end_session', 'why': 'Knee pain on squats.'},
      <String, Object?>{
        'type': 'decide',
        'verdict': 'rest',
        'why': 'Your heart is over the range: sit for a minute.',
        'restSec': 60,
      },
      <String, Object?>{
        'type': 'mark_stale',
        'answers': <String>['push.overall', 'c3'],
        'why': 'Two months old',
      },
      <String, Object?>{
        'type': 'log_habit',
        'habit': 'Late nights',
        'amount': 1,
        'day': '2026-12-08',
        'time': '23:30',
        'another': true,
      },
      <String, Object?>{
        'type': 'log_weight',
        'kg': 82.4,
        'waistCm': 90.0,
        'neckCm': 38.0,
        'at': '2026-12-08T07:40',
      },
      <String, Object?>{
        'type': 'kitchen_set',
        'place': 'fridge',
        'items': <Object?>[
          <String, Object?>{
            'name': 'Greek yoghurt',
            'amount': 500.0,
            'unit': 'g',
            'opened': true,
            'useBy': '2026-12-12',
          },
          <String, Object?>{'name': 'Ketchup'},
        ],
      },
      <String, Object?>{
        'type': 'kitchen_add',
        'items': <Object?>[
          <String, Object?>{
            'name': 'Rice',
            'place': 'cupboard',
            'amount': 1000.0,
            'unit': 'g',
          },
        ],
      },
      <String, Object?>{
        'type': 'kitchen_use',
        'items': <Object?>[
          <String, Object?>{'item': 'i1', 'amount': 400.0},
          <String, Object?>{'item': 'i2', 'all': true},
        ],
        'why': 'Chicken and rice',
      },
      <String, Object?>{
        'type': 'set_meal_plan',
        'weekStart': '2026-12-14',
        'kcal': 2300,
        'why': 'Maintenance less a little.',
        'days': <Object?>[
          <String, Object?>{
            'day': '2026-12-14',
            'offTarget': 'One meal planned.',
            'meals': <Object?>[
              <String, Object?>{
                'slot': 'dinner',
                'time': '19:00',
                'name': 'Chicken and rice',
                'servings': 2,
                'per': <String, Object?>{
                  'kcal': 780.0,
                  'proteinG': 55.0,
                  'carbG': 90.0,
                  'fatG': 20.0,
                  'fibreG': 7.0,
                },
                'minutes': 25,
                'ingredients': <Object?>[
                  <String, Object?>{
                    'name': 'Chicken thighs',
                    'amount': 400.0,
                    'unit': 'g',
                  },
                ],
                'steps': <Object?>[
                  'Cook the rice.',
                  'Fry the chicken.',
                  'Serve.',
                ],
              },
            ],
          },
          <String, Object?>{
            'day': '2026-12-15',
            'offTarget': 'One meal planned.',
            'meals': <Object?>[
              <String, Object?>{
                'slot': 'lunch',
                'name': 'Chicken and rice',
                'leftover': '2026-12-14',
              },
            ],
          },
        ],
      },
      <String, Object?>{
        'type': 'cooked',
        'slot': 's1',
        'uses': <Object?>[
          <String, Object?>{'item': 'k1', 'amount': 400.0},
          <String, Object?>{'item': 'k2', 'all': true},
        ],
        'why': 'Dinner for both',
      },
    ];

    test('every type has a sample', () {
      expect(
        samples.map((Map<String, Object?> s) => s['type']).toSet(),
        CoachAction.types.toSet(),
      );
    });

    for (final Map<String, Object?> sample in samples) {
      test(sample['type']! as String, () {
        final CoachAction a = CoachAction.read(sample);
        expect(a, isNot(isA<RefusedAction>()));
        expect(roundTrip(a.toJson()), roundTrip(sample));
        expect(
          checkAction(
            a,
            menu,
            now,
            shared: const <String>['Late nights'],
            live: a is Decide
                ? const LiveContext(
                    ref: '2026-12-08/1',
                    breach: BreachKind.hrHigh,
                  )
                : null,
            kitchen: KitchenContext(
              targets: const MealTargets(
                proteinLowG: 130,
                proteinAimLowG: 150,
                proteinAimHighG: 175,
                fatLowG: 41,
                fatHighG: 122,
              ),
              items: a is Cooked
                  ? const <String, bool>{'k1': true, 'k2': true}
                  : const <String, bool>{'i1': true, 'i2': true},
              household: a is Cooked
                  ? const HouseholdContext(
                      slots: <String, SlotState>{
                        's1': (leftover: false, cooked: false),
                      },
                    )
                  : null,
            ),
          ),
          isNull,
        );
      });
    }
  });

  group('actions refused', () {
    String? why(Map<String, Object?> json) =>
        checkAction(CoachAction.read(json), menu, now);

    test('unknown type and bad shape', () {
      expect(why(<String, Object?>{'type': 'buy_now'}), 'unknown_type');
      expect(why(<String, Object?>{'type': 'move_session'}), 'shape');
      expect(why(<String, Object?>{'nope': 1}), 'shape');
    });

    test('past days are never touched', () {
      expect(
        why(<String, Object?>{
          'type': 'move_session',
          'session': '2026-12-07/1',
          'to': '2026-12-09',
        }),
        'past',
      );
      expect(
        why(<String, Object?>{
          'type': 'set_week',
          'weekStart': '2026-12-07',
          'sessions': <Object?>[
            <String, Object?>{'day': '2026-12-07', 'session': strength()},
          ],
          'why': 'x',
        }),
        'past',
      );
    });

    test('set_week: only this week or next, two a day, menu only', () {
      Map<String, Object?> week(String start, List<Object?> sessions) =>
          <String, Object?>{
            'type': 'set_week',
            'weekStart': start,
            'sessions': sessions,
            'why': 'x',
          };
      expect(why(week('2026-12-21', <Object?>[])), 'week_start');
      expect(why(week('2026-12-08', <Object?>[])), 'week_start');
      expect(why(week('2026-12-14', <Object?>[])), isNull);
      final Map<String, Object?> s = <String, Object?>{
        'day': '2026-12-10',
        'session': strength(),
      };
      expect(why(week('2026-12-07', <Object?>[s, s, s])), 'per_day');
      final Map<String, Object?> off = strength();
      ((off['groups']! as List<Object?>)[0]!
          as Map<String, Object?>)['steps'] = <Object?>[
        <String, Object?>{'variant': 'barbell-squat', 'sets': 3, 'reps': '5'},
      ];
      expect(
        why(
          week('2026-12-07', <Object?>[
            <String, Object?>{'day': '2026-12-10', 'session': off},
          ]),
        ),
        'off_menu',
      );
    });

    test('doses out of bounds', () {
      final Map<String, Object?> s = strength();
      final Map<String, Object?> group =
          (s['groups']! as List<Object?>)[0]! as Map<String, Object?>;
      (group['steps']! as List<Object?>).clear();
      expect(SessionSpec.fromJson(s), isNull);
      expect(
        StepSpec.fromJson(<String, Object?>{'variant': 'walk', 'restSec': 900}),
        isNull,
      );
      expect(
        CoachReply.fromJson(<String, Object?>{'message': 'See www.x.com'}),
        isNull,
      );
      expect(repsInBounds('8–12'), isTrue);
      expect(repsInBounds('20–40 s'), isTrue);
      expect(repsInBounds('0'), isFalse);
      expect(repsInBounds('12–8'), isFalse);
      expect(repsInBounds('4 s'), isFalse);
      expect(
        why(<String, Object?>{
          'type': 'adjust_dose',
          'session': '2026-12-10/1',
          'step': 0,
          'sets': 9,
        }),
        'shape',
      );
      expect(
        why(<String, Object?>{
          'type': 'adjust_dose',
          'session': '2026-12-10/1',
          'step': 0,
        }),
        'shape',
      );
    });

    test(
      'a cardio session may not hold strength; a strength step needs sets',
      () {
        final SessionSpec walk = SessionSpec.fromJson(<String, Object?>{
          'kind': 'walk',
          'title': 'Walk',
          'groups': <Object?>[
            <String, Object?>{
              'steps': <Object?>[
                <String, Object?>{
                  'variant': 'goblet-squat-db',
                  'sets': 2,
                  'reps': '10',
                },
              ],
            },
          ],
        })!;
        expect(checkSession(walk, menu), 'kind');
        final SessionSpec bare = SessionSpec.fromJson(<String, Object?>{
          'kind': 'strength',
          'title': 'S',
          'groups': <Object?>[
            <String, Object?>{
              'steps': <Object?>[
                <String, Object?>{'variant': 'goblet-squat-db'},
              ],
            },
          ],
        })!;
        expect(checkSession(bare, menu), 'dose');
      },
    );

    test('minutes: strength sets, per side, rounds', () {
      final SessionSpec s = SessionSpec.fromJson(strength())!;
      // 5 min walk + 3×(40+120) + 2×(80+60) = 300 + 480 + 280 = 1060 s.
      expect(estimateMinutes(s, menu), 20);
      expect(checkSession(s, menu), isNull);
    });

    test('verdicts only for a week that has ended or ends today', () {
      Map<String, Object?> v(String week) => <String, Object?>{
        'type': 'weekly_verdict',
        'week': week,
        'grade': 'A',
        'text': 'x',
      };
      expect(why(v('2026-12-07')), 'early');
      expect(why(v('2026-11-30')), isNull);
      expect(why(v('2026-11-16')), 'late');
      expect(why(<String, Object?>{...v('2026-11-30'), 'grade': 'E'}), 'shape');
    });

    test('check-ins: ahead, in waking hours, within a fortnight', () {
      Map<String, Object?> c(String at) => <String, Object?>{
        'type': 'schedule_check_in',
        'at': at,
        'topic': 'week',
      };
      expect(why(c('2026-12-08T18:05')), 'past');
      expect(why(c('2026-12-09T06:30')), 'hour');
      expect(why(c('2026-12-30T09:00')), 'too_far');
    });

    test('purchases carry no link and a sane cost', () {
      final Map<String, Object?> p = <String, Object?>{
        'type': 'suggest_purchase',
        'item': 'Kettlebell',
        'why': 'See https://example.com',
        'basis': 'x',
        'costLow': 10,
        'costHigh': 20,
        'currency': 'GBP',
      };
      expect(why(p), 'shape');
      expect(why(<String, Object?>{...p, 'why': 'ok', 'costLow': 30}), 'shape');
    });

    test('a reply past twelve actions refuses the rest', () {
      final CoachReply r = CoachReply.fromJson(<String, Object?>{
        'message': 'Right.',
        'actions': <Object?>[
          for (int i = 0; i < 14; i++)
            <String, Object?>{'type': 'forget', 'memory': 'm$i'},
        ],
      })!;
      expect(r.actions.whereType<Forget>(), hasLength(12));
      expect(
        r.actions.whereType<RefusedAction>().map((RefusedAction a) => a.reason),
        <String>['too_many', 'too_many'],
      );
      expect(CoachReply.fromJson(<String, Object?>{'message': ' '}), isNull);
    });
  });

  group('loads, moves and bounds on a step', () {
    Map<String, Object?> session(List<Object?> warmup, Object? step) =>
        <String, Object?>{
          'kind': 'strength',
          'title': 'Strength A',
          'warmup': warmup,
          'groups': <Object?>[
            <String, Object?>{
              'rounds': 1,
              'steps': <Object?>[step],
            },
          ],
          'hrStop': 92,
        };
    final Map<String, Object?> full = session(
      <Object?>[
        <String, Object?>{
          'variant': 'breathe',
          'seconds': 120,
          'moves': <Object?>[
            <String, Object?>{'id': 'breathe', 'seconds': 30},
            <String, Object?>{'id': 'walk', 'seconds': 90},
          ],
          'bounds': <String, Object?>{
            'hr': <String, Object?>{'high': 70},
          },
        },
      ],
      <String, Object?>{
        'variant': 'goblet-squat-db',
        'sets': 3,
        'reps': '8-12',
        'kg': 12.5,
        'bounds': <String, Object?>{
          'hr': <String, Object?>{'low': 50, 'high': 85},
          'kg': <String, Object?>{'low': 10, 'high': 15.25},
          'reps': <String, Object?>{'low': 6},
        },
      },
    );

    test('read and write back unchanged, and serve as written', () {
      final SessionSpec spec = SessionSpec.fromJson(full)!;
      expect(roundTrip(spec.toJson()), roundTrip(full));
      expect(spec.hrStop, 92);
      expect(spec.steps.last.kg, 12.5);
      expect(spec.steps.last.bounds!.kg!.holds(15.25), isTrue);
      expect(spec.steps.last.bounds!.reps!.holds(5), isFalse);
      expect(spec.steps.first.moves, hasLength(2));
      // What a log keeps: everything but the bounds.
      final Map<String, Object?> logged = roundTrip(
        SessionSnapshot(key: 'k', spec: spec, minutes: 20).forLog.toJson(),
      );
      expect(jsonEncode(logged), isNot(contains('bounds')));
      expect(jsonEncode(logged), contains('"kg":12.5'));
      expect(jsonEncode(logged), contains('"hrStop":92'));
      expect(jsonEncode(logged), contains('"moves"'));
    });

    test('a session written before them reads as it did', () {
      final SessionSpec old = SessionSpec.fromJson(strength())!;
      expect(old.hrStop, isNull);
      for (final StepSpec s in old.steps) {
        expect(s.kg, isNull);
        expect(s.moves, isEmpty);
        expect(s.bounds, isNull);
        expect(s.unread, isNull);
      }
      expect(roundTrip(old.toJson()), roundTrip(strength()));
      // And one from a later build still does, its new keys passed over.
      final Map<String, Object?> later = strength()..['tempo'] = '3-1-1';
      expect(roundTrip(SessionSpec.fromJson(later)!.toJson()), strength());
    });

    test('a load, moves or bounds that do not read refuse the step by '
        'name, where a dose that does not refuses its shape', () {
      String? why(Map<String, Object?> step, {bool timed = false}) {
        final Map<String, Object?> json = timed
            ? <String, Object?>{
                'kind': 'walk',
                'title': 'Walk',
                'groups': <Object?>[
                  <String, Object?>{
                    'rounds': 1,
                    'steps': <Object?>[
                      <String, Object?>{'variant': 'walk', 'seconds': 1200},
                      step,
                    ],
                  },
                ],
              }
            : session(const <Object?>[], step);
        final SessionSpec? spec = SessionSpec.fromJson(json);
        return spec == null ? 'shape' : checkSession(spec, menu);
      }

      const Map<String, Object?> squat = <String, Object?>{
        'variant': 'goblet-squat-db',
        'sets': 3,
        'reps': '8-12',
      };
      const Map<String, Object?> breathe = <String, Object?>{
        'variant': 'breathe',
        'seconds': 120,
      };
      expect(why(squat), isNull);
      expect(why(<String, Object?>{...squat, 'kg': 12.5}), isNull);
      for (final Object? kg in <Object?>[0.25, 500.5, 12.345, '12', true]) {
        expect(
          why(<String, Object?>{...squat, 'kg': kg}),
          'load',
          reason: '$kg',
        );
      }
      // Bodyweight takes no load, nor does a timed step.
      expect(
        why(<String, Object?>{
          'variant': 'split-squat',
          'sets': 2,
          'reps': '10',
          'kg': 10,
        }),
        'load',
      );
      expect(why(<String, Object?>{...breathe, 'kg': 10}, timed: true), 'load');
      expect(why(<String, Object?>{...squat, 'sets': 9, 'kg': 10}), 'shape');
      for (final Object? bounds in <Object?>[
        7,
        <String, Object?>{},
        <String, Object?>{'hr': <String, Object?>{}},
        <String, Object?>{
          'hr': <String, Object?>{'low': 39},
        },
        <String, Object?>{
          'hr': <String, Object?>{'high': 111},
        },
        <String, Object?>{
          'hr': <String, Object?>{'low': 60.5},
        },
        <String, Object?>{
          'kg': <String, Object?>{'low': 20, 'high': 10},
        },
        <String, Object?>{
          'reps': <String, Object?>{'high': 101},
        },
        <String, Object?>{
          'hr': <String, Object?>{'high': 80},
          'reps': <String, Object?>{'low': 'six'},
        },
      ]) {
        expect(
          why(<String, Object?>{...squat, 'bounds': bounds}),
          'bounds',
          reason: '$bounds',
        );
      }
      // A load's or a rep count's range is for a strength step.
      expect(
        why(<String, Object?>{
          ...breathe,
          'bounds': <String, Object?>{
            'reps': <String, Object?>{'low': 5},
          },
        }, timed: true),
        'bounds',
      );
      Map<String, Object?> moved(List<Object?> moves) => <String, Object?>{
        ...breathe,
        'moves': moves,
      };
      Map<String, Object?> move(String id, int seconds) => <String, Object?>{
        'id': id,
        'seconds': seconds,
      };
      expect(
        why(
          moved(<Object?>[move('breathe', 60), move('walk', 60)]),
          timed: true,
        ),
        isNull,
      );
      expect(
        why(
          moved(<Object?>[move('breathe', 60), move('walk', 50)]),
          timed: true,
        ),
        'moves',
      );
      expect(why(moved(<Object?>[move('breathe', 120)]), timed: true), 'moves');
      expect(
        why(
          moved(<Object?>[move('breathe', 115), move('walk', 5)]),
          timed: true,
        ),
        'moves',
      );
      expect(
        why(
          moved(<Object?>[for (int i = 0; i < 9; i++) move('walk', 10)]),
          timed: true,
        ),
        'moves',
      );
      expect(
        why(
          moved(<Object?>[move('breathe', 60), move('split-squat', 60)]),
          timed: true,
        ),
        'moves',
      );
      expect(
        why(
          moved(<Object?>[move('breathe', 60), move('jog', 60)]),
          timed: true,
        ),
        'off_menu',
      );
      expect(
        why(<String, Object?>{
          ...squat,
          'moves': <Object?>[move('breathe', 60), move('walk', 60)],
        }),
        'moves',
      );
    });

    test('a session’s stop is 60 to 115, and a session may run four '
        'hours', () {
      String? why(Map<String, Object?> change) {
        final SessionSpec? spec = SessionSpec.fromJson(<String, Object?>{
          'kind': 'walk',
          'title': 'Long walk',
          'groups': <Object?>[
            <String, Object?>{
              'rounds': 1,
              'steps': <Object?>[
                <String, Object?>{'variant': 'walk', 'seconds': 1800},
              ],
            },
          ],
          ...change,
        });
        return spec == null ? 'shape' : checkSession(spec, menu);
      }

      expect(why(<String, Object?>{'hrStop': 60}), isNull);
      expect(why(<String, Object?>{'hrStop': 115}), isNull);
      for (final Object? stop in <Object?>[59, 116, 90.5, '90']) {
        expect(
          why(<String, Object?>{'hrStop': stop}),
          'bounds',
          reason: '$stop',
        );
      }
      Map<String, Object?> steps(List<Object?> steps) => <String, Object?>{
        'groups': <Object?>[
          <String, Object?>{'rounds': 1, 'steps': steps},
        ],
      };
      Map<String, Object?> timed(String id, int seconds) => <String, Object?>{
        'variant': id,
        'seconds': seconds,
      };
      expect(why(steps(<Object?>[timed('walk', 14400)])), isNull);
      expect(why(steps(<Object?>[timed('walk', 14401)])), 'shape');
      expect(
        why(steps(<Object?>[timed('walk', 14400), timed('walk', 300)])),
        'minutes',
      );
      expect(
        why(steps(<Object?>[timed('walk', 600), timed('breathe', 7200)])),
        isNull,
      );
      expect(
        why(steps(<Object?>[timed('walk', 600), timed('breathe', 7230)])),
        'dose',
      );
    });
  });

  test('state round-trips and drops what will not read', () {
    final SessionSnapshot snap = SessionSnapshot(
      key: 'c-20261210-1',
      spec: SessionSpec.fromJson(strength())!,
      minutes: 20,
    );
    final CoachState state = CoachState(
      rev: 7,
      runsPlan: true,
      weeks: <AuthoredWeek>[
        AuthoredWeek(
          weekStart: DateTime(2026, 12, 7),
          sessions: <PlannedSession>[
            PlannedSession(SessionRef(DateTime(2026, 12, 10), 1), snap),
          ],
          setAt: now,
          why: 'Legs.',
        ),
      ],
      memory: <MemoryNote>[
        MemoryNote(
          id: 'm1',
          note: 'Hates mornings.',
          topic: MemoryTopic.preference,
          at: now,
        ),
      ],
      nextMemory: 2,
      intake: IntakeState(
        answers: <String, IntakeAnswer>{
          'push.cardio': IntakeAnswer(at: now, number: 8),
          'goals.main': IntakeAnswer(at: now, text: 'Get fit'),
          'diet.meals': IntakeAnswer.skipped(now),
        },
        coachQuestions: const <IntakeQuestion>[
          IntakeQuestion(
            id: 'c1',
            section: IntakeSection.sleep,
            kind: IntakeKind.yesNo,
            text: 'Do you nap?',
          ),
        ],
        nextCoachQuestion: 2,
        finishedAt: now,
      ),
      ledger: <LedgerEntry>[
        LedgerEntry(
          ref: SessionRef(DateTime(2026, 12, 8), 1),
          snapshot: snap,
          closedAt: now,
          skip: SkipKind.owed,
          skipWhy: 'Skipped.',
        ),
      ],
      closedThrough: DateTime(2026, 12, 7),
      medals: <MedalAward>[
        MedalAward('first-session', now),
        MedalAward('pb-goblet-squat-db', now, detail: '3×14'),
      ],
      verdicts: <VerdictRecord>[
        VerdictRecord(
          week: DateTime(2026, 11, 30),
          grade: Grade.c,
          at: now,
          messageId: 'abc',
        ),
      ],
      commendations: <CommendationRecord>[
        CommendationRecord(week: DateTime(2026, 12, 7), title: 'Grit', at: now),
      ],
      longestStreak: 3,
      bestLevel: 2,
      meals: <MealRecord>[
        MealRecord(
          day: DateTime(2026, 12, 8),
          text: 'Steak',
          at: now,
          proteinG: 50,
        ),
      ],
      purchases: <PurchaseRecord>[
        PurchaseRecord(
          id: 'p1',
          suggestion:
              CoachAction.read(<String, Object?>{
                    'type': 'suggest_purchase',
                    'item': 'Bench',
                    'why': 'Floor press is capped.',
                    'basis': 'Floor press at the top for three weeks.',
                    'costLow': 80,
                    'costHigh': 150,
                    'currency': 'GBP',
                  })
                  as SuggestPurchase,
          at: now,
        ),
      ],
      checkIns: <PendingCheckIn>[PendingCheckIn(now, CheckInTopic.food)],
      moves: <MoveRecord>[
        MoveRecord(
          SessionRef(DateTime(2026, 12, 9), 1),
          SessionRef(DateTime(2026, 12, 10), 2),
          now,
        ),
      ],
      lastContactAt: now,
      takenOverAt: now,
    );
    final Map<String, Object?> json = roundTrip(state.toJson());
    expect(roundTrip(CoachState.fromJson(json).toJson()), json);

    final Map<String, Object?> broken = <String, Object?>{
      ...json,
      'memory': <Object?>[
        'nonsense',
        <String, Object?>{'id': 'x'},
      ],
      'medals': <Object?>[
        <String, Object?>{'id': 'made-up-medal', 'at': 1},
      ],
      'ledger': 'not a list',
    };
    final CoachState read = CoachState.fromJson(broken);
    expect(read.memory, isEmpty);
    expect(read.medals, isEmpty);
    expect(read.ledger, isEmpty);
    expect(read.weeks, hasLength(1));
    expect(CoachState.fromJson('garbage').rev, 0);
    expect(
      CoachState.fromJson(<String, Object?>{
        'v': coachStateVersion + 1,
      }).writable,
      isFalse,
    );
  });

  test('intake re-asks after eight weeks', () {
    final IntakeState s = IntakeState(finishedAt: DateTime(2026, 10, 1, 20));
    expect(s.reaskDue(DateTime(2026, 11, 25)), isFalse);
    expect(s.reaskDue(DateTime(2026, 11, 26, 7)), isTrue);
    expect(
      IntakeAnswer.fromJson(<String, Object?>{
        'at': 1,
        'text': 'a',
        'yes': true,
      }),
      isNull,
    );
    expect(
      IntakeQuestion.fromJson(<String, Object?>{
        'id': 'push.cardio',
        'section': 'push',
        'kind': 'scale',
        'text': 'How hard on cardio?',
        'low': 1,
        'high': 10,
        'reask': true,
      })?.reask,
      isTrue,
    );
    expect(
      IntakeQuestion.fromJson(<String, Object?>{
        'id': 'push.cardio',
        'section': 'push',
        'kind': 'choice',
        'text': 'One choice is no choice',
        'choices': <Object?>['Only'],
      }),
      isNull,
    );
  });

  test('messages round-trip', () {
    final CoachMessage m = CoachMessage(
      role: MessageRole.coach,
      at: now,
      text: 'C. Two of four.',
      trigger: CoachTrigger.verdictDue,
      outcomes: const <ActionOutcome>[
        ActionOutcome(type: 'move_session', applied: false, reason: 'past'),
      ],
      verdictWeek: DateTime(2026, 11, 30),
      verdictGrade: Grade.c,
      cost: 0.043,
    );
    final Map<String, Object?> json = roundTrip(m.toJson());
    expect(roundTrip(CoachMessage.fromJson(json)!.toJson()), json);
    expect(
      CoachMessage.fromJson(<String, Object?>{'role': 'person', 'at': 1}),
      isNull,
    );
    expect(
      CoachMessage.fromJson(<String, Object?>{
        'role': 'event',
        'at': 1,
        'medal': 'streak-12',
      })?.medal,
      'streak-12',
    );
  });

  test('standing falls twice as fast as it rises, within bounds', () {
    int p = 0;
    for (int i = 0; i < 10; i++) {
      p = standingStep(p, StandingEvent.kept);
    }
    expect(p, 200);
    expect(standingLevels[standingLevel(p)].name, 'Regular');
    p = standingStep(
      standingStep(p, StandingEvent.missed),
      StandingEvent.missed,
    );
    expect(p, 120);
    expect(standingStep(10, StandingEvent.missed), 0);
    expect(standingStep(990, StandingEvent.fullWeek), standingMax);
    expect(knownMedal('streak-12'), isTrue);
    expect(knownMedal('block-3'), isTrue);
    expect(knownMedal('block-'), isFalse);
    expect(knownMedal('gold-star'), isFalse);
  });
}
