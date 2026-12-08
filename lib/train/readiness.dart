// Readiness (docs/fitness/evidence.md §5.2): the night's recovery signals can
// only ever make a day easier. The rule is judgement built on Kiviniemi
// 2007's thresholds, applied to the Watch's passive SDNN, which is itself an
// extrapolation; the resting-heart-rate +5 bpm floor is unsourced.

import 'dart:math' as math;

import 'package:tracker/data/day.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';

class RecoveryInputs {
  const RecoveryInputs({
    this.hrv = const <({DateTime day, double sdnnMs})>[],
    this.restingHr = const <({DateTime day, double bpm})>[],
    this.sleepHoursLastNight,
    this.alcoholGramsLastEvening,
    this.bodyKg,
  });

  /// SDNN samples, any number a day.
  final List<({DateTime day, double sdnnMs})> hrv;
  final List<({DateTime day, double bpm})> restingHr;
  final double? sleepHoursLastNight;

  /// Grams of alcohol logged from 12:00 the previous day to bedtime.
  final double? alcoholGramsLastEvening;
  final double? bodyKg;
}

/// Marks a session key that readiness changed (`n-w09-int~easy`), so the
/// logs show which days were downgraded (§3.3 maxReadinessDowngradeDays).
const String readinessKeyMark = '~';

/// Valid days the heart-rate terms need before they apply (§5.2).
const int _baselineDays = 10;

/// The alcohol bands need a body weight; without one, a default of
/// 65 kg (judgement).
const double _fallbackKg = 65;

Readiness readinessFrom(RecoveryInputs inputs, DateTime today) {
  final DateTime day = startOfDay(today);
  final List<String> reasons = <String>[];

  final Map<DateTime, double> hrv = _dailyMeans(<({DateTime day, double v})>[
    for (final ({DateTime day, double sdnnMs}) s in inputs.hrv)
      (day: s.day, v: s.sdnnMs),
  ]).map((DateTime d, double v) => MapEntry<DateTime, double>(d, math.log(v)));
  final double? lnToday = hrv[day];
  final List<double> hrvBase = _before(hrv, day);
  bool hrvLow = false;
  if (lnToday != null && hrvBase.length >= _baselineDays) {
    final ({double mean, double sd}) b = _meanSd(hrvBase);
    final double? y1 = hrv[addDays(day, -1)];
    final double? y2 = hrv[addDays(day, -2)];
    final bool fellTwice = y1 != null && y2 != null && lnToday < y1 && y1 < y2;
    hrvLow = lnToday < b.mean - b.sd || fellTwice;
  }
  if (hrvLow) {
    reasons.add(
      'Your heart rate variability is below your usual range, a sign you '
      "haven't fully recovered.",
    );
  }

  final Map<DateTime, double> rhr = _dailyMeans(<({DateTime day, double v})>[
    for (final ({DateTime day, double bpm}) s in inputs.restingHr)
      (day: s.day, v: s.bpm),
  ]);
  final double? rhrToday = rhr[day];
  final List<double> rhrBase = _before(rhr, day);
  bool rhrHigh = false;
  if (rhrToday != null && rhrBase.length >= _baselineDays) {
    final ({double mean, double sd}) b = _meanSd(rhrBase);
    rhrHigh = rhrToday > b.mean + b.sd && rhrToday - b.mean >= 5;
  }
  if (rhrHigh) {
    reasons.add('Your heart was working harder overnight than usual.');
  }

  final double? sleep = inputs.sleepHoursLastNight;
  final bool sleepLow = sleep != null && sleep >= 0 && sleep < 6;
  if (sleepLow) reasons.add('You slept less than six hours.');

  final double? kgIn = inputs.bodyKg;
  final double kg = kgIn != null && kgIn > 0 ? kgIn : _fallbackKg;
  final double grams = inputs.alcoholGramsLastEvening ?? 0;
  final bool alcHigh = grams > 0.75 * kg;
  final bool alcMod = grams > 0.25 * kg;
  if (alcMod) {
    reasons.add(
      alcHigh
          ? 'You drank a fair amount last evening, and alcohol disturbs '
                'recovery overnight.'
          : 'You drank last evening, and alcohol disturbs recovery overnight.',
    );
  }

  final int flags = <bool>[
    hrvLow,
    rhrHigh,
    sleepLow,
    alcMod,
  ].where((bool f) => f).length;
  if (alcHigh || flags >= 2) return Readiness(ReadinessLevel.rest, reasons);
  if (flags == 1) return Readiness(ReadinessLevel.easy, reasons);
  return const Readiness(ReadinessLevel.go);
}

/// The session as readiness leaves it (§5.2). Never harder: intervals become
/// steady work (the same length on an easy day, 20 minutes on a rest day),
/// strength on a rest day loses a set and stops 2 reps further from failure,
/// and everything else stays as planned. A changed plan's key carries
/// [readinessKeyMark].
SessionPlan applyReadiness(SessionPlan planned, Readiness readiness) {
  if (readiness.level == ReadinessLevel.go) return planned;
  final bool rest = readiness.level == ReadinessLevel.rest;
  final String mark = '$readinessKeyMark${rest ? 'rest' : 'easy'}';
  switch (planned.kind) {
    case SessionKind.intervals:
      return _steady(
        key: '${planned.key}$mark',
        minutes: rest ? math.min(20, planned.minutes) : planned.minutes,
        why: rest
            ? "Your body hasn't recovered overnight, so today's hard spells "
                  'become 20 steady minutes. Rest instead if you would rather.'
            : "Your body hasn't fully recovered overnight, so today's hard "
                  'spells become steady work of the same length.',
      );
    case SessionKind.strength:
      if (!rest) return planned;
      final List<BlockGroup> groups = <BlockGroup>[
        for (final BlockGroup g in planned.groups)
          BlockGroup(
            blocks: <Block>[for (final Block b in g.blocks) _lighter(b)],
            iterations: g.iterations,
          ),
      ];
      return SessionPlan(
        key: '${planned.key}$mark',
        kind: planned.kind,
        title: planned.title,
        minutes: math.min(
          planned.minutes,
          strengthMinutes(<Block>[
            ...planned.warmup,
            for (final BlockGroup g in groups)
              for (int i = 0; i < g.iterations; i++) ...g.blocks,
            ...planned.cooldown,
          ]),
        ),
        warmup: planned.warmup,
        groups: groups,
        cooldown: planned.cooldown,
        why:
            "Your body hasn't recovered overnight, so today is lighter: one "
            'set fewer of each move, and stop each set with 2 more reps in '
            'you.',
      );
    case SessionKind.walk || SessionKind.easy || SessionKind.snack:
      return planned;
  }
}

Block _lighter(Block b) {
  final int? sets = b.sets;
  if (sets == null) return b;
  final int fewer = sets > 1 ? sets - 1 : 1;
  final Target t = b.target;
  final String prefix = ' $sets×';
  final int at = b.name.lastIndexOf(prefix);
  final String name = at < 0
      ? b.name
      : strengthBlockName(
          b.name.substring(0, at),
          fewer,
          b.name.substring(at + prefix.length),
        );
  return Block(
    name: name,
    duration: b.duration,
    sets: fewer,
    reps: b.reps,
    restSeconds: b.restSeconds,
    target: t.type == TargetType.rir
        ? Target(TargetType.rir, t.low + 2, t.high + 2)
        : t,
    needs: b.needs,
    cue: b.cue,
    figure: b.figure,
    howTo: b.howTo,
    variant: b.variant,
  );
}

SessionPlan _steady({
  required String key,
  required int minutes,
  required String why,
}) => SessionPlan(
  key: key,
  kind: SessionKind.easy,
  title: 'Steady cardio',
  minutes: minutes,
  warmup: const <Block>[
    Block(
      name: 'Warm-up',
      duration: Duration(minutes: 5),
      target: Target(TargetType.hrPctMax, 0.5, 0.6),
      cue: 'No heart rate? Go by feel: very light to light.',
    ),
  ],
  groups: <BlockGroup>[
    BlockGroup(
      blocks: <Block>[
        Block(
          name: 'Steady pace',
          duration: Duration(minutes: minutes - 10),
          target: const Target(TargetType.hrPctMax, 0.6, 0.7),
          cue:
              'You can still talk in full sentences. No heart rate? Go by '
              'feel: light to somewhat hard.',
        ),
      ],
    ),
  ],
  cooldown: const <Block>[
    Block(
      name: 'Cool-down',
      duration: Duration(minutes: 5),
      target: Target(TargetType.hrPctMax, 0.5, 0.6),
      cue: 'No heart rate? Go by feel: extremely light to very light.',
    ),
  ],
  why: why,
);

/// The mean of each day's valid (positive, finite) samples, keyed by local
/// midnight.
Map<DateTime, double> _dailyMeans(List<({DateTime day, double v})> samples) {
  final Map<DateTime, List<double>> byDay = <DateTime, List<double>>{};
  for (final ({DateTime day, double v}) s in samples) {
    if (!s.v.isFinite || s.v <= 0) continue;
    byDay.putIfAbsent(startOfDay(s.day), () => <double>[]).add(s.v);
  }
  return byDay.map(
    (DateTime d, List<double> v) => MapEntry<DateTime, double>(
      d,
      v.reduce((double a, double b) => a + b) / v.length,
    ),
  );
}

/// The values of the [_baselineDays] most recent days before [day].
List<double> _before(Map<DateTime, double> byDay, DateTime day) {
  final List<DateTime> days =
      byDay.keys.where((DateTime d) => d.isBefore(day)).toList()
        ..sort((DateTime a, DateTime b) => b.compareTo(a));
  return <double>[for (final DateTime d in days.take(_baselineDays)) byDay[d]!];
}

({double mean, double sd}) _meanSd(List<double> values) {
  final double mean =
      values.reduce((double a, double b) => a + b) / values.length;
  final double sumSq = values.fold(
    0,
    (double s, double v) => s + (v - mean) * (v - mean),
  );
  return (mean: mean, sd: math.sqrt(sumSq / (values.length - 1)));
}
