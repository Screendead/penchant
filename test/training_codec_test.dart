import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/account/account.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/training.dart';
import 'package:tracker/train/model.dart';

void main() {
  final TrainingProfile profile = TrainingProfile(
    gate: GateOutcome.pacing,
    screenedAt: DateTime.utc(2026, 12, 1, 9, 30),
    startedOn: DateTime(2026, 12, 7),
    birthYear: 1990,
    restingHr: 58,
    bodyKg: 72.5,
    trainAtMinute: 7 * 60 + 15,
    weekdays: const <int>{2, 4, 6},
    equipment: const <Equipment>{Equipment.dumbbells, Equipment.band},
    cardio: CardioActivity.cycling,
    notify: false,
    coachSeesHealth: true,
    pacingFromMinutes: 30,
    pacingSeen: true,
  );

  group('TrainingProfile', () {
    test('round-trips every field', () {
      final TrainingProfile read = readTrainingProfile(
        trainingProfileContent(profile),
      )!;
      expect(read.gate, profile.gate);
      expect(read.screenedAt.isAtSameMomentAs(profile.screenedAt), isTrue);
      expect(read.startedOn, profile.startedOn);
      expect(read.startedOn.hour, 0);
      expect(read.birthYear, 1990);
      expect(read.restingHr, 58);
      expect(read.bodyKg, 72.5);
      expect(read.trainAtMinute, 435);
      expect(read.weekdays, <int>{2, 4, 6});
      expect(read.equipment, <Equipment>{Equipment.dumbbells, Equipment.band});
      expect(read.cardio, CardioActivity.cycling);
      expect(read.notify, isFalse);
      expect(read.coachSeesHealth, isTrue);
      expect(read.pacingFromMinutes, 30);
      expect(read.pacingSeen, isTrue);
      expect(read.track, Track.pacing);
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

    test('reads a profile saved before the pacing walk as having none', () {
      expect(
        readTrainingProfile(
          <String, Object?>{...trainingProfileContent(profile)}
            ..remove(pacingFromField),
        )!.pacingFromMinutes,
        isNull,
      );
      expect(
        readTrainingProfile(<String, Object?>{
          ...trainingProfileContent(profile),
          pacingFromField: -5,
        })!.pacingFromMinutes,
        isNull,
      );
    });

    test('seals only the fields sealed.dart lists', () {
      expect(
        trainingProfileContent(profile).keys,
        everyElement(isIn(contentFields[trainingProfilesCollection]!)),
      );
    });

    test('is null without the screen, its time, the start or birth year', () {
      final Map<String, Object?> good = trainingProfileContent(profile);
      for (final String key in <String>[
        gateField,
        screenedAtField,
        startedOnField,
        birthYearField,
      ]) {
        expect(
          readTrainingProfile(<String, Object?>{...good}..remove(key)),
          isNull,
          reason: key,
        );
      }
      expect(
        readTrainingProfile(<String, Object?>{...good, gateField: 'unknown'}),
        isNull,
      );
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

    test('reads a profile saved before the pacing walk as having none', () {
      expect(
        readTrainingProfile(
          <String, Object?>{...trainingProfileContent(profile)}
            ..remove(pacingFromField),
        )!.pacingFromMinutes,
        isNull,
      );
      expect(
        readTrainingProfile(<String, Object?>{
          ...trainingProfileContent(profile),
          pacingFromField: -5,
        })!.pacingFromMinutes,
        isNull,
      );
    });

    test('seals only the fields sealed.dart lists', () {
      expect(
        SessionLogContent(
          log,
          zone: 'UTC',
          feltNextDayAt: DateTime.now(),
        ).toMap().keys,
        everyElement(isIn(contentFields[trainingSessionsCollection]!)),
      );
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
