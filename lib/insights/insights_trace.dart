// A trace of one Insights run: every comparison the page's false-discovery
// family considered, the gates each met, the step itself and what the page
// shows, beside the input's coverage and the stages' times. Pure Dart, so a
// Mac tool can run it on a bundle (docs/architecture/diagnostics.md).

import 'package:tracker/data/day.dart';
import 'package:tracker/insights/after_event.dart';
import 'package:tracker/insights/before_use.dart';
import 'package:tracker/insights/calendar_days.dart';
import 'package:tracker/insights/check_in_urges.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/day_tags.dart';
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/data/check_in.dart';
import 'package:tracker/insights/habit_follows.dart';
import 'package:tracker/insights/health_source.dart' as hs;
import 'package:tracker/insights/hours_after.dart';
import 'package:tracker/insights/insights_recorder.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/measure_shifts.dart';
import 'package:tracker/insights/payoff.dart';
import 'package:tracker/insights/places.dart';
import 'package:tracker/insights/recovery.dart';
import 'package:tracker/insights/replacement.dart';
import 'package:tracker/insights/stats.dart';
import 'package:tracker/insights/trigger_amounts.dart';
import 'package:tracker/insights/what_follows.dart';

/// The shape of [insightsTraceJson]; raise with a change a reader must know.
const int insightsTraceVersion = 1;

/// One comparison of the page's family as the engine left it and as the
/// page went on to treat it.
class ComparisonTrace {
  const ComparisonTrace({
    required this.result,
    required this.gates,
    required this.chance,
    this.practicalSize,
    this.shownIndex,
    this.pageRefusal = false,
    this.sameBedtimeGates = const <TraceGate>[],
  });

  /// The engine's result, before the false-discovery step.
  final HabitInsight result;
  final List<TraceGate> gates;

  /// A finding the false-discovery step refused.
  final bool chance;

  /// For a finding past that step: its size against the outcome's floor.
  final double? practicalSize;

  /// Its place in [InsightsReport.findings] when the page shows it.
  final int? shownIndex;

  /// The refusal the page gives for its habit ([InsightsReport.refused]).
  final bool pageRefusal;

  /// The gates of [HabitFinding.sameBedtime], when it ran.
  final List<TraceGate> sameBedtimeGates;

  /// What became of it: shown, refused, chance, tooSmall, or
  /// hiddenBySlopeOrLine ([oneOfSlopeAndLine]).
  String get status => shownIndex != null
      ? 'shown'
      : result is HabitRefusal
      ? 'refused'
      : chance
      ? 'chance'
      : (practicalSize ?? 0) < 1
      ? 'tooSmall'
      : 'hiddenBySlopeOrLine';

  /// The first gate it failed; null for a finding. Gates checked together
  /// (the days, and the days on each side) are all taken down.
  String? get stoppedAt {
    for (final TraceGate g in gates) {
      if (g.pass == false) return g.gate;
    }
    return null;
  }

  /// Why the page does not show it; null when it does.
  String? get reason => switch (status) {
    'shown' => null,
    'refused' => (result as HabitRefusal).reason.name,
    final String s => s,
  };
}

typedef TraceSpan = ({int count, int days, DateTime? first, DateTime? last});

/// One traced run: the report it made, unchanged, and how it got there.
class InsightsTrace {
  const InsightsTrace({
    required this.report,
    required this.from,
    required this.through,
    required this.comparisons,
    required this.alongside,
    required this.stages,
    required this.micros,
    required this.uses,
    required this.outcomes,
    required this.samples,
    required this.streams,
    required this.conditions,
    required this.archived,
  });

  final InsightsReport report;
  final DateTime from;
  final DateTime through;
  final List<ComparisonTrace> comparisons;
  final List<TraceFamily> alongside;
  final List<TraceStage> stages;
  final int micros;

  /// Entries, days with one, first and last day, by habit id.
  final Map<String, TraceSpan> uses;

  /// Days with a value, first and last, by outcome.
  final Map<String, TraceSpan> outcomes;

  /// Samples and the days they touch, by Health sample measure.
  final Map<String, TraceSpan> samples;

  /// Calendar events, place stays, tagged day notes and check-ins.
  final Map<String, TraceSpan> streams;

  /// Each held-fixed condition's id and how many days it covers.
  final Map<String, int> conditions;
  final int archived;
}

/// [computeInsights] on [input], traced. Its report is the one the same
/// input gives without a trace: the recorder is only ever written.
InsightsTrace traceInsights(InsightsInput input) {
  final InsightsRecorder recorder = InsightsRecorder();
  final Stopwatch watch = Stopwatch()..start();
  final InsightsReport report = recordInsights(
    recorder,
    () => computeInsights(input),
  );
  final int micros = watch.elapsedMicroseconds;
  final Map<HabitFinding, int> shown = Map<HabitFinding, int>.identity();
  for (int i = 0; i < report.findings.length; i++) {
    shown[report.findings[i]] = i;
  }
  final List<ComparisonTrace> rows = <ComparisonTrace>[];
  for (int i = 0; i < recorder.considered.length; i++) {
    final HabitInsight result = recorder.considered[i];
    final HabitInsight after = recorder.judged[i];
    final String? pageReason = switch (after) {
      HabitRefusal(:final RefusalReason reason) => reason.name,
      final HabitFinding f when practicalSize(f, floors: report.floors) < 1 =>
        RefusalReason.tooSmall.name,
      HabitFinding() => null,
    };
    rows.add(
      ComparisonTrace(
        result: result,
        gates: result.kind == InsightKind.hoursAfter
            ? _hoursAfterGates(result)
            : recorder.gatesOf(result),
        chance: result is HabitFinding && after is HabitRefusal,
        practicalSize: after is HabitFinding
            ? practicalSize(after, floors: report.floors)
            : null,
        shownIndex: after is HabitFinding ? shown[after] : null,
        pageRefusal:
            pageReason != null &&
            report.refused.any(
              (HabitRefusal r) =>
                  r.reason.name == pageReason &&
                  r.habitId == result.habitId &&
                  r.metricId == result.metricId &&
                  r.kind == result.kind &&
                  r.lagDays == result.lagDays &&
                  r.cut == result.cut &&
                  r.window == result.window,
            ),
        sameBedtimeGates: switch (result) {
          HabitFinding(sameBedtime: final HabitInsight held) =>
            recorder.gatesOf(held),
          _ => const <TraceGate>[],
        },
      ),
    );
  }
  return InsightsTrace(
    report: report,
    from: input.from,
    through: input.through,
    comparisons: rows,
    alongside: recorder.alongside,
    stages: recorder.stages,
    micros: micros,
    uses: _spans(<String, Iterable<DateTime>>{
      for (final HabitUse u in input.uses) u.habitId: const <DateTime>[],
    }, input.uses.map((HabitUse u) => (u.habitId, u.at))),
    outcomes: _spans(
      const <String, Iterable<DateTime>>{},
      input.outcomes.map((DailyOutcome o) => (o.metricId, o.date)),
    ),
    samples: _spans(const <String, Iterable<DateTime>>{}, <(String, DateTime)>[
      for (final MapEntry<String, List<hs.HealthSample>> e
          in input.samples.entries)
        for (final hs.HealthSample s in e.value) (e.key, s.start),
    ]),
    streams: _spans(const <String, Iterable<DateTime>>{}, <(String, DateTime)>[
      for (final CalendarEvent e in input.events) ('calendarEvents', e.start),
      for (final PlaceStay s in input.stays) ('placeStays', s.arrival),
      for (final DayTags t in input.dayTags) ('taggedDays', t.day),
      for (final CheckInAnswer c in input.checkIns) ('checkIns', c.at),
    ]),
    conditions: <String, int>{
      for (final DayCondition c in input.conditions) c.id: c.days,
    },
    archived: input.archived.length,
  );
}

Map<String, TraceSpan> _spans(
  Map<String, Iterable<DateTime>> seed,
  Iterable<(String, DateTime)> items,
) {
  final Map<String, List<DateTime>> by = <String, List<DateTime>>{
    for (final String k in seed.keys) k: <DateTime>[],
  };
  for (final (String key, DateTime at) in items) {
    (by[key] ??= <DateTime>[]).add(at);
  }
  return <String, TraceSpan>{
    for (final MapEntry<String, List<DateTime>> e in by.entries)
      e.key: (
        count: e.value.length,
        days: <DateTime>{
          for (final DateTime d in e.value) startOfDay(d),
        }.length,
        first: e.value.isEmpty
            ? null
            : e.value.reduce((a, b) => a.isBefore(b) ? a : b),
        last: e.value.isEmpty
            ? null
            : e.value.reduce((a, b) => a.isAfter(b) ? a : b),
      ),
  };
}

// The hours-after judge has two gates on days and one on the interval, all
// readable from its result.
List<TraceGate> _hoursAfterGates(HabitInsight r) {
  const HoursAfterGates g = HoursAfterGates();
  final int without = r.usableDays - r.exposedDays;
  final Interval? interval = switch (r) {
    HabitFinding(:final Interval interval) => interval,
    HabitRefusal(:final Interval? interval) => interval,
  };
  return <TraceGate>[
    TraceGate(
      'withDays',
      r.exposedDays >= g.minEventDays,
      value: r.exposedDays,
      limit: g.minEventDays,
    ),
    if (r.exposedDays >= g.minEventDays)
      TraceGate(
        'withoutDays',
        without >= g.minControlDays,
        value: without,
        limit: g.minControlDays,
      ),
    if (interval != null)
      TraceGate(
        'intervalClearOfZero',
        !interval.crossesZero,
        value: <double>[interval.low, interval.high],
      )
    else if (r.exposedDays >= g.minEventDays && without >= g.minControlDays)
      // Enough days each side and still refused: the fit had no solution.
      const TraceGate('fit', false),
  ];
}

/// What a finding's card offers, or the first gate that stops it, by the
/// finding in [InsightsReport.findings]; and what the top of Insights says.
typedef ExperimentTrace = ({
  Map<HabitFinding, ExperimentOffer> offers,
  ExperimentOutlook outlook,
});

/// [experimentOffers] and [experimentOutlook] as the page has them, each
/// offer behind the card's own gates ([experimentCardBlock]) in the card's
/// order.
ExperimentTrace experimentTrace(
  InsightsReport report,
  DailyHabitSeries habits, {
  required DateTime today,
  required Set<String> live,
  required double adherence,
  required bool hasKey,
  required ExperimentStore store,
  required double? Function(String metricId) spreadOf,
  required double Function(String metricId) coverageOf,
}) {
  final List<({HabitFinding finding, ExperimentOffer offer})> offers =
      experimentOffers(
        report,
        habits,
        today: today,
        live: live,
        adherence: adherence,
      );
  final Map<HabitFinding, ExperimentOffer> by =
      Map<HabitFinding, ExperimentOffer>.identity();
  for (final ({HabitFinding finding, ExperimentOffer offer}) o in offers) {
    final ExperimentBlock? card = experimentCardBlock(
      o.finding,
      withRecovery: o.offer.block == ExperimentBlock.withRecovery,
      hasKey: hasKey,
      running: store.active != null,
    );
    by[o.finding] = card == null ? o.offer : (idea: null, block: card);
  }
  return (
    offers: by,
    outlook: experimentOutlook(
      offers,
      hasKey: hasKey,
      store: store,
      today: today,
      spreadOf: spreadOf,
      coverageOf: coverageOf,
      floors: report.floors,
    ),
  );
}

/// How a trace names habits and tags: a stable alias in State only, the
/// person's own words only where the bundle's scope allows them.
class TraceNames {
  TraceNames({
    required List<String> habitOrder,
    this.habitNames = const <String, String>{},
    this.showTags = false,
  }) : _habits = <String, String>{
         for (int i = 0; i < habitOrder.length; i++)
           habitOrder[i]: 'habit ${i + 1}',
       };

  final Map<String, String> _habits;
  final Map<String, String> _tags = <String, String>{};
  int _unknown = 0;

  /// Habit id to name; empty in State only.
  final Map<String, String> habitNames;

  /// Whether tags and triggers appear as written (they may be free text).
  final bool showTags;

  /// "habit n" by place in the habit list (creation order, archived
  /// included); a habit not in it, "other habit n" in order of first use here.
  String habit(String id) => _habits[id] ??= 'other habit ${++_unknown}';

  String tag(String tag) =>
      showTags ? tag : _tags[tag] ??= 'tag ${_tags.length + 1}';
}

// JSON holds no NaN or infinity.
Object? _n(num? v) => v == null
    ? null
    : v is int || v.isFinite
    ? v
    : v.isNaN
    ? 'NaN'
    : v > 0
    ? 'Infinity'
    : '-Infinity';

Object? _value(Object? v) => switch (v) {
  null => null,
  final num n => _n(n),
  final List<Object?> l => <Object?>[for (final Object? e in l) _value(e)],
  final Object o => o.toString(),
};

List<Object?>? _interval(Interval? i) =>
    i == null ? null : <Object?>[_n(i.low), _n(i.high)];

String? _day(DateTime? d) => d == null
    ? null
    : '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';

Map<String, Object?> _gate(TraceGate g) => <String, Object?>{
  'gate': g.gate,
  'pass': g.pass,
  'value': _value(g.value),
  'limit': _value(g.limit),
};

Map<String, Object?> _span(TraceSpan s) => <String, Object?>{
  'count': s.count,
  'days': s.days,
  'first': _day(s.first),
  'last': _day(s.last),
};

String _bootstrap(List<TraceGate> gates) {
  for (final TraceGate g in gates) {
    if (g.gate == 'bootstrapClearOfZero') {
      return g.pass == false
          ? 'failed'
          : g.value == null
          ? 'noBlocks'
          : 'passed';
    }
  }
  return 'notReached';
}

Map<String, Object?> _experiment(
  ComparisonTrace c,
  InsightsReport report,
  ExperimentTrace? experiments,
  TraceNames names,
) {
  final ExperimentBlock? kindBlock = experimentKindBlock(c.result);
  final int? at = c.shownIndex;
  if (at == null) {
    return <String, Object?>{
      'eligible': false,
      'block': 'notShown',
      'kindBlock': kindBlock?.name,
    };
  }
  if (experiments == null) {
    return <String, Object?>{
      'block': 'notWorkedOut',
      'kindBlock': kindBlock?.name,
    };
  }
  final ExperimentOffer? offer = experiments.offers[report.findings[at]];
  if (offer == null) {
    return <String, Object?>{'eligible': false, 'block': 'habitGone'};
  }
  final ExperimentIdea? idea = offer.idea;
  return <String, Object?>{
    'eligible': idea != null,
    'block': offer.block?.name,
    if (idea != null)
      'plan': <String, Object?>{
        'kind': idea.kind.name,
        'fromMinutes': idea.fromMinutes,
        'limit': _n(idea.limit),
        'share': _n(idea.share),
        'shrink': _n(idea.shrink),
        'adherence': _n(idea.adherence),
        'expected': _n(idea.expected),
        'interval': <Object?>[_n(idea.low), _n(idea.high)],
      },
  };
}

Map<String, Object?> _comparison(
  int i,
  ComparisonTrace c,
  InsightsReport report,
  ExperimentTrace? experiments,
  TraceNames names, {
  required bool full,
}) {
  final HabitInsight r = c.result;
  final (double? effect, Interval? interval, double? p) = switch (r) {
    HabitFinding(:final effect, :final interval, :final pValue) => (
      effect,
      interval,
      pValue,
    ),
    HabitRefusal(:final effect, :final interval, :final pValue) => (
      effect,
      interval,
      pValue,
    ),
  };
  final bool sides =
      r.kind == InsightKind.use ||
      r.kind == InsightKind.doseLine ||
      r.kind == InsightKind.lastUseLine ||
      r.kind == InsightKind.hoursAfter;
  final HabitInsight? held = r is HabitFinding ? r.sameBedtime : null;
  return <String, Object?>{
    'i': i,
    'habit': names.habit(r.habitId),
    'habitId': r.habitId,
    'metric': r.metricId,
    'kind': r.kind.name,
    'lag': r.lagDays,
    if (r.window case final HourWindow w) 'window': <int>[w.start, w.end],
    'cut': _n(r.cut),
    'step': _n(r.step),
    'days': r.usableDays,
    'exposedDays': r.exposedDays,
    'unexposedDays': sides ? r.usableDays - r.exposedDays : null,
    if (full && r.raw != null)
      'raw': <String, Object?>{
        'exposedMean': _n(r.raw!.exposedMean),
        'unexposedMean': _n(r.raw!.unexposedMean),
        'interval': _interval(r.raw!.interval),
      },
    'gates': <Object?>[for (final TraceGate g in c.gates) _gate(g)],
    'stoppedAt': c.stoppedAt,
    'engine': switch (r) {
      HabitFinding() => 'finding',
      HabitRefusal(:final RefusalReason reason) => reason.name,
    },
    if (r case HabitRefusal(:final HoursAfterShortfall shortfall))
      'shortfall': shortfall.name,
    if (r case HabitRefusal(:final String entangledWith))
      'entangledWith': names.habit(entangledWith),
    'estimate': _n(effect),
    'interval': _interval(interval),
    'pValue': _n(p),
    'bootstrap': r.kind == InsightKind.hoursAfter
        ? 'none'
        : _bootstrap(c.gates),
    if (r is HabitFinding) 'standardized': _n(r.standardized),
    if (r is HabitFinding && r.heldFixed.isNotEmpty)
      'heldFixed': r.heldFixed.toList()..sort(),
    if (held != null)
      'sameBedtime': <String, Object?>{
        'engine': switch (held) {
          HabitFinding() => 'finding',
          HabitRefusal(:final RefusalReason reason) => reason.name,
        },
        'gates': <Object?>[
          for (final TraceGate g in c.sameBedtimeGates) _gate(g),
        ],
      },
    'falseDiscovery': p == null
        ? null
        : <String, Object?>{
            'pValue': _n(p),
            'line': _n(report.findingCutoff),
            'kept': r is HabitFinding && !c.chance,
          },
    'practicalSize': _n(c.practicalSize),
    'status': c.status,
    'reason': c.reason,
    'pageRefusal': c.pageRefusal,
    'shownIndex': c.shownIndex,
    'experiment': _experiment(c, report, experiments, names),
  };
}

Map<String, Object?> _family(
  String family,
  String habitId, {
  required TraceNames names,
  String? metric,
  String? key,
  double? effect,
  Interval? interval,
  double? p,
  String? verdict,
  Map<String, Object?> more = const <String, Object?>{},
}) => <String, Object?>{
  'family': family,
  'habit': names.habit(habitId),
  'habitId': habitId,
  'metric': ?metric,
  'key': ?key,
  'estimate': _n(effect),
  'interval': _interval(interval),
  'pValue': _n(p),
  'verdict': verdict,
  ...more,
};

List<Map<String, Object?>> _families(
  InsightsReport r,
  TraceNames names, {
  required bool full,
}) => <Map<String, Object?>>[
  for (final BeforeUse b in r.beforeUse)
    _family(
      'beforeUse',
      b.habitId,
      names: names,
      metric: b.metricId,
      key: b.kind.name,
      effect: b.effect,
      interval: b.interval,
      p: b.pValue,
      verdict: b.refusal?.name ?? 'found',
      more: <String, Object?>{
        'days': b.usableDays,
        'exposedDays': b.exposedDays,
        'shortfall': b.shortfall?.name,
      },
    ),
  for (final HabitFollows f in r.follows)
    _family(
      'follows',
      f.followerId,
      names: names,
      key: names.habit(f.leadId),
      p: f.pValue,
      verdict: f.verdict?.name,
      more: <String, Object?>{
        'days': f.days,
        'followedDays': f.followedDays,
        'uses': f.uses,
        'share': _n(f.share),
        'chance': _n(f.chance),
      },
    ),
  for (final Recovery x in r.recovery)
    _family(
      'recovery',
      x.habitId,
      names: names,
      metric: x.metricId,
      verdict: x.refusal?.name ?? 'found',
      more: <String, Object?>{
        'days': x.usableDays,
        'heavyDays': x.heavyDays,
        'cut': _n(x.cut),
        'floor': _n(x.floor),
        'nights': <Object?>[
          for (final RecoveryNight n in x.nights)
            <String, Object?>{
              'estimate': _n(n.effect),
              'interval': _interval(n.interval),
              'pValue': _n(n.pValue),
              'off': n.off,
              'back': n.back,
            },
        ],
      },
    ),
  for (final Payoff p in r.payoffs)
    _family(
      'payoff',
      p.habitId,
      names: names,
      metric: p.metricId,
      effect: p.effect,
      interval: p.interval,
      p: p.pValue,
      verdict: p.refusal?.name ?? 'found',
      more: <String, Object?>{
        'fellOn': _day(p.fall.day),
        'stopped': p.fall.stopped,
        'baselineValues': p.baselineValues,
        'sinceValues': p.sinceValues,
        'capped': p.capped,
        'autocorrelation': _n(p.autocorrelation),
        if (p.otherHabitId case final String other)
          'otherHabit': names.habit(other),
      },
    ),
  for (final Replacement x in r.replacements)
    _family(
      'replacement',
      x.habitId,
      names: names,
      key: names.habit(x.riserId),
      effect: x.effect,
      interval: x.interval,
      p: x.pValue,
      verdict: x.refusal?.name ?? 'found',
      more: <String, Object?>{
        'baselineDays': x.baselineDays,
        'sinceDays': x.sinceDays,
        'began': x.began,
      },
    ),
  for (final AfterEvent a in r.afterEvent)
    _family(
      'afterEvent',
      a.habitId,
      names: names,
      effect: a.effect,
      interval: a.interval,
      p: a.pValue,
      verdict: a.refusal?.name ?? 'found',
      more: <String, Object?>{
        'eventDays': a.eventDays,
        'controlDays': a.controlDays,
        if (full) 'eventRate': _n(a.eventRate),
        if (full) 'controlRate': _n(a.controlRate),
      },
    ),
  for (final CalendarDay c in r.calendarDays)
    _family(
      'calendarDays',
      c.habitId,
      names: names,
      key: c.feature.name,
      effect: c.effect,
      interval: c.interval,
      p: c.pValue,
      verdict: c.refusal?.name ?? 'found',
      more: <String, Object?>{
        'cut': _n(c.cut),
        'days': c.usableDays,
        'moreDays': c.moreDays,
      },
    ),
  for (final AtPlace a in r.atPlace)
    _family(
      'atPlace',
      a.habitId,
      names: names,
      key: 'place ${a.placeId}',
      effect: a.effect,
      interval: a.interval,
      p: a.pValue,
      verdict: a.refusal?.name ?? 'found',
      more: <String, Object?>{
        'days': a.days,
        'useShare': _n(a.useShare),
        'timeShare': _n(a.timeShare),
      },
    ),
  for (final MeasureShift s in r.shifts)
    <String, Object?>{
      'family': 'shifts',
      'metric': s.metricId,
      'key': _day(s.shift.at),
      'pValue': _n(s.shift.pValue),
      'verdict': s.found ? 'found' : 'notFound',
      'daysBefore': s.shift.daysBefore,
      'daysAfter': s.shift.daysAfter,
      'habits': <String>[
        for (final HabitChange h in s.habits) names.habit(h.habitId),
      ],
    },
  for (final HabitTriggers h in r.triggers)
    for (final TriggerAmount t in h.triggers)
      _family(
        'triggers',
        h.habitId,
        names: names,
        key: names.tag(t.trigger),
        p: t.pValue,
        verdict: t.verdict?.name,
        more: <String, Object?>{
          'entries': t.entries,
          'withDays': t.withDays,
          'withoutDays': t.withoutDays,
          'habitEntries': h.entries,
          'habitTagged': h.tagged,
          if (full) 'withMean': _n(t.withMean),
          if (full) 'withoutMean': _n(t.withoutMean),
        },
      ),
  for (final HabitDayTags h in r.dayTags)
    for (final DayTagAmount t in h.tags)
      _family(
        'dayTags',
        h.habitId,
        names: names,
        key: names.tag(t.tag),
        effect: t.effect,
        p: t.pValue,
        verdict: t.refusal?.name ?? 'found',
        more: <String, Object?>{
          'withDays': t.withDays,
          'withoutDays': t.withoutDays,
          'habitDays': h.days,
          'habitTagged': h.tagged,
          if (full) 'withMean': _n(t.withMean),
          if (full) 'withoutMean': _n(t.withoutMean),
        },
      ),
  for (final CheckInUrge u in r.checkInUrges)
    _family(
      'checkInUrges',
      u.habitId,
      names: names,
      p: u.pValue,
      verdict: u.refusal?.name ?? 'found',
      more: <String, Object?>{
        'days': u.days,
        'entries': u.entries,
        'checkIns': u.checkIns,
        'noUrge': u.noUrge,
        if (full) 'entryMean': _n(u.entryMean),
        if (full) 'checkInMean': _n(u.checkInMean),
      },
    ),
];

/// [trace] as JSON, every habit and tag through [names]. [full] adds the
/// raw means a State only bundle leaves out. [experiments], when worked
/// out, fills each shown finding's plan or its first blocking gate.
Map<String, Object?> insightsTraceJson(
  InsightsTrace trace, {
  required TraceNames names,
  bool full = false,
  ExperimentTrace? experiments,
}) {
  final InsightsReport report = trace.report;
  final int considered = trace.comparisons
      .where((ComparisonTrace c) => insightPValue(c.result) != null)
      .length;
  final int alongside = trace.alongside.fold<int>(
    0,
    (int s, TraceFamily f) => s + f.pValues,
  );
  final double q = const InsightGates().falseDiscoveryRate;
  final int family = considered + alongside;
  final double? line = report.findingCutoff;
  final ExperimentOutlook? outlook = experiments?.outlook;
  final List<Map<String, Object?>> comparisons = <Map<String, Object?>>[
    for (final (int i, ComparisonTrace c) in trace.comparisons.indexed)
      _comparison(i, c, report, experiments, names, full: full),
  ];
  return <String, Object?>{
    'v': insightsTraceVersion,
    'window': <String, Object?>{
      'from': _day(trace.from),
      'through': _day(trace.through),
    },
    'coverage': <String, Object?>{
      'habits': <String, Object?>{
        for (final MapEntry<String, TraceSpan> e in trace.uses.entries)
          names.habit(e.key): <String, Object?>{
            'habitId': e.key,
            ..._span(e.value),
          },
      },
      'outcomes': <String, Object?>{
        for (final MapEntry<String, TraceSpan> e in trace.outcomes.entries)
          e.key: _span(e.value),
      },
      'samples': <String, Object?>{
        for (final MapEntry<String, TraceSpan> e in trace.samples.entries)
          e.key: _span(e.value),
      },
      'streams': <String, Object?>{
        for (final MapEntry<String, TraceSpan> e in trace.streams.entries)
          e.key: _span(e.value),
      },
      'conditions': trace.conditions,
      'archivedHabits': trace.archived,
    },
    'stages': <Object?>[
      for (final TraceStage s in trace.stages)
        <String, Object?>{'stage': s.stage, 'ms': s.micros / 1000},
      <String, Object?>{'stage': 'total', 'ms': trace.micros / 1000},
    ],
    'falseDiscovery': <String, Object?>{
      'q': q,
      'family': family,
      'dayAfterAndHoursAfter': considered,
      'alongside': <String, int>{
        for (final TraceFamily f in trace.alongside) f.family: f.pValues,
      },
      'line': _n(line),
      'kept': line == null ? 0 : (line * family / q).round(),
    },
    'report': <String, Object?>{
      'findings': report.findings.length,
      'refused': report.refused.length,
      'hoursAfterChecks': report.hoursAfterChecks,
      'floors': <String, Object?>{
        for (final MapEntry<String, double> e in report.floors.entries)
          e.key: _n(e.value),
      },
    },
    'comparisons': comparisons,
    'families': _families(report, names, full: full),
    'experiments': outlook == null
        ? null
        : <String, Object?>{
            'block': outlook.block?.name,
            'findings': outlook.findings,
            'testable': outlook.testable,
            if (outlook.suggestion case final ExperimentSuggestion s)
              'suggestion': <String, Object?>{
                'habit': names.habit(s.idea.habitId),
                'metric': s.idea.metricId,
                'kind': s.idea.kind.name,
                'weeks': s.weeks,
                'power': _n(s.power),
              },
            if (outlook.lead case final ({ExperimentIdea idea, int? weeks}) l)
              'lead': <String, Object?>{
                'habit': names.habit(l.idea.habitId),
                'metric': l.idea.metricId,
                'kind': l.idea.kind.name,
                'weeksNeeded': l.weeks,
              },
            'until': _day(outlook.until),
          },
    if (names.habitNames.isNotEmpty)
      'habitNames': <String, String>{
        for (final MapEntry<String, String> e in names.habitNames.entries)
          names.habit(e.key): e.value,
      },
  };
}

Object? _cell(Object? v) => switch (v) {
  null || num() || bool() || String() => v,
  final Object o => _jsonish(o),
};

String _jsonish(Object o) => switch (o) {
  final List<Object?> l => '[${l.map(_jsonish0).join(', ')}]',
  final Map<Object?, Object?> m =>
    '{${m.entries.map((e) => '${e.key}: ${_jsonish0(e.value)}').join(', ')}}',
  _ => o.toString(),
};

String _jsonish0(Object? v) => v == null ? 'null' : _jsonish(v);

/// [insightsTraceJson]'s output as flat tables for the console: one row per
/// comparison (`insights_comparisons`), per gate (`insights_gates`), per
/// comparison of the other families (`insights_families`), per stage
/// (`insights_stages`) and per input stream (`insights_coverage`). Every
/// cell is null, a number, a bool or a string.
Map<String, List<Map<String, Object?>>> insightsTraceTables(
  Map<String, Object?> json,
) {
  List<Map<String, Object?>> rows(Object? list) => <Map<String, Object?>>[
    for (final Object? r in (list as List<Object?>? ?? const <Object?>[]))
      r as Map<String, Object?>,
  ];
  final List<Map<String, Object?>> comparisons = rows(json['comparisons']);
  final Map<String, Object?> coverage =
      json['coverage'] as Map<String, Object?>? ?? const <String, Object?>{};
  return <String, List<Map<String, Object?>>>{
    'insights_comparisons': <Map<String, Object?>>[
      for (final Map<String, Object?> c in comparisons)
        <String, Object?>{
          for (final MapEntry<String, Object?> e in c.entries)
            if (e.key != 'gates' &&
                e.key != 'experiment' &&
                e.key != 'falseDiscovery' &&
                e.key != 'sameBedtime')
              e.key: _cell(e.value),
          'experimentBlock':
              (c['experiment'] as Map<String, Object?>?)?['block'],
          'experimentEligible':
              (c['experiment'] as Map<String, Object?>?)?['eligible'],
          'fdrKept': (c['falseDiscovery'] as Map<String, Object?>?)?['kept'],
          'sameBedtime': (c['sameBedtime'] as Map<String, Object?>?)?['engine'],
        },
    ],
    'insights_gates': <Map<String, Object?>>[
      for (final Map<String, Object?> c in comparisons)
        for (final (int k, Map<String, Object?> g) in rows(c['gates']).indexed)
          <String, Object?>{
            'i': c['i'],
            'habit': c['habit'],
            'metric': c['metric'],
            'kind': c['kind'],
            'n': k,
            'gate': g['gate'],
            'pass': g['pass'],
            'value': _cell(g['value']),
            'limit': _cell(g['limit']),
          },
    ],
    'insights_families': <Map<String, Object?>>[
      for (final Map<String, Object?> f in rows(json['families']))
        <String, Object?>{
          for (final MapEntry<String, Object?> e in f.entries)
            e.key: _cell(e.value),
        },
    ],
    'insights_stages': rows(json['stages']),
    'insights_coverage': <Map<String, Object?>>[
      for (final String stream in <String>[
        'habits',
        'outcomes',
        'samples',
        'streams',
      ])
        for (final MapEntry<String, Object?> e
            in (coverage[stream] as Map<String, Object?>? ??
                    const <String, Object?>{})
                .entries)
          <String, Object?>{
            'stream': stream,
            'name': e.key,
            for (final MapEntry<String, Object?> f
                in (e.value as Map<String, Object?>).entries)
              f.key: _cell(f.value),
          },
    ],
  };
}

/// The probe "explain experiments": a row for what the top of Insights says,
/// then one per finding shown, with its plan or the first gate that stops
/// one, from [insightsTraceJson]'s output.
List<Map<String, Object?>> explainExperiments(Map<String, Object?> json) {
  final Map<String, Object?>? outlook =
      json['experiments'] as Map<String, Object?>?;
  final List<Object?> comparisons =
      json['comparisons'] as List<Object?>? ?? const <Object?>[];
  return <Map<String, Object?>>[
    <String, Object?>{
      'row': 'top',
      'block': outlook?['block'] ?? (outlook == null ? 'notWorkedOut' : null),
      'findings': outlook?['findings'],
      'testable': outlook?['testable'],
      'suggestion': _cell(outlook?['suggestion']),
      'lead': _cell(outlook?['lead']),
    },
    for (final Object? row in comparisons)
      if (row case final Map<String, Object?> c when c['status'] == 'shown')
        <String, Object?>{
          'row': 'finding',
          'i': c['i'],
          'habit': c['habit'],
          'metric': c['metric'],
          'kind': c['kind'],
          'lag': c['lag'],
          'eligible': (c['experiment'] as Map<String, Object?>?)?['eligible'],
          'block': (c['experiment'] as Map<String, Object?>?)?['block'],
          'plan': _cell((c['experiment'] as Map<String, Object?>?)?['plan']),
        },
  ];
}
