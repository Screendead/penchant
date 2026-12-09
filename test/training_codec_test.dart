import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/account/account.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/training.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/train_setup.dart' show TrainSettings;

void main() {
  final TrainingProfile profile = TrainingProfile(
    weekSetAt: DateTime.utc(2026, 12, 1, 9, 30),
    startedOn: DateTime(2026, 12, 7),
    birthYear: 1990,
    startWeek: 5,
    restingHr: 58,
    bodyKg: 72.5,
    trainAtMinute: 7 * 60 + 15,
    weekdays: const <int>{2, 4, 6},
    equipment: const <Equipment>{
      Equipment.dumbbells,
      Equipment.band,
      Equipment.gym,
    },
    cardio: CardioActivity.cycling,
    notify: false,
    coachSeesHealth: true,
  );

  group('TrainingProfile', () {
    test('round-trips every field', () {
      final TrainingProfile read = readTrainingProfile(
        trainingProfileContent(profile),
      )!;
      expect(read.weekSetAt.isAtSameMomentAs(profile.weekSetAt), isTrue);
      expect(read.startWeek, 5);
      expect(read.startedOn, profile.startedOn);
      expect(read.startedOn.hour, 0);
      expect(read.birthYear, 1990);
      expect(read.restingHr, 58);
      expect(read.bodyKg, 72.5);
      expect(read.trainAtMinute, 435);
      expect(read.weekdays, <int>{2, 4, 6});
      expect(read.equipment, <Equipment>{
        Equipment.dumbbells,
        Equipment.band,
        Equipment.gym,
      });
      expect(read.cardio, CardioActivity.cycling);
      expect(read.notify, isFalse);
      expect(read.coachSeesHealth, isTrue);
    });

    test('keeps the kit’s loads as they were set up, and a profile from '
        'before them has none', () {
      const KitLoads kit = KitLoads(
        db: PlateRack(
          handleKg: 2,
          handles: 2,
          plates: <Plates>[(kg: 1.25, count: 4), (kg: 2.5, count: 4)],
        ),
        kb: ListRack(weights: <double>[8, 12]),
      );
      final Map<String, Object?> content = trainingProfileContent(
        profile.copyWith(kit: kit),
      );
      expect(
        content.keys,
        everyElement(isIn(contentFields[trainingProfilesCollection]!)),
      );
      final TrainingProfile read = readTrainingProfile(content)!;
      expect(read.kit!.toJson(), kit.toJson());
      expect(rackLoads(read.kit!.db!, together: 2), <double>[2, 4.5, 7, 9.5]);
      expect(readTrainingProfile(trainingProfileContent(profile))!.kit, isNull);
      expect(trainingProfileContent(profile).containsKey(kitField), isFalse);
      // A kit that will not read is none, and the profile still reads.
      expect(
        readTrainingProfile(<String, Object?>{
          ...content,
          kitField: 'heavy',
        })!.kit,
        isNull,
      );
      // The settings form's copy keeps it.
      expect(
        const TrainSettings(
          birthYear: 1990,
          bodyKg: 72.5,
          trainAtMinute: 600,
          weekdays: <int>{1},
          equipment: <Equipment>{Equipment.dumbbells},
          cardio: CardioActivity.walking,
          notify: true,
        ).applyTo(read).kit,
        same(read.kit),
      );
    });

    test('reads a profile saved before the coach as not sharing Health', () {
      final TrainingProfile read = readTrainingProfile(
        <String, Object?>{...trainingProfileContent(profile)}
          ..remove(coachSeesHealthField),
      )!;
      expect(read.coachSeesHealth, isFalse);
      expect(
        readTrainingProfile(<String, Object?>{
          ...trainingProfileContent(profile),
          coachSeesHealthField: 'yes',
        })!.coachSeesHealth,
        isFalse,
      );
    });

    test('reads a profile from before placement, whatever the screen said', () {
      final Map<String, Object?> old = <String, Object?>{
        ...trainingProfileContent(profile),
        gateField: 'seeDoctor',
        'pacingFrom': 20,
        'pacingSeen': true,
      }..remove(startWeekField);
      final TrainingProfile read = readTrainingProfile(old)!;
      expect(read.startWeek, isNull);
      expect(read.birthYear, 1990);
      for (final String gate in <String>['pacing', 'normal', 'unknown']) {
        expect(
          readTrainingProfile(<String, Object?>{...old, gateField: gate}),
          isNotNull,
        );
      }
      final TrainingProfile noTime = readTrainingProfile(
        <String, Object?>{...old}
          ..remove(gateField)
          ..remove(weekSetAtField),
      )!;
      expect(noTime.weekSetAt, profile.startedOn);
    });

    test('clamps the start week to the programme', () {
      Object? week(Object? stored) => readTrainingProfile(<String, Object?>{
        ...trainingProfileContent(profile),
        startWeekField: stored,
      })!.startWeek;
      expect(week(0), 1);
      expect(week(99), programmeWeeks());
      expect(week('5'), isNull);
    });

    test('seals only the fields sealed.dart lists', () {
      expect(
        trainingProfileContent(profile).keys,
        everyElement(isIn(contentFields[trainingProfilesCollection]!)),
      );
    });

    test('is null without the start or birth year', () {
      final Map<String, Object?> good = trainingProfileContent(profile);
      for (final String key in <String>[startedOnField, birthYearField]) {
        expect(
          readTrainingProfile(<String, Object?>{...good}..remove(key)),
          isNull,
          reason: key,
        );
      }
      expect(
        readTrainingProfile(<String, Object?>{
          ...good,
          startedOnField: '2026-02-30',
        }),
        isNull,
      );
      expect(readTrainingProfile(const <String, Object?>{}), isNull);
    });

    test('reads bad settings as their defaults, never throwing', () {
      final TrainingProfile read = readTrainingProfile(<String, Object?>{
        ...trainingProfileContent(profile),
        restingHrField: 900,
        bodyKgField: 'heavy',
        trainAtMinuteField: 1440,
        weekdaysField: <Object?>[0, 8, 'Mon', null],
        equipmentField: <Object?>['barbell', 7, 'kettlebell'],
        cardioField: 'swimming',
        notifyField: 'yes',
      })!;
      expect(read.restingHr, isNull);
      expect(read.bodyKg, isNull);
      expect(read.trainAtMinute, 18 * 60);
      expect(read.weekdays, <int>{1, 3, 5});
      expect(read.equipment, <Equipment>{Equipment.kettlebell});
      expect(read.cardio, CardioActivity.walking);
      expect(read.notify, isTrue);
    });
  });

  group('SessionLog', () {
    final SessionLog log = SessionLog(
      id: 's1',
      sessionKey: 'n-w03-int',
      plannedFor: DateTime(2026, 12, 8),
      outcome: SessionOutcome.partial,
      loggedAt: DateTime.utc(2026, 12, 8, 18, 40),
      effort: 15,
      feltAfter: Felt.drained,
      feltNextDay: Felt.fine,
      note: 'Knee twinged on the last rep',
    );

    test('round-trips every field, the zone and next-day time included', () {
      final SessionLogContent read = SessionLogContent.read(
        's1',
        SessionLogContent(
          log,
          zone: 'Europe/London',
          feltNextDayAt: DateTime.utc(2026, 12, 9, 8),
        ).toMap(),
      )!;
      expect(read.log.id, 's1');
      expect(read.log.sessionKey, 'n-w03-int');
      expect(read.log.plannedFor, DateTime(2026, 12, 8));
      expect(read.log.outcome, SessionOutcome.partial);
      expect(read.log.loggedAt!.isAtSameMomentAs(log.loggedAt!), isTrue);
      expect(read.log.effort, 15);
      expect(read.log.feltAfter, Felt.drained);
      expect(read.log.feltNextDay, Felt.fine);
      expect(read.log.note, log.note);
      expect(read.zone, 'Europe/London');
      expect(
        read.feltNextDayAt!.isAtSameMomentAs(DateTime.utc(2026, 12, 9, 8)),
        isTrue,
      );
    });

    test('seals only the fields sealed.dart lists', () {
      expect(
        SessionLogContent(
          SessionLog(
            id: 's1',
            sessionKey: 'n-w03-int',
            plannedFor: DateTime(2026, 12, 8),
            outcome: SessionOutcome.done,
            results: const <SetLog>[SetLog(step: 0, reps: 8)],
            heart: const SessionHeart(minutes: 30, avgBpm: 120, maxBpm: 150),
            feedback: const SessionFeedback(enjoy: 3),
            breaches: const <BreachRecord>[
              BreachRecord(
                kind: BreachKind.kgHigh,
                step: 0,
                value: 20,
                verdict: BreachVerdict.carryOn,
                by: BreachBy.device,
              ),
            ],
            startedAt: DateTime.utc(2026, 12, 8, 18),
            timeline: const <StepMark>[StepMark(step: 0, atSec: 0)],
          ),
          zone: 'UTC',
          feltNextDayAt: DateTime.now(),
        ).toMap().keys,
        everyElement(isIn(contentFields[trainingSessionsCollection]!)),
      );
    });

    test('reads what it can of a log’s breaches and timeline', () {
      final SessionLog read = SessionLogContent.read('s1', <String, Object?>{
        ...SessionLogContent(log).toMap(),
        'br': <Object?>[
          <String, Object?>{
            'kind': 'hr_stop',
            'step': 3,
            'value': 181,
            'verdict': 'end',
            'by': 'device',
          },
          <String, Object?>{'kind': 'hr_fast', 'step': 3, 'value': 1},
          'x',
        ],
        't0': 'yesterday',
        'tl': <Object?>[0, 0, 3, 120, 103, 200, 250, 300, 4, -5, 7],
        'fb': 4,
      })!.log;
      expect(read.breaches.single.kind, BreachKind.hrStop);
      expect(read.breaches.single.verdict, BreachVerdict.end);
      expect(read.startedAt, isNull);
      expect(
        <(int, int, bool)>[
          for (final StepMark m in read.timeline) (m.step, m.atSec, m.rest),
        ],
        <(int, int, bool)>[(0, 0, false), (3, 120, false), (3, 200, true)],
      );
      expect(read.feedback, isNull);
    });

    test('is null without its key, day or outcome', () {
      final Map<String, Object?> good = SessionLogContent(log).toMap();
      for (final String key in <String>[
        sessionKeyField,
        plannedForField,
        sessionOutcomeField,
      ]) {
        expect(
          SessionLogContent.read('s1', <String, Object?>{...good}..remove(key)),
          isNull,
          reason: key,
        );
      }
      expect(
        SessionLogContent.read('s1', <String, Object?>{
          ...good,
          sessionOutcomeField: 'abandoned',
        }),
        isNull,
      );
    });

    test('reads bad optional values as absent, never throwing', () {
      final SessionLog read = SessionLogContent.read('s1', <String, Object?>{
        ...SessionLogContent(log).toMap(),
        loggedAtField: '18:40',
        effortField: 21,
        feltAfterField: 'great',
        feltNextDayField: 3,
        sessionNoteField: '   ',
        feltNextDayAtField: 1.5,
      })!.log;
      expect(read.loggedAt, isNull);
      expect(read.effort, isNull);
      expect(read.feltAfter, isNull);
      expect(read.feltNextDay, isNull);
      expect(read.note, isNull);
    });
  });

  test('both collections are born sealed and swept with the account', () {
    for (final String collection in <String>[
      trainingProfilesCollection,
      trainingSessionsCollection,
    ]) {
      expect(bornSealedCollections, contains(collection));
      expect(Account.ownedCollections, contains(collection));
    }
  });
}
