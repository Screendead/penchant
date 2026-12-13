import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/app_lock/app_lock.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/chat_page.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/siri.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/player_cues.dart';
import 'package:tracker/train/player/player_views.dart';
import 'package:tracker/train/player/session_run.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/rewards/standing_widget.dart';

import 'fake_sealer.dart';
import 'fakes.dart';
import 'train_player_harness.dart';

const SessionPlan _strength = SessionPlan(
  key: 'n-w05-str-a',
  kind: SessionKind.strength,
  title: 'Strength A',
  minutes: 10,
  groups: <BlockGroup>[
    BlockGroup(
      blocks: <Block>[
        Block(
          name: 'Goblet squat 2×8–12',
          sets: 2,
          reps: '8–12',
          restSeconds: 60,
          figure: 'squat',
        ),
      ],
    ),
  ],
);

const SessionPlan _intervals = SessionPlan(
  key: 'n-w10-int',
  kind: SessionKind.intervals,
  title: '2×1 intervals',
  minutes: 5,
  warmup: <Block>[Block(name: 'Warm-up', duration: Duration(minutes: 1))],
  groups: <BlockGroup>[
    BlockGroup(
      iterations: 2,
      blocks: <Block>[
        Block(name: 'Hard pace', duration: Duration(minutes: 1)),
        Block(name: 'Easy pace', duration: Duration(minutes: 1)),
      ],
    ),
  ],
);

final TrainingProfile _profile = TrainingProfile(
  weekSetAt: DateTime(2026, 12),
  startWeek: 1,
  startedOn: DateTime(2026, 12),
  birthYear: 1990,
  bodyKg: 90,
);

class _FakeTalk extends CoachTalk {
  _FakeTalk(super.ref, this.asks);

  final List<TurnAsk> asks;

  @override
  Future<TalkResult> turn(
    TurnAsk ask, {
    CoachTrigger? retryOf,
    CoachState? written,
  }) async {
    asks.add(ask);
    return const TalkResult.ok();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final DateTime t0 = DateTime(2026, 12, 8, 7);

  group('the player outside the app', () {
    test('step changes ahead add each lead-in and stop at 15 minutes', () {
      DateTime now = t0;
      final SessionRun run = SessionRun(
        playerSteps(_intervals),
        now: () => now,
      );
      expect(run.changesAhead(PlayerCues.alertsAhead), isEmpty);
      run.start();
      // Lead-in 3 s, then each 1-minute step after its own lead-in.
      final List<({DateTime at, int step})> ahead = run.changesAhead(
        PlayerCues.alertsAhead,
      );
      expect(ahead.map((c) => c.at.difference(t0).inSeconds).toList(), <int>[
        63,
        126,
        189,
        252,
        315,
      ]);
      expect(ahead.last.step, run.steps.length);
      expect(run.changesAhead(const Duration(minutes: 2)), hasLength(1));
      now = t0.add(const Duration(seconds: 10));
      run.pause();
      expect(run.changesAhead(PlayerCues.alertsAhead), isEmpty);
    });

    test('"Still going?" comes 30 minutes past a last step that runs on', () {
      DateTime now = t0;
      final SessionRun run = SessionRun(
        playerSteps(_intervals),
        runsOn: true,
        now: () => now,
      )..start();
      final DateTime due = t0.add(
        const Duration(seconds: 315) + stillGoingAfter,
      );
      expect(stillGoingAt(run), isNull);
      now = t0.add(const Duration(seconds: 260));
      run.tick();
      expect(stillGoingAt(run), due);
      now = t0.add(const Duration(seconds: 400));
      run.tick();
      expect(run.over, isTrue);
      expect(stillGoingAt(run), due);
      run.pause();
      expect(stillGoingAt(run), isNull);
      now = now.add(const Duration(minutes: 1));
      run.resume();
      expect(stillGoingAt(run), due.add(const Duration(minutes: 1)));
      run.finish();
      expect(stillGoingAt(run), isNull);

      now = t0;
      final SessionRun snack = SessionRun(
        playerSteps(_intervals),
        now: () => now,
      )..start();
      now = t0.add(const Duration(seconds: 260));
      snack.tick();
      expect(stillGoingAt(snack), isNull);
    });

    test(
      'the Watch is sent the steps ahead on the same clock as the alerts',
      () {
        DateTime now = t0;
        final SessionRun run = SessionRun(
          playerSteps(_intervals),
          now: () => now,
        )..start();
        final LiveCue cue = liveCue(run)!;
        expect(cue.step, '0.0');
        expect(cue.sayNow, 'Warm-up');
        // Where the Watch puts each step's start (TrainCue.shown): the cue's
        // end, then each step's lead-in and length in turn.
        DateTime at = cue.endsAt!;
        final List<int> starts = <int>[];
        for (final LiveStep s in cue.ahead) {
          starts.add(at.difference(t0).inSeconds);
          at = at.add(Duration(seconds: s.lead + s.seconds!));
        }
        final List<({DateTime at, int step})> changes = run.changesAhead(
          PlayerCues.alertsAhead,
        );
        expect(starts, <int>[
          for (final c in changes.take(cue.ahead.length))
            c.at.difference(t0).inSeconds,
        ]);
        expect(cue.ahead.map((LiveStep s) => s.step), <String>[
          '1.0',
          '2.0',
          '3.0',
          '4.0',
        ]);
        expect(cue.ahead.first.saySoon, 'Hard pace next, 1 minute');
        expect(cue.ahead.first.sayNow, 'Hard pace');
        expect(cue.more, isFalse);
        expect(spokenSoonAfter(cue), 'Hard pace next, 1 minute');
        expect(liveAhead(run, max: 2).more, isTrue);

        // A strength session's steps stop at the next set, which waits for
        // Done, and its words name the set and reps.
        now = t0;
        final SessionRun lift = SessionRun(
          playerSteps(_strength),
          now: () => now,
        )..start();
        expect(liveCue(lift)!.ahead, isEmpty);
        expect(liveCue(lift)!.sayNow, 'Goblet squat, set 1 of 2');
        lift.done();
        final LiveCue rest = liveCue(lift)!;
        expect(rest.sayNow, 'Rest, 1 minute');
        expect(rest.ahead, hasLength(1));
        expect(rest.ahead.single.seconds, isNull);
        expect(
          rest.ahead.single.saySoon,
          'Goblet squat next, set 2 of 2, 8 to 12 reps',
        );
        expect(spokenLength(const Duration(seconds: 90)), '1 minute 30');
      },
    );

    test('a rest is cued with its next set, and the alerts stop there', () {
      DateTime now = t0;
      final SessionRun run = SessionRun(playerSteps(_strength), now: () => now);
      expect(sessionCue(run, 'Strength A'), isNull);
      run.start();
      expect(
        sessionCue(run, 'Strength A'),
        const SessionCue(
          title: 'Strength A',
          step: 'Goblet squat',
          detail: 'Set 1 of 2',
          next: 'Then: rest 1 min',
          over: 'Now: rest 1 min',
        ),
      );
      expect(stepAlerts(run, 'Strength A'), isEmpty);
      now = t0.add(const Duration(seconds: 40));
      run.done();
      final SessionCue rest = sessionCue(run, 'Strength A')!;
      expect(rest.step, 'Rest');
      expect(rest.detail, isNull);
      expect(rest.next, 'Then: Goblet squat, set 2 of 2');
      expect(rest.over, 'Now: Goblet squat, set 2 of 2');
      expect(rest.from, now);
      expect(rest.ends, now.add(const Duration(seconds: 60)));
      expect(stepAlerts(run, 'Strength A'), <StepAlert>[
        StepAlert(
          at: now.add(const Duration(seconds: 60)),
          title: 'Goblet squat',
          body: 'Set 2 of 2',
        ),
      ]);
      now = now.add(const Duration(seconds: 20));
      run.pause();
      final SessionCue paused = sessionCue(run, 'Strength A')!;
      expect(paused.detail, 'Paused');
      expect(paused.left, 40);
      expect(paused.ends, isNull);
    });

    testWidgets('the player shows, alerts and ends through its channel', (
      WidgetTester tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      const MethodChannel channel = MethodChannel('test/cues');
      final List<MethodCall> calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        MethodCall call,
      ) async {
        calls.add(call);
        return null;
      });
      // No Watch: with one following, it taps each step itself and the
      // alerts are not set.
      final PlayerRig rig = PlayerRig(plan: _intervals)
        ..t = t0
        ..live.available = LiveAvailability.noWatch;
      await rig.open(tester, cues: const PlayerCues(channel));
      expect(calls, isEmpty);
      await tester.tap(find.text(PlayerViews.startLabel));
      await tester.pump();
      expect(calls.map((MethodCall c) => c.method), <String>['sessionCue']);
      final Map<Object?, Object?> shown =
          calls.single.arguments as Map<Object?, Object?>;
      expect(shown['step'], 'Warm-up');
      expect(shown['detail'], 'Get ready');
      expect(
        shown['ends'],
        t0.add(const Duration(seconds: 63)).millisecondsSinceEpoch,
      );

      calls.clear();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      expect(calls.map((MethodCall c) => c.method), <String>['stepAlerts']);
      final List<Object?> alerts =
          (calls.single.arguments as Map<Object?, Object?>)['alerts']!
              as List<Object?>;
      expect(alerts, hasLength(5));
      expect((alerts.first! as Map<Object?, Object?>)['title'], 'Hard pace');
      // The last step runs on past its planned time: its end is not the
      // session's.
      expect(
        (alerts.last! as Map<Object?, Object?>)['title'],
        'Time’s up: keep going',
      );

      calls.clear();
      rig.t = t0.add(const Duration(seconds: 70));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(calls.map((MethodCall c) => c.method), <String>[
        'stepAlerts',
        'sessionCue',
      ]);
      expect(
        (calls.first.arguments as Map<Object?, Object?>)['alerts'],
        isEmpty,
      );
      expect(
        (calls.last.arguments as Map<Object?, Object?>)['step'],
        'Hard pace',
      );

      calls.clear();
      await tester.pumpWidget(const SizedBox());
      expect(calls.map((MethodCall c) => c.method), <String>['sessionEnd']);
    });
  });

  group('tell my coach', () {
    List<Override> ready({
      bool allowed = true,
      bool keyLoaded = true,
      AsyncValue<TrainingProfile?>? profile,
    }) => <Override>[
      trainingProfileProvider.overrideWithValue(
        profile ?? AsyncData<TrainingProfile?>(_profile),
      ),
      sessionLogsProvider.overrideWithValue(
        const AsyncData<List<SessionLog>>(<SessionLog>[]),
      ),
      coachCallProvider.overrideWithValue((_, _) async => null),
      userProvider.overrideWith((ref) => Stream<User?>.value(FakeUser('a'))),
      userProfileProvider.overrideWith(
        (ref) => Stream<User?>.value(FakeUser('a')),
      ),
      claudeAllowedProvider.overrideWithValue(allowed),
      appLockSavedProvider.overrideWithValue(false),
      sealerProvider.overrideWithValue(keyLoaded ? FakeSealer() : null),
      coachWordsSupportedProvider.overrideWithValue(true),
      coachWordsChannelProvider.overrideWithValue(
        const CoachWordsChannel(MethodChannel('test/coach_words')),
      ),
    ];

    Future<ProviderContainer> containerWith(List<Override> overrides) async {
      final ProviderContainer c = ProviderContainer(overrides: overrides);
      addTearDown(c.dispose);
      c.listen(coachWordsReadyProvider, (_, _) {});
      c.listen(userProvider, (_, _) {});
      c.listen(userProfileProvider, (_, _) {});
      await Future<void>.delayed(Duration.zero);
      return c;
    }

    test('words from Siri are taken once and sent when ready', () async {
      final List<String> pending = <String>['  Missed Tuesday  '];
      const MethodChannel channel = MethodChannel('test/coach_words');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (MethodCall call) async =>
                pending.isEmpty ? null : pending.removeAt(0),
          );
      final ProviderContainer c = await containerWith(ready());
      c.listen(coachWordsListenerProvider, (_, _) {});
      await Future<void>.delayed(Duration.zero);
      expect(c.read(coachWordsReadyProvider), (
        words: 'Missed Tuesday',
        outcome: CoachWordsOutcome.send,
      ));
      expect(pending, isEmpty);
    });

    test('waits for the training profile; with none, sends nothing', () async {
      final ProviderContainer loading = await containerWith(
        ready(profile: const AsyncLoading<TrainingProfile?>()),
      );
      loading.read(pendingCoachWordsProvider.notifier).request('Hello');
      expect(loading.read(coachWordsReadyProvider), isNull);

      final ProviderContainer none = await containerWith(
        ready(profile: const AsyncData<TrainingProfile?>(null)),
      );
      none.read(pendingCoachWordsProvider.notifier).request('Hello');
      expect(
        none.read(coachWordsReadyProvider)?.outcome,
        CoachWordsOutcome.setUp,
      );
    });

    testWidgets('the chat sends ready words once, as if typed', (
      WidgetTester tester,
    ) async {
      final List<TurnAsk> asks = <TurnAsk>[];
      final ProviderContainer c = ProviderContainer(
        overrides: <Override>[
          ...ready(),
          coachTalkProvider.overrideWith((ref) => _FakeTalk(ref, asks)),
          mealsProvider.overrideWithValue(
            const AsyncData<List<LoggedMeal>>(<LoggedMeal>[]),
          ),
          coachMessagesProvider.overrideWithValue(
            const AsyncData<List<StoredMessage>>(<StoredMessage>[]),
          ),
          offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
        ],
      );
      addTearDown(c.dispose);
      c.listen(userProvider, (_, _) {});
      c.listen(userProfileProvider, (_, _) {});
      await tester.pump();
      c.read(pendingCoachWordsProvider.notifier).request('Skipping Friday');
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: c,
          child: const MaterialApp(home: CoachChatPage()),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(asks.map((TurnAsk a) => a.text), <String>['Skipping Friday']);
      expect(c.read(pendingCoachWordsProvider), isNull);
    });

    test('waits for the journal key; sends nothing unverified', () async {
      final ProviderContainer locked = await containerWith(
        ready(keyLoaded: false),
      );
      locked.read(pendingCoachWordsProvider.notifier).request('Hello');
      expect(locked.read(coachWordsReadyProvider), isNull);

      final ProviderContainer c = await containerWith(ready(allowed: false));
      c.read(pendingCoachWordsProvider.notifier).request('Hello');
      expect(
        c.read(coachWordsReadyProvider)?.outcome,
        CoachWordsOutcome.verifyEmail,
      );
      c.read(pendingCoachWordsProvider.notifier).request('x' * 1001);
      expect(c.read(coachWordsReadyProvider)?.words, 'Hello');
    });
  });

  group('the standing widget', () {
    const CoachStats stats = CoachStats(
      points: 0,
      level: 0,
      changeThisWeek: 0,
      bestLevel: 0,
      streak: 3,
      longestStreak: 4,
      sessionsThisWeek: 1,
      minutesThisWeek: 30,
      sessionsLastWeek: 2,
      minutesLastWeek: 60,
      doneShare4Weeks: 0.5,
      owed: 2,
      moves14Days: 1,
      medals14Days: <String>['Secret medal'],
      nextMedals: <MedalProgress>[],
    );

    test('holds only the standing, streak, owed and next session', () {
      final ScheduledSession next = ScheduledSession(
        plan: _strength,
        at: DateTime(2026, 12, 9, 18),
      );
      final Map<String, Object?> json =
          jsonDecode(standingSnapshot(stats, next)) as Map<String, Object?>;
      expect(json.keys.toSet(), <String>{
        'version',
        'level',
        'progress',
        'toNext',
        'streak',
        'owed',
        'next',
      });
      expect(json['level'], stats.levelName);
      expect(json['streak'], 3);
      expect(json['owed'], 2);
      expect(json['next'], <String, Object?>{
        'title': 'Strength A',
        'at': DateTime(2026, 12, 9, 18).millisecondsSinceEpoch,
        'minutes': 10,
      });
      expect(standingSnapshot(stats, null), isNot(contains('Secret')));
    });

    test('the next session is the first not past its day', () {
      final List<ScheduledSession> upcoming = <ScheduledSession>[
        ScheduledSession(plan: _strength, at: DateTime(2026, 12, 7, 18)),
        ScheduledSession(plan: _intervals, at: DateTime(2026, 12, 8, 6)),
      ];
      expect(nextSession(upcoming, t0)?.plan.title, '2×1 intervals');
      expect(nextSession(upcoming, DateTime(2026, 12, 9)), isNull);
    });

    test('saves through its channel; null clears', () async {
      const MethodChannel channel = MethodChannel('test/standing');
      final List<MethodCall> calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
            calls.add(call);
            return null;
          });
      await const StandingWidgetChannel(channel).save('{}');
      await const StandingWidgetChannel(channel).save(null);
      expect(calls.map((MethodCall c) => c.method), <String>[
        'standing',
        'standing',
      ]);
      expect(calls.last.arguments, <String, Object?>{'json': null});
    });
  });
}
