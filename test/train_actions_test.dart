import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/readiness.dart';
import 'package:tracker/train/train_actions.dart';

final DateTime _now = DateTime(2026, 12, 8, 19, 30);

final TrainingProfile _profile = TrainingProfile(
  gate: GateOutcome.normal,
  screenedAt: DateTime(2026, 10, 1, 9),
  startedOn: DateTime(2026, 10, 1),
  birthYear: 1996,
  restingHr: 58,
  bodyKg: 65,
  trainAtMinute: 7 * 60,
  weekdays: const <int>{2, 4, 6},
  equipment: const <Equipment>{Equipment.dumbbells},
  cardio: CardioActivity.cycling,
  notify: false,
);

SessionPlan _intervals() => weekSessions(
  10,
  Track.normal,
  equipment: _profile.equipment,
  cardio: _profile.cardio,
).firstWhere((SessionPlan p) => p.kind == SessionKind.intervals);

SessionLog _logged(
  SessionOutcome outcome, {
  Felt? felt,
  bool warningSigns = false,
}) => loggedSession(
  id: 'a',
  session: ScheduledSession(
    plan: applyReadiness(_intervals(), const Readiness(ReadinessLevel.easy)),
    at: DateTime(2026, 12, 8, 18),
  ),
  outcome: outcome,
  effort: 15,
  felt: felt,
  warningSigns: warningSigns,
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

    test('"worse" without a warning sign drops back, never stops', () {
      expect(
        checkInVerdict(_logged(SessionOutcome.done, felt: Felt.worse)),
        CheckInVerdict.dropBack,
      );
    });

    test('a warning sign stops, whatever he felt', () {
      for (final Felt felt in Felt.values) {
        expect(
          checkInVerdict(
            _logged(SessionOutcome.partial, felt: felt, warningSigns: true),
          ),
          CheckInVerdict.stopSeeDoctor,
        );
      }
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

    test('worse moves to pacing; drained drops back', () {
      expect(
        checkInVerdict(withNextDay(done, Felt.worse, warningSigns: false)),
        CheckInVerdict.toPacing,
      );
      expect(
        checkInVerdict(withNextDay(done, Felt.drained, warningSigns: false)),
        CheckInVerdict.dropBack,
      );
      expect(
        checkInVerdict(withNextDay(done, Felt.fine, warningSigns: false)),
        CheckInVerdict.carryOn,
      );
    });

    test('a warning sign then stops, and the rest of the log is kept', () {
      final SessionLog updated = withNextDay(
        done,
        Felt.good,
        warningSigns: true,
      );
      expect(checkInVerdict(updated), CheckInVerdict.stopSeeDoctor);
      expect(
        (updated.id, updated.sessionKey, updated.plannedFor, updated.effort),
        (done.id, done.sessionKey, done.plannedFor, done.effort),
      );
    });
  });

  group('new safety answers', () {
    const GateResult clear = GateResult(GateOutcome.normal);
    const GateResult wait = GateResult(GateOutcome.normal, waitDays: 7);

    test('one clear set does not end pacing; a confirmed return does', () {
      expect(
        settledGate(clear, pacingNow: true, returnConfirmed: false),
        GateOutcome.pacing,
      );
      expect(
        settledGate(clear, pacingNow: true, returnConfirmed: true),
        GateOutcome.normal,
      );
      expect(
        settledGate(clear, pacingNow: false, returnConfirmed: false),
        GateOutcome.normal,
      );
    });

    test('see a doctor is never softened', () {
      for (final bool pacingNow in <bool>[true, false]) {
        for (final bool confirmed in <bool>[true, false]) {
          expect(
            settledGate(
              const GateResult(GateOutcome.seeDoctor),
              pacingNow: pacingNow,
              returnConfirmed: confirmed,
            ),
            GateOutcome.seeDoctor,
          );
        }
      }
    });

    test('a wait moves the start; otherwise a plan under way keeps its '
        'start', () {
      expect(
        startAfter(wait, GateOutcome.normal, _now),
        DateTime(2026, 12, 15),
      );
      expect(
        startAfter(clear, GateOutcome.normal, _now),
        DateTime(2026, 12, 8),
      );
      expect(
        startAfter(
          clear,
          GateOutcome.normal,
          _now,
          current: _profile.startedOn,
        ),
        _profile.startedOn,
      );
      // A start still ahead was a wait; clear answers end it.
      expect(
        startAfter(
          clear,
          GateOutcome.normal,
          _now,
          current: DateTime(2026, 12, 12),
        ),
        DateTime(2026, 12, 8),
      );
    });

    test('restamp the screening and keep every setting', () {
      final TrainingProfile p = rescreened(
        _profile,
        const GateResult(GateOutcome.pacing),
        pacingNow: false,
        returnConfirmed: false,
        now: _now,
      );
      expect(
        (p.gate, p.screenedAt, p.startedOn),
        (GateOutcome.pacing, _now, _profile.startedOn),
      );
      expect(
        (
          p.birthYear,
          p.restingHr,
          p.bodyKg,
          p.trainAtMinute,
          p.weekdays,
          p.equipment,
          p.cardio,
          p.notify,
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
        ),
      );
    });

    test("take pacing's walk from new answers, keep it while pacing", () {
      TrainingProfile after(GateResult r, int? before) => rescreened(
        TrainingProfile(
          gate: GateOutcome.pacing,
          screenedAt: _now,
          startedOn: _profile.startedOn,
          birthYear: _profile.birthYear,
          pacingFromMinutes: before,
        ),
        r,
        pacingNow: false,
        returnConfirmed: false,
        now: _now,
      );
      expect(
        after(
          const GateResult(GateOutcome.pacing, pacingMinutes: 30),
          10,
        ).pacingFromMinutes,
        30,
      );
      expect(
        after(const GateResult(GateOutcome.pacing), 10).pacingFromMinutes,
        10,
      );
      expect(
        after(const GateResult(GateOutcome.normal), 10).pacingFromMinutes,
        isNull,
      );
    });

    test("mark the check-in's pacing kept by the return question", () {
      TrainingProfile after(
        GateOutcome r, {
        required bool pacingNow,
        bool ok = false,
      }) => rescreened(
        _profile,
        GateResult(r),
        pacingNow: pacingNow,
        returnConfirmed: ok,
        now: _now,
      );
      final TrainingProfile kept = after(GateOutcome.normal, pacingNow: true);
      expect((kept.gate, kept.pacingSeen), (GateOutcome.pacing, true));
      final TrainingProfile left = after(
        GateOutcome.normal,
        pacingNow: true,
        ok: true,
      );
      expect((left.gate, left.pacingSeen), (GateOutcome.normal, false));
      final TrainingProfile answered = after(
        GateOutcome.pacing,
        pacingNow: false,
      );
      expect((answered.gate, answered.pacingSeen), (GateOutcome.pacing, false));
    });
  });

  test('a stored key finds the plan it was served as', () {
    final SessionPlan plan = _intervals();
    expect(planForKey(plan.key, _profile)?.key, plan.key);
    final String eased = '${plan.key}${readinessKeyMark}rest';
    expect(planForKey(eased, _profile)?.key, eased);
    expect(planForKey('gone', _profile), isNull);
    expect(planForKey(pacingSession(2).key, _profile)?.minutes, 10);
  });
}
