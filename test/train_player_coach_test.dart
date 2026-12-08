// The coach inside the session player (lib/train/player/live_coach.dart,
// player_coach_sheet.dart, the live routing in talk.dart): what the request
// says of the session under way, changes made to the run in place, the log's
// snapshot of what was served, and "too heavy", "my knee hurts" and "add a
// set" by voice. With a directory, also renders the player with the coach
// sheet open:
//   flutter test test/train_player_coach_test.dart --dart-define=RENDER_DIR=<dir>

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/say_it/speech.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/chat_page.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/coach/voice/coach_voice.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/live_coach.dart';
import 'package:tracker/train/player/player_coach_sheet.dart';
import 'package:tracker/train/player/player_effects.dart';
import 'package:tracker/train/player/session_player.dart';
import 'package:tracker/train/player/session_run.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/train_actions.dart';

import 'fakes.dart';
import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

final DateTime _now = DateTime(2026, 12, 8, 18);
final CoachMenu _menu = coachMenu(<Equipment>{Equipment.dumbbells});

const SessionSpec _spec = SessionSpec(
  kind: SessionKind.strength,
  title: 'Strength A',
  warmup: <StepSpec>[StepSpec(variant: 'warm-up', seconds: 60)],
  groups: <GroupSpec>[
    GroupSpec(
      steps: <StepSpec>[
        StepSpec(
          variant: 'goblet-squat-db',
          sets: 3,
          reps: '8-12',
          restSec: 90,
        ),
        StepSpec(variant: 'push-up', sets: 2, reps: '10', restSec: 60),
      ],
    ),
  ],
);

SessionPlan _plan() => planFromSnapshot(
  const SessionSnapshot(key: 'c-20261208-1', spec: _spec, minutes: 25),
  _menu,
);

final SessionRef _ref = SessionRef(DateTime(2026, 12, 8), 1);

final SwapExercise _toSplit = SwapExercise(
  session: _ref,
  from: 'goblet-squat-db',
  to: 'split-squat',
);

AdjustDose _sets(int sets, {int step = 1}) =>
    AdjustDose(session: _ref, step: step, sets: sets);

void main() {
  group('the run', () {
    test('steps know their place in the spec', () {
      final List<PlayerStep> steps = playerSteps(_plan());
      expect(steps.map((PlayerStep s) => s.slot).toSet(), <int>{0, 1, 2});
      expect(steps.first.part, 0);
      expect(steps.last.slot, 2);
    });

    test('a set added mid-block keeps the set under way', () {
      DateTime t = _now;
      final SessionRun run = SessionRun(playerSteps(_plan()), now: () => t);
      run.start();
      t = t.add(const Duration(seconds: 64));
      run.tick();
      expect(run.step.set, 1);
      expect(run.phase, PlayerPhase.waiting);
      final PlayerStep here = run.step;
      final LiveEdit edit = editLive(
        plan: _plan(),
        action: _sets(4),
        menu: _menu,
        ahead: <int>{1, 2},
      );
      run.revise(playerSteps(edit.plan!));
      expect(run.step.sets, 4);
      expect(run.step.set, 1);
      expect(run.phase, PlayerPhase.waiting);
      expect(run.index, 1);
      expect(identical(run.steps.first, playerSteps(_plan()).first), isFalse);
      expect(run.step.block, isNot(same(here.block)));
    });

    test('a rest under way keeps its clock when another step changes', () {
      DateTime t = _now;
      final SessionPlan plan = _plan();
      final SessionRun run = SessionRun(playerSteps(plan), now: () => t);
      run.start();
      t = t.add(const Duration(seconds: 64));
      run.tick();
      run.done();
      t = t.add(const Duration(seconds: 30));
      expect(run.step.kind, PlayerStepKind.rest);
      final LiveEdit edit = editLive(
        plan: plan,
        action: _sets(3, step: 2),
        menu: _menu,
        ahead: <int>{1, 2},
      );
      run.revise(playerSteps(edit.plan!));
      expect(run.step.kind, PlayerStepKind.rest);
      expect(run.remaining, const Duration(seconds: 60));
      final LiveEdit more = editLive(
        plan: edit.plan!,
        action: _sets(4),
        menu: _menu,
        ahead: <int>{1, 2},
      );
      run.revise(playerSteps(more.plan!));
      expect(run.step.kind, PlayerStepKind.rest);
      expect(run.remaining, const Duration(seconds: 60));
      expect(run.nextStep!.sets, 4);
    });

    test('every table session reads within the server’s bounds', () {
      final TrainingProfile profile = TrainingProfile(
        weekSetAt: DateTime(2026, 11, 30),
        startedOn: DateTime(2026, 11, 30),
        birthYear: 1990,
        startWeek: 1,
        weekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
        equipment: Equipment.values.toSet(),
      );
      int checked = 0;
      for (final int week in <int>[1, 4, 8, 12]) {
        for (final ScheduledSession s in upcoming(
          profile: profile.copyWith(startWeek: week),
          logs: const <SessionLog>[],
          readiness: const Readiness.unknown(),
          now: _now,
          days: 7,
        )) {
          if (snapshotOf(s.plan) == null) continue;
          final SessionRun run = SessionRun(
            playerSteps(s.plan),
            now: () => _now,
          );
          run.start();
          while (true) {
            final Map<String, Object?> j = liveJson(
              ref: '2026-12-08/1',
              plan: s.plan,
              run: run,
            )!;
            checked++;
            expect(j['step'], inInclusiveRange(0, 19));
            expect(
              SessionSpec.fromJson(j['spec']),
              isNotNull,
              reason: s.plan.key,
            );
            for (final String k in <String>['set', 'sets']) {
              if (j[k] != null) expect(j[k], inInclusiveRange(1, 6));
            }
            for (final String k in <String>['round', 'rounds']) {
              if (j[k] != null) expect(j[k], inInclusiveRange(1, 12));
            }
            for (final Object? d in j['done']! as List<Object?>) {
              expect(
                (d! as Map<String, Object?>)['step'],
                inInclusiveRange(0, 19),
              );
            }
            if (run.finished) break;
            run.next();
          }
        }
      }
      expect(checked, greaterThan(50));
    });

    test('fewer sets than done moves on to the next exercise', () {
      DateTime t = _now;
      final SessionPlan plan = _plan();
      final SessionRun run = SessionRun(playerSteps(plan), now: () => t);
      run.start();
      t = t.add(const Duration(seconds: 64));
      run.tick();
      run.done();
      run.next();
      expect(run.step.set, 2);
      final LiveEdit edit = editLive(
        plan: plan,
        action: _sets(1),
        menu: _menu,
        ahead: <int>{1, 2},
      );
      run.revise(playerSteps(edit.plan!));
      expect(run.step.block.variant, 'push-up');
      expect(run.step.set, 1);
    });

    test('a change with nothing left ends the session', () {
      DateTime t = _now;
      const SessionSpec one = SessionSpec(
        kind: SessionKind.strength,
        title: 'Short',
        groups: <GroupSpec>[
          GroupSpec(
            steps: <StepSpec>[
              StepSpec(variant: 'push-up', sets: 2, reps: '10', restSec: 60),
            ],
          ),
        ],
      );
      final SessionPlan plan = planFromSnapshot(
        const SessionSnapshot(key: 'c-1', spec: one, minutes: 5),
        _menu,
      );
      final SessionRun run = SessionRun(playerSteps(plan), now: () => t);
      run.start();
      run.done();
      run.next();
      expect(run.step.set, 2);
      final LiveEdit edit = editLive(
        plan: plan,
        action: _sets(1, step: 0),
        menu: _menu,
        ahead: <int>{0},
      );
      run.revise(playerSteps(edit.plan!));
      expect(run.finished, isTrue);
    });
  });

  group('the coach’s changes', () {
    test('a swap changes only the steps ahead and is checked', () {
      final LiveEdit edit = editLive(
        plan: _plan(),
        action: _toSplit,
        menu: _menu,
        ahead: <int>{1, 2},
      );
      expect(edit.summary, 'Swapped Goblet squat for Split squat');
      expect(edit.plan!.groups.single.blocks.first.variant, 'split-squat');
      expect(edit.plan!.groups.single.blocks.first.sets, 3);
      expect(
        editLive(
          plan: _plan(),
          action: _toSplit,
          menu: _menu,
          ahead: <int>{2},
        ).reason,
        'done_already',
      );
      expect(
        editLive(
          plan: _plan(),
          action: SwapExercise(session: _ref, from: 'lunge', to: 'split-squat'),
          menu: _menu,
          ahead: <int>{1, 2},
        ).reason,
        'not_in_session',
      );
      expect(
        editLive(
          plan: _plan(),
          action: _sets(4, step: 9),
          menu: _menu,
          ahead: <int>{1, 2},
        ).reason,
        'no_step',
      );
    });

    test('the request says where the person is and what is done', () {
      DateTime t = _now;
      final SessionPlan plan = _plan();
      final SessionRun run = SessionRun(playerSteps(plan), now: () => t);
      run.start();
      t = t.add(const Duration(seconds: 64));
      run.tick();
      run.done();
      run.next();
      final Map<String, Object?> json = liveJson(
        ref: '2026-12-08/1',
        plan: plan,
        run: run,
      )!;
      expect(json['step'], 1);
      expect(json['set'], 2);
      expect(json['sets'], 3);
      expect(json['state'], 'working');
      expect(json['done'], <Map<String, Object?>>[
        <String, Object?>{'step': 0, 'sets': 1},
        <String, Object?>{'step': 1, 'sets': 1},
      ]);
      expect(SessionSpec.fromJson(json['spec']), isNotNull);
    });

    test('the log keeps what the player served', () {
      final SessionPlan opened = _plan();
      final ScheduledSession session = ScheduledSession(
        plan: opened,
        at: _now,
        ref: '2026-12-08/1',
      );
      final SessionPlan served = editLive(
        plan: opened,
        action: _toSplit,
        menu: _menu,
        ahead: <int>{1, 2},
      ).plan!;
      servedInPlayer[opened] = served;
      final SessionLog log = loggedSession(
        id: 'l',
        session: session,
        outcome: SessionOutcome.partial,
        now: _now,
      );
      expect(log.sessionKey, 'c-20261208-1');
      expect(log.served!.spec.steps.map((StepSpec s) => s.variant), <String>[
        'warm-up',
        'split-squat',
        'push-up',
      ]);
    });
  });

  test(
    'a turn from the player sends the session and routes its changes',
    () async {
      final _Store store = _Store(const CoachState());
      final List<Map<String, Object?>> sent = <Map<String, Object?>>[];
      final _Live live = _Live(_plan());
      final ProviderContainer c = ProviderContainer(
        overrides: <Override>[
          ..._turnOverrides(store),
          coachCallProvider.overrideWithValue((
            Map<String, Object?> data,
            Duration _,
          ) async {
            sent.add(data);
            final String ref =
                (data['live']! as Map<String, Object?>)['ref']! as String;
            return <String, Object?>{
              'reason': 'ok',
              'reply': <String, Object?>{
                'message': 'Split squats instead. Easy on the knee.',
                'actions': <Object?>[
                  <String, Object?>{
                    'type': 'swap_exercise',
                    'session': ref,
                    'from': 'goblet-squat-db',
                    'to': 'split-squat',
                  },
                  <String, Object?>{
                    'type': 'remember',
                    'note': 'Knee hurts on goblet squats.',
                    'topic': 'injury',
                  },
                  <String, Object?>{'type': 'end_session', 'why': 'Enough.'},
                ],
              },
            };
          }),
        ],
      );
      addTearDown(c.dispose);
      c.listen(userProvider, (_, _) {});
      await c.read(userProvider.future);
      final TalkResult result = await withClock(
        Clock.fixed(_now),
        () => c
            .read(coachTalkProvider)
            .turn(
              TurnAsk(
                triggers: const <CoachTrigger>[CoachTrigger.message],
                text: 'My knee hurts on these.',
                live: live,
              ),
            ),
      );
      expect(result.ok, isTrue);
      final Map<String, Object?> asked =
          sent.single['live']! as Map<String, Object?>;
      expect(asked['ref'], matches(RegExp(r'^2026-12-08/\d+$')));
      expect(asked['step'], 1);
      expect(live.applied.map((CoachAction a) => a.type), <String>[
        'swap_exercise',
        'end_session',
      ]);
      expect(store.state.memory.single.note, 'Knee hurts on goblet squats.');
      expect(
        store.messages.last.outcomes.map((ActionOutcome o) => o.type),
        <String>['swap_exercise', 'remember', 'end_session'],
      );
      expect(
        store.messages.last.outcomes.every((ActionOutcome o) => o.applied),
        isTrue,
      );
    },
  );

  test('a turn names today’s session by its own ref', () async {
    final _Store store = _Store(const CoachState());
    final TrainingProfile profile = TrainingProfile(
      weekSetAt: DateTime(2026, 11, 30),
      startedOn: DateTime(2026, 11, 30),
      birthYear: 1990,
      startWeek: 3,
      weekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
      equipment: const <Equipment>{Equipment.dumbbells},
    );
    final ScheduledSession today = upcoming(
      profile: profile,
      logs: const <SessionLog>[],
      readiness: const Readiness.unknown(),
      now: _now,
      days: 1,
    ).firstWhere((ScheduledSession s) => s.ref != null);
    final _Live live = _Live(today.plan);
    final List<Map<String, Object?>> sent = <Map<String, Object?>>[];
    final ProviderContainer c = ProviderContainer(
      overrides: <Override>[
        ..._turnOverrides(store, profile: profile),
        coachCallProvider.overrideWithValue((
          Map<String, Object?> data,
          Duration _,
        ) async {
          sent.add(data);
          return <String, Object?>{
            'reason': 'ok',
            'reply': <String, Object?>{
              'message': 'One more set.',
              'actions': <Object?>[
                <String, Object?>{
                  'type': 'adjust_dose',
                  'session': today.ref,
                  'step': 1,
                  'sets': 4,
                },
              ],
            },
          };
        }),
      ],
    );
    addTearDown(c.dispose);
    c.listen(userProvider, (_, _) {});
    await c.read(userProvider.future);
    await withClock(
      Clock.fixed(_now),
      () => c
          .read(coachTalkProvider)
          .turn(
            TurnAsk(
              triggers: const <CoachTrigger>[CoachTrigger.message],
              text: 'Add a set.',
              live: live,
            ),
          ),
    );
    expect((sent.single['live']! as Map<String, Object?>)['ref'], today.ref);
    expect(live.applied.single.type, 'adjust_dose');
    expect(store.state.weeks, isEmpty);
  });

  group('the player', () {
    setUpAll(loadRenderFonts);

    testWidgets('“too heavy”, a knee and another set, by voice', (
      WidgetTester tester,
    ) async {
      final _Rig rig = _Rig();
      await rig.pump(tester);
      await tester.tap(find.text(SessionPlayerPage.startLabel));
      await tester.pump(const Duration(seconds: 64));
      expect(find.text('1/3'), findsOneWidget);

      await tester.tap(find.byTooltip(SessionPlayerPage.coachTooltip));
      await _settle(tester);
      expect(find.byType(PlayerCoachSheet), findsOneWidget);
      expect(rig.speech.listens, <bool>[true]);

      for (final String said in <String>[
        'This is too heavy',
        'My knee hurts on these',
        'Add a set',
      ]) {
        rig.speech.hear(said);
        await tester.pump(const Duration(milliseconds: 1600));
        await tester.pump();
        await tester.pump();
      }
      expect(rig.asked, <String>[
        'This is too heavy',
        'My knee hurts on these',
        'Add a set',
      ]);
      expect(rig.speech.spoken, hasLength(3));

      await tester.tap(find.byTooltip(PlayerCoachSheet.closeTooltip));
      await _settle(tester);
      expect(find.text('Split squat'), findsOneWidget);
      final StepSpec served = snapshotOf(
        servedInPlayer[rig.opened]!,
      )!.spec.steps[1];
      expect(
        (served.variant, served.sets, served.reps),
        ('split-squat', 4, '10'),
      );
      expect(find.text('1/4'), findsOneWidget);
      expect(find.textContaining('10 reps'), findsOneWidget);
    });

    testWidgets('the coach ending it leaves a partial session to log', (
      WidgetTester tester,
    ) async {
      final _Rig rig = _Rig()
        ..script = <CoachAction>[const EndSession(why: 'Enough.')];
      SessionOutcome? popped;
      await rig.pump(tester, onPop: (SessionOutcome? o) => popped = o);
      await tester.tap(find.text('open'));
      await _settle(tester);
      await tester.tap(find.text(SessionPlayerPage.startLabel));
      await tester.pump();
      await tester.tap(find.byTooltip(SessionPlayerPage.coachTooltip));
      await _settle(tester);
      await tester.tap(find.text('Something hurts'));
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byTooltip(PlayerCoachSheet.closeTooltip));
      await _settle(tester);
      expect(find.text(SessionPlayerPage.endedTitle), findsOneWidget);
      await tester.tap(find.text(SessionPlayerPage.logLabel));
      await _settle(tester);
      expect(popped, SessionOutcome.partial);
    });

    for (final (String name, Brightness b, bool wide)
        in <(String, Brightness, bool)>[
          ('light', Brightness.light, false),
          ('dark', Brightness.dark, false),
          ('wide', Brightness.light, true),
        ]) {
      testWidgets('renders the sheet open ($name)', (
        WidgetTester tester,
      ) async {
        final _Rig rig = _Rig();
        final GlobalKey frame = GlobalKey();
        await rig.pump(tester, frame: frame, brightness: b, wide: wide);
        await tester.tap(find.text(SessionPlayerPage.startLabel));
        await tester.pump(const Duration(seconds: 64));
        await tester.tap(find.byTooltip(SessionPlayerPage.coachTooltip));
        await _settle(tester);
        rig.speech.hear('My knee hurts on these');
        await tester.pump(const Duration(milliseconds: 1600));
        await tester.pump();
        await tester.pump();
        expect(
          find.byType(CoachThreadBubble, skipOffstage: false),
          findsNWidgets(2),
        );
        expect(
          find.text('My knee hurts on these', skipOffstage: false),
          findsOneWidget,
        );
        if (_dir.isNotEmpty) {
          await _shoot(tester, frame, 'player-coach-$name');
        }
        expect(tester.takeException(), isNull);
      });
    }
  });
}

class _Live implements LiveTurn {
  _Live(this.plan);

  @override
  final SessionPlan plan;
  final List<CoachAction> applied = <CoachAction>[];

  @override
  Map<String, Object?>? toJson(String ref) => <String, Object?>{
    'ref': ref,
    'spec': snapshotOf(plan)!.spec.toJson(),
    'step': 1,
    'state': 'working',
  };

  @override
  ActionOutcome apply(CoachAction action, CoachMenu menu) {
    applied.add(action);
    return ActionOutcome(type: action.type, applied: true);
  }
}

class _Speech implements CoachSpeech {
  StreamController<String>? words;
  final List<bool> listens = <bool>[];
  final List<String> spoken = <String>[];

  void hear(String w) => words!.add(w);

  @override
  Future<bool> available() async => true;

  @override
  Future<bool> requestAccess() async => true;

  @override
  Stream<String> listen({bool talk = false}) {
    unawaited(words?.close());
    listens.add(talk);
    return (words = StreamController<String>()).stream;
  }

  @override
  Future<void> stop() async {
    final StreamController<String>? w = words;
    words = null;
    await w?.close();
  }

  @override
  Future<bool> speak(String text, {bool talk = false}) async {
    spoken.add(text);
    return true;
  }

  @override
  Future<void> stopSpeaking() async {}
}

final NotifierProvider<_Thread, List<StoredMessage>> _thread =
    NotifierProvider<_Thread, List<StoredMessage>>(_Thread.new);

class _Thread extends Notifier<List<StoredMessage>> {
  @override
  List<StoredMessage> build() => const <StoredMessage>[];

  void add(MessageRole role, String text) => state = <StoredMessage>[
    StoredMessage(
      'm${state.length}',
      CoachMessage(role: role, at: clock.now(), text: text),
    ),
    ...state,
  ];
}

// A turn as the coach would answer each phrase: an easier variant, then a
// knee-friendly one, then a fourth set, each made through the live turn.
class _Talk extends CoachTalk {
  _Talk(super.ref, this.rig);

  final _Rig rig;

  @override
  Future<TalkResult> turn(
    TurnAsk ask, {
    CoachTrigger? retryOf,
    CoachState? written,
  }) async {
    final _Thread thread = ref.read(_thread.notifier);
    final String text = ask.text!;
    rig.asked.add(text);
    thread.add(MessageRole.person, text);
    final String ref0 = '${SessionRef(startOfDay(clock.now()), 1)}';
    final List<CoachAction> actions =
        rig.script ??
        switch (text.toLowerCase()) {
          final String t when t.contains('heavy') => <CoachAction>[
            AdjustDose(session: SessionRef.parse(ref0)!, step: 1, reps: '10'),
          ],
          final String t when t.contains('knee') => <CoachAction>[
            SwapExercise(
              session: SessionRef.parse(ref0)!,
              from: 'goblet-squat-db',
              to: 'split-squat',
            ),
          ],
          final String t when t.contains('set') => <CoachAction>[
            AdjustDose(session: SessionRef.parse(ref0)!, step: 1, sets: 4),
          ],
          _ => const <CoachAction>[],
        };
    ask.live!.toJson(ref0);
    final List<ActionOutcome> outcomes = <ActionOutcome>[
      for (final CoachAction a in actions) ask.live!.apply(a, _menu),
    ];
    rig.outcomes.addAll(outcomes);
    thread.add(MessageRole.coach, switch (text.toLowerCase()) {
      final String t when t.contains('knee') =>
        'Split squats instead. Front knee over the toes, slow down.',
      final String t when t.contains('set') => 'Fourth set added. Same weight.',
      _ => 'Ten reps a set. Leave two in the tank.',
    });
    return const TalkResult.ok();
  }
}

class _Rig {
  final _Speech speech = _Speech();
  final List<String> asked = <String>[];
  final List<ActionOutcome> outcomes = <ActionOutcome>[];
  List<CoachAction>? script;
  final SessionPlan opened = _plan();

  Future<void> pump(
    WidgetTester tester, {
    GlobalKey? frame,
    Brightness brightness = Brightness.light,
    void Function(SessionOutcome?)? onPop,
    bool wide = false,
  }) async {
    tester.view
      ..physicalSize = wide ? const Size(2560, 1600) : const Size(1170, 2532)
      ..devicePixelRatio = wide ? 2 : 3;
    addTearDown(tester.view.reset);
    tester.binding.platformDispatcher.platformBrightnessTestValue = brightness;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    addTearDown(
      tester.binding.platformDispatcher.clearPlatformBrightnessTestValue,
    );
    final Widget player = SessionPlayerPage(
      plan: opened,
      effects: PlayerEffects.none,
      coach: true,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          coachSpeechProvider.overrideWithValue(speech),
          coachCanListenProvider.overrideWith((Ref ref) async => true),
          coachMessagesProvider.overrideWith(
            (Ref ref) => AsyncData<List<StoredMessage>>(ref.watch(_thread)),
          ),
          coachTalkProvider.overrideWith((Ref ref) => _Talk(ref, this)),
          coachCallProvider.overrideWithValue(
            (Map<String, Object?> _, Duration _) async => null,
          ),
          offlineProvider.overrideWith((Ref ref) => Stream<bool>.value(false)),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: appTheme(Brightness.light),
          darkTheme: appTheme(Brightness.dark),
          builder: (BuildContext context, Widget? child) =>
              RepaintBoundary(key: frame, child: child),
          home: onPop == null
              ? player
              : Builder(
                  builder: (BuildContext context) => TextButton(
                    onPressed: () async => onPop(
                      await Navigator.of(context).push<SessionOutcome>(
                        MaterialPageRoute<SessionOutcome>(
                          builder: (_) => player,
                        ),
                      ),
                    ),
                    child: const Text('open'),
                  ),
                ),
        ),
      ),
    );
    await tester.pump();
  }
}

List<Override> _turnOverrides(
  _Store store, {
  TrainingProfile? profile,
}) => <Override>[
  userProvider.overrideWith((ref) => Stream<User?>.value(FakeUser('someone'))),
  coachStoreProvider.overrideWithValue(store),
  coachStateProvider.overrideWithValue(AsyncData<CoachState?>(store.state)),
  coachMessagesProvider.overrideWithValue(
    const AsyncData<List<StoredMessage>>(<StoredMessage>[]),
  ),
  trainingProfileProvider.overrideWithValue(
    AsyncData<TrainingProfile?>(
      profile ??
          TrainingProfile(
            weekSetAt: DateTime(2026, 11, 30),
            startedOn: DateTime(2026, 11, 30),
            birthYear: 1990,
            startWeek: 1,
            equipment: const <Equipment>{Equipment.dumbbells},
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
];

class _NoDistance implements WorkoutDistanceSource {
  @override
  Future<double?> workoutKm(DateTime since) async => null;
}

class _Store implements CoachStore {
  _Store(this.state);

  CoachState state;
  final List<CoachMessage> messages = <CoachMessage>[];
  int _ids = 0;

  @override
  Stream<CoachState?> watchState(String uid) =>
      Stream<CoachState?>.value(state);

  @override
  Future<CoachState> update(
    String uid,
    CoachState Function(CoachState current) change,
  ) async => state = change(state).copyWith(rev: state.rev + 1);

  @override
  Stream<List<StoredMessage>> watchMessages(String uid, {int limit = 50}) =>
      Stream<List<StoredMessage>>.value(const <StoredMessage>[]);

  @override
  Future<CoachMessage?> readMessage(String id) async => null;

  @override
  String newMessageId() => 'm${_ids++}';

  @override
  Future<String> addMessage(
    String uid,
    CoachMessage message, {
    String? id,
  }) async {
    messages.add(message);
    return id ?? newMessageId();
  }

  @override
  Future<void> forget(String uid) async {}
}

// The run's clock and the figures keep frames coming, so no pumpAndSettle.
Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _shoot(
  WidgetTester tester,
  GlobalKey frame,
  String name,
) => tester.runAsync(() async {
  final ui.Image image =
      await (frame.currentContext!.findRenderObject()! as RenderRepaintBoundary)
          .toImage(pixelRatio: 2);
  final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
  await Directory(_dir).create(recursive: true);
  await File('$_dir/$name.png').writeAsBytes(png!.buffer.asUint8List());
});
