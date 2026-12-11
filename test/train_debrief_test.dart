// The debrief (lib/train/debrief/): what a tap saves, that the coach is asked
// once and with the answers, that its changes undo, and the arithmetic of a
// session's figures and bests.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/train/coach/chat_page.dart' show coachDraftProvider;
import 'package:tracker/train/coach/change.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/debrief/debrief_ask.dart';
import 'package:tracker/train/debrief/debrief_changes.dart';
import 'package:tracker/train/debrief/debrief_facts.dart';
import 'package:tracker/train/debrief/debrief_page.dart';
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/ui/train_ui.dart' show TrainPlace;

import 'train_debrief_fixtures.dart';
import 'train_debrief_harness.dart';

/// A coach that answers [reply] and keeps what it was sent.
class _Coach {
  _Coach([this.reply]);

  final Map<String, Object?>? reply;
  final List<Map<String, Object?>> sent = <Map<String, Object?>>[];

  Future<Object?> call(Map<String, Object?> data, Duration _) async {
    sent.add(data);
    return <String, Object?>{
      'reason': 'ok',
      'reply':
          reply ??
          <String, Object?>{
            'message': 'A steady one. The same again next time.',
            'actions': <Object?>[],
          },
    };
  }
}

Future<void> _open(
  WidgetTester tester,
  DebriefHarness harness, {
  bool celebrate = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 3600);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  addTearDown(harness.container.dispose);
  await tester.pumpWidget(
    debriefScope(
      harness,
      MaterialApp(
        theme: appTheme(Brightness.light),
        home: Navigator(
          onGenerateRoute: (RouteSettings _) => MaterialPageRoute<void>(
            builder: (BuildContext context) =>
                const Scaffold(body: Center(child: Text('Home'))),
          ),
        ),
      ),
    ),
  );
  tester
      .state<NavigatorState>(find.byType(Navigator).last)
      .push(
        MaterialPageRoute<void>(
          builder: (BuildContext context) =>
              DebriefPage(logId: 'log-1', celebrate: celebrate),
        ),
      );
  await _settle(tester);
}

// The waiting state loops, so no pumpAndSettle.
Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Map<String, Object?> _sentLog(Map<String, Object?> data) =>
    (data['logs']! as List<Object?>).cast<Map<String, Object?>>().first;

void main() {
  group('what a session came to', () {
    test('sets, load moved and the exercises it reached', () {
      final SessionFacts facts = SessionFacts.of(
        strengthLog(),
        menu: debriefMenu,
      );
      expect(facts.sets, 12);
      // 30 × 12.5 + 35 × 10 + 36 × 12.5; the push-ups carry no load.
      expect(facts.moved, 1175);
      expect(facts.minutes, 45);
      expect(facts.everySet, isTrue);
      expect(facts.headline, 'Done. Every set.');
      expect(
        <(int, String, String)>[
          for (final ExerciseDone e in facts.exercises)
            (e.step, e.name, e.done),
        ],
        <(int, String, String)>[
          (1, 'Goblet squat', '3 × 10 at 12.5 kg'),
          (2, 'Push-up', '10 · 8 · 6'),
          (3, 'One-arm row', '12 · 12 · 11 at 10 kg'),
          (4, 'Romanian deadlift', '3 × 12 at 12.5 kg'),
        ],
      );
    });

    test('a session cut short lists only what it got to, in pounds too', () {
      final SessionFacts facts = SessionFacts.of(
        strengthLog(
          outcome: SessionOutcome.partial,
          results: strengthSets.sublist(0, 5),
        ),
        menu: debriefMenu,
        inPounds: true,
      );
      expect(facts.exercises.map((ExerciseDone e) => e.step), <int>[1, 2]);
      expect(facts.exercises.first.done, '3 × 10 at 27.5 lb');
      expect(facts.headline, '5 sets done.');
      expect(facts.earlyLine, isNotNull);
      expect(facts.share, closeTo(5 / 12, 0.001));
      expect(facts.moved, closeTo(375 / kgPerPound, 0.001));
    });
  });

  group('bests', () {
    String nameOf(String id) => variantName(id) ?? id;

    test('heavier, more reps and longer than any earlier log', () {
      final List<SessionBest> bests = sessionBests(strengthLog(), <SessionLog>[
        earlierStrengthLog(),
        strengthLog(),
      ], nameOf: nameOf);
      expect(
        <(BestKind, String, String)>[
          for (final SessionBest b in bests) (b.kind, b.title, b.detail),
        ],
        <(BestKind, String, String)>[
          (BestKind.load, 'Heaviest goblet squat', '12.5 kg, up from 10 kg'),
          (BestKind.reps, 'Most reps, push-up', '10 in a set, up from 8'),
          (BestKind.length, 'Longest session yet', '45 min, up from 40'),
        ],
      );
    });

    test('a first session, and a first go at an exercise, set none', () {
      expect(
        sessionBests(strengthLog(), const <SessionLog>[], nameOf: nameOf),
        isEmpty,
      );
      final SessionLog before = SessionLog(
        id: 'log-0',
        sessionKey: 'k',
        plannedFor: DateTime(2026, 12, 2),
        outcome: SessionOutcome.done,
        loggedAt: DateTime(2026, 12, 2, 19),
        served: const SessionSnapshot(key: 'k', spec: walkSpec, minutes: 30),
      );
      expect(
        sessionBests(strengthLog(), <SessionLog>[before], nameOf: nameOf),
        isEmpty,
      );
    });

    test('a later log is not what a session is measured against', () {
      final SessionLog later = strengthLog(
        id: 'log-2',
        loggedAt: DateTime(2026, 12, 12, 18),
      );
      expect(
        sessionBests(earlierStrengthLog(), <SessionLog>[later], nameOf: nameOf),
        isEmpty,
      );
    });
  });

  group('what a log waits on', () {
    final SessionLog said = strengthLog(feedback: someFeedback);

    test('feedback, then a debrief, then nothing', () {
      DebriefWant want(SessionLog log, List<CoachMessage> messages) =>
          debriefWant(log, messages: messages, now: debriefNow, coachOn: true);
      expect(want(strengthLog(), const <CoachMessage>[]), DebriefWant.feedback);
      // The coach already answered the session unheard: nothing more is
      // asked of it, so the row can go and the coach's own turns resume.
      expect(
        want(strengthLog(), <CoachMessage>[debriefMessage()]),
        DebriefWant.nothing,
      );
      expect(
        wantsFeedback(strengthLog(), debriefNow, <CoachMessage>[
          debriefMessage(),
        ]),
        isFalse,
      );
      expect(want(said, const <CoachMessage>[]), DebriefWant.debrief);
      expect(want(said, <CoachMessage>[debriefMessage()]), DebriefWant.nothing);
      expect(
        want(strengthLog(note: 'Fine.'), <CoachMessage>[debriefMessage()]),
        DebriefWant.nothing,
      );
      expect(
        debriefWant(
          strengthLog(),
          messages: const <CoachMessage>[],
          now: debriefNow.add(debriefFreshFor),
          coachOn: true,
        ),
        DebriefWant.nothing,
      );
      expect(
        debriefWant(
          said,
          messages: const <CoachMessage>[],
          now: debriefNow,
          coachOn: false,
        ),
        DebriefWant.nothing,
      );
    });

    test('a movement snack asks nothing and gets no debrief', () {
      final SessionLog snack = SessionLog(
        id: 'snack-1',
        sessionKey: 'snack',
        plannedFor: DateTime(2026, 12, 9),
        outcome: SessionOutcome.done,
        loggedAt: debriefLogged,
        startedAt: debriefLogged.subtract(const Duration(minutes: 4)),
      );
      expect(snack.isSnack, isTrue);
      expect(
        debriefWant(
          snack,
          messages: const <CoachMessage>[],
          now: debriefNow,
          coachOn: true,
        ),
        DebriefWant.nothing,
      );
      expect(wantsFeedback(snack, debriefNow, const <CoachMessage>[]), isFalse);
      expect(canAskDebrief(snack, debriefNow), isFalse);
    });

    test('its debrief is the after-session message that follows it', () {
      final CoachMessage before = CoachMessage(
        role: MessageRole.coach,
        at: debriefLogged.subtract(const Duration(hours: 1)),
        text: 'Earlier.',
        trigger: CoachTrigger.afterSession,
      );
      final CoachMessage chat = CoachMessage(
        role: MessageRole.coach,
        at: debriefLogged.add(const Duration(minutes: 1)),
        text: 'An answer to a question.',
        trigger: CoachTrigger.message,
      );
      final CoachMessage debrief = debriefMessage();
      expect(debriefOf(said, <CoachMessage>[before, chat]), isNull);
      expect(debriefOf(said, <CoachMessage>[before, chat, debrief]), debrief);
      // The coach has spoken since, so the page does not ask on its own.
      expect(coachSpokeSince(said, <CoachMessage>[before, chat]), isTrue);
      expect(coachSpokeSince(said, <CoachMessage>[before]), isFalse);
    });
  });

  group('a change in words', () {
    const StepSpec was = StepSpec(
      variant: 'push-up',
      sets: 3,
      reps: '8-12',
      restSec: 90,
    );

    test('sets and reps, load, rest', () {
      final OutcomeChange? dose = doseChange(
        was,
        was.copyWith(sets: 2, reps: '8'),
        name: 'Push-up',
      );
      expect(
        (dose?.what, dose?.was, dose?.now),
        ('Push-up', '3 × 8–12', '2 × 8'),
      );
      final OutcomeChange? rest = doseChange(
        was,
        was.copyWith(restSec: 60),
        name: 'Push-up',
      );
      expect(
        (rest?.what, rest?.was, rest?.now),
        ('Push-up, rest', '90 s', '60 s'),
      );
    });

    test('rows come from applied plan changes, undone ones marked', () {
      final CoachMessage message = debriefMessage(
        outcomes: const <ActionOutcome>[
          ActionOutcome(
            type: 'adjust_dose',
            applied: true,
            summary: 'Goblet squat to 15 kg',
            undo: 'u1',
            what: 'Goblet squat',
            was: '12.5 kg',
            now: '15 kg',
          ),
          ActionOutcome(type: 'remember', applied: true, summary: 'Noted'),
          ActionOutcome(type: 'move_session', applied: false, reason: 'past'),
          ActionOutcome(
            type: 'swap_exercise',
            applied: true,
            summary: 'Swapped push-ups for floor presses',
            undo: 'u2',
          ),
        ],
      );
      final List<DebriefChange> rows = debriefChanges(
        message,
        messages: <CoachMessage>[
          CoachMessage(
            role: MessageRole.event,
            at: debriefNow,
            text: 'Undid',
            undid: 'u2',
          ),
        ],
      );
      expect(
        <(String, String?, String?, bool)>[
          for (final DebriefChange c in rows) (c.what, c.was, c.now, c.undone),
        ],
        <(String, String?, String?, bool)>[
          ('Goblet squat', '12.5 kg', '15 kg', false),
          ('Swapped push-ups for floor presses', null, null, true),
        ],
      );
      expect(debriefRefused(message), 1);
      expect(
        undoOrder(message.outcomes, liveUndos(<String>['u1', 'u2'])),
        <String>['u2', 'u1'],
      );
      expect(undoOrder(message.outcomes, liveUndos(<String>['u1'])), <String>[
        'u1',
      ]);
    });
  });

  group('the page', () {
    testWidgets('saves what was tapped, in one write, and asks the coach '
        'once with it', (WidgetTester tester) async {
      final _Coach coach = _Coach();
      final DebriefHarness harness = DebriefHarness(
        logs: <SessionLog>[
          strengthLog(
            heart: const SessionHeart(minutes: 45, avgBpm: 124, maxBpm: 151),
          ),
        ],
        call: coach.call,
      );
      await withDebriefClock(() async {
        await _open(tester, harness);
        expect(find.text('How was it?'), findsOneWidget);
        await tester.tap(find.text('About right'));
        await tester.tap(find.bySemanticsLabel('4 of 5'));
        // Push-up is the second exercise: its row's "Hard".
        await tester.tap(find.text('Hard').at(1));
        await tester.tap(find.text('Painful').at(3));
        await tester.tap(find.text('Knee'));
        await tester.tap(find.text('Short on time'));
        await tester.tap(find.text('Poor sleep'));
        // Tapped again, an answer is taken back.
        await tester.tap(find.text('Poor sleep'));
        await tester.tap(find.text('More'));
        await tester.enterText(find.byType(TextField), ' Felt strong. ');
        await tester.pump();
        await tester.tap(find.text('Send to your coach'));
        await _settle(tester);
      });

      const SessionFeedback tapped = SessionFeedback(
        load: LoadFeel.right,
        enjoy: 4,
        steps: <StepFeedback>[
          (step: 2, feel: StepFeel.hard),
          (step: 4, feel: StepFeel.pain),
        ],
        pain: <PainArea>[PainArea.knee],
        blockers: <Blocker>[Blocker.time],
        next: NextWish.more,
      );
      expect(harness.writes.writes, hasLength(1));
      expect(harness.writes.writes.single.op, 'updateSessionLog');
      final SessionLog saved = harness.writes.sessionLogs['log-1']!;
      expect(saved.feedback?.toStored(), tapped.toStored());
      expect(saved.note, 'Felt strong.');
      // The rest of the log is as it stood.
      expect(saved.heart?.avgBpm, 124);
      expect(saved.results, hasLength(12));

      expect(coach.sent, hasLength(1));
      expect(coach.sent.single['triggers'], <String>['afterSession']);
      final Map<String, Object?> log = _sentLog(coach.sent.single);
      expect(log['feedback'], tapped.toRequest());
      expect(log['note'], 'Felt strong.');
      expect(
        find.text('A steady one. The same again next time.'),
        findsOneWidget,
      );
      expect(find.text('Your debrief.'), findsOneWidget);

      // Changing an answer afterwards saves and does not ask again.
      await withDebriefClock(() async {
        await tester.tap(find.text('Change your answers'));
        await _settle(tester);
        await tester.tap(find.text('Less'));
        await tester.tap(find.text('Save'));
        await _settle(tester);
      });
      expect(
        harness.writes.sessionLogs['log-1']!.feedback?.next,
        NextWish.less,
      );
      expect(coach.sent, hasLength(1));

      // Nor does opening it again, here or in another page.
      await withDebriefClock(() async {
        await tester.tap(find.text('Done'));
        await _settle(tester);
        expect(find.text('Home'), findsOneWidget);
        await harness.container
            .read(debriefAsksProvider.notifier)
            .afterFeedback('log-1');
        await _open(tester, harness);
      });
      expect(find.text('Your debrief.'), findsOneWidget);
      expect(coach.sent, hasLength(1));
      expect(
        harness.messages.where((CoachMessage m) => m.role == MessageRole.coach),
        hasLength(1),
      );
    });

    testWidgets('left with Later, the coach still looks once, with no '
        'answers', (WidgetTester tester) async {
      final _Coach coach = _Coach();
      final DebriefHarness harness = DebriefHarness(
        logs: <SessionLog>[strengthLog()],
        call: coach.call,
      );
      await withDebriefClock(() async {
        await _open(tester, harness, celebrate: true);
        expect(find.text('Done. Every set.'), findsOneWidget);
        // The medals are worked out by Train's open, with no turn of its
        // own.
        expect(harness.opens, <bool>[false]);
        await tester.tap(find.text('Later'));
        await _settle(tester);
      });
      expect(find.text('Home'), findsOneWidget);
      expect(harness.writes.writes, isEmpty);
      expect(coach.sent, hasLength(1));
      expect(_sentLog(coach.sent.single).containsKey('feedback'), isFalse);

      await withDebriefClock(() async {
        await _open(tester, harness);
      });
      // The debrief is there; the questions still wait.
      expect(find.text('Your debrief.'), findsOneWidget);
      expect(find.text('Say how it went'), findsOneWidget);
      expect(coach.sent, hasLength(1));
    });

    testWidgets('opened on a later launch, a debrief that is stored is shown '
        'and none is asked for', (WidgetTester tester) async {
      final _Coach coach = _Coach();
      final DebriefHarness harness = DebriefHarness(
        logs: <SessionLog>[strengthLog(feedback: someFeedback)],
        messages: <CoachMessage>[debriefMessage()],
        undos: liveUndos(<String>['u1', 'u2', 'u3']),
        call: coach.call,
      );
      await withDebriefClock(() async {
        await _open(tester, harness);
        expect(find.text('Three changes.'), findsOneWidget);
        await tester.tap(find.text('Done'));
        await _settle(tester);
      });
      expect(coach.sent, isEmpty);

      // The same of a log with no answers: leaving it asks nothing either.
      final DebriefHarness unanswered = DebriefHarness(
        logs: <SessionLog>[strengthLog()],
        messages: <CoachMessage>[debriefMessage()],
        call: coach.call,
      );
      await withDebriefClock(() async {
        await _open(tester, unanswered);
        expect(find.text('Say how it went'), findsOneWidget);
        await tester.tap(find.text('Done'));
        await _settle(tester);
      });
      expect(coach.sent, isEmpty);
    });

    testWidgets('the was-and-now words of an earlier change stay on the '
        'device', (WidgetTester tester) async {
      final _Coach coach = _Coach();
      final DebriefHarness harness = DebriefHarness(
        logs: <SessionLog>[strengthLog(feedback: someFeedback)],
        messages: <CoachMessage>[
          CoachMessage(
            role: MessageRole.coach,
            at: debriefLogged.subtract(const Duration(hours: 2)),
            text: 'Heavier squats on Wednesday.',
            trigger: CoachTrigger.message,
            outcomes: debriefMessage().outcomes,
          ),
        ],
        call: coach.call,
      );
      await withDebriefClock(() async {
        await _open(tester, harness);
      });
      expect(coach.sent, hasLength(1));
      final String sent = jsonEncode(coach.sent.single);
      expect(sent, contains('Heavier squats on Wednesday.'));
      // ("now" is the request's own clock.)
      for (final String key in <String>['"what"', '"was"']) {
        expect(sent, isNot(contains(key)));
      }
      expect(sent, isNot(contains('3 × 8–12')));
    });

    testWidgets('with the coach not running the plan it asks only on the '
        'button', (WidgetTester tester) async {
      final _Coach coach = _Coach();
      final DebriefHarness harness = DebriefHarness(
        logs: <SessionLog>[strengthLog()],
        runsPlan: false,
        call: coach.call,
      );
      await withDebriefClock(() async {
        await _open(tester, harness);
        await tester.tap(find.text('Too hard'));
        await tester.pump();
        await tester.tap(find.text('Send to your coach'));
        await _settle(tester);
        expect(coach.sent, isEmpty);
        expect(find.text('Saved.'), findsOneWidget);
        await tester.tap(find.text('Ask for your debrief'));
        await _settle(tester);
      });
      expect(coach.sent, hasLength(1));
      expect(
        (_sentLog(coach.sent.single)['feedback']! as Map<String, Object?>),
        <String, Object?>{'load': 'hard'},
      );
      expect(find.text('Ask for your debrief'), findsNothing);
    });

    testWidgets('with no coach the flow ends on the summary', (
      WidgetTester tester,
    ) async {
      final DebriefHarness harness = DebriefHarness(
        logs: <SessionLog>[strengthLog()],
        coachOn: false,
      );
      await withDebriefClock(() async {
        await _open(tester, harness);
        expect(find.text('Send to your coach'), findsNothing);
        await tester.tap(find.text('About right'));
        await tester.pump();
        await tester.tap(find.text('Save'));
        await _settle(tester);
      });
      expect(
        harness.writes.sessionLogs['log-1']!.feedback?.load,
        LoadFeel.right,
      );
      expect(find.text('Saved.'), findsOneWidget);
      expect(find.text('This session'.toUpperCase()), findsOneWidget);
      expect(find.text('Ask for your debrief'), findsNothing);
    });

    testWidgets('a save that cannot be made says so and stays', (
      WidgetTester tester,
    ) async {
      final _Coach coach = _Coach();
      final DebriefHarness harness = DebriefHarness(
        logs: <SessionLog>[strengthLog()],
        call: coach.call,
      );
      harness.writes.canCreate = false;
      await withDebriefClock(() async {
        await _open(tester, harness);
        await tester.tap(find.text('About right'));
        await tester.pump();
        await tester.tap(find.text('Send to your coach'));
        await _settle(tester);
      });
      expect(find.text('How was it?'), findsOneWidget);
      expect(find.textContaining('journal key'), findsOneWidget);
      expect(harness.writes.writes, isEmpty);
      expect(coach.sent, isEmpty);
    });

    testWidgets('Reply leaves the debrief for the Coach place, ready to '
        'type', (WidgetTester tester) async {
      final DebriefHarness harness = DebriefHarness(
        logs: <SessionLog>[strengthLog(feedback: someFeedback)],
        messages: <CoachMessage>[debriefMessage()],
        call: _Coach().call,
      );
      final List<String?> opened = <String?>[];
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 3600);
      addTearDown(tester.view.reset);
      addTearDown(harness.container.dispose);
      await withDebriefClock(() async {
        await tester.pumpWidget(
          debriefScope(
            harness,
            MaterialApp(
              theme: appTheme(Brightness.light),
              onGenerateRoute: (RouteSettings settings) {
                opened.add(settings.name);
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder: (BuildContext context) =>
                      Scaffold(body: Text('${settings.name}')),
                );
              },
            ),
          ),
        );
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push(
              MaterialPageRoute<void>(
                builder: (BuildContext context) =>
                    const DebriefPage(logId: 'log-1'),
              ),
            );
        await _settle(tester);
        await tester.tap(find.text('Reply'));
        await _settle(tester);
      });
      expect(find.byType(DebriefPage), findsNothing);
      // Back on the app's own route, whose shell goes to the place.
      expect(opened, <String?>['/']);
      expect(harness.container.read(coachDraftProvider), '');
      expect(harness.container.read(debriefLeftForProvider), TrainPlace.coach);
    });

    testWidgets('two changes to one session show as was and now, and both '
        'undo', (WidgetTester tester) async {
      const String ref = '2026-12-12/1';
      final CoachState state = CoachState(
        runsPlan: true,
        weeks: <AuthoredWeek>[
          AuthoredWeek(
            weekStart: DateTime(2026, 12, 7),
            sessions: <PlannedSession>[
              PlannedSession(
                SessionRef.parse(ref)!,
                const SessionSnapshot(
                  key: 'c-20261212-1',
                  spec: strengthSpec,
                  minutes: 45,
                ),
              ),
            ],
            setAt: DateTime(2026, 12, 7),
          ),
        ],
      );
      final _Coach coach = _Coach(<String, Object?>{
        'message': 'Fewer push-ups, shorter rests.',
        'actions': <Object?>[
          <String, Object?>{
            'type': 'adjust_dose',
            'session': ref,
            'step': 2,
            'sets': 2,
            'reps': '8',
          },
          <String, Object?>{
            'type': 'adjust_dose',
            'session': ref,
            'step': 2,
            'restSec': 60,
          },
        ],
      });
      final DebriefHarness harness = DebriefHarness(
        logs: <SessionLog>[strengthLog(feedback: someFeedback)],
        state: state,
        call: coach.call,
        profile: debriefProfile().copyWith(equipment: Equipment.values.toSet()),
      );
      StepSpec pushUp() =>
          harness.state.weeks.single.sessions.single.snapshot.spec.steps[2];
      await withDebriefClock(() async {
        // Answers already saved and no debrief: opening it asks.
        await _open(tester, harness);
      });
      expect(coach.sent, hasLength(1));
      expect((pushUp().sets, pushUp().reps, pushUp().restSec), (2, '8', 60));
      expect(find.text('Two changes.'), findsOneWidget);
      expect(find.text('3 × 8–12'), findsOneWidget);
      expect(find.text('2 × 8'), findsOneWidget);
      expect(find.text('Push-up, rest'), findsOneWidget);
      expect(find.text('90 s'), findsOneWidget);
      expect(find.text('60 s'), findsOneWidget);

      await withDebriefClock(() async {
        await tester.tap(find.text('Undo these changes'));
        await _settle(tester);
      });
      expect((pushUp().sets, pushUp().reps, pushUp().restSec), (3, '8-12', 90));
      expect(find.text('Changes undone.'), findsOneWidget);
      expect(find.text('Undo these changes'), findsNothing);
    });
  });

  test('a note set blank or null is removed', () {
    final SessionLog log = strengthLog()
        .withFeedback(someFeedback)
        .withNote('  ');
    expect(log.note, isNull);
    expect(log.feedback?.toStored(), someFeedback.toStored());
    expect(strengthLog(note: 'x').withNote(null).note, isNull);
    expect(strengthLog().withNote(' Fine. ').note, 'Fine.');
  });
}
