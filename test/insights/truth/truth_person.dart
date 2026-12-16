import 'dart:math';

import 'package:tracker/data/day.dart';
import 'package:tracker/data/urge.dart' show UrgeOutcome;
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/health_source.dart' show HealthMetric;
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/train/model.dart' show SessionOutcome;

import '../links/synthetic_person.dart' show SyntheticPerson, personStart;

// A made-up person whose truth is known: every stream the stage 3 engine will
// read, drawn from one hidden day-level state per node, with links planted
// between nodes at a stated lag and strength (docs/design/mood/stage-3.md,
// "The truth generator"). An engine sees only the rendered streams, as
// InsightsInput, the shape the Diagnostics replay feeds the engines; the
// harness alone sees the truth.
//
// Each node's hidden value is in its own standard deviations, carried over
// from the day before (its own AR(1) part), plus a weekend shift, spells for
// two habits and, when asked, a hidden driver shared by several nodes. A
// planted link adds `strength` times the source's standardised value to the
// target's day-to-day change, so with the target's own yesterday held fixed
// the two correlate at about `strength` (engine.md section 2's scale: 0.15
// weak, 0.25 medium, 0.40 strong). Rendering (a habit drawn as a yes or no, a
// mood read at a few random moments, a scale's noise) weakens what any engine
// can see; that loss is part of what the harness measures.

/// The grouped nodes the generator draws, by the ids findings use.
abstract final class TruthNode {
  static const String valence = 'mood.valence';
  static const String energy = 'mood.energy';
  static const String sleep = 'sleep.amount';
  static const String recovery = 'recovery';
  static const String movement = 'movement';
  static const String training = 'training';
  static const String eating = 'eating.energy';
  static const String caffeine = 'caffeine';
  static const String alcohol = 'alcohol';
  static const String weight = 'weight';

  /// The urge behind noted urges and check-ins: an input only, never a target
  /// (Jack, round 32: urges and check-ins feed the model, never totals).
  static const String urge = 'urge';

  static const String wine = 'habit:wine';
  static const String coffee = 'habit:coffee';
  static const String snack = 'habit:snack';

  static String habit(String id) => 'habit:$id';

  static bool isHabit(String node) => node.startsWith('habit:');

  static const List<String> all = <String>[
    sleep,
    recovery,
    weight,
    coffee,
    caffeine,
    valence,
    energy,
    snack,
    movement,
    training,
    eating,
    urge,
    wine,
    alcohol,
  ];

  /// Where in the wake-day each node's value sits: last night (0), the
  /// morning (1), the day (2), the evening (3). A same-day link must run from
  /// an earlier phase to a later one, as the engine's phase order would
  /// read it.
  static int phase(String node) => switch (node) {
    sleep || recovery => 0,
    weight || coffee || caffeine => 1,
    wine || alcohol => 3,
    _ => 2,
  };
}

/// When a planted cause acts, as engine.md's lag windows name them: earlier
/// the same wake-day, the previous wake-day (for sleep, the night after it),
/// the mean of the three before, the mean of the seven before.
enum TruthLag { sameDay, previousDay, threeDays, week }

/// One directed link the generator plants.
class PlantedLink {
  const PlantedLink(
    this.source,
    this.target,
    this.lag,
    this.strength, {
    this.sign = 1,
  });

  final String source;
  final String target;
  final TruthLag lag;

  /// On the hidden scale: about the partial correlation with the target's own
  /// yesterday held fixed. For [TruthLag.threeDays] and [TruthLag.week] it is
  /// per unit of the source's daily standard deviation, so the window's mean,
  /// which varies less, carries a weaker link.
  final double strength;

  /// 1 or -1: whether more of the source goes with more of the target.
  final int sign;

  @override
  String toString() =>
      '$source -> $target (${lag.name}, ${sign < 0 ? '-' : '+'}$strength)';
}

/// The links stage 3's checks plant. No node is both a target and a source,
/// so no planted chain can show as a link of its own.
abstract final class TruthLinks {
  /// Four that stage 2's family can express, one at each of engine.md's
  /// strengths and one at 0.80, past them: stage 2's floors (half the
  /// person's own spread) refuse most links of 0.40 once rendered, and a
  /// stand-in that finds nothing could not be told from an engine that shows
  /// nothing. And a strong one it cannot express (sleep against mood).
  static const List<PlantedLink> ci = <PlantedLink>[
    PlantedLink(
      TruthNode.wine,
      TruthNode.valence,
      TruthLag.previousDay,
      0.80,
      sign: -1,
    ),
    PlantedLink(TruthNode.urge, TruthNode.snack, TruthLag.previousDay, 0.40),
    PlantedLink(TruthNode.wine, TruthNode.eating, TruthLag.previousDay, 0.25),
    PlantedLink(TruthNode.coffee, TruthNode.valence, TruthLag.sameDay, 0.15),
    PlantedLink(TruthNode.sleep, TruthNode.energy, TruthLag.sameDay, 0.40),
  ];

  /// Twelve, four of each strength, as engine.md section 2's simulation
  /// planted, over the fourteen grouped nodes.
  static const List<PlantedLink> wide = <PlantedLink>[
    PlantedLink(
      TruthNode.wine,
      TruthNode.valence,
      TruthLag.previousDay,
      0.40,
      sign: -1,
    ),
    PlantedLink(TruthNode.sleep, TruthNode.energy, TruthLag.sameDay, 0.40),
    PlantedLink(TruthNode.urge, TruthNode.snack, TruthLag.previousDay, 0.40),
    PlantedLink(
      TruthNode.training,
      TruthNode.recovery,
      TruthLag.previousDay,
      0.40,
      sign: -1,
    ),
    PlantedLink(TruthNode.wine, TruthNode.eating, TruthLag.previousDay, 0.25),
    PlantedLink(TruthNode.coffee, TruthNode.energy, TruthLag.sameDay, 0.25),
    PlantedLink(
      TruthNode.movement,
      TruthNode.valence,
      TruthLag.previousDay,
      0.25,
    ),
    PlantedLink(
      TruthNode.alcohol,
      TruthNode.recovery,
      TruthLag.previousDay,
      0.25,
      sign: -1,
    ),
    PlantedLink(TruthNode.wine, TruthNode.weight, TruthLag.previousDay, 0.15),
    PlantedLink(TruthNode.caffeine, TruthNode.snack, TruthLag.sameDay, 0.15),
    PlantedLink(
      TruthNode.movement,
      TruthNode.eating,
      TruthLag.previousDay,
      0.15,
    ),
    PlantedLink(TruthNode.coffee, TruthNode.valence, TruthLag.sameDay, 0.15),
  ];
}

/// The nodes a hidden driver moves, each with its sign: a hard stretch lowers
/// mood and sleep and brings on wine, eating and the urge, all the same day.
const Map<String, int> defaultDriven = <String, int>{
  TruthNode.valence: -1,
  TruthNode.sleep: -1,
  TruthNode.wine: 1,
  TruthNode.eating: 1,
  TruthNode.urge: 1,
};

/// How much each node carries over from the day before.
const Map<String, double> defaultCarry = <String, double>{
  TruthNode.valence: 0.6,
  TruthNode.energy: 0.6,
  TruthNode.sleep: 0.3,
  TruthNode.recovery: 0.6,
  TruthNode.movement: 0.4,
  TruthNode.training: 0.3,
  TruthNode.eating: 0.3,
  TruthNode.caffeine: 0.4,
  TruthNode.alcohol: 0.4,
  TruthNode.weight: 0.97,
  TruthNode.urge: 0.6,
  TruthNode.wine: 0.3,
  TruthNode.coffee: 0.3,
  TruthNode.snack: 0.3,
};

/// Fridays and Saturdays, in the node's standard deviations.
const Map<String, double> _weekend = <String, double>{
  TruthNode.wine: 0.8,
  TruthNode.alcohol: 0.8,
  TruthNode.valence: 0.5,
  TruthNode.snack: 0.3,
  TruthNode.sleep: 0.4,
  TruthNode.movement: -0.4,
  TruthNode.urge: 0.5,
  TruthNode.eating: 0.3,
};

/// The habits that come in spells of about two weeks, on or off.
const Set<String> _spelled = <String>{TruthNode.wine, TruthNode.snack};
const double _spellShift = 0.5;

/// Everything a made-up person can be asked to carry.
class TruthSpec {
  const TruthSpec({
    this.days = 180,
    this.links = const <PlantedLink>[],
    this.hiddenDriver = false,
    this.driverLoading = 0.4,
    this.driven = defaultDriven,
    this.carry = defaultCarry,
    this.checkInsPerDay = 3,
    this.answered = 0.6,
    this.missWhenLow = 0,
    this.hasHealth = true,
    this.healthMissing = 0.15,
    this.mealsMissing = 0.15,
    this.scaleMissing = 0.3,
    this.quietDays = 0.05,
  });

  final int days;
  final List<PlantedLink> links;

  /// A shared cause nobody logs: a slow state (carry 0.5) that moves every
  /// node in [driven] by [driverLoading] of its standard deviations.
  final bool hiddenDriver;
  final double driverLoading;
  final Map<String, int> driven;

  /// Each node's carry-over from the day before; a node it leaves out
  /// carries none.
  final Map<String, double> carry;

  /// Random prompts a day, one in each equal part of 09:00 to 21:00, of which
  /// [answered] are answered (within the drawn-moment hour).
  final int checkInsPerDay;
  final double answered;

  /// How much less often a prompt is answered per standard deviation the
  /// day's pleasantness sits low: 0 answers every mood alike.
  final double missWhenLow;

  /// False gives no Apple Health values at all.
  final bool hasHealth;

  /// Shares of days with no Health values, no meals logged, no weigh-in.
  final double healthMissing;
  final double mealsMissing;
  final double scaleMissing;

  /// Days the app was left alone: no mood, meal, weigh-in, urge or check-in.
  /// Habits are still logged, as a habit tracker's entries are.
  final double quietDays;

  /// The node pairs a hidden driver ties together, each as two sorted ids
  /// joined by `~`; empty without one.
  Set<String> get drivenPairs {
    if (!hiddenDriver) return const <String>{};
    final List<String> nodes = driven.keys.toList()..sort();
    return <String>{
      for (int i = 0; i < nodes.length; i++)
        for (int j = i + 1; j < nodes.length; j++) '${nodes[i]}~${nodes[j]}',
    };
  }
}

/// One made-up person: what an engine is given, and the truth it is scored
/// against.
class TruthPerson {
  const TruthPerson({
    required this.input,
    required this.planted,
    required this.drivenPairs,
    required this.days,
  });

  final InsightsInput input;
  final List<PlantedLink> planted;
  final Set<String> drivenPairs;
  final int days;
}

/// Stage 2's made-up person ([SyntheticPerson]) as a truth person with no
/// link and no Health values: its journal and streams as they are.
TruthPerson truthOfStage2(SyntheticPerson p, {int days = 180}) => TruthPerson(
  input: InsightsInput(
    uses: p.uses,
    outcomes: const <DailyOutcome>[],
    from: personStart,
    through: p.through,
    streams: p.streams,
    hasHealth: false,
  ),
  planted: const <PlantedLink>[],
  drivenPairs: const <String>{},
  days: days,
);

/// The first day of every truth person.
final DateTime truthStart = DateTime(2026, 1, 5);

const int _burnIn = 30;

double _normal(Random r) =>
    sqrt(-2 * log(1 - r.nextDouble())) * cos(2 * pi * r.nextDouble());

int _poisson(Random r, double rate) {
  final double limit = exp(-rate);
  double product = r.nextDouble();
  int n = 0;
  while (product > limit) {
    n++;
    product *= r.nextDouble();
  }
  return n;
}

double _logistic(double x) => 1 / (1 + exp(-x));

double _clampUnit(double v) => v < -1 ? -1 : (v > 1 ? 1 : v);

/// A person drawn from [seed] as [spec] says.
TruthPerson truthPerson(int seed, TruthSpec spec) {
  for (final PlantedLink l in spec.links) {
    assert(l.target != TruthNode.urge, 'urges are inputs only: $l');
    assert(
      l.lag != TruthLag.sameDay ||
          TruthNode.phase(l.source) < TruthNode.phase(l.target),
      'a same-day link must run from an earlier phase: $l',
    );
  }
  final Map<String, double> incoming = <String, double>{};
  for (final PlantedLink l in spec.links) {
    incoming[l.target] = (incoming[l.target] ?? 0) + l.strength * l.strength;
  }
  assert(incoming.values.every((double v) => v < 1), 'too much planted');

  final Random r = Random(seed);
  final List<String> order = <String>[...TruthNode.all]
    ..sort((String a, String b) => TruthNode.phase(a) - TruthNode.phase(b));
  final int total = spec.days + _burnIn;

  // Each node's standard deviation as the hidden parts add up, so a source is
  // standardised before it pushes a target.
  double sdOf(String node) {
    final double w = _weekend[node] ?? 0;
    final double driver = spec.hiddenDriver && spec.driven.containsKey(node)
        ? spec.driverLoading * spec.driverLoading
        : 0;
    final double spell = _spelled.contains(node)
        ? _spellShift * _spellShift
        : 0;
    return sqrt(1 + w * w * (2 / 7) * (5 / 7) + driver + spell);
  }

  final Map<String, double> sd = <String, double>{
    for (final String n in TruthNode.all) n: sdOf(n),
  };
  final Map<String, List<double>> x = <String, List<double>>{
    for (final String n in TruthNode.all) n: List<double>.filled(total, 0),
  };
  final Map<String, double> core = <String, double>{
    for (final String n in TruthNode.all) n: 0,
  };
  final Map<String, bool> spellOn = <String, bool>{
    for (final String n in _spelled) n: r.nextBool(),
  };
  double hidden = 0;

  double window(String node, int k, TruthLag lag) {
    final List<double> v = x[node]!;
    double meanOf(int span) {
      double s = 0;
      for (int i = 1; i <= span; i++) {
        s += v[max(0, k - i)];
      }
      return s / span;
    }

    return switch (lag) {
          TruthLag.sameDay => v[k],
          TruthLag.previousDay => v[max(0, k - 1)],
          TruthLag.threeDays => meanOf(3),
          TruthLag.week => meanOf(7),
        } /
        sd[node]!;
  }

  for (int k = 0; k < total; k++) {
    final DateTime day = addDays(truthStart, k - _burnIn);
    final bool weekend =
        day.weekday == DateTime.friday || day.weekday == DateTime.saturday;
    hidden = 0.5 * hidden + sqrt(0.75) * _normal(r);
    for (final String n in _spelled) {
      if (r.nextDouble() < 1 / 14) spellOn[n] = !spellOn[n]!;
    }
    for (final String n in order) {
      double pushed = 0;
      for (final PlantedLink l in spec.links) {
        if (l.target == n) {
          pushed += l.sign * l.strength * window(l.source, k, l.lag);
        }
      }
      final double phi = spec.carry[n] ?? 0;
      final double innovation =
          pushed + sqrt(1 - (incoming[n] ?? 0)) * _normal(r);
      core[n] = phi * core[n]! + sqrt(1 - phi * phi) * innovation;
      double v = core[n]!;
      if (weekend) v += _weekend[n] ?? 0;
      if (_spelled.contains(n)) v += spellOn[n]! ? _spellShift : -_spellShift;
      if (spec.hiddenDriver) {
        v += (spec.driven[n] ?? 0) * spec.driverLoading * hidden;
      }
      x[n]![k] = v;
    }
  }

  final List<HabitUse> uses = <HabitUse>[];
  final List<DailyOutcome> outcomes = <DailyOutcome>[];
  final List<MoodMoment> moods = <MoodMoment>[];
  final List<FoodItem> food = <FoodItem>[];
  final List<SessionMoment> sessions = <SessionMoment>[];
  final List<WeightMoment> weighIns = <WeightMoment>[];
  final List<UrgeMoment> urges = <UrgeMoment>[];
  final List<CheckInMoment> checkIns = <CheckInMoment>[];

  for (int d = 0; d < spec.days; d++) {
    final int k = d + _burnIn;
    final DateTime day = addDays(truthStart, d);
    double at(String node) => x[node]![k];
    DateTime time(int minutes) =>
        DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
    final bool quiet = r.nextDouble() < spec.quietDays;

    ({double valence, double energy}) feeling(int minutes) => (
      valence: _clampUnit(
        0.1 + 0.25 * at(TruthNode.valence) + 0.2 * _normal(r),
      ),
      energy: _clampUnit(
        0.3 -
            0.5 * (minutes - 540) / 720 +
            0.25 * at(TruthNode.energy) +
            0.2 * _normal(r),
      ),
    );

    // Habits: always logged.
    final bool wine =
        r.nextDouble() < _logistic(-0.3 + 1.2 * at(TruthNode.wine));
    final int glasses = wine
        ? 1 + _poisson(r, 0.8 * exp(0.4 * at(TruthNode.wine)))
        : 0;
    for (int g = 0; g < glasses; g++) {
      final int minutes = 18 * 60 + 30 + 45 * g + r.nextInt(30);
      uses.add(
        HabitUse(
          habitId: 'wine',
          at: time(minutes),
          amount: 1,
          urge: 2 + r.nextInt(4),
        ),
      );
      if (!quiet && r.nextInt(3) == 0) {
        final ({double valence, double energy}) f = feeling(minutes);
        moods.add((
          at: time(minutes),
          day: day,
          valence: f.valence,
          energy: f.energy,
          source: MoodSource.entry,
          overall: false,
          habitId: 'wine',
          odds: 1 / 3,
          promptedAt: null,
        ));
      }
    }
    final int cups = _poisson(r, 1.6 * exp(0.35 * at(TruthNode.coffee)));
    for (int c = 0; c < cups; c++) {
      uses.add(
        HabitUse(
          habitId: 'coffee',
          at: time(7 * 60 + 30 + 120 * c + r.nextInt(60)),
          amount: 1,
        ),
      );
    }
    final bool snack = r.nextDouble() < _logistic(1.2 * at(TruthNode.snack));
    if (snack) {
      uses.add(
        HabitUse(
          habitId: 'snack',
          at: time(15 * 60 + r.nextInt(120)),
          amount: 1,
        ),
      );
    }

    // Random prompts: each answered one gives a mood log and a check-in.
    if (!quiet) {
      final int part = 720 ~/ spec.checkInsPerDay;
      final double lowness = -at(TruthNode.valence) / sd[TruthNode.valence]!;
      final double answerRate =
          (spec.answered * (1 - spec.missWhenLow * lowness)).clamp(0.05, 1.0);
      for (int c = 0; c < spec.checkInsPerDay; c++) {
        final int prompted = 540 + part * c + r.nextInt(part);
        if (r.nextDouble() >= answerRate) continue;
        final int minutes = prompted + r.nextInt(10);
        final double urge =
            0.8 + 1.5 * (minutes - 540) / 720 + 0.8 * at(TruthNode.urge);
        checkIns.add((
          at: time(minutes),
          promptedAt: time(prompted),
          strength: urge.round().clamp(0, 5),
        ));
        final ({double valence, double energy}) f = feeling(minutes);
        moods.add((
          at: time(minutes),
          day: day,
          valence: f.valence,
          energy: f.energy,
          source: MoodSource.checkIn,
          overall: false,
          habitId: null,
          odds: 1 / part,
          promptedAt: time(prompted),
        ));
      }
      // A log the person started, at a low moment.
      if (r.nextDouble() < 0.15) {
        final int minutes = 600 + r.nextInt(600);
        final ({double valence, double energy}) f = feeling(minutes);
        moods.add((
          at: time(minutes),
          day: day,
          valence: _clampUnit(f.valence - 0.4),
          energy: f.energy,
          source: MoodSource.self,
          overall: false,
          habitId: null,
          odds: null,
          promptedAt: null,
        ));
      }
      // Noted urges, for Wine in the evening and Snack after lunch.
      for (final (String habit, int from, bool used) in <(String, int, bool)>[
        ('wine', 16 * 60, wine),
        ('snack', 12 * 60, snack),
      ]) {
        final int noted = _poisson(r, 0.2 * exp(0.5 * at(TruthNode.urge)));
        for (int u = 0; u < noted; u++) {
          final int minutes = from + r.nextInt(180);
          final bool had = used && r.nextDouble() < 0.2;
          urges.add((
            at: time(minutes),
            habitId: habit,
            strength: (2.5 + 0.8 * at(TruthNode.urge) + 0.5 * _normal(r))
                .round()
                .clamp(1, 5),
            outcome: had
                ? UrgeOutcome.hadOne
                : r.nextBool()
                ? UrgeOutcome.passed
                : null,
            outcomeAt: had ? time(minutes + 15) : null,
          ));
        }
      }
    }

    // Apple Health: last night's sleep, the day's recovery and steps.
    if (spec.hasHealth && r.nextDouble() >= spec.healthMissing) {
      void value(HealthMetric m, double v) =>
          outcomes.add(DailyOutcome(date: day, metricId: m.id, value: v));
      value(
        HealthMetric.sleepAsleep,
        420 + 45 * at(TruthNode.sleep) + 15 * _normal(r),
      );
      value(HealthMetric.sleepOnset, 690 + 30 * _normal(r));
      value(
        HealthMetric.heartRateVariabilitySDNN,
        max(10, 45 + 8 * at(TruthNode.recovery) + 3 * _normal(r)),
      );
      value(
        HealthMetric.restingHeartRate,
        58 - 3 * at(TruthNode.recovery) + _normal(r),
      );
      value(
        HealthMetric.stepCount,
        max(0, 8000 + 2500 * at(TruthNode.movement) + 800 * _normal(r)),
      );
    }

    if (!quiet && r.nextDouble() >= spec.mealsMissing) {
      final double kcal = 2000 + 300 * at(TruthNode.eating);
      void meal(
        int minutes,
        double share, {
        double? caffeineMg,
        double? alcoholG,
      }) => food.add((
        day: day,
        minutes: minutes,
        kcal: max(50, share * kcal + 60 * _normal(r)),
        caffeineMg: caffeineMg,
        alcoholG: alcoholG,
        countsAs: '',
      ));
      final double caffeine = at(TruthNode.caffeine);
      final double alcohol = at(TruthNode.alcohol);
      meal(
        8 * 60 + r.nextInt(60),
        0.25,
        caffeineMg: (80 + 60 * caffeine).clamp(0, 400).toDouble(),
      );
      meal(13 * 60 + r.nextInt(60), 0.33);
      meal(
        19 * 60 + r.nextInt(120),
        0.42,
        alcoholG: alcohol > 0.3 ? 14 * (1 + alcohol - 0.3) : null,
      );
    }

    if (day.weekday == DateTime.monday ||
        day.weekday == DateTime.wednesday ||
        day.weekday == DateTime.friday) {
      final double t = at(TruthNode.training);
      final SessionOutcome outcome = t > -1
          ? SessionOutcome.done
          : t > -1.5
          ? SessionOutcome.partial
          : SessionOutcome.skipped;
      final bool skipped = outcome == SessionOutcome.skipped;
      sessions.add((
        day: day,
        at: skipped ? null : time(17 * 60 + r.nextInt(60)),
        outcome: outcome,
        effort: skipped ? null : (13 + 2.5 * t).round().clamp(6, 20),
      ));
    }

    if (!quiet && r.nextDouble() >= spec.scaleMissing) {
      weighIns.add((
        at: time(7 * 60 + r.nextInt(30)),
        kg: 78 + 1.0 * at(TruthNode.weight) + 0.3 * _normal(r),
      ));
    }
  }

  return TruthPerson(
    input: InsightsInput(
      uses: uses,
      outcomes: outcomes,
      from: truthStart,
      through: addDays(truthStart, spec.days - 1),
      streams: InsightStreams(
        moods: moods,
        food: food,
        sessions: sessions,
        weighIns: weighIns,
        urges: urges,
        checkIns: checkIns,
        alcoholHabits: const <String>['wine'],
        caffeineHabits: const <String>['coffee'],
      ),
      hasHealth: spec.hasHealth && outcomes.isNotEmpty,
    ),
    planted: spec.links,
    drivenPairs: spec.drivenPairs,
    days: spec.days,
  );
}
