// The intake: the bank's shape, its edits to the coach state, the answers
// that reach the training profile, and the page (lib/train/intake/).

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/main.dart' show routePage;
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/intake/intake_answer_field.dart';
import 'package:tracker/train/intake/intake_card.dart';
import 'package:tracker/train/intake/intake_edits.dart';
import 'package:tracker/train/intake/intake_page.dart';
import 'package:tracker/train/intake/intake_store.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/train_setup.dart' show equipmentWord;

import 'fake_intake_store.dart';
import 'fake_sealer.dart';
import 'fake_writes.dart';
import 'fakes.dart';

final DateTime _now = DateTime(2026, 12, 8, 9, 30);

IntakeAnswer _text(String t, [DateTime? at]) =>
    IntakeAnswer(at: at ?? _now, text: t);
IntakeAnswer _number(num n, [DateTime? at]) =>
    IntakeAnswer(at: at ?? _now, number: n);
IntakeAnswer _choices(List<String> c) => IntakeAnswer(at: _now, choices: c);

TrainingProfile _profile() => TrainingProfile(
  weekSetAt: DateTime(2026, 12),
  startWeek: 1,
  startedOn: DateTime(2026, 12),
  birthYear: 1990,
  bodyKg: 90,
);

final GlobalKey<NavigatorState> _nav = GlobalKey<NavigatorState>();

Future<void> _open(
  WidgetTester tester,
  FakeIntakeStore store, {
  IntakeMode mode = IntakeMode.full,
  FakeTrackerWrites? writes,
  TrainingProfile? profile,
}) async {
  final User user = FakeUser('someone');
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        ...store.overrides,
        userProvider.overrideWith((ref) => Stream<User?>.value(user)),
        offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
        trackerWritesProvider.overrideWithValue(writes ?? FakeTrackerWrites()),
        memoryJournal(),
        sealerProvider.overrideWithValue(FakeSealer()),
        trainingProfileProvider.overrideWithValue(
          AsyncData<TrainingProfile?>(profile),
        ),
      ],
      child: MaterialApp(navigatorKey: _nav, home: const SizedBox()),
    ),
  );
  _nav.currentState!.push(
    MaterialPageRoute<void>(builder: (_) => IntakePage(mode: mode)),
  );
  await tester.pumpAndSettle();
}

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(390 * 3, 4000 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  group('the bank', () {
    test('has about 115 questions in every section, ids stable and unique', () {
      expect(intakeBank.length, inInclusiveRange(90, 125));
      final Set<String> ids = <String>{};
      for (final IntakeQuestion q in intakeBank) {
        expect(ids.add(q.id), isTrue, reason: q.id);
        expect(q.id.split('.').first, q.section.name, reason: q.id);
        expect(intakeIdPattern.hasMatch(q.id), isTrue, reason: q.id);
        expect(q.coachAdded, isFalse, reason: q.id);
      }
      for (final IntakeSection s in IntakeSection.values) {
        expect(
          intakeBank.where((IntakeQuestion q) => q.section == s).length,
          greaterThanOrEqualTo(5),
          reason: s.name,
        );
      }
    });

    test('every question reads back as written', () {
      for (final IntakeQuestion q in intakeBank) {
        final IntakeQuestion? back = IntakeQuestion.fromJson(q.toJson());
        expect(back, isNotNull, reason: q.id);
        expect(back!.toJson(), q.toJson(), reason: q.id);
      }
    });

    test('holds the contract\'s examples with their kinds', () {
      const Map<String, (IntakeKind, bool)> examples =
          <String, (IntakeKind, bool)>{
            'goals.main': (IntakeKind.text, false),
            'goals.look': (IntakeKind.multi, false),
            'goals.date': (IntakeKind.text, false),
            'history.peak': (IntakeKind.text, false),
            'history.sports': (IntakeKind.multi, false),
            'history.yearsOff': (IntakeKind.number, false),
            'health.conditions': (IntakeKind.text, false),
            'health.injuries': (IntakeKind.text, false),
            'health.meds': (IntakeKind.text, false),
            'health.energy': (IntakeKind.scale, true),
            'body.weight': (IntakeKind.number, true),
            'body.height': (IntakeKind.number, false),
            'body.waist': (IntakeKind.number, true),
            'body.sex': (IntakeKind.choice, false),
            'body.cycle': (IntakeKind.choice, false),
            'body.pregnancy': (IntakeKind.choice, false),
            'body.menopause': (IntakeKind.choice, false),
            'health.hrMeds': (IntakeKind.yesNo, false),
            'activity.steps': (IntakeKind.choice, false),
            'activity.job': (IntakeKind.choice, false),
            'activity.now': (IntakeKind.text, true),
            'strength.pushUps': (IntakeKind.number, true),
            'strength.squats': (IntakeKind.number, true),
            'strength.weak': (IntakeKind.multi, false),
            'diet.meals': (IntakeKind.number, false),
            'diet.protein': (IntakeKind.choice, false),
            'diet.cook': (IntakeKind.scale, false),
            'diet.alcohol': (IntakeKind.number, true),
            'sleep.hours': (IntakeKind.number, true),
            'sleep.quality': (IntakeKind.scale, true),
            'habits.share': (IntakeKind.yesNo, false),
            'habits.worst': (IntakeKind.text, false),
            'schedule.days': (IntakeKind.multi, false),
            'schedule.time': (IntakeKind.choice, false),
            'schedule.minutes': (IntakeKind.number, false),
            'kit.have': (IntakeKind.multi, false),
            'kit.gym': (IntakeKind.yesNo, false),
            'kit.budget': (IntakeKind.choice, false),
            'push.cardio': (IntakeKind.scale, true),
            'push.strength': (IntakeKind.scale, true),
            'push.food': (IntakeKind.scale, true),
            'push.sleep': (IntakeKind.scale, true),
            'push.habits': (IntakeKind.scale, true),
            'push.overall': (IntakeKind.scale, true),
            'push.noExcuses': (IntakeKind.yesNo, false),
            'style.tone': (IntakeKind.choice, false),
            'style.swearing': (IntakeKind.yesNo, false),
            'style.length': (IntakeKind.choice, false),
            'motivation.why': (IntakeKind.text, false),
            'motivation.quit': (IntakeKind.text, false),
            'motivation.stakes': (IntakeKind.text, false),
            'now.feel': (IntakeKind.scale, true),
            'now.week': (IntakeKind.text, true),
            'now.barrier': (IntakeKind.text, true),
          };
      for (final MapEntry<String, (IntakeKind, bool)> e in examples.entries) {
        final IntakeQuestion? q = intakeQuestion(e.key);
        expect(q, isNotNull, reason: e.key);
        expect((q!.kind, q.reask), e.value, reason: e.key);
      }
      for (final IntakeQuestion q in intakeBank.where(
        (IntakeQuestion q) => q.section == IntakeSection.push && q.reask,
      )) {
        expect((q.low, q.high), (1, 10), reason: q.id);
      }
    });

    test('cycle, pregnancy and menopause are asked only where they apply', () {
      IntakeState with_(Map<String, String> chose) => IntakeState(
        answers: <String, IntakeAnswer>{
          for (final MapEntry<String, String> c in chose.entries)
            c.key: IntakeAnswer(at: _now, choices: <String>[c.value]),
        },
      );
      Set<String> body(IntakeState s, {int? age}) => <String>{
        for (final IntakeQuestion q in askedIn(IntakeMode.full, s, age: age))
          if (<String>{sexId, cycleId, pregnancyId, menopauseId}.contains(q.id))
            q.id,
      };
      const Set<String> all = <String>{
        sexId,
        cycleId,
        pregnancyId,
        menopauseId,
      };
      // Unanswered or skipped, everything is offered.
      expect(body(const IntakeState()), all);
      expect(
        body(
          IntakeState(
            answers: <String, IntakeAnswer>{sexId: IntakeAnswer.skipped(_now)},
          ),
        ),
        all,
      );
      expect(body(with_(<String, String>{sexId: sexNeither})), all);
      expect(body(with_(<String, String>{sexId: sexMale})), <String>{sexId});
      expect(body(with_(<String, String>{sexId: sexFemale}), age: 25), <String>{
        sexId,
        cycleId,
        pregnancyId,
      });
      expect(body(with_(<String, String>{sexId: sexFemale}), age: 62), <String>{
        sexId,
        cycleId,
        menopauseId,
      });
      expect(
        body(
          with_(<String, String>{
            sexId: sexFemale,
            pregnancyId: pregnantSecond,
          }),
          age: 38,
        ),
        <String>{sexId, pregnancyId},
      );
      expect(
        body(
          with_(<String, String>{sexId: sexFemale, menopauseId: menopausePast}),
          age: 50,
        ),
        <String>{sexId, pregnancyId, menopauseId},
      );
      // Every mode holds them all, for a page that shows them as answers
      // change.
      expect(
        askedIn(
          IntakeMode.full,
          with_(<String, String>{sexId: sexMale}),
          all: true,
        ).length,
        intakeBank.length,
      );
    });

    test(
      'the readers other parts use answer only while a question applies',
      () {
        IntakeState s(Map<String, IntakeAnswer> a) => IntakeState(answers: a);
        IntakeAnswer c(String v) =>
            IntakeAnswer(at: _now, choices: <String>[v]);
        final IntakeState pregnant = s(<String, IntakeAnswer>{
          pregnancyId: c(pregnantThird),
        });
        expect(intakePregnant(pregnant), isTrue);
        expect(intakeTrimester(pregnant), 3);
        expect(intakePregnant(const IntakeState()), isFalse);
        // Answered, then sex answered male: no longer read.
        expect(
          intakePregnant(
            s(<String, IntakeAnswer>{
              pregnancyId: c(pregnantFirst),
              sexId: c(sexMale),
            }),
          ),
          isFalse,
        );
        expect(
          intakeHadBaby(s(<String, IntakeAnswer>{pregnancyId: c(hadBaby)})),
          isTrue,
        );
        expect(
          intakeMenopause(
            s(<String, IntakeAnswer>{menopauseId: c(menopauseIn)}),
          ),
          isTrue,
        );
        expect(
          intakeOnHrMeds(
            s(<String, IntakeAnswer>{
              hrMedsId: IntakeAnswer(at: _now, yes: true),
            }),
          ),
          isTrue,
        );
        expect(
          intakeOnHrMeds(
            s(<String, IntakeAnswer>{hrMedsId: IntakeAnswer.skipped(_now)}),
          ),
          isFalse,
        );
      },
    );

    test('long answers are text; kit and days match the profile\'s words', () {
      for (final String id in intakeLongAnswers) {
        expect(intakeQuestion(id)?.kind, IntakeKind.text, reason: id);
      }
      final List<String> kit = intakeQuestion('kit.have')!.choices;
      for (final Equipment e in Equipment.values) {
        if (e == Equipment.gym) continue;
        expect(kit, contains(equipmentWord(e)));
      }
      expect(intakeQuestion('kit.gym')!.kind, IntakeKind.yesNo);
      expect(intakeQuestion('schedule.days')!.choices, weekdayChoices);
    });
  });

  group('edits', () {
    test('answers the coach marked out of date bring the card back alone; an '
        'answer or the round ends the mark, and the 8-week clock stays', () {
      final DateTime then = DateTime(2026, 10, 1);
      final DateTime marked = DateTime(2026, 11, 3);
      final DateTime round = DateTime(2026, 11, 4);
      final IntakeState s = IntakeState.fromJson(
        IntakeState(
          answers: <String, IntakeAnswer>{
            'body.weight': _number(90, then),
            'sleep.hours': _number(7, then),
            'c1': IntakeAnswer(at: then, text: 'Sore knee'),
          },
          finishedAt: then,
          coachQuestions: <IntakeQuestion>[
            IntakeQuestion.fromJson(<String, Object?>{
              'id': 'c1',
              'section': 'health',
              'kind': 'text',
              'text': 'How is the knee?',
            }, coachAdded: true)!,
          ],
          nextCoachQuestion: 2,
          stale: <String, DateTime>{'sleep.hours': marked, 'c1': marked},
        ).toJson(),
      );
      expect(s.staleIds, <String>{'sleep.hours', 'c1'});
      expect(s.reaskDue(round), isFalse);
      expect(intakeCardState(s, round), IntakeCardState.reask);
      expect(
        askedIn(
          IntakeMode.reask,
          s,
          all: true,
          due: false,
          stale: s.staleIds,
        ).map((IntakeQuestion q) => q.id),
        <String>['sleep.hours', 'c1'],
      );

      final IntakeState answered = withAnswer(
        s,
        'sleep.hours',
        _number(6, round),
        roundStart: round,
      );
      expect(answered.staleIds, <String>{'c1'});

      final IntakeState ended = finished(
        answered,
        round,
        reask: true,
        due: false,
        roundStart: round,
      );
      expect(ended.staleIds, isEmpty);
      expect(ended.reaskedAt, isNull);
      expect(intakeCardState(ended, round), isNull);
    });

    test('a re-ask round keeps the old answer in history, six at most', () {
      final DateTime round = DateTime(2027, 2, 2);
      IntakeState s = IntakeState(
        answers: <String, IntakeAnswer>{
          'body.weight': _number(90, DateTime(2026, 12, 8)),
        },
        history: <String, List<IntakeAnswer>>{
          'body.weight': <IntakeAnswer>[
            for (int i = 0; i < 6; i++) _number(100 - i, DateTime(2026, i + 1)),
          ],
        },
      );
      s = withAnswer(s, 'body.weight', _number(88, round), roundStart: round);
      expect(s.answers['body.weight']!.number, 88);
      expect(s.history['body.weight']!.length, 6);
      expect(s.history['body.weight']!.last.number, 90);
      expect(s.history['body.weight']!.first.number, 99);

      // A correction inside the round uses no slot.
      s = withAnswer(s, 'body.weight', _number(87, round), roundStart: round);
      expect(s.history['body.weight']!.last.number, 90);

      // Skipping what was answered in the round puts back the earlier one.
      final IntakeState kept = withAnswer(
        s,
        'body.weight',
        IntakeAnswer.skipped(round),
        roundStart: round,
      );
      expect(kept.answers['body.weight']!.number, 90);
      expect(kept.history['body.weight']!.last.number, 95);

      // Skipping an answer from before the round keeps it.
      expect(
        withAnswer(
          IntakeState(
            answers: <String, IntakeAnswer>{
              'sleep.hours': _number(7, DateTime(2026, 12)),
            },
          ),
          'sleep.hours',
          IntakeAnswer.skipped(round),
          roundStart: round,
        ).answers['sleep.hours']!.number,
        7,
      );

      // Skipping an answer given in the round puts back the one before it.
      final IntakeState back = withAnswer(
        IntakeState(
          answers: <String, IntakeAnswer>{'body.waist': _number(95, round)},
          history: <String, List<IntakeAnswer>>{
            'body.waist': <IntakeAnswer>[_number(99, DateTime(2026, 12))],
          },
        ),
        'body.waist',
        IntakeAnswer.skipped(round),
        roundStart: round,
      );
      expect(back.answers['body.waist']!.number, 99);
      expect(back.history['body.waist'], isEmpty);

      // Outside a round an answer is just replaced, and null clears it.
      final IntakeState plain = withAnswer(
        IntakeState(answers: <String, IntakeAnswer>{'goals.main': _text('a')}),
        'goals.main',
        null,
      );
      expect(plain.answers, isEmpty);
      expect(plain.history, isEmpty);
    });

    test('edits keep the rest of the coach state', () {
      final CoachState before = CoachState(
        rev: 7,
        nextMemory: 4,
        longestStreak: 9,
        medals: <MedalAward>[],
        intake: IntakeState(
          coachQuestions: <IntakeQuestion>[
            const IntakeQuestion(
              id: 'c1',
              section: IntakeSection.diet,
              kind: IntakeKind.text,
              text: 'What do you eat after training?',
            ),
          ],
          nextCoachQuestion: 2,
        ),
      );
      final CoachState after = answerEdit(
        'goals.main',
        _text('Run a marathon'),
      )(before);
      expect(after.rev, 7);
      expect(after.nextMemory, 4);
      expect(after.longestStreak, 9);
      expect(after.intake.coachQuestions.single.id, 'c1');
      expect(after.intake.nextCoachQuestion, 2);
      expect(after.intake.answers['goals.main']!.text, 'Run a marathon');
      expect(
        IntakeState.fromJson(after.intake.toJson()).toJson(),
        after.intake.toJson(),
      );
    });

    test('the habits question sets seesHabits; the switch stamps takeover', () {
      CoachState c = answerEdit(
        habitsShareId,
        IntakeAnswer(at: _now, yes: true),
      )(const CoachState());
      expect(c.seesHabits, isTrue);
      c = answerEdit(habitsShareId, IntakeAnswer.skipped(_now))(c);
      expect(c.seesHabits, isTrue);
      c = answerEdit(habitsShareId, null)(c);
      expect(c.seesHabits, isFalse);
      c = answerEdit(habitsShareId, IntakeAnswer(at: _now, yes: true))(c);
      c = answerEdit(habitsShareId, IntakeAnswer(at: _now, yes: false))(c);
      expect(c.seesHabits, isFalse);

      c = runsPlanEdit(true, _now)(c);
      expect(c.runsPlan, isTrue);
      expect(c.takenOverAt, _now);
      c = runsPlanEdit(false, _now)(c);
      c = runsPlanEdit(true, DateTime(2027))(c);
      expect(c.takenOverAt, _now);
    });

    test('finishing stamps the first finish once, and each re-ask', () {
      IntakeState s = finished(const IntakeState(), _now, reask: false);
      expect(s.finishedAt, _now);
      s = finished(s, DateTime(2027), reask: false);
      expect(s.finishedAt, _now);
      expect(s.reaskDue(DateTime(2027, 2, 2)), isTrue);
      s = finished(s, DateTime(2027, 2, 2), reask: true);
      expect(s.reaskedAt, DateTime(2027, 2, 2));
      expect(s.reaskDue(DateTime(2027, 2, 3)), isFalse);
    });

    test('weight, heart rate, kit, days and time reach the profile', () {
      final TrainingProfile p = _profile();
      expect(profileFromIntake(p, <String, IntakeAnswer>{}), isNull);
      expect(
        profileFromIntake(p, <String, IntakeAnswer>{
          'body.weight': _number(90),
        }),
        isNull,
      );
      final TrainingProfile changed = profileFromIntake(
        p,
        <String, IntakeAnswer>{
          'body.weight': _number(84.5),
          'health.restingHr': _number(58),
          'kit.have': _choices(<String>[kitDumbbells, 'Barbell and rack']),
          'schedule.days': _choices(<String>['Monday', 'Saturday']),
          'schedule.time': _choices(<String>['Early, before 8 am']),
        },
      )!;
      expect(changed.bodyKg, 84.5);
      expect(changed.restingHr, 58);
      expect(changed.equipment, <Equipment>{Equipment.dumbbells});
      expect(changed.weekdays, <int>{1, 6});
      expect(changed.trainAtMinute, 7 * 60);
      expect(changed.startWeek, p.startWeek);

      final TrainingProfile none = profileFromIntake(
        changed,
        <String, IntakeAnswer>{
          'kit.have': _choices(<String>[kitNone]),
          'schedule.time': _choices(<String>['It changes']),
        },
      )!;
      expect(none.equipment, isEmpty);
      expect(none.trainAtMinute, 7 * 60);
    });

    test('the home kit answer keeps a gym; the gym question sets it', () {
      final TrainingProfile p = _profile();
      final TrainingProfile gym = profileFromIntake(p, <String, IntakeAnswer>{
        'kit.gym': IntakeAnswer(at: _now, yes: true),
      })!;
      expect(gym.equipment, <Equipment>{...p.equipment, Equipment.gym});
      final TrainingProfile home = profileFromIntake(
        gym,
        <String, IntakeAnswer>{
          'kit.have': _choices(<String>[kitBand]),
        },
      )!;
      expect(home.equipment, <Equipment>{Equipment.band, Equipment.gym});
      final TrainingProfile noGym = profileFromIntake(
        home,
        <String, IntakeAnswer>{'kit.gym': IntakeAnswer(at: _now, yes: false)},
      )!;
      expect(noGym.equipment, <Equipment>{Equipment.band});
    });

    test('the card asks to start, resume, then re-ask when due', () {
      expect(intakeCardState(const IntakeState(), _now), IntakeCardState.start);
      expect(
        intakeCardState(
          IntakeState(
            answers: <String, IntakeAnswer>{'goals.main': _text('x')},
          ),
          _now,
        ),
        IntakeCardState.resume,
      );
      final IntakeState done = IntakeState(finishedAt: _now);
      expect(intakeCardState(done, _now), isNull);
      expect(
        intakeCardState(done, _now.add(const Duration(days: 56))),
        IntakeCardState.reask,
      );
    });
  });

  test('typed text is kept only as it will read back', () {
    final String emoji = '\u{1F3C3}\u200D\u2642\uFE0F';
    for (final String typed in <String>[
      'Knees\tand\r\nback',
      'Run $emoji every day',
      '${'a' * 999}$emoji',
      'x' * 1200,
      '\u202Eflipped\u0007',
    ]) {
      final String clean = intakeText(typed);
      final IntakeAnswer a = IntakeAnswer(at: _now, text: clean);
      expect(IntakeAnswer.fromJson(a.toJson())?.text, clean, reason: typed);
    }
    expect(intakeText('Knees\tand\r\nback'), 'Knees and\nback');
  });

  group('the page', () {
    testWidgets('answers save as given, skips save, and the page moves on', (
      WidgetTester tester,
    ) async {
      _tall(tester);
      final FakeIntakeStore store = FakeIntakeStore();
      await withClock(Clock.fixed(_now), () async {
        await _open(tester, store);
        expect(find.text(intakeSectionTitle(IntakeSection.goals)), findsOne);

        await tester.tap(find.text('Get stronger'));
        await tester.pump();
        expect(store.state.intake.answers['goals.look']!.choices, <String>[
          'Get stronger',
        ]);
        await tester.tap(find.text('Lose fat'));
        await tester.pump();
        expect(store.state.intake.answers['goals.look']!.choices, <String>[
          'Lose fat',
          'Get stronger',
        ]);

        await tester.tap(find.text('What I can do'));
        await tester.pump();
        expect(store.state.intake.answers['goals.first'], isNotNull);
        await tester.tap(find.text('What I can do'));
        await tester.pump();
        expect(store.state.intake.answers['goals.first'], isNull);

        await tester.enterText(find.byType(TextField).first, 'Run 10 km');
        await tester.pump();
        expect(store.state.intake.answers['goals.main'], isNull);
        await tester.pump(const Duration(seconds: 1));
        expect(store.state.intake.answers['goals.main']!.text, 'Run 10 km');

        await tester.tap(find.text(IntakePage.skip).last);
        await tester.pump();
        expect(store.state.intake.answers['goals.win']!.skipped, isTrue);
        expect(find.text(IntakePage.skipped), findsOne);

        await tester.tap(find.text(IntakePage.next));
        await tester.pumpAndSettle();
        expect(find.text(intakeSectionTitle(IntakeSection.history)), findsOne);
      });
    });

    testWidgets('a typed answer is saved on close, and weight reaches the '
        'profile', (WidgetTester tester) async {
      _tall(tester);
      final FakeIntakeStore store = FakeIntakeStore(
        CoachState(
          intake: IntakeState(
            answers: <String, IntakeAnswer>{
              for (final IntakeQuestion q in intakeBank)
                if (q.section.index < IntakeSection.body.index)
                  q.id: IntakeAnswer.skipped(_now),
            },
          ),
        ),
      );
      final FakeTrackerWrites writes = FakeTrackerWrites();
      await withClock(Clock.fixed(_now), () async {
        await _open(tester, store, writes: writes, profile: _profile());
        // Resumes at the first section with an open question.
        expect(find.text(intakeSectionTitle(IntakeSection.body)), findsOne);
        await tester.enterText(find.byType(TextField).first, '82');
        await tester.tap(find.byTooltip(IntakePage.close));
        await tester.pumpAndSettle();
      });
      expect(store.state.intake.answers['body.weight']!.number, 82);
      expect(writes.trainingProfile?.bodyKg, 82);
      expect(find.byType(IntakePage), findsNothing);
    });

    testWidgets('closing pushes only this visit\'s answers to the profile', (
      WidgetTester tester,
    ) async {
      _tall(tester);
      final FakeIntakeStore store = FakeIntakeStore(
        CoachState(
          intake: IntakeState(
            answers: <String, IntakeAnswer>{
              'body.weight': _number(80, DateTime(2026, 11)),
              'schedule.days': _choices(<String>['Sunday']),
            },
            finishedAt: DateTime(2026, 11),
          ),
        ),
      );
      final FakeTrackerWrites writes = FakeTrackerWrites();
      await withClock(Clock.fixed(_now), () async {
        await _open(
          tester,
          store,
          mode: IntakeMode.review,
          writes: writes,
          profile: _profile(),
        );
        await tester.tap(find.text(IntakePage.done));
        await tester.pumpAndSettle();
      });
      expect(writes.trainingProfile, isNull);
    });

    testWidgets('out-of-range numbers say so and save nothing', (
      WidgetTester tester,
    ) async {
      _tall(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: IntakeAnswerField(
              question: intakeQuestion('body.weight')!,
              answer: null,
              onChanged: (IntakeAnswer? a) => fail('saved $a'),
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextField), '900');
      await tester.pump();
      expect(
        find.text(
          IntakeAnswerField.numberError(intakeQuestion('body.weight')!),
        ),
        findsOne,
      );
    });

    testWidgets('"Your answers" lists them, edits from them and runs the '
        'plan', (WidgetTester tester) async {
      _tall(tester);
      final FakeIntakeStore store = FakeIntakeStore(
        CoachState(
          intake: IntakeState(
            answers: <String, IntakeAnswer>{
              for (final IntakeQuestion q in intakeBank)
                q.id: IntakeAnswer.skipped(_now),
              'goals.main': _text('Get fit for a trek'),
            },
            finishedAt: _now,
          ),
        ),
      );
      await withClock(Clock.fixed(_now), () async {
        await _open(tester, store, mode: IntakeMode.review);
        expect(find.text(IntakePage.answersTitle), findsWidgets);
        expect(find.text('Get fit for a trek'), findsOne);
        expect(
          // The feeding and dairy questions wait for a baby in the last
          // year.
          find.text(IntakePage.counts(1, intakeBank.length - 4, 0)),
          findsOne,
        );

        await tester.tap(find.byType(Switch));
        await tester.pump();
        expect(store.state.runsPlan, isTrue);
        expect(store.state.takenOverAt, _now);

        await tester.tap(find.text('Get fit for a trek'));
        await tester.pumpAndSettle();
        expect(find.text(intakeSectionTitle(IntakeSection.goals)), findsOne);
        await tester.enterText(find.byType(TextField).first, 'A long trek');
        await tester.tap(find.text(IntakePage.backToAnswers));
        await tester.pumpAndSettle();
        expect(find.text('A long trek'), findsOne);
        expect(store.state.intake.answers['goals.main']!.text, 'A long trek');

        await tester.tap(find.text(IntakePage.done));
        await tester.pumpAndSettle();
      });
      expect(store.done, isEmpty);
      expect(find.byType(IntakePage), findsNothing);
    });

    testWidgets('finishing stamps finishedAt and starts the coach once', (
      WidgetTester tester,
    ) async {
      _tall(tester);
      final FakeIntakeStore store = FakeIntakeStore(
        CoachState(
          intake: IntakeState(
            answers: <String, IntakeAnswer>{
              for (final IntakeQuestion q in intakeBank)
                q.id: IntakeAnswer.skipped(_now),
            },
          ),
        ),
      );
      await withClock(Clock.fixed(_now), () async {
        await _open(tester, store);
        await tester.tap(find.text(IntakePage.finish));
        await tester.pumpAndSettle();
      });
      expect(store.state.intake.finishedAt, _now);
      expect(store.done, <bool>[false]);
      expect(find.byType(IntakePage), findsNothing);
    });

    testWidgets('the re-ask asks only the "where you are now" questions and '
        'shows last time\'s answer', (WidgetTester tester) async {
      _tall(tester);
      final DateTime then = DateTime(2026, 10, 1);
      final FakeIntakeStore store = FakeIntakeStore(
        CoachState(
          intake: IntakeState(
            answers: <String, IntakeAnswer>{
              'body.weight': _number(90, then),
              'body.height': _number(180, then),
            },
            finishedAt: then,
          ),
        ),
      );
      await withClock(Clock.fixed(_now), () async {
        await _open(tester, store, mode: IntakeMode.reask);
        expect(find.text(intakeSectionTitle(IntakeSection.health)), findsOne);
        await tester.tap(find.text(IntakePage.next));
        await tester.pumpAndSettle();
        expect(find.text(intakeSectionTitle(IntakeSection.body)), findsOne);
        expect(find.text(intakeQuestion('body.height')!.text), findsNothing);
        expect(find.text('${IntakePage.lastTime}: 90 kg'), findsOne);
        // A skip and its undo leave the stored answer alone.
        await tester.tap(find.text(IntakePage.skip).first);
        await tester.pump();
        await tester.tap(find.text(IntakePage.undo));
        await tester.pump();
        expect(store.state.intake.answers['body.weight']!.number, 90);
        expect(store.state.intake.history['body.weight'], isNull);
        await tester.enterText(find.byType(TextField).first, '86');
        await tester.pump(const Duration(seconds: 1));
        expect(store.state.intake.answers['body.weight']!.number, 86);
        expect(store.state.intake.history['body.weight']!.single.number, 90);

        while (find.text(IntakePage.done).evaluate().isEmpty) {
          await tester.tap(
            find.text(IntakePage.next).evaluate().isEmpty
                ? find.text(IntakePage.toAnswers)
                : find.text(IntakePage.next),
          );
          await tester.pumpAndSettle();
        }
        expect(find.byType(Switch), findsNothing);
        await tester.tap(find.text(IntakePage.done));
        await tester.pumpAndSettle();
      });
      expect(store.state.intake.reaskedAt, _now);
      expect(store.state.intake.finishedAt, then);
      expect(store.done, <bool>[true]);
    });

    testWidgets('the coach\'s questions have their own page, by section', (
      WidgetTester tester,
    ) async {
      _tall(tester);
      final FakeIntakeStore store = FakeIntakeStore(
        CoachState(
          intake: IntakeState(
            answers: <String, IntakeAnswer>{
              for (final IntakeQuestion q in intakeBank)
                q.id: IntakeAnswer.skipped(_now),
            },
            coachQuestions: const <IntakeQuestion>[
              IntakeQuestion(
                id: 'c1',
                section: IntakeSection.diet,
                kind: IntakeKind.yesNo,
                text: 'Do you eat breakfast before training?',
              ),
            ],
            nextCoachQuestion: 2,
          ),
        ),
      );
      await withClock(Clock.fixed(_now), () async {
        await _open(tester, store);
        expect(find.text(IntakePage.coachSection), findsOne);
        expect(find.text(intakeSectionTitle(IntakeSection.diet)), findsOne);
        await tester.tap(find.text(IntakeAnswerField.yes));
        await tester.pump();
      });
      expect(store.state.intake.answers['c1']!.yes, isTrue);
    });

    testWidgets('state a newer build wrote shows read-only and saves nothing', (
      WidgetTester tester,
    ) async {
      _tall(tester);
      final FakeIntakeStore store = FakeIntakeStore(
        CoachState.fromJson(<String, Object?>{'v': coachStateVersion + 1}),
      );
      await withClock(Clock.fixed(_now), () async {
        await _open(tester, store);
        expect(find.text(IntakePage.readOnly), findsOne);
        await tester.tap(find.text('Get stronger'));
        await tester.pump();
      });
      expect(store.writes, 0);
    });

    testWidgets('offline writes say they will save later', (
      WidgetTester tester,
    ) async {
      _tall(tester);
      final FakeIntakeStore store = FakeIntakeStore()
        ..answer = IntakeSave.offline;
      await withClock(Clock.fixed(_now), () async {
        await _open(tester, store);
        await tester.tap(find.text('Get stronger'));
        await tester.pump();
      });
      expect(find.text(IntakePage.offline), findsOne);
    });

    test('the routes open the three modes', () {
      expect((routePage(IntakePage.route) as IntakePage).mode, IntakeMode.full);
      expect(
        (routePage(IntakePage.reaskRoute) as IntakePage).mode,
        IntakeMode.reask,
      );
      expect(
        (routePage(IntakePage.answersRoute) as IntakePage).mode,
        IntakeMode.review,
      );
    });
  });
}
