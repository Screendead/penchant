import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/apply.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/talk.dart' show asksMealPlan;
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/plan_check.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';

final Map<String, Object?> _fixture =
    jsonDecode(File('functions/coach_talk_fixture.json').readAsStringSync())
        as Map<String, Object?>;

CoachMenu _menuOf(List<Object?> raw) => CoachMenu(<MenuItem>[
  for (final Object? i in raw)
    if (i case final Map<String, Object?> m)
      MenuItem(
        id: m['id']! as String,
        name: m['name']! as String,
        variantClass: VariantClass.values.byName(m['class']! as String),
        perSide: m['perSide'] == true,
        load: LoadKind.read(m['load']),
      ),
]);

final CoachMenu _menu = _menuOf(_fixture['menu']! as List<Object?>);

/// The fixture's now: Wednesday 9 December 2026, 18:00.
final DateTime _now = DateTime(2026, 12, 9, 18);

SessionSpec _spec(Map<String, Object?> json) => SessionSpec.fromJson(json)!;

final SessionSpec _strength = _spec(<String, Object?>{
  'kind': 'strength',
  'title': 'Strength A',
  'warmup': <Object?>[
    <String, Object?>{'variant': 'warm-up', 'seconds': 300},
  ],
  'groups': <Object?>[
    <String, Object?>{
      'rounds': 1,
      'steps': <Object?>[
        <String, Object?>{
          'variant': 'goblet-squat-db',
          'sets': 3,
          'reps': '8-12',
          'restSec': 90,
        },
        <String, Object?>{
          'variant': 'push-up',
          'sets': 3,
          'reps': '6-15',
          'restSec': 90,
        },
      ],
    },
  ],
});

final SessionSpec _walk = _spec(<String, Object?>{
  'kind': 'walk',
  'title': 'Walk',
  'groups': <Object?>[
    <String, Object?>{
      'rounds': 1,
      'steps': <Object?>[
        <String, Object?>{'variant': 'brisk-walk', 'seconds': 1800},
      ],
    },
  ],
});

PlannedSession _planned(String ref, SessionSpec spec) => PlannedSession(
  SessionRef.parse(ref)!,
  SessionSnapshot(key: 'k-$ref', spec: spec, minutes: 30),
);

/// This week authored: Strength A today and Friday, a walk tomorrow.
final CoachState _state = CoachState(
  weeks: <AuthoredWeek>[
    AuthoredWeek(
      weekStart: DateTime(2026, 12, 7),
      sessions: <PlannedSession>[
        _planned('2026-12-09/1', _strength),
        _planned('2026-12-10/1', _walk),
        _planned('2026-12-11/1', _strength),
      ],
      setAt: DateTime(2026, 12, 7),
    ),
  ],
);

Applied _apply(
  List<Map<String, Object?>> actions, {
  CoachState? state,
  DateTime? now,
  CoachLoads? loads,
}) {
  int id = 0;
  return applyActions(
    state: state ?? _state,
    actions: <CoachAction>[
      for (final Map<String, Object?> a in actions) CoachAction.read(a),
    ],
    menu: _menu,
    now: now ?? _now,
    habits: const <String>['Beer'],
    table: const <ScheduledSession>[],
    logs: const <SessionLog>[],
    newMessageId: () => 'x${id++}',
    loads: loads,
  );
}

List<String?> _reasons(Applied a) => <String?>[
  for (final ActionOutcome o in a.outcomes) o.applied ? null : o.reason,
];

Iterable<String> _refs(CoachState s) => <String>[
  for (final AuthoredWeek w in s.weeks)
    for (final PlannedSession p in w.sessions) '${p.ref}',
];

void main() {
  test('a week of meals is asked for in the words the server matches', () {
    final Map<String, Object?> asks =
        _fixture['mealPlanAsks']! as Map<String, Object?>;
    Map<String, Object?> request(String text, {List<String>? caps}) =>
        <String, Object?>{
          'caps': caps ?? <String>['train2', 'train7'],
          'text': text,
        };
    for (final Object? words in asks['yes']! as List<Object?>) {
      expect(asksMealPlan(request(words! as String)), isTrue, reason: '$words');
    }
    for (final Object? words in asks['no']! as List<Object?>) {
      expect(
        asksMealPlan(request(words! as String)),
        isFalse,
        reason: '$words',
      );
    }
    const String plan = 'Make me a meal plan for next week.';
    expect(asksMealPlan(request(plan, caps: <String>['train6'])), isFalse);
    expect(
      asksMealPlan(<String, Object?>{
        ...request(plan),
        'live': <String, Object?>{},
      }),
      isFalse,
    );
  });

  group('coach_talk_fixture.json through the device', () {
    final CoachMenu menu = _menuOf(_fixture['menu']! as List<Object?>);
    final Map<String, Object?> now = _fixture['now']! as Map<String, Object?>;
    final List<int> date = (now['date']! as String)
        .split('-')
        .map(int.parse)
        .toList();
    final List<int> time = (now['time']! as String)
        .split(':')
        .map(int.parse)
        .toList();
    final DateTime at = DateTime(date[0], date[1], date[2], time[0], time[1]);

    for (final Object? raw in _fixture['cases']! as List<Object?>) {
      final Map<String, Object?> c = raw! as Map<String, Object?>;
      // What the turn's request carried: its caps, the kit's loads and the
      // session under way.
      final Map<String, Object?> context =
          c['context'] as Map<String, Object?>? ?? const <String, Object?>{};
      // An app this build is not: the server alone answers for it.
      if (context['caps'] case final List<Object?> caps
          when !caps.contains('train2') ||
              (c['actions']! as List<Object?>).contains('needs_update')) {
        continue;
      }
      final List<String> habits = <String>[
        for (final Object? h
            in (context['habits'] ?? _fixture['habits'])! as List<Object?>)
          h! as String,
      ];
      test('${c['name']}', () {
        final CoachReply? reply = CoachReply.fromJson(c['reply']);
        expect(reply == null ? 'shape' : 'ok', c['expect']);
        if (reply == null) return;
        expect(
          checkReply(
            reply.actions,
            menu,
            at,
            habits: habits,
            shared: habits,
            answered: switch (context['intake']) {
              final Map<String, Object?> intake => <String>[
                for (final Object? a in intake['answers']! as List<Object?>)
                  if (a case {'a': final Object _, 'id': final String id}) id,
              ],
              _ => null,
            },
            loads: switch (context['loads']) {
              final Map<String, Object?> lists => CoachLoads(
                <LoadKind, List<double>>{
                  for (final MapEntry<String, Object?> e in lists.entries)
                    LoadKind.values.byName(e.key): <double>[
                      for (final Object? kg in e.value! as List<Object?>)
                        (kg! as num).toDouble(),
                    ],
                },
              ),
              _ => null,
            },
            live: LiveContext.fromJson(context['live']),
            kitchen: KitchenContext.fromJson(
              context['kitchen'],
              intake: context['intake'],
              household: context['household'],
              dependents: context['dependents'],
            ),
          ),
          c['actions'],
        );
      });
    }
  });

  group('applyActions', () {
    test('a skip leaves the plan and enters the ledger as owed', () {
      final Applied a = _apply(<Map<String, Object?>>[
        <String, Object?>{
          'type': 'skip_session',
          'session': '2026-12-09/1',
          'owed': true,
          'why': 'Slept badly',
        },
        <String, Object?>{
          'type': 'skip_session',
          'session': '2026-12-10/2',
          'owed': false,
          'why': 'No such',
        },
      ]);
      expect(_reasons(a), <String?>[null, 'no_session']);
      expect(_refs(a.state), isNot(contains('2026-12-09/1')));
      expect(a.state.ledger.single.ref, SessionRef.parse('2026-12-09/1'));
      expect(a.state.ledger.single.skip, SkipKind.owed);
    });

    test('a swap changes only a step the session holds', () {
      final Applied a = _apply(<Map<String, Object?>>[
        <String, Object?>{
          'type': 'swap_exercise',
          'session': '2026-12-11/1',
          'from': 'goblet-squat-db',
          'to': 'split-squat',
        },
        <String, Object?>{
          'type': 'swap_exercise',
          'session': '2026-12-10/1',
          'from': 'goblet-squat-db',
          'to': 'split-squat',
        },
        <String, Object?>{
          'type': 'swap_exercise',
          'session': '2026-12-11/1',
          'from': 'push-up',
          'to': 'walk',
        },
      ]);
      expect(_reasons(a), <String?>[null, 'not_in_session', 'kind']);
      final PlannedSession friday = a.state.weeks.single.sessions.firstWhere(
        (PlannedSession p) => '${p.ref}' == '2026-12-11/1',
      );
      expect(
        friday.snapshot.spec.steps.map((StepSpec s) => s.variant),
        containsAllInOrder(<String>['split-squat', 'push-up']),
      );
    });

    test('a dose changes the step counted over warmup first', () {
      final Applied a = _apply(<Map<String, Object?>>[
        <String, Object?>{
          'type': 'adjust_dose',
          'session': '2026-12-11/1',
          'step': 1,
          'sets': 5,
        },
        <String, Object?>{
          'type': 'adjust_dose',
          'session': '2026-12-11/1',
          'step': 9,
          'sets': 5,
        },
      ]);
      expect(_reasons(a), <String?>[null, 'no_step']);
      final StepSpec goblet = a.state.weeks.single.sessions
          .firstWhere((PlannedSession p) => '${p.ref}' == '2026-12-11/1')
          .snapshot
          .spec
          .steps[1];
      expect(goblet.variant, 'goblet-squat-db');
      expect(goblet.sets, 5);
    });

    test('a load is one the kit makes, refused with its two nearest; a '
        'range is set on the step; a swap leaves the old load behind', () {
      final CoachLoads loads = CoachLoads(<LoadKind, List<double>>{
        LoadKind.db: <double>[5, 7.5, 10],
      });
      Map<String, Object?> dose(int step, Map<String, Object?> change) =>
          <String, Object?>{
            'type': 'adjust_dose',
            'session': '2026-12-11/1',
            'step': step,
            ...change,
          };
      final Applied a = _apply(<Map<String, Object?>>[
        dose(1, <String, Object?>{
          'kg': 10,
          'bounds': <String, Object?>{
            'kg': <String, Object?>{'low': 7.5, 'high': 10},
            'reps': <String, Object?>{'low': 6},
          },
        }),
        dose(1, <String, Object?>{'kg': 8}),
        dose(2, <String, Object?>{'kg': 10}),
        dose(0, <String, Object?>{
          'bounds': <String, Object?>{
            'reps': <String, Object?>{'high': 12},
          },
        }),
        <String, Object?>{
          'type': 'decide',
          'verdict': 'carry_on',
          'why': 'Fine.',
        },
      ], loads: loads);
      expect(_reasons(a), <String?>[
        null,
        'load',
        'load',
        'bounds',
        'no_breach',
      ]);
      expect(
        a.outcomes[1].summary,
        'Goblet squat: 8 kg is not a load the kit makes; nearest 7.5 or 10 kg',
      );
      expect(a.outcomes[2].summary, isNull);
      StepSpec goblet(CoachState s) => s.weeks.single.sessions
          .firstWhere((PlannedSession p) => '${p.ref}' == '2026-12-11/1')
          .snapshot
          .spec
          .steps[1];
      expect(goblet(a.state).kg, 10);
      expect(goblet(a.state).sets, 3);
      expect(goblet(a.state).bounds!.kg!.high, 10);

      final Applied swapped = _apply(
        <Map<String, Object?>>[
          <String, Object?>{
            'type': 'swap_exercise',
            'session': '2026-12-11/1',
            'from': 'goblet-squat-db',
            'to': 'split-squat',
          },
        ],
        state: a.state,
        loads: loads,
      );
      expect(_reasons(swapped), <String?>[null]);
      final StepSpec split = goblet(swapped.state);
      expect(split.variant, 'split-squat');
      expect(split.kg, isNull);
      expect(split.bounds!.kg, isNull);
      expect(split.bounds!.reps!.low, 6);
      expect(split.sets, 3);
    });

    test('bounds in a dose change replace only the ranges they name', () {
      Map<String, Object?> dose(Map<String, Object?> bounds) =>
          <String, Object?>{
            'type': 'adjust_dose',
            'session': '2026-12-11/1',
            'step': 1,
            'bounds': bounds,
          };
      Map<String, Object?> range(num low, num high) => <String, Object?>{
        'low': low,
        'high': high,
      };
      StepBounds bounds(CoachState s) => s.weeks.single.sessions
          .firstWhere((PlannedSession p) => '${p.ref}' == '2026-12-11/1')
          .snapshot
          .spec
          .steps[1]
          .bounds!;
      final Applied set = _apply(<Map<String, Object?>>[
        dose(<String, Object?>{
          'hr': range(50, 85),
          'kg': range(6, 9),
          'reps': range(5, 15),
        }),
      ]);
      expect(_reasons(set), <String?>[null]);

      final Applied kg = _apply(<Map<String, Object?>>[
        dose(<String, Object?>{'kg': range(7.5, 10)}),
      ], state: set.state);
      expect(_reasons(kg), <String?>[null]);
      expect(
        bounds(kg.state),
        const StepBounds(
          hr: Range(low: 50, high: 85),
          kg: Range(low: 7.5, high: 10),
          reps: Range(low: 5, high: 15),
        ),
      );

      final Applied reps = _apply(<Map<String, Object?>>[
        dose(<String, Object?>{
          'reps': <String, Object?>{'high': 12},
        }),
      ], state: set.state);
      expect(
        bounds(reps.state),
        const StepBounds(
          hr: Range(low: 50, high: 85),
          kg: Range(low: 6, high: 9),
          reps: Range(high: 12),
        ),
      );

      final Applied both = _apply(<Map<String, Object?>>[
        dose(<String, Object?>{'kg': range(7.5, 10), 'reps': range(6, 12)}),
      ], state: set.state);
      expect(
        bounds(both.state),
        const StepBounds(
          hr: Range(low: 50, high: 85),
          kg: Range(low: 7.5, high: 10),
          reps: Range(low: 6, high: 12),
        ),
      );
    });

    test('a load already in the plan that the kit cannot make refuses '
        'no change but one setting it, so two such steps are each fixed', () {
      final CoachLoads loads = CoachLoads(<LoadKind, List<double>>{
        LoadKind.db: <double>[7.5, 9, 12],
        LoadKind.db2: <double>[7.5, 9, 12],
      });
      final SessionSpec stale = _spec(<String, Object?>{
        'kind': 'strength',
        'title': 'Strength B',
        'groups': <Object?>[
          <String, Object?>{
            'rounds': 1,
            'steps': <Object?>[
              <String, Object?>{
                'variant': 'goblet-squat-db',
                'sets': 3,
                'reps': '8-12',
                'kg': 8,
              },
              <String, Object?>{
                'variant': 'romanian-deadlift-db',
                'sets': 3,
                'reps': '8-12',
                'kg': 8,
              },
            ],
          },
        ],
      });
      final CoachState state = CoachState(
        weeks: <AuthoredWeek>[
          AuthoredWeek(
            weekStart: DateTime(2026, 12, 7),
            sessions: <PlannedSession>[_planned('2026-12-11/1', stale)],
            setAt: DateTime(2026, 12, 7),
          ),
        ],
      );
      Map<String, Object?> dose(int step, Map<String, Object?> change) =>
          <String, Object?>{
            'type': 'adjust_dose',
            'session': '2026-12-11/1',
            'step': step,
            ...change,
          };
      final Applied a = _apply(
        <Map<String, Object?>>[
          dose(0, <String, Object?>{'reps': '6-10'}),
          dose(0, <String, Object?>{'kg': 8}),
          dose(0, <String, Object?>{'kg': 7.5}),
          dose(1, <String, Object?>{'kg': 9}),
        ],
        state: state,
        loads: loads,
      );
      expect(_reasons(a), <String?>[null, 'load', null, null]);
      expect(
        a.outcomes[1].summary,
        'Goblet squat: 8 kg is not a load the kit makes; nearest 7.5 or 9 kg',
      );
      final List<StepSpec> steps =
          a.state.weeks.single.sessions.single.snapshot.spec.steps;
      expect(<double?>[steps[0].kg, steps[1].kg], <double?>[7.5, 9]);
      expect(steps[0].reps, '6-10');
    });

    test('a new time keeps a sequence’s moves in step with it', () {
      final SessionSpec spec = _spec(<String, Object?>{
        'kind': 'walk',
        'title': 'Walk',
        'warmup': <Object?>[
          <String, Object?>{
            'variant': 'warm-up',
            'seconds': 300,
            'moves': <Object?>[
              <String, Object?>{'id': 'mobility', 'seconds': 100},
              <String, Object?>{'id': 'walk', 'seconds': 200},
            ],
          },
        ],
        'groups': <Object?>[
          <String, Object?>{
            'rounds': 1,
            'steps': <Object?>[
              <String, Object?>{'variant': 'brisk-walk', 'seconds': 1800},
            ],
          },
        ],
      });
      final CoachState state = CoachState(
        runsPlan: true,
        weeks: <AuthoredWeek>[
          AuthoredWeek(
            weekStart: DateTime(2026, 12, 7),
            sessions: <PlannedSession>[_planned('2026-12-10/1', spec)],
            setAt: DateTime(2026, 12, 7),
          ),
        ],
      );
      StepSpec warmup(Applied a) =>
          a.state.weeks.single.sessions.single.snapshot.spec.steps.first;
      Map<String, Object?> seconds(int s) => <String, Object?>{
        'type': 'adjust_dose',
        'session': '2026-12-10/1',
        'step': 0,
        'seconds': s,
      };
      final Applied longer = _apply(<Map<String, Object?>>[
        seconds(400),
      ], state: state);
      expect(_reasons(longer), <String?>[null]);
      expect(
        <(String, int)>[
          for (final MoveSpec m in warmup(longer).moves) (m.id, m.seconds),
        ],
        <(String, int)>[('mobility', 133), ('walk', 267)],
      );
      // Too short for two moves of ten seconds: one move again.
      final Applied short = _apply(<Map<String, Object?>>[
        seconds(15),
      ], state: state);
      expect(_reasons(short), <String?>[null]);
      expect(warmup(short).moves, isEmpty);
      expect(warmup(short).seconds, 15);
    });

    test('a move takes a new ref and refuses a full day', () {
      final Applied a = _apply(<Map<String, Object?>>[
        <String, Object?>{
          'type': 'move_session',
          'session': '2026-12-10/1',
          'to': '2026-12-11',
        },
        <String, Object?>{
          'type': 'move_session',
          'session': '2026-12-09/1',
          'to': '2026-12-11',
        },
      ]);
      expect(_reasons(a), <String?>[null, 'per_day']);
      expect(
        _refs(a.state),
        containsAll(<String>['2026-12-11/1', '2026-12-11/2', '2026-12-09/1']),
      );
      expect(a.state.moves.single.to, SessionRef.parse('2026-12-11/2'));
    });

    test('a dose and a move keep what they replaced and what they became', () {
      final Applied a = _apply(<Map<String, Object?>>[
        <String, Object?>{
          'type': 'adjust_dose',
          'session': '2026-12-11/1',
          'step': 1,
          'sets': 5,
          'reps': '6-8',
        },
        <String, Object?>{
          'type': 'move_session',
          'session': '2026-12-10/1',
          'to': '2026-12-12',
        },
      ]);
      expect(_reasons(a), <String?>[null, null]);
      final ActionOutcome dose = a.outcomes[0];
      expect(dose.what, isNotNull);
      expect(dose.now, '5 × 6–8');
      expect(dose.was, isNot(dose.now));
      final ActionOutcome move = a.outcomes[1];
      expect(move.was, 'Thursday');
      expect(move.now, 'Saturday');
    });

    test('a week is set from today on and keeps past days', () {
      final Applied a = _apply(
        <Map<String, Object?>>[
          <String, Object?>{
            'type': 'set_week',
            'weekStart': '2026-12-07',
            'why': 'Harder',
            'sessions': <Object?>[
              <String, Object?>{'day': '2026-12-12', 'session': _walk.toJson()},
            ],
          },
        ],
        state: _state.copyWith(
          weeks: <AuthoredWeek>[
            AuthoredWeek(
              weekStart: DateTime(2026, 12, 7),
              sessions: <PlannedSession>[
                _planned('2026-12-07/1', _strength),
                ..._state.weeks.single.sessions,
              ],
              setAt: DateTime(2026, 12, 7),
            ),
          ],
        ),
      );
      expect(_reasons(a), <String?>[null]);
      expect(_refs(a.state), <String>['2026-12-07/1', '2026-12-12/1']);
    });

    test('notes, commendations, purchases and check-ins keep their limits', () {
      Map<String, Object?> buy(String item) => <String, Object?>{
        'type': 'suggest_purchase',
        'item': item,
        'why': 'Capped at 12 kg',
        'basis': 'Effort 10 at the heaviest dumbbell',
        'costLow': 40,
        'costHigh': 70,
        'currency': 'GBP',
      };
      Map<String, Object?> checkIn(String at) => <String, Object?>{
        'type': 'schedule_check_in',
        'at': at,
        'topic': 'session',
      };
      final Applied a = _apply(<Map<String, Object?>>[
        <String, Object?>{
          'type': 'remember',
          'note': 'Hates lunges',
          'topic': 'preference',
        },
        <String, Object?>{'type': 'forget', 'memory': 'm1'},
        <String, Object?>{'type': 'forget', 'memory': 'm1'},
        <String, Object?>{
          'type': 'commend',
          'title': 'Showed up',
          'text': 'Four in a row.',
        },
        <String, Object?>{'type': 'commend', 'title': 'Again', 'text': 'No.'},
        buy('Kettlebell'),
        buy('kettlebell'),
        buy('Bench'),
      ]);
      expect(_reasons(a), <String?>[
        null,
        null,
        'no_memory',
        null,
        'one_a_week',
        null,
        'already_open',
        null,
      ]);
      expect(a.state.memory, isEmpty);
      expect(a.extra.single.message.commendation, 'Showed up');
      expect(
        _reasons(_apply(<Map<String, Object?>>[buy('Rack')], state: a.state)),
        <String?>['two_a_week'],
      );

      final Applied b = _apply(<Map<String, Object?>>[
        checkIn('2026-12-10T08:00'),
        checkIn('2026-12-11T08:00'),
        checkIn('2026-12-12T08:00'),
        checkIn('2026-12-13T08:00'),
      ]);
      expect(_reasons(b), <String?>[null, null, null, 'three_pending']);
    });

    test('a write-off needs an owed entry, and a verdict comes once', () {
      final Applied a = _apply(<Map<String, Object?>>[
        <String, Object?>{
          'type': 'write_off_owed',
          'owed': '2026-12-02/1',
          'why': 'Stale',
        },
        <String, Object?>{
          'type': 'skip_session',
          'session': '2026-12-10/1',
          'owed': false,
          'why': 'Ill',
        },
        <String, Object?>{
          'type': 'write_off_owed',
          'owed': '2026-12-10/1',
          'why': 'Excused already',
        },
        <String, Object?>{
          'type': 'weekly_verdict',
          'week': '2026-11-30',
          'grade': 'D',
          'text': 'Half a week.',
        },
        <String, Object?>{
          'type': 'weekly_verdict',
          'week': '2026-11-30',
          'grade': 'C',
          'text': 'Again.',
        },
      ]);
      expect(_reasons(a), <String?>[
        'no_entry',
        null,
        'not_owed',
        null,
        'already_given',
      ]);
      expect(a.state.verdicts.single.grade, Grade.d);
    });

    test('a block numbers its re-tests; a new block keeps every result', () {
      Map<String, Object?> block(String title) => <String, Object?>{
        'type': 'set_block',
        'start': '2026-12-14',
        'weeks': 8,
        'goal': 'Run 5 km in under 30 minutes.',
        'phases': <Object?>[
          <String, Object?>{'weeks': 8, 'name': 'Build', 'focus': 'Run.'},
        ],
        'retests': <Object?>[
          <String, Object?>{
            'day': '2026-12-14',
            'title': title,
            'measure': 'minutes',
          },
        ],
        'why': 'Eight weeks.',
      };
      final Applied first = _apply(<Map<String, Object?>>[
        block('Timed 5 km'),
        <String, Object?>{
          'type': 'record_retest',
          'retest': 't1',
          'day': '2026-12-09',
          'value': 34.5,
        },
        <String, Object?>{
          'type': 'record_retest',
          'retest': 't1',
          'day': '2026-12-09',
          'value': 33,
        },
        <String, Object?>{
          'type': 'record_retest',
          'retest': 't9',
          'day': '2026-12-09',
          'value': 33,
        },
      ]);
      expect(_reasons(first), <String?>[
        null,
        null,
        'already_given',
        'no_retest',
      ]);
      expect(first.outcomes[1].summary, 'Recorded: Timed 5 km, 34:30');
      final Applied second = _apply(<Map<String, Object?>>[
        block('Timed 5 km again'),
      ], state: first.state);
      expect(second.state.block!.retests.single.id, 't2');
      expect(second.state.retestResults.single.value, 34.5);
      final CoachState back = CoachState.fromJson(second.state.toJson());
      expect(back.block!.retests.single.title, 'Timed 5 km again');
      expect(back.retestResults.single.title, 'Timed 5 km');
      expect(back.nextRetest, 3);
    });
  });

  group('notifications in the coach\'s words', () {
    test('notify sets the quiet notice or a check-in, never with a habit', () {
      final Applied a = _apply(<Map<String, Object?>>[
        <String, Object?>{'type': 'notify', 'text': 'Two days quiet. Move.'},
        <String, Object?>{
          'type': 'notify',
          'at': '2026-12-10T08:00',
          'text': 'Walk first thing.',
          'topic': 'session',
        },
        <String, Object?>{
          'type': 'notify',
          'at': '2026-12-10T08:00',
          'text': 'Walk before work.',
        },
        <String, Object?>{'type': 'notify', 'text': 'No beer tonight.'},
        <String, Object?>{'type': 'notify', 'text': 'Sleep 8 hours.'},
      ]);
      expect(_reasons(a), <String?>[
        null,
        null,
        null,
        'notice_habit',
        'notice_words',
      ]);
      expect(a.state.quietNotice, 'Two days quiet. Move.');
      expect(a.state.checkIns.single.text, 'Walk before work.');
      expect(a.state.checkIns.single.topic, CheckInTopic.general);
    });
  });

  group('purchases with a link', () {
    test('a link and price read, show in the summary and reach the card', () {
      final Applied a = _apply(<Map<String, Object?>>[
        <String, Object?>{
          'type': 'suggest_purchase',
          'item': 'A 16 kg kettlebell',
          'why': 'Outgrown the dumbbells.',
          'basis': 'RIR 0 at 12 kg.',
          'costLow': 40,
          'costHigh': 70,
          'currency': 'GBP',
          'url': 'https://shop.example.com/kb-16',
          'price': 54.99,
        },
      ]);
      final ActionOutcome o = a.outcomes.single;
      expect(
        o.summary,
        'Suggested: A 16 kg kettlebell, £54.99 at shop.example.com',
      );
      expect(o.link, 'https://shop.example.com/kb-16');
      final PurchaseRecord p = a.state.purchases.single;
      expect(
        PurchaseRecord.fromJson(p.toJson())!.suggestion.url,
        'https://shop.example.com/kb-16',
      );
    });
  });

  group('undo', () {
    final Map<String, Object?> move = <String, Object?>{
      'type': 'move_session',
      'session': '2026-12-10/1',
      'to': '2026-12-12',
    };
    final Map<String, Object?> note = <String, Object?>{
      'type': 'remember',
      'note': 'Hates lunges',
      'topic': 'preference',
    };

    test('takes back an action and only that one', () {
      final Applied a = _apply(<Map<String, Object?>>[move, note]);
      final String moveUndo = a.outcomes[0].undo!;
      final String noteUndo = a.outcomes[1].undo!;
      expect(moveUndo, isNot(noteUndo));
      final (CoachState back, String said) = undoAction(
        a.state,
        moveUndo,
        _now,
      );
      expect(said, a.outcomes[0].summary);
      expect(_refs(back), _refs(_state));
      expect(back.memory.single.note, 'Hates lunges');
      expect(back.undos.map((UndoRecord u) => u.id), <String>[noteUndo]);
      final (CoachState noNote, _) = undoAction(back, noteUndo, _now);
      expect(noNote.memory, isEmpty);
      expect(noNote.undos, isEmpty);
      expect(
        () => undoAction(noNote, noteUndo, _now),
        throwsA(isA<UndoRefused>()),
      );
    });

    test('is refused once something since has changed what it made', () {
      final Applied a = _apply(<Map<String, Object?>>[move]);
      final Applied b = _apply(<Map<String, Object?>>[
        <String, Object?>{
          'type': 'skip_session',
          'session': '2026-12-12/1',
          'owed': true,
          'why': 'Busy',
        },
      ], state: a.state);
      expect(_reasons(b), <String?>[null]);
      expect(
        () => undoAction(b.state, a.outcomes.single.undo!, _now),
        throwsA(
          isA<UndoRefused>().having(
            (UndoRefused r) => r.reason,
            'reason',
            'changed',
          ),
        ),
      );
    });

    test('a plan change lasts until midnight, a note a week', () {
      final Applied a = _apply(<Map<String, Object?>>[move, note]);
      final DateTime tomorrow = DateTime(2026, 12, 10, 8);
      expect(
        () => undoAction(a.state, a.outcomes[0].undo!, tomorrow),
        throwsA(isA<UndoRefused>()),
      );
      expect(
        undoAction(a.state, a.outcomes[1].undo!, tomorrow).$1.memory,
        isEmpty,
      );
      final CoachState stored = CoachState.fromJson(a.state.toJson());
      expect(stored.undos.length, 2);
      expect(undoAction(stored, a.outcomes[0].undo!, _now).$1.weeks.length, 1);
    });
  });

  // The kitchen and the plan are written as documents of their own, in
  // order, after the state; what is gone since the request is refused.
  group('the kitchen and the week\'s meals', () {
    LoggedKitchenItem item(
      String id,
      String name,
      KitchenPlace place,
      double? amount,
      KitchenUnit? unit,
    ) => LoggedKitchenItem(
      KitchenItem(
        name: name,
        place: place,
        amount: amount,
        unit: unit,
        at: DateTime(2026, 12, 1),
      ),
      id: id,
      createdAt: DateTime(2026, 12, 1),
    );
    Map<String, Object?> cooked(String name) => <String, Object?>{
      'slot': 'dinner',
      'name': name,
      'servings': 2,
      'per': <String, Object?>{
        'kcal': 780,
        'proteinG': 55,
        'carbG': 90,
        'fatG': 20,
        'fibreG': 7,
      },
      'minutes': 25,
      'ingredients': <Object?>[
        <String, Object?>{'name': 'Rice', 'amount': 150, 'unit': 'g'},
      ],
      'steps': <Object?>['Cook the rice.', 'Fry the chicken.', 'Serve.'],
    };
    Map<String, Object?> day(String d, String name) => <String, Object?>{
      'day': d,
      'offTarget': 'One meal planned.',
      'meals': <Object?>[cooked(name)],
    };
    const KitchenContext context = KitchenContext(
      targets: MealTargets(
        proteinLowG: 130,
        proteinAimLowG: 150,
        proteinAimHighG: 175,
        fatLowG: 41,
        fatHighG: 122,
      ),
      items: <String, bool>{'i1': true, 'i2': true, 'i3': true},
    );
    Applied run(
      List<Map<String, Object?>> actions, {
      List<LoggedMealPlan> plans = const <LoggedMealPlan>[],
      KitchenContext kitchen = context,
    }) {
      int id = 0;
      return applyActions(
        state: _state,
        actions: <CoachAction>[
          for (final Map<String, Object?> a in actions) CoachAction.read(a),
        ],
        menu: _menu,
        now: _now,
        table: const <ScheduledSession>[],
        logs: const <SessionLog>[],
        newMessageId: () => 'x${id++}',
        kitchenItems: <LoggedKitchenItem>[
          item('k1', 'Chicken thighs', KitchenPlace.fridge, 600, KitchenUnit.g),
          item('k2', 'Onion', KitchenPlace.cupboard, 3, KitchenUnit.item),
          item('k3', 'Milk', KitchenPlace.fridge, 1, KitchenUnit.item),
          item('k4', 'Peas', KitchenPlace.freezer, null, null),
        ],
        kitchenHandles: const <String, String>{
          'i1': 'k1',
          'i2': 'k2',
          'i3': 'k3',
        },
        mealPlans: plans,
        kitchen: kitchen,
        newKitchenId: () => 'n${id++}',
        newMealPlanId: () => 'p${id++}',
      );
    }

    test('a dish takes what it used, an item adds to its namesake, and a '
        'place set from a photo replaces it whole', () {
      final Applied a = run(<Map<String, Object?>>[
        <String, Object?>{
          'type': 'kitchen_use',
          'items': <Object?>[
            <String, Object?>{'item': 'i1', 'amount': 400},
            <String, Object?>{'item': 'i2', 'all': true},
          ],
        },
        <String, Object?>{
          'type': 'kitchen_add',
          'items': <Object?>[
            <String, Object?>{
              'name': 'milk',
              'place': 'fridge',
              'amount': 1,
              'unit': 'item',
            },
            <String, Object?>{
              'name': 'Rice',
              'place': 'cupboard',
              'amount': 1000,
              'unit': 'g',
            },
          ],
        },
        <String, Object?>{
          'type': 'kitchen_set',
          'place': 'freezer',
          'items': <Object?>[
            <String, Object?>{
              'name': 'Frozen peas',
              'amount': 900,
              'unit': 'g',
            },
          ],
        },
        <String, Object?>{
          'type': 'kitchen_use',
          'items': <Object?>[
            <String, Object?>{'item': 'i2', 'all': true},
          ],
        },
      ]);
      expect(_reasons(a), <String?>[null, null, null, 'no_item']);
      expect(
        a.outcomes.first.summary,
        'Used 400 g of Chicken thighs; Onion used up',
      );
      expect(
        <(String, bool, String?, double?)>[
          for (final KitchenWrite w in a.kitchen)
            (w.id, w.creates, w.entry?.name, w.entry?.amount),
        ],
        <(String, bool, String?, double?)>[
          ('k1', false, 'Chicken thighs', 200),
          ('k2', false, null, null),
          ('k3', false, 'Milk', 2),
          ('n0', true, 'Rice', 1000),
          ('k4', false, null, null),
          ('n1', true, 'Frozen peas', 900),
        ],
      );
    });

    test('a week\'s plan keeps its past days and replaces the rest in its '
        'own document; a new week gets one', () {
      final MealPlan stored = MealPlan.read(<String, Object?>{
        'weekStart': '2026-12-07',
        'kcal': 2300,
        'days': <Object?>[
          day('2026-12-08', 'Old past'),
          day('2026-12-10', 'Old future'),
        ],
      }, DateTime(2026, 12, 6))!;
      final Applied a = run(
        <Map<String, Object?>>[
          <String, Object?>{
            'type': 'set_meal_plan',
            'weekStart': '2026-12-07',
            'kcal': 2300,
            'days': <Object?>[
              day('2026-12-10', 'New'),
              day('2026-12-11', 'Newer'),
            ],
          },
          <String, Object?>{
            'type': 'set_meal_plan',
            'weekStart': '2026-12-14',
            'kcal': 2300,
            'days': <Object?>[day('2026-12-14', 'Next')],
          },
        ],
        plans: <LoggedMealPlan>[
          LoggedMealPlan(stored, id: 'plan1', createdAt: DateTime(2026, 12, 7)),
        ],
      );
      expect(_reasons(a), <String?>[null, null]);
      expect(
        a.mealPlans.map((MealPlanWrite w) => (w.id, w.creates)),
        <(String, bool)>[('plan1', false), ('p0', true)],
      );
      expect(
        a.mealPlans.first.plan.days.map((PlanDay d) => d.meals.single.name),
        <String>['Old past', 'New', 'Newer'],
      );
      expect(a.mealPlans.first.plan.at, _now);
      expect(
        a.outcomes.first.summary,
        'Meals planned for the week of 7 Dec: 2',
      );
    });

    test('from the kitchen alone, a plan may use what an add earlier in the '
        'reply put there, and is stamped with the request\'s currency', () {
      final KitchenContext alone = KitchenContext.fromJson(<String, Object?>{
        'targets': context.targets.toJson(),
        'currency': 'GBP',
        'buying': 'kitchen',
        'items': <Object?>[
          <String, Object?>{
            'id': 'i1',
            'name': 'Chicken thighs',
            'place': 'fridge',
          },
        ],
      })!;
      final Map<String, Object?> plan = <String, Object?>{
        'type': 'set_meal_plan',
        'weekStart': '2026-12-14',
        'kcal': 2300,
        'days': <Object?>[day('2026-12-14', 'Rice bowl')],
        'prices': <Object?>[
          <String, Object?>{'name': 'Rice', 'price': 1.2},
        ],
      };
      final Applied a = run(<Map<String, Object?>>[
        plan,
        <String, Object?>{
          'type': 'kitchen_add',
          'items': <Object?>[
            <String, Object?>{'name': 'rice', 'place': 'cupboard'},
          ],
        },
        plan,
      ], kitchen: alone);
      expect(_reasons(a), <String?>['kitchen_only', null, null]);
      expect(a.mealPlans.single.plan.currency, 'GBP');
      expect(a.mealPlans.single.plan.estimatedCost, 1.2);
    });
  });
}
