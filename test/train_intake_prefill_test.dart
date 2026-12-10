// Suggested intake answers from Health and the log
// (lib/train/intake/intake_prefill.dart), and how the intake shows, accepts
// and offers them. Every figure here is invented.

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/category.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/coach/outside.dart';
import 'package:tracker/train/intake/intake_edits.dart';
import 'package:tracker/train/intake/intake_page.dart';
import 'package:tracker/train/intake/intake_prefill.dart';
import 'package:tracker/train/model.dart';

import 'fake_intake_store.dart';

// A Wednesday.
final DateTime _today = DateTime(2026, 12, 9);

Map<DateTime, double> _days(
  int n,
  double Function(int i) value, {
  int from = 0,
}) => <DateTime, double>{
  for (int i = from; i < from + n; i++) addDays(_today, -i): value(i),
};

HealthWorkout _w(DateTime start, int minutes, String activity, [double? km]) =>
    HealthWorkout(
      start: start,
      end: start.add(Duration(minutes: minutes)),
      activity: activity,
      km: km,
    );

PrefillHabit _habit(
  ViceCategory c,
  Unit u,
  double Function(int i) value, {
  String? label,
  int days = 28,
}) => PrefillHabit(
  category: c,
  unit: u,
  unitLabel: label,
  days: _days(days, value),
);

Map<String, IntakeSuggestion> _from({
  Map<HealthMetric, Map<DateTime, double>> health =
      const <HealthMetric, Map<DateTime, double>>{},
  List<HealthWorkout>? workouts,
  List<PrefillHabit> habits = const <PrefillHabit>[],
}) => intakeSuggestions(
  PrefillData(
    today: _today,
    health: health,
    workouts: workouts,
    habits: habits,
  ),
);

void main() {
  group('Health', () {
    test('weight is the latest reading, height whole centimetres', () {
      final Map<String, IntakeSuggestion> s = _from(
        health: <HealthMetric, Map<DateTime, double>>{
          HealthMetric.bodyMass: <DateTime, double>{
            addDays(_today, -10): 84.04,
            addDays(_today, -2): 83.46,
          },
          HealthMetric.height: <DateTime, double>{DateTime(2023, 5, 1): 178.4},
        },
      );
      expect(s['body.weight']!.answer.number, 83.5);
      expect(s['body.weight']!.source, 'From Apple Health, 2 days ago');
      expect(s['body.height']!.answer.number, 178);
    });

    test('resting heart rate is the median; too few days suggest nothing', () {
      expect(
        _from(
          health: <HealthMetric, Map<DateTime, double>>{
            HealthMetric.restingHeartRate: _days(9, (int i) => 50.0 + i),
          },
        )['health.restingHr']!.answer.number,
        54,
      );
      expect(
        _from(
          health: <HealthMetric, Map<DateTime, double>>{
            HealthMetric.restingHeartRate: _days(6, (int i) => 50),
          },
        ),
        isNot(contains('health.restingHr')),
      );
    });

    test('steps pick the bank\'s bucket, leaving today out', () {
      final Map<String, IntakeSuggestion> s = _from(
        health: <HealthMetric, Map<DateTime, double>>{
          HealthMetric.stepCount: <DateTime, double>{
            ..._days(20, (int i) => 7200, from: 1),
            _today: 300,
          },
        },
      );
      expect(s['activity.steps']!.answer.choices, <String>['6,000 to 10,000']);
    });

    test('sleep: hours on work nights, times by median', () {
      // Nights ending Monday to Friday sleep 6 h 50, weekends 8 h 30.
      final Map<DateTime, double> asleep = _days(
        28,
        (int i) => addDays(_today, -i).weekday <= 5 ? 410 : 510,
      );
      final Map<DateTime, double> onset = _days(
        28,
        (int i) => addDays(_today, -i).weekday <= 5 ? 690 : 750,
      );
      final Map<DateTime, double> end = _days(
        28,
        (int i) => addDays(_today, -i).weekday <= 5 ? 1110 : 1230,
      );
      final Map<String, IntakeSuggestion> s = _from(
        health: <HealthMetric, Map<DateTime, double>>{
          HealthMetric.sleepAsleep: asleep,
          HealthMetric.sleepOnset: onset,
          HealthMetric.sleepEnd: end,
        },
      );
      expect(s['sleep.hours']!.answer.number, 7);
      expect(
        s['sleep.times']!.answer.text,
        'Weekdays: asleep by about 23:30, up about 06:30. '
        'Weekends: asleep by about 00:30, up about 08:30.',
      );
    });

    test('workouts: the week, the best distance and the usual time', () {
      final List<HealthWorkout> ws = <HealthWorkout>[
        for (int i = 1; i <= 24; i++)
          _w(
            addDays(_today, -2 * i).add(const Duration(hours: 18)),
            40,
            i.isEven || i == 1 ? 'running' : 'strength training',
            i.isEven ? 4.0 + i / 10 : null,
          ),
      ];
      final Map<String, IntakeSuggestion> s = _from(workouts: ws);
      expect(
        s['activity.now']!.answer.text,
        'About 3 workouts a week, about 120 minutes a week, mostly running '
        'and strength training.',
      );
      expect(s['activity.best']!.answer.text, 'Running, 6.4 km in 40 minutes.');
      expect(s['schedule.time']!.answer.choices, <String>['Evening, 5 to 8']);
      expect(s, isNot(contains('history.longest')));
    });

    test(
      'a year of weeks with workouts says over a year; none says nothing',
      () {
        final List<HealthWorkout> ws = <HealthWorkout>[
          for (int i = 0; i < 60; i++)
            _w(
              addDays(_today, -7 * i - 1).add(const Duration(hours: 7)),
              30,
              'walking',
            ),
        ];
        expect(_from(workouts: ws)['history.longest']!.answer.choices, <String>[
          'Over a year',
        ]);
        final Map<String, IntakeSuggestion> none = _from(
          workouts: const <HealthWorkout>[],
        );
        expect(none, isNot(contains('activity.now')));
        expect(none, isNot(contains('schedule.time')));
      },
    );
  });

  group('the log', () {
    test('drinks a week from a habit counted in drinks', () {
      final Map<String, IntakeSuggestion> s = _from(
        habits: <PrefillHabit>[
          _habit(ViceCategory.alcohol, Unit.drink, (int i) => i.isEven ? 2 : 0),
        ],
      );
      expect(s['diet.alcohol']!.answer.number, 7);
      expect(s['diet.alcohol']!.from, PrefillFrom.log);
    });

    test('a habit in its own unit, or too new, suggests nothing', () {
      expect(
        _from(
          habits: <PrefillHabit>[
            _habit(ViceCategory.alcohol, Unit.drink, (int i) => 1),
            _habit(ViceCategory.alcohol, Unit.item, (int i) => 1, label: 'ml'),
          ],
        ),
        isNot(contains('diet.alcohol')),
      );
      expect(
        _from(
          habits: <PrefillHabit>[
            _habit(ViceCategory.caffeine, Unit.item, (int i) => 2, label: 'mg'),
          ],
        ),
        isNot(contains('diet.caffeine')),
      );
      expect(
        _from(
          habits: <PrefillHabit>[
            _habit(ViceCategory.alcohol, Unit.drink, (int i) => 1, days: 10),
          ],
        ),
        isNot(contains('diet.alcohol')),
      );
      expect(
        _from(
          habits: <PrefillHabit>[
            _habit(ViceCategory.alcohol, Unit.drink, (int i) => 0),
          ],
        ),
        isNot(contains('diet.alcohol')),
      );
    });

    test('coffees a day, and smoking every day or sometimes', () {
      expect(
        _from(
          habits: <PrefillHabit>[
            _habit(
              ViceCategory.caffeine,
              Unit.item,
              (int i) => 3,
              label: 'cups',
            ),
          ],
        )['diet.caffeine']!.answer.number,
        3,
      );
      expect(
        _from(
          habits: <PrefillHabit>[
            _habit(ViceCategory.nicotine, Unit.puff, (int i) => 12),
          ],
        )['habits.smoke']!.answer.choices,
        <String>['Every day'],
      );
      expect(
        _from(
          habits: <PrefillHabit>[
            _habit(
              ViceCategory.nicotine,
              Unit.item,
              (int i) => i % 7 == 0 ? 3 : 0,
              label: 'cigarettes',
            ),
          ],
        )['habits.smoke']!.answer.choices,
        <String>['Sometimes'],
      );
      for (final String label in <String>['pouches', 'gum']) {
        expect(
          _from(
            habits: <PrefillHabit>[
              _habit(
                ViceCategory.nicotine,
                Unit.item,
                (int i) => 8,
                label: label,
              ),
            ],
          )['habits.smoke'],
          isNull,
        );
      }
      expect(
        _from(
          habits: <PrefillHabit>[
            _habit(ViceCategory.nicotine, Unit.item, (int i) => 8),
          ],
        )['habits.smoke'],
        isNull,
      );
    });
  });

  test('every suggestion is a valid answer to its question', () {
    final Map<String, IntakeSuggestion> s = _from(
      health: <HealthMetric, Map<DateTime, double>>{
        HealthMetric.bodyMass: _days(3, (int i) => 400),
        HealthMetric.height: _days(1, (int i) => 181),
        HealthMetric.restingHeartRate: _days(20, (int i) => 61),
        HealthMetric.stepCount: _days(20, (int i) => 2500, from: 1),
        HealthMetric.sleepAsleep: _days(30, (int i) => 30),
      },
      workouts: <HealthWorkout>[
        _w(
          addDays(_today, -3).add(const Duration(hours: 6)),
          25,
          'cycling',
          12,
        ),
      ],
    );
    // Out of range: 400 kg, half an hour's sleep.
    expect(s, isNot(contains('body.weight')));
    expect(s, isNot(contains('sleep.hours')));
    for (final MapEntry<String, IntakeSuggestion> e in s.entries) {
      final IntakeQuestion q = intakeQuestion(e.key)!;
      final Map<String, Object?> json = e.value.answerAt(_today).toJson();
      expect(IntakeAnswer.fromJson(json), isNotNull, reason: e.key);
      if (e.value.answer.choices case final List<String> c) {
        expect(q.choices, containsAll(c), reason: e.key);
      }
    }
  });

  group('disagreement', () {
    IntakeAnswer n(num v) => IntakeAnswer(at: _today, number: v);
    IntakeAnswer c(String v) => IntakeAnswer(at: _today, choices: <String>[v]);

    test('counts only what differs noticeably', () {
      final IntakeQuestion weight = intakeQuestion('body.weight')!;
      expect(prefillDisagrees(weight, n(90), n(87.5)), isTrue);
      expect(prefillDisagrees(weight, n(90), n(88.5)), isFalse);
      final IntakeQuestion hr = intakeQuestion('health.restingHr')!;
      expect(prefillDisagrees(hr, n(60), n(66)), isTrue);
      expect(prefillDisagrees(hr, n(60), n(64)), isFalse);
      final IntakeQuestion alcohol = intakeQuestion('diet.alcohol')!;
      expect(prefillDisagrees(alcohol, n(10), n(14)), isTrue);
      expect(prefillDisagrees(alcohol, n(20), n(24)), isFalse);
      final IntakeQuestion steps = intakeQuestion('activity.steps')!;
      expect(prefillDisagrees(steps, c('No idea'), c('Over 10,000')), isTrue);
      expect(
        prefillDisagrees(steps, c('Over 10,000'), c('Over 10,000')),
        isFalse,
      );
    });

    test('never for free text or preferences', () {
      final IntakeAnswer a = IntakeAnswer(at: _today, text: 'Nothing much');
      final IntakeAnswer b = IntakeAnswer(at: _today, text: 'Running');
      expect(prefillDisagrees(intakeQuestion('activity.now')!, a, b), isFalse);
      expect(
        prefillDisagrees(
          intakeQuestion('schedule.time')!,
          c('Around lunch'),
          c('Evening, 5 to 8'),
        ),
        isFalse,
      );
    });
  });

  group('the page', () {
    final DateTime now = DateTime(2026, 12, 9, 8);
    final Map<String, IntakeSuggestion> suggested = <String, IntakeSuggestion>{
      'body.weight': IntakeSuggestion(
        IntakeAnswer(at: now, number: 82.4),
        PrefillFrom.health,
        'From Apple Health, yesterday',
      ),
      'body.height': IntakeSuggestion(
        IntakeAnswer(at: now, number: 180),
        PrefillFrom.health,
        'From Apple Health',
      ),
    };

    Future<void> open(
      WidgetTester tester,
      FakeIntakeStore store,
      IntakeMode mode,
    ) async {
      tester.view.physicalSize = const Size(390 * 3, 4000 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      store.suggestions = suggested;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...store.overrides,
            trainingProfileProvider.overrideWithValue(
              const AsyncData<TrainingProfile?>(null),
            ),
          ],
          child: MaterialApp(home: IntakePage(mode: mode)),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows suggestions with their source and Next accepts them', (
      WidgetTester tester,
    ) async {
      final FakeIntakeStore store = FakeIntakeStore(
        CoachState(
          intake: IntakeState(
            answers: <String, IntakeAnswer>{
              for (final IntakeQuestion q in intakeBank)
                if (q.section.index < IntakeSection.body.index)
                  q.id: IntakeAnswer.skipped(now),
            },
          ),
        ),
      );
      await withClock(Clock.fixed(now), () async {
        await open(tester, store, IntakeMode.full);
        expect(
          find.text(IntakePage.prefilled(2, <PrefillFrom>{PrefillFrom.health})),
          findsOneWidget,
        );
        expect(find.text('From Apple Health, yesterday'), findsOneWidget);
        expect(find.text('82.4'), findsOneWidget);
        expect(store.state.intake.answers['body.weight'], isNull);

        // Changing one keeps the change; Next accepts the other as shown.
        await tester.enterText(find.text('180'), '181');
        await tester.tap(find.text(IntakePage.next));
        await tester.pumpAndSettle();
      });
      expect(store.state.intake.answers['body.weight']!.number, 82.4);
      expect(store.state.intake.answers['body.height']!.number, 181);
    });

    testWidgets(
      'the answers page shows the data, offering it where it disagrees',
      (WidgetTester tester) async {
        final FakeIntakeStore store = FakeIntakeStore(
          CoachState(
            intake: IntakeState(
              answers: <String, IntakeAnswer>{
                'body.weight': IntakeAnswer(at: now, number: 90),
                'body.height': IntakeAnswer(at: now, number: 180),
              },
              finishedAt: now,
            ),
          ),
        );
        await withClock(Clock.fixed(now), () async {
          await open(tester, store, IntakeMode.review);
          expect(
            find.text('From Apple Health, yesterday: 82.4 kg'),
            findsOneWidget,
          );
          expect(find.text(IntakePage.useThis), findsOneWidget);
          expect(find.text(IntakePage.matches), findsOneWidget);
          await tester.ensureVisible(find.text(IntakePage.useThis));
          await tester.pumpAndSettle();
          await tester.tap(find.text(IntakePage.useThis));
          await tester.pumpAndSettle();
        });
        expect(store.state.intake.answers['body.weight']!.number, 82.4);
        expect(find.text(IntakePage.useThis), findsNothing);
        expect(find.text(IntakePage.matches), findsNWidgets(2));
      },
    );
  });
}
