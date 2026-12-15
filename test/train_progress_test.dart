// What the eye cannot check on Progress and a session's detail: the
// arithmetic that turns a log and Health's series into the graph, the
// history and the trends, and what a corrected set and a delete send.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/progress/progress_data.dart';
import 'package:tracker/train/progress/session_chart.dart';
import 'package:tracker/train/progress/session_detail_page.dart';
import 'package:tracker/train/debrief/debrief_facts.dart' show debriefOf;
import 'package:tracker/train/progress/set_fix_sheet.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/session_heart.dart';
import 'package:tracker/train/ui/train_heart_chart.dart';
import 'package:tracker/train/ui/train_ui.dart';

import 'fake_writes.dart';
import 'fakes.dart';
import 'insights_harness.dart' show FixedToday;

const SessionSpec _intervals = SessionSpec(
  kind: SessionKind.intervals,
  title: 'Intervals',
  warmup: <StepSpec>[
    StepSpec(variant: 'walk', seconds: 600, zone: Zone(ZoneType.hr, 50, 65)),
  ],
  groups: <GroupSpec>[
    GroupSpec(
      rounds: 2,
      steps: <StepSpec>[
        StepSpec(variant: 'run', seconds: 240, zone: Zone(ZoneType.hr, 85, 95)),
        StepSpec(
          variant: 'walk',
          seconds: 180,
          zone: Zone(ZoneType.hr, 60, 70),
        ),
      ],
    ),
  ],
  cooldown: <StepSpec>[StepSpec(variant: 'walk', seconds: 300)],
);

const SessionSpec _strength = SessionSpec(
  kind: SessionKind.strength,
  title: 'Strength',
  groups: <GroupSpec>[
    GroupSpec(
      steps: <StepSpec>[
        StepSpec(variant: 'goblet-squat-db', sets: 3, reps: '10', kg: 10),
      ],
    ),
    GroupSpec(
      steps: <StepSpec>[StepSpec(variant: 'push-up', sets: 3, reps: '8-12')],
    ),
  ],
);

final DateTime _day = DateTime(2026, 12, 9);

SessionLog _log({
  String id = 'a',
  DateTime? day,
  SessionOutcome outcome = SessionOutcome.done,
  SessionSpec spec = _strength,
  List<SetLog> results = const <SetLog>[],
  DateTime? loggedAt,
  int minutes = 40,
}) => SessionLog(
  id: id,
  sessionKey: 'k',
  plannedFor: day ?? _day,
  outcome: outcome,
  loggedAt: loggedAt ?? (day ?? _day).add(const Duration(hours: 19)),
  served: SessionSnapshot(key: 'k', spec: spec, minutes: minutes),
  ref: SessionRef(day ?? _day, 1).toString(),
  results: results,
);

void main() {
  group('the graph from what is stored', () {
    test('a timeline becomes spans in order, each to the next', () {
      final List<StepSpan> spans = spansFromTimeline(
        timeline: const <StepMark>[
          StepMark(step: 2, atSec: 840),
          StepMark(step: 0, atSec: 0),
          StepMark(step: 1, atSec: 600),
        ],
        spec: _intervals,
        hrMax: 180,
        end: 1000,
        offset: 30,
      );
      expect(
        <(double, double)>[
          for (final StepSpan s in spans) (s.span.start, s.span.end),
        ],
        <(double, double)>[(30, 630), (630, 870), (870, 1000)],
      );
      expect(
        <TrainPhase>[for (final StepSpan s in spans) s.span.phase],
        <TrainPhase>[TrainPhase.warmUp, TrainPhase.work, TrainPhase.rest],
      );
      expect(spans[1].span.low, 153);
      expect(spans[1].span.high, 171);
    });

    test('a rest has no range, and a timeline at its limit no last span', () {
      final List<StepSpan> rest = spansFromTimeline(
        timeline: const <StepMark>[
          StepMark(step: 1, atSec: 0),
          StepMark(step: 1, atSec: 240, rest: true),
        ],
        spec: _intervals,
        hrMax: 180,
        end: 300,
      );
      expect(rest.last.span.phase, TrainPhase.rest);
      expect(rest.last.span.hasRange, isFalse);

      final List<StepSpan> cut = spansFromTimeline(
        timeline: <StepMark>[
          for (int i = 0; i < maxTimelineMarks; i++)
            StepMark(step: 1, atSec: i * 10),
        ],
        spec: _intervals,
        hrMax: 180,
        end: 5000,
      );
      expect(cut.length, maxTimelineMarks - 1);
      expect(cut.last.span.end, (maxTimelineMarks - 1) * 10);
    });

    test('readings skip empty buckets and carry the workout’s peak', () {
      final List<HeartReading> readings = readingsFromSeries(<HeartBucket>[
        (mean: 100, max: 104),
        (mean: double.nan, max: double.nan),
        (mean: 120, max: 131),
        (mean: 110, max: 112),
      ], offset: 60);
      expect(
        <(double, double)>[
          for (final HeartReading r in readings) (r.seconds, r.bpm),
        ],
        <(double, double)>[(65, 100), (85, 131), (95, 110)],
      );
      expect(
        heartRuns(readings, gap: gapFor(const Duration(seconds: 10))),
        <Matcher>[hasLength(1), hasLength(2)],
      );
      expect(heartStats(readings)!.peak, 131);
    });

    test('time in each zone leaves the gaps out', () {
      final List<double> minutes = heartZoneMinutes(
        const <HeartReading>[
          HeartReading(0, 100),
          HeartReading(60, 100),
          HeartReading(600, 150),
          HeartReading(660, 150),
        ],
        180,
        gap: 90,
      );
      // Each run's last reading stands for the usual ten seconds.
      expect(minutes[0], closeTo(70 / 60, 0.01));
      expect(minutes[3], closeTo(70 / 60, 0.01));
      expect(minutes[1] + minutes[2] + minutes[4], 0);
    });

    test('a screen reader hears the average, the peak and each zone', () {
      expect(
        heartSummary(
          const <HeartReading>[
            HeartReading(0, 100),
            HeartReading(60, 100),
            HeartReading(600, 150),
            HeartReading(660, 150),
          ],
          180,
          gap: 90,
        ),
        'Heart rate: average 125, peak 150 beats per minute. '
        '1 minute in zone 1, 1 minute in zone 4',
      );
      expect(
        heartSummary(const <HeartReading>[], 180),
        'Heart rate: no readings',
      );
    });

    test('a broken bound is placed only where a reading agrees', () {
      final List<StepSpan> spans = spansFromTimeline(
        timeline: const <StepMark>[
          StepMark(step: 0, atSec: 0),
          StepMark(step: 1, atSec: 600),
        ],
        spec: _intervals,
        hrMax: 180,
        end: 840,
      );
      const List<HeartReading> readings = <HeartReading>[
        HeartReading(300, 176),
        HeartReading(700, 174),
        HeartReading(800, 160),
      ];
      const BreachRecord high = BreachRecord(
        kind: BreachKind.hrHigh,
        step: 1,
        value: 175,
        verdict: BreachVerdict.ease,
        by: BreachBy.device,
      );
      expect(markOf(high, spans, readings)!.seconds, 700);
      expect(
        markOf(
          const BreachRecord(
            kind: BreachKind.hrHigh,
            step: 1,
            value: 190,
            verdict: BreachVerdict.ease,
            by: BreachBy.device,
          ),
          spans,
          readings,
        ),
        isNull,
      );
    });
  });

  group('a corrected set', () {
    const List<SetLog> results = <SetLog>[
      SetLog(step: 0, reps: 10, kg: 10),
      SetLog(step: 0, reps: 9, kg: 10),
      SetLog(step: 1, reps: 8),
    ];

    test('replaces, adds in the step’s place, or is removed', () {
      final List<SetLog> fixed = withSetFixed(
        results,
        step: 0,
        set: 1,
        answer: const SetFixed(kg: 12.5, reps: 10),
      );
      expect(fixed.length, 3);
      expect(fixed[1].kg, 12.5);
      expect(fixed[1].reps, 10);

      final List<SetLog> added = withSetFixed(
        results,
        step: 0,
        set: 2,
        answer: const SetFixed(kg: 10, reps: 8),
      );
      expect(<int>[for (final SetLog s in added) s.step], <int>[0, 0, 0, 1]);
      expect(added[2].reps, 8);

      final List<SetLog> removed = withSetFixed(
        results,
        step: 0,
        set: 0,
        answer: const SetNotDone(),
      );
      expect(removed.length, 2);
      expect(removed.first.reps, 9);
    });

    test('the load list always holds the logged load', () {
      expect(setFixLoads(const <double>[5, 10, 15], 12.5), <double>[
        5,
        10,
        12.5,
        15,
      ]);
      expect(setFixLoads(const <double>[], null).first, 2.5);
    });
  });

  group('history and trends', () {
    test('weeks run newest first and a made-up session counts when done', () {
      final SessionLog made = SessionLog(
        id: 'm',
        sessionKey: 'k',
        plannedFor: DateTime(2026, 11, 25),
        outcome: SessionOutcome.done,
        loggedAt: DateTime(2026, 12, 1, 8),
        makesUp: SessionRef(DateTime(2026, 11, 25), 1).toString(),
        served: const SessionSnapshot(key: 'k', spec: _strength, minutes: 40),
      );
      final List<({DateTime week, List<HistoryEntry> entries})> weeks =
          historyWeeks(<SessionLog>[
            _log(day: DateTime(2026, 11, 24)),
            made,
            _log(id: 'b'),
          ], titleOf: (_) => null);
      expect(
        <DateTime>[for (final w in weeks) w.week],
        <DateTime>[
          DateTime(2026, 12, 7),
          DateTime(2026, 11, 30),
          DateTime(2026, 11, 23),
        ],
      );
      expect(weeks[1].entries.single.log!.id, 'm');
      expect(historyWeekWords(weeks[1].week, _day), 'Last week');
    });

    test('trends wait for two whole weeks and two sessions of a lift', () {
      List<Trend> trends(List<SessionLog> logs) =>
          progressTrends(logs, _day, pounds: false, nameOf: (String id) => id);
      expect(trends(<SessionLog>[_log()]), isEmpty);

      final List<Trend> some = trends(<SessionLog>[
        _log(
          id: 'c',
          day: DateTime(2026, 12, 2),
          results: const <SetLog>[
            SetLog(step: 0, reps: 10, kg: 12.5),
            SetLog(step: 0, reps: 10, kg: 10),
          ],
        ),
        _log(
          id: 'b',
          day: DateTime(2026, 11, 25),
          results: const <SetLog>[SetLog(step: 0, reps: 10, kg: 10)],
        ),
        _log(id: 'a', day: DateTime(2026, 11, 24)),
      ]);
      expect(
        <TrendKind>[for (final Trend t in some) t.kind],
        <TrendKind>[TrendKind.sessions, TrendKind.minutes, TrendKind.load],
      );
      expect(some[0].values, <double>[2, 1]);
      expect(some[1].values, <double>[80, 40]);
      // Each session's estimate: 10 x 10 and 12.5 x 10 by Epley.
      expect(some[2].values[0], closeTo(13.33, 0.01));
      expect(some[2].values[1], closeTo(16.67, 0.01));
      expect(some[2].now, '12.5 kg');
      expect(some[2].change, 'up 2.5 kg in 1 week');
    });

    test('at a load that has not moved, the trend tells the reps', () {
      List<Trend> trends(List<int> reps) => progressTrends(
        <SessionLog>[
          for (final (int i, int r) in reps.indexed)
            _log(
              id: 'r$i',
              day: DateTime(2026, 11, 2 + 7 * i),
              results: <SetLog>[
                SetLog(step: 0, reps: r, kg: 16),
                SetLog(step: 0, reps: r - 2, kg: 16),
                // A lighter set with more reps is not the top load's reps.
                SetLog(step: 0, reps: r + 4, kg: 12),
              ],
            ),
        ],
        _day,
        pounds: false,
        nameOf: (String id) => id,
      );
      final Trend up = trends(<int>[8, 9, 10, 12]).last;
      expect(up.now, '16 kg');
      expect(up.change, 'reps up from 8 to 12 in 3 weeks');
      expect(up.values.first, lessThan(up.values.last));
      expect(
        trends(<int>[10, 9]).last.change,
        'reps down from 10 to 9 in 1 week',
      );
      expect(trends(<int>[10, 10]).last.change, 'level over 1 week');
    });

    test('a skipped session adds nothing to the totals', () {
      expect(
        totals(<SessionLog>[
          _log(),
          _log(id: 'b', outcome: SessionOutcome.skipped),
        ]),
        (sessions: 1, minutes: 40),
      );
    });
  });

  group('a lift over months', () {
    test('Epley reads any set with a load and reps, nothing else', () {
      expect(estimatedMax(16, 12), closeTo(22.4, 1e-9));
      expect(estimatedMax(100, 1), closeTo(103.33, 0.01));
      expect(estimatedMax(16, 15), closeTo(24, 1e-9));
      expect(estimatedMax(16, 20), closeTo(26.67, 0.01));
      expect(estimatedMax(16, 0), isNull);
      expect(estimatedMax(0, 10), isNull);
    });

    test('at a fixed weight the line keeps rising as reps pass 15', () {
      const List<int> reps = <int>[12, 14, 15, 17, 20];
      final List<SessionLog> logs = <SessionLog>[
        for (final (int i, int r) in reps.indexed)
          _log(
            id: 'r$i',
            day: DateTime(2026, 11, 2 + 7 * i),
            results: <SetLog>[SetLog(step: 0, reps: r, kg: 16)],
          ),
      ];
      final List<LiftSession> squat = liftHistory(logs, 'goblet-squat-db');
      expect(squat, hasLength(reps.length));
      final List<double> line = <double>[
        for (final LiftSession s in squat) s.value,
      ];
      for (int i = 1; i < line.length; i++) {
        expect(line[i], greaterThan(line[i - 1]), reason: '${reps[i]} reps');
      }
      final Trend trend = progressTrends(
        logs,
        _day,
        pounds: false,
        nameOf: (String id) => id,
      ).last;
      expect(trend.values, line);
      expect(liftSummary(squat), startsWith('Up 19 %'));
    });

    test('each session gives its best set; unloaded, timed, skipped and '
        'stray sets are left out of a loaded lift', () {
      final List<LiftSession> squat = liftHistory(<SessionLog>[
        _log(
          id: 'b',
          day: DateTime(2026, 12, 2),
          results: const <SetLog>[
            SetLog(step: 0, reps: 12, kg: 16),
            SetLog(step: 0, reps: 6, kg: 20),
            // A long light set reads too: 8 x 25 is 14.67, under the best.
            SetLog(step: 0, reps: 25, kg: 8),
            SetLog(step: 1, reps: 12),
            SetLog(step: 0, seconds: 40),
            SetLog(step: 9, reps: 10, kg: 30),
          ],
        ),
        _log(
          id: 's',
          day: DateTime(2026, 11, 30),
          outcome: SessionOutcome.skipped,
          results: const <SetLog>[SetLog(step: 0, reps: 10, kg: 40)],
        ),
        _log(
          id: 'a',
          day: DateTime(2026, 11, 25),
          results: const <SetLog>[SetLog(step: 0, reps: 8, kg: 16)],
        ),
        _log(id: 'p', day: DateTime(2026, 11, 26)),
      ], 'goblet-squat-db');
      expect(
        <String>[for (final LiftSession s in squat) s.log.id],
        <String>['a', 'b'],
      );
      final LiftSession b = squat.last;
      // 20 x 6 (24) outranks 16 x 12 (22.4).
      expect(b.best.kg, 20);
      expect(b.best.reps, 6);
      expect(b.value, closeTo(24, 1e-9));
      expect(b.sets, 3);
      expect(b.topKg, 20);
      expect(b.topReps, 6);
      expect(liftHistory(<SessionLog>[_log()], 'push-up'), isEmpty);
    });

    test('a lift without a load follows its most reps in a set, and stays '
        'out of the trends', () {
      final List<SessionLog> logs = <SessionLog>[
        for (final (int i, List<int> reps) in <List<int>>[
          <int>[8, 7],
          <int>[10, 9, 11],
          <int>[12, 10],
        ].indexed)
          _log(
            id: 'p$i',
            day: DateTime(2026, 11, 18 + 7 * i),
            results: <SetLog>[
              for (final int r in reps) SetLog(step: 1, reps: r),
            ],
          ),
      ];
      final List<LiftSession> push = liftHistory(logs, 'push-up');
      expect(
        <LiftMeasure>{for (final LiftSession s in push) s.measure},
        <LiftMeasure>{LiftMeasure.reps},
      );
      expect(
        <double>[for (final LiftSession s in push) s.value],
        <double>[8, 11, 12],
      );
      expect(push[1].sets, 3);
      expect(bestWords(push.last), '12\u00A0reps');
      expect(liftSummary(push), 'Up 4\u00A0reps in 2 weeks: 8 to 12\u00A0reps');
      expect(
        progressTrends(
          logs,
          _day,
          pounds: false,
          nameOf: (String id) => id,
        ).where((Trend t) => t.kind == TrendKind.load),
        isEmpty,
      );
    });

    test('one measure for a lift across its history: a load once any set '
        'has one', () {
      final List<LiftSession> squat = liftHistory(<SessionLog>[
        _log(
          id: 'a',
          day: DateTime(2026, 11, 25),
          results: const <SetLog>[SetLog(step: 0, reps: 15)],
        ),
        _log(
          id: 'b',
          day: DateTime(2026, 12, 2),
          results: const <SetLog>[
            SetLog(step: 0, reps: 10, kg: 10),
            SetLog(step: 0, reps: 20),
          ],
        ),
      ], 'goblet-squat-db');
      expect(
        <String>[for (final LiftSession s in squat) s.log.id],
        <String>['b'],
      );
      expect(squat.single.measure, LiftMeasure.load);
      expect(squat.single.sets, 1);
    });

    test('a hold follows its longest; timed steps that are not lifts are '
        'left out', () {
      const SessionSpec core = SessionSpec(
        kind: SessionKind.strength,
        title: 'Core',
        warmup: <StepSpec>[StepSpec(variant: 'walk', seconds: 300)],
        groups: <GroupSpec>[
          GroupSpec(
            steps: <StepSpec>[
              StepSpec(variant: 'hollow-hold', sets: 3, reps: '20 s'),
            ],
          ),
        ],
      );
      final Map<String, List<LiftSession>> lifts = liftSessions(<SessionLog>[
        for (final (int i, int held) in <int>[20, 30].indexed)
          _log(
            id: 'h$i',
            day: DateTime(2026, 11, 25 + 7 * i),
            spec: core,
            results: <SetLog>[
              const SetLog(step: 0, seconds: 300),
              SetLog(step: 1, seconds: held),
              SetLog(step: 1, seconds: held - 5),
            ],
          ),
      ]);
      expect(lifts.keys, <String>['hollow-hold']);
      final List<LiftSession> hold = lifts['hollow-hold']!;
      expect(hold.last.measure, LiftMeasure.hold);
      expect(hold.last.value, 30);
      expect(bestWords(hold.last), '30\u00A0s');
      expect(liftSummary(hold), 'Up 10\u00A0s in 1 week: 20 to 30\u00A0s');
    });

    test('the list holds every lift, the latest done first, two of one name '
        'told apart', () {
      const SessionSpec spec = SessionSpec(
        kind: SessionKind.strength,
        title: 'Strength',
        groups: <GroupSpec>[
          GroupSpec(
            steps: <StepSpec>[
              StepSpec(variant: 'goblet-squat-db', sets: 3, reps: '10'),
              StepSpec(variant: 'push-up', sets: 3, reps: '8-12'),
              StepSpec(variant: 'gone-lift', name: 'Old lift', sets: 3),
            ],
          ),
        ],
      );
      final List<LiftRow> rows = liftList(
        <SessionLog>[
          _log(
            id: 'a',
            day: DateTime(2026, 11, 25),
            spec: spec,
            results: const <SetLog>[
              SetLog(step: 0, reps: 10, kg: 10),
              SetLog(step: 2, reps: 5),
            ],
          ),
          _log(
            id: 'b',
            day: DateTime(2026, 12, 2),
            spec: spec,
            results: const <SetLog>[SetLog(step: 1, reps: 9)],
          ),
        ],
        nameOf: (String id) => switch (id) {
          'goblet-squat-db' || 'push-up' => 'Same name',
          _ => null,
        },
      );
      expect(
        <String>[for (final LiftRow r in rows) r.variant],
        <String>['push-up', 'gone-lift', 'goblet-squat-db'],
      );
      expect(rows[1].name, 'Old lift');
      expect(rows[0].name, isNot(rows[2].name));
      expect(rows[0].name, startsWith('Same name, '));
    });

    test('a session of only long sets still has an estimate', () {
      final LiftSession s = liftHistory(<SessionLog>[
        _log(results: const <SetLog>[SetLog(step: 0, reps: 20, kg: 8)]),
      ], 'goblet-squat-db').single;
      expect(s.value, closeTo(13.33, 0.01));
    });

    test('the summary runs from the first estimate to the last', () {
      final List<LiftSession> squat = liftHistory(<SessionLog>[
        for (final (int i, int reps) in <int>[8, 10, 12].indexed)
          _log(
            id: 'w$i',
            day: DateTime(2026, 8, 31 + 49 * i),
            results: <SetLog>[SetLog(step: 0, reps: reps, kg: 16)],
          ),
      ], 'goblet-squat-db');
      // 16 x 8 is 20.27, 16 x 12 is 22.4: up 11 % over 14 weeks.
      expect(
        liftSummary(squat),
        'Up 11 % in 14 weeks: 16\u00A0kg\u00A0×\u00A08 to 16\u00A0kg\u00A0×\u00A012',
      );
      expect(
        liftSummary(squat, pounds: true),
        'Up 11 % in 14 weeks: 35.5\u00A0lb\u00A0×\u00A08 to 35.5\u00A0lb\u00A0×\u00A012',
      );
      expect(liftSummary(squat.take(1).toList()), isNull);
    });

    test('an estimate reads to the half kilogram or the whole pound', () {
      expect(estimateNumber(22.4), '22.5');
      expect(estimateNumber(20.27), '20.5');
      expect(estimateNumber(20.2), '20');
      expect(estimateNumber(22.4, pounds: true), '49');
    });
  });

  test('a debrief belongs to the session it followed', () {
    final SessionLog first = _log(loggedAt: DateTime(2026, 12, 9, 18));
    final SessionLog second = _log(
      id: 'b',
      loggedAt: DateTime(2026, 12, 9, 20),
    );
    CoachMessage coach(DateTime at, {CoachTrigger? trigger}) => CoachMessage(
      role: MessageRole.coach,
      at: at,
      text: 'words',
      trigger: trigger ?? CoachTrigger.afterSession,
    );
    final CoachMessage after = coach(DateTime(2026, 12, 9, 18, 2));
    expect(
      debriefOf(
        first,
        <CoachMessage>[
          coach(DateTime(2026, 12, 9, 17)),
          coach(DateTime(2026, 12, 9, 18, 1), trigger: CoachTrigger.message),
          after,
        ],
        logs: <SessionLog>[first, second],
      ),
      same(after),
    );
    // The only debrief came after the second session, so it is not the
    // first's.
    expect(
      debriefOf(
        first,
        <CoachMessage>[coach(DateTime(2026, 12, 9, 20, 1))],
        logs: <SessionLog>[first, second],
      ),
      isNull,
    );
  });

  group('what the page sends', () {
    final SessionLog log = _log(
      results: const <SetLog>[
        SetLog(step: 0, reps: 10, kg: 10),
        SetLog(step: 0, reps: 10, kg: 10),
        SetLog(step: 0, reps: 9, kg: 10),
      ],
    );

    Future<FakeTrackerWrites> open(WidgetTester tester) async {
      final FakeTrackerWrites writes = FakeTrackerWrites();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 1600);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            userProvider.overrideWith(
              (ref) => Stream<FakeUser>.value(FakeUser('u')),
            ),
            offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
            todayProvider.overrideWith(() => FixedToday(_day)),
            trainingProfileProvider.overrideWithValue(
              AsyncData<TrainingProfile?>(
                TrainingProfile(
                  weekSetAt: _day,
                  startedOn: _day,
                  birthYear: 1988,
                ),
              ),
            ),
            everySessionLogProvider.overrideWithValue(
              AsyncData<List<SessionLog>>(<SessionLog>[log]),
            ),
            coachMessagesProvider.overrideWithValue(
              const AsyncData<List<StoredMessage>>(<StoredMessage>[]),
            ),
            workoutHeartSourceProvider.overrideWithValue(const _NoHealth()),
            trackerWritesProvider.overrideWithValue(writes),
          ],
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            home: const MediaQuery(
              data: MediaQueryData(
                size: Size(390, 1600),
                disableAnimations: true,
              ),
              child: SessionDetailPage(logId: 'a'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return writes;
    }

    testWidgets('a corrected set rewrites the log with that set changed', (
      WidgetTester tester,
    ) async {
      final FakeTrackerWrites writes = await open(tester);
      await tester.tap(find.text('Goblet squat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Set 3'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(SetFixSheet.save));
      await tester.pumpAndSettle();

      expect(writes.writes.single.op, 'updateSessionLog');
      expect(writes.writes.single.id, 'a');
      final List<SetLog> sent = writes.sessionLogs['a']!.results;
      expect(<int?>[for (final SetLog s in sent) s.reps], <int?>[10, 10, 10]);
      expect(sent.every((SetLog s) => s.kg == 10 && s.step == 0), isTrue);
    });

    testWidgets('a set not done is taken out of the log', (
      WidgetTester tester,
    ) async {
      final FakeTrackerWrites writes = await open(tester);
      await tester.tap(find.text('Goblet squat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Set 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(SetFixSheet.notDone));
      await tester.pumpAndSettle();

      expect(writes.writes.single.op, 'updateSessionLog');
      expect(
        <int?>[for (final SetLog s in writes.sessionLogs['a']!.results) s.reps],
        <int?>[10, 9],
      );
    });

    testWidgets('deleting asks first, then deletes that log', (
      WidgetTester tester,
    ) async {
      final FakeTrackerWrites writes = await open(tester);
      await tester.tap(find.text(SessionDetailPage.deleteLabel));
      await tester.pumpAndSettle();
      expect(writes.writes, isEmpty);
      await tester.tap(find.text(SessionDetailPage.deleteConfirm));
      await tester.pumpAndSettle();
      expect(writes.writes.single, const Write('deleteSessionLog', 'a'));
    });
  });
}

class _NoHealth implements WorkoutHeartSource {
  const _NoHealth();

  @override
  Future<List<WorkoutSpan>?> workouts(DateTime from, DateTime to) async => null;

  @override
  Future<List<HeartMinute>?> byMinute(WorkoutSpan span) async => null;

  @override
  Future<List<HeartBucket>?> series(
    WorkoutSpan span, {
    Duration bucket = const Duration(seconds: 10),
  }) async => null;
}
