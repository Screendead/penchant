import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/readiness.dart';
import 'package:tracker/train/train_actions.dart';

final DateTime _now = DateTime(2026, 12, 8, 19, 30);

final TrainingProfile _profile = TrainingProfile(
  weekSetAt: DateTime(2026, 10, 1, 9),
  startedOn: DateTime(2026, 10, 1),
  birthYear: 1996,
  startWeek: 3,
  restingHr: 58,
  bodyKg: 65,
  trainAtMinute: 7 * 60,
  weekdays: const <int>{2, 4, 6},
  equipment: const <Equipment>{Equipment.dumbbells},
  cardio: CardioActivity.cycling,
  notify: false,
  coachSeesHealth: true,
);

SessionPlan _intervals() => weekSessions(
  10,
  equipment: _profile.equipment,
  cardio: _profile.cardio,
).firstWhere((SessionPlan p) => p.kind == SessionKind.intervals);

SessionLog _logged(SessionOutcome outcome, {Felt? felt}) => loggedSession(
  id: 'a',
  session: ScheduledSession(
    plan: applyReadiness(_intervals(), const Readiness(ReadinessLevel.easy)),
    at: DateTime(2026, 12, 8, 18),
  ),
  outcome: outcome,
  effort: 15,
  felt: felt,
  now: _now,
);

void main() {
  group('the log an after-session answer becomes', () {
    test('keeps the served key and the session’s day', () {
      final SessionLog log = _logged(SessionOutcome.done, felt: Felt.fine);
      expect(log.sessionKey, '${_intervals().key}${readinessKeyMark}easy');
      expect(log.plannedFor, DateTime(2026, 12, 8));
      expect(log.loggedAt, _now);
      expect(checkInVerdict(log), CheckInVerdict.carryOn);
    });

    test('drained is ordinary; worse drops back', () {
      expect(
        checkInVerdict(_logged(SessionOutcome.done, felt: Felt.drained)),
        CheckInVerdict.carryOn,
      );
      expect(
        checkInVerdict(_logged(SessionOutcome.done, felt: Felt.worse)),
        CheckInVerdict.dropBack,
      );
    });

    test('a skipped session carries no effort or feeling', () {
      final SessionLog log = _logged(
        SessionOutcome.skipped,
        felt: Felt.drained,
      );
      expect((log.effort, log.feltAfter), (null, null));
      expect(checkInVerdict(log), CheckInVerdict.carryOn);
    });
  });

  group('the next morning’s answer', () {
    final SessionLog done = _logged(SessionOutcome.done, felt: Felt.good);

    test('drained or worse drops back, and the rest of the log is kept', () {
      expect(
        checkInVerdict(withNextDay(done, Felt.worse)),
        CheckInVerdict.dropBack,
      );
      expect(
        checkInVerdict(withNextDay(done, Felt.drained)),
        CheckInVerdict.dropBack,
      );
      final SessionLog fine = withNextDay(done, Felt.fine);
      expect(checkInVerdict(fine), CheckInVerdict.carryOn);
      expect(
        (
          fine.id,
          fine.sessionKey,
          fine.plannedFor,
          fine.effort,
          fine.feltAfter,
        ),
        (done.id, done.sessionKey, done.plannedFor, done.effort, Felt.good),
      );
    });
  });

  group('moving the week', () {
    test('restamps where the plan starts and keeps every setting', () {
      final TrainingProfile moved = movedToWeek(_profile, 6, _now);
      expect((moved.startWeek, moved.weekSetAt), (6, _now));
      expect(moved.startedOn, _profile.startedOn);
      expect(
        (
          moved.birthYear,
          moved.restingHr,
          moved.bodyKg,
          moved.trainAtMinute,
          moved.weekdays,
          moved.equipment,
          moved.cardio,
          moved.notify,
          moved.coachSeesHealth,
        ),
        (
          _profile.birthYear,
          _profile.restingHr,
          _profile.bodyKg,
          _profile.trainAtMinute,
          _profile.weekdays,
          _profile.equipment,
          _profile.cardio,
          _profile.notify,
          _profile.coachSeesHealth,
        ),
      );
    });

    test('stays inside the programme and brings a later start to today', () {
      expect(movedToWeek(_profile, 99, _now).startWeek, programmeWeeks());
      expect(movedToWeek(_profile, 0, _now).startWeek, 1);
      final TrainingProfile waiting = _profile.copyWith(
        startedOn: DateTime(2026, 12, 15),
      );
      expect(movedToWeek(waiting, 5, _now).startedOn, DateTime(2026, 12, 8));
    });

    test('the replay serves the chosen week from then on', () {
      final TrainingProfile moved = movedToWeek(_profile, 7, _now);
      expect(
        trainState(profile: moved, logs: const <SessionLog>[], now: _now).week,
        7,
      );
    });
  });

  test('a stored key finds the plan it was served as', () {
    final SessionPlan plan = _intervals();
    expect(planForKey(plan.key, _profile)?.key, plan.key);
    final String eased = '${plan.key}${readinessKeyMark}rest';
    expect(planForKey(eased, _profile)?.key, eased);
    expect(planForKey('gone', _profile), isNull);
    expect(planForKey('p-l2', _profile), isNull);
  });
}
