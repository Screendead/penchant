import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/year/year_data.dart';

import 'fakes.dart';

final Vice _coffee = fakeVice('coffee');
final Vice _tea = fakeVice('tea');

List<ViceActivity> _daily(
  String viceID,
  DateTime from,
  int days,
  int q,
) => <ViceActivity>[
  for (int d = 0; d < days; d++)
    fakeActivity(viceID, q, DateTime(from.year, from.month, from.day + d, 9)),
];

SessionLog _log(
  String id,
  DateTime day, {
  SessionOutcome outcome = SessionOutcome.done,
  String key = 'n-w01-easy',
}) => SessionLog(id: id, sessionKey: key, plannedFor: day, outcome: outcome);

LoggedWeighIn _weigh(DateTime at, double kg) => LoggedWeighIn(
  WeighIn(at: at, kg: kg),
  id: at.toIso8601String(),
  createdAt: at,
);

void main() {
  test('the story is offered through December and the first half of '
      'January', () {
    expect(reviewYearFor(DateTime(2026, 11, 30, 23, 59)), isNull);
    expect(reviewYearFor(DateTime(2026, 12, 1)), 2026);
    expect(reviewYearFor(DateTime(2026, 12, 31, 23, 59)), 2026);
    expect(reviewYearFor(DateTime(2027, 1, 15, 23, 59)), 2026);
    expect(reviewYearFor(DateTime(2027, 1, 16)), isNull);
  });

  test('only the year’s entries of habits that still exist count, each on '
      'its own local day across the clock change', () {
    final YearSummary s = buildYearSummary(
      year: 2026,
      today: DateTime(2026, 12, 14, 20),
      vices: <Vice>[_coffee],
      journal: <ViceActivity>[
        ..._daily('coffee', DateTime(2026, 3, 27), 6, 1),
        fakeActivity('coffee', 5, DateTime(2025, 12, 31, 23, 30)),
        fakeActivity('gone', 5, DateTime(2026, 6, 1, 9)),
        // Tomorrow, from a device clock ahead of this one.
        fakeActivity('coffee', 5, DateTime(2026, 12, 15, 9)),
        fakeActivity('coffee', 1, DateTime(2026, 3, 29, 23, 30), amount: 0.5),
      ],
    )!;
    final HabitYear coffee = s.habits.single;
    // Six days, March 29 holding two entries: the cover counts days, which
    // no habit's own line can outnumber.
    expect(s.daysLogged, 6);
    expect(s.start, DateTime(2026, 3, 27));
    expect(s.end, DateTime(2026, 12, 15));
    expect(s.beganLate, isTrue);
    expect(s.running, isTrue);
    // March 29 is day 87 of 2026 and the night the clocks go forward in
    // Europe; the half measure lands on it, not the day after.
    expect(coffee.daily[87], 1.5);
    expect(coffee.daily[88], 1);
    expect(coffee.total, 6.5);
    expect(coffee.daysLogged, 6);
  });

  test('busiest and quietest compare months by their days in the span, and '
      'a month with under a week in it never stands for one', () {
    final YearSummary s = buildYearSummary(
      year: 2026,
      today: DateTime(2026, 12, 3),
      vices: <Vice>[_coffee],
      journal: <ViceActivity>[
        // Began October 20: 12 days at 3 a day reads busier than November's
        // 30 at 2, though November's total is larger.
        ..._daily('coffee', DateTime(2026, 10, 20), 12, 3),
        ..._daily('coffee', DateTime(2026, 11, 1), 30, 2),
        // December's 3 days at 9 a day are too few to count.
        ..._daily('coffee', DateTime(2026, 12, 1), 3, 9),
      ],
    )!;
    final HabitYear coffee = s.habits.single;
    expect(coffee.busiest?.month, 10);
    expect(coffee.busiest?.perDay, 3);
    expect(coffee.quietest?.month, 11);
    expect(coffee.quietest?.perDay, 2);
    expect(s.clearDays, 0);
  });

  test('a habit with too few days gets no card, and one month alone has no '
      'busiest or quietest', () {
    final YearSummary s = buildYearSummary(
      year: 2026,
      today: DateTime(2026, 12, 31),
      vices: <Vice>[_coffee, _tea],
      journal: <ViceActivity>[
        ..._daily('coffee', DateTime(2026, 12, 1), 20, 1),
        ..._daily('tea', DateTime(2026, 12, 1), habitFloorDays - 1, 1),
      ],
    )!;
    expect(s.habits.map((HabitYear h) => h.vice.id), <String>['coffee']);
    expect(s.habits.single.busiest, isNull);
    expect(s.habits.single.quietest, isNull);
    // Days 21 to 31 have no entry; the tea entries sit inside coffee's days.
    expect(s.clearDays, 11);
    expect(s.running, isFalse);
  });

  test('a past year runs to its last day, and a leap year has 366', () {
    final YearSummary s = buildYearSummary(
      year: 2028,
      today: DateTime(2029, 1, 10),
      vices: <Vice>[_coffee],
      journal: _daily('coffee', DateTime(2028, 12, 25), 7, 1),
    )!;
    expect(s.dayCount, 366);
    expect(s.end, DateTime(2029, 1, 1));
    expect(s.habits.single.daily.length, 366);
    expect(s.habits.single.daily[365], 1);
  });

  test('a year with no entry has no story', () {
    expect(
      buildYearSummary(
        year: 2026,
        today: DateTime(2026, 12, 14),
        vices: <Vice>[_coffee],
        journal: _daily('coffee', DateTime(2025, 6, 1), 30, 1),
      ),
      isNull,
    );
  });

  test('training counts the plan’s finished sessions of the year, not '
      'snacks, skips or last year', () {
    List<SessionLog> logs(int done) => <SessionLog>[
      for (int i = 0; i < done; i++) _log('d$i', DateTime(2026, 11, 2 + i)),
      _log('skip', DateTime(2026, 11, 20), outcome: SessionOutcome.skipped),
      _log('part', DateTime(2026, 11, 21), outcome: SessionOutcome.partial),
      _log('snack', DateTime(2026, 11, 22), key: 'snack'),
      _log('old', DateTime(2025, 11, 22)),
    ];
    YearSummary build(int done) => buildYearSummary(
      year: 2026,
      today: DateTime(2026, 12, 14),
      vices: <Vice>[_coffee],
      journal: _daily('coffee', DateTime(2026, 11, 1), 10, 1),
      sessions: logs(done),
    )!;
    expect(build(trainingFloorSessions - 1).training, isNull);
    final TrainingYear t = build(4).training!;
    expect(t.sessions, 4);
    expect(t.first, DateTime(2026, 11, 2));
    expect(t.days, <int>[305, 306, 307, 308]);
    // None was timed, so none counts time, whatever its planned length.
    expect(t.minutes, 0);
    expect(t.timed, 0);
  });

  test('time trained is how long sessions took, not their planned length', () {
    const SessionSnapshot served = SessionSnapshot(
      key: 'n-w01-easy',
      spec: SessionSpec(
        kind: SessionKind.easy,
        title: 'Easy 30',
        groups: <GroupSpec>[],
      ),
      minutes: 40,
    );
    final DateTime day = DateTime(2026, 11, 2);
    SessionLog log(String id, int i, {int? took, SessionHeart? heart}) =>
        SessionLog(
          id: id,
          sessionKey: served.key,
          plannedFor: DateTime(2026, 11, 2 + i),
          outcome: SessionOutcome.done,
          served: served,
          startedAt: took == null ? null : DateTime(2026, 11, 2 + i, 7),
          loggedAt: took == null
              ? null
              : DateTime(2026, 11, 2 + i, 7).add(Duration(minutes: took)),
          heart: heart,
        );
    final TrainingYear t = buildYearSummary(
      year: 2026,
      today: DateTime(2026, 12, 14),
      vices: <Vice>[_coffee],
      journal: _daily('coffee', day, 10, 1),
      sessions: <SessionLog>[
        log('a', 0, took: 25),
        log('b', 1, took: 52),
        log(
          'c',
          2,
          heart: const SessionHeart(minutes: 31, avgBpm: 130, maxBpm: 160),
        ),
        log('d', 3),
      ],
    )!.training!;
    expect(t.sessions, 4);
    expect(t.timed, 3);
    expect(t.minutes, 25 + 52 + 31);
  });

  test('weigh-ins give the year’s first and latest by their own time', () {
    final YearSummary s = buildYearSummary(
      year: 2026,
      today: DateTime(2026, 12, 14),
      vices: <Vice>[_coffee],
      journal: _daily('coffee', DateTime(2026, 11, 1), 10, 1),
      weighIns: <LoggedWeighIn>[
        _weigh(DateTime(2026, 12, 13, 7), 82.9),
        _weigh(DateTime(2025, 12, 20, 7), 90),
        _weigh(DateTime(2026, 11, 2, 7), 84.2),
        _weigh(DateTime(2026, 11, 20, 7), 83.5),
      ],
    )!;
    expect(s.weight!.first.kg, 84.2);
    expect(s.weight!.latest.kg, 82.9);
    expect(s.weight!.days, hasLength(3));
  });
}
