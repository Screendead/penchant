// The coach's request and checks (lib/train/coach.dart): what leaves the
// device while the Health switch is off, and the red-flag and reply checks it
// shares with functions/coach.js through functions/coach_fixture.json.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/coach.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/train_setup.dart' show cardioWord;

final Map<String, Object?> _fixture =
    jsonDecode(File('functions/coach_fixture.json').readAsStringSync())
        as Map<String, Object?>;

Map<String, Object?> _payload({required bool ask}) {
  final Map<String, Object?> p =
      jsonDecode(jsonEncode(_fixture['payload'])) as Map<String, Object?>;
  if (!ask) {
    p['mode'] = 'week';
    p.remove('question');
  }
  return p;
}

List<String> _list(String key) => <String>[
  for (final Object? v in _fixture[key]! as List<Object?>) v! as String,
];

void main() {
  group('shared with functions/coach.js', () {
    test('the lists are the fixture’s', () {
      expect(coachRedFlagTerms, _list('redFlagTerms'));
      expect(coachDeniedTerms, _list('deniedTerms'));
      expect(coachOffMenuTerms, _list('offMenuTerms'));
      expect(coachNumberWords, _list('numberWords'));
      expect(programmeExercises()..sort(), _list('exercises'));
      expect(<String>[
        for (final CardioActivity c in CardioActivity.values) cardioWord(c),
      ], _list('cardio'));
    });

    test('each red-flag case reads as the server reads it', () {
      for (final Object? c in _fixture['redFlagCases']! as List<Object?>) {
        final Map<String, Object?> rc = c! as Map<String, Object?>;
        expect(
          firstCoachTerm(rc['text']! as String, coachRedFlagTerms) != null,
          rc['flag'],
          reason: rc['text']! as String,
        );
      }
    });

    test('each reply case gets the server’s reason', () {
      for (final Object? c in _fixture['checkCases']! as List<Object?>) {
        final Map<String, Object?> cc = c! as Map<String, Object?>;
        expect(
          checkCoachReply(cc['reply'], <String, Object?>{
            ..._payload(ask: cc['mode'] != 'week'),
            if (cc['question'] case final String q) 'question': q,
          }),
          cc['expect'],
          reason: jsonEncode(cc['reply']),
        );
      }
    });

    test('a recorded warning sign or a red-flag note is never sent', () {
      final Map<String, Object?> sign = _payload(ask: false);
      ((sign['logs']! as List<Object?>).first! as Map)['after'] = 'warningSign';
      expect(coachRedFlagIn(sign), isTrue);
      final Map<String, Object?> note = _payload(ask: true);
      note['question'] = 'I felt light-headed on the stairs.';
      expect(coachRedFlagIn(note), isTrue);
      expect(coachRedFlagIn(_payload(ask: true)), isFalse);
    });
  });

  group('coachRequest', () {
    final DateTime now = DateTime(2026, 12, 8, 9, 30);
    TrainingProfile profile({required bool shares}) => TrainingProfile(
      gate: GateOutcome.normal,
      screenedAt: DateTime(2026, 10, 1),
      startedOn: DateTime(2026, 10, 27),
      birthYear: 1987,
      restingHr: 57,
      bodyKg: 81.5,
      equipment: const <Equipment>{Equipment.dumbbells},
      coachSeesHealth: shares,
    );
    final List<SessionLog> logs = <SessionLog>[
      SessionLog(
        id: 'log-secret-id',
        sessionKey: 'n-w05-str-a',
        plannedFor: DateTime(2026, 12, 5),
        outcome: SessionOutcome.done,
        loggedAt: DateTime(2026, 12, 5, 19),
        effort: 14,
        feltAfter: Felt.good,
        feltNextDay: Felt.drained,
        note: 'Squats felt heavy.',
      ),
    ];
    const Readiness readiness = Readiness(ReadinessLevel.easy, <String>[
      'You slept less than six hours.',
    ]);
    const CoachHealth health = CoachHealth(
      hrvMs: 47,
      restingHr: 63,
      sleepHours: 5.5,
      vo2Max: 33.4,
    );

    Map<String, Object?> request({required bool shares}) {
      final TrainingProfile p = profile(shares: shares);
      return coachRequest(
        mode: CoachMode.ask,
        profile: p,
        state: trainState(profile: p, logs: logs, now: now),
        upcoming: upcoming(
          profile: p,
          logs: logs,
          readiness: readiness,
          now: now,
        ),
        logs: logs,
        readiness: readiness,
        now: now,
        health: health,
        question: 'Can I swap today for a ride?',
      );
    }

    test('sends no Health figure while the switch is off', () {
      final Map<String, Object?> off = request(shares: false);
      expect(off.keys.toSet(), <String>{
        'mode',
        'plan',
        'logs',
        'meal',
        'menu',
        'question',
      });
      final String sent = jsonEncode(off);
      for (final String leak in <String>[
        'You slept',
        '1987',
        '57',
        '81.5',
        '47',
        '63',
        '33.4',
        'bpm',
        'log-secret-id',
        '2026',
      ]) {
        expect(sent, isNot(contains(leak)), reason: leak);
      }
      expect((off['plan']! as Map<String, Object?>)['readiness'], 'easy');
    });

    test('adds the summary, and nothing else, once the switch is on', () {
      final Map<String, Object?> on = request(shares: true);
      final Map<String, Object?> off = request(shares: false);
      expect(on['health'], health.toJson());
      expect(<String, Object?>{...on}..remove('health'), off);
    });

    test('has the shape the server takes', () {
      final Map<String, Object?> sent = request(shares: true);
      final Map<String, Object?> fixture = _payload(ask: true);
      Set<String> keys(Object? m) => (m! as Map<String, Object?>).keys.toSet();
      expect(keys(sent['plan']), keys(fixture['plan']));
      expect(keys(sent['menu']), keys(fixture['menu']));
      final Object? coming =
          ((sent['plan']! as Map<String, Object?>)['coming']! as List).first;
      final Object? fixtureComing =
          ((fixture['plan']! as Map<String, Object?>)['coming']! as List).first;
      expect(keys(coming), keys(fixtureComing));
      expect(
        keys((sent['logs']! as List<Object?>).single),
        keys((fixture['logs']! as List<Object?>).first),
      );
      expect(keys(sent['health']), <String>{
        'hrvMs',
        'restingHr',
        'sleepHours',
        'vo2Max',
      });
    });
  });
}
