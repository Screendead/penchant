import 'dart:math';

import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/stats.dart' show mean;

import '../links/synthetic_person.dart' show syntheticPerson;
import 'truth_days.dart';
import 'truth_person.dart';

// The planted-link harness: any engine that turns InsightsInput into directed
// findings, scored against made-up people whose truth is known
// (docs/design/mood/stage-3.md, "The validation harness"). It knows nothing of
// how an engine works, so stage 2's family, the stage 3 engine and two
// deliberately bad engines are all measured the same way, and the table it
// prints has the columns of engine.md section 2.

/// One link an engine shows: [source] goes with [target] at [lag], the same
/// way round when [sign] is 1. An undirected finding ([directed] false) says
/// the two go together with no order between them.
class Finding {
  const Finding({
    required this.source,
    required this.target,
    required this.sign,
    this.lag,
    this.directed = true,
  });

  final String source;
  final String target;

  /// Null when the engine cannot say when.
  final TruthLag? lag;
  final int sign;
  final bool directed;

  String get key {
    if (directed) return '$source>$target';
    return source.compareTo(target) <= 0
        ? '$source~$target'
        : '$target~$source';
  }

  String get pair =>
      source.compareTo(target) <= 0 ? '$source~$target' : '$target~$source';

  @override
  String toString() =>
      '$source ${directed ? '->' : '~'} $target (${lag?.name ?? '?'}, '
      '${sign < 0 ? '-' : '+'})';
}

/// An engine as the harness sees it. [reaches] says whether a planted link is
/// one the engine could express at all (stage 2 compares habits with
/// streams only); recovery is counted over those, and the rest are listed.
class TruthEngine {
  const TruthEngine({
    required this.name,
    required this.run,
    this.reaches = _always,
    this.whyMissed,
  });

  final String name;
  final List<Finding> Function(InsightsInput input) run;
  final bool Function(PlantedLink link) reaches;

  /// Why the engine did not show [link] for [input], in its own terms (each
  /// comparison's refusal); empty when it cannot say. Called only for a missed link
  /// within reach, after [run] on the same input.
  final List<String> Function(InsightsInput input, PlantedLink link)? whyMissed;
}

bool _always(PlantedLink link) => true;

/// How one finding stands against the truth.
enum Verdict {
  /// On a planted link: the same pair, the right way round or undirected.
  hit,

  /// On a planted pair, the wrong way round.
  reversed,

  /// Joins two planted links end to end (A to B to C shown as A to C).
  mediated,

  /// On no planted pair.
  falseLink,
}

/// [f] against [planted].
Verdict verdictOf(Finding f, List<PlantedLink> planted) {
  for (final PlantedLink p in planted) {
    final bool same = p.source == f.source && p.target == f.target;
    final bool flipped = p.source == f.target && p.target == f.source;
    if (same || (!f.directed && flipped)) return Verdict.hit;
  }
  for (final PlantedLink p in planted) {
    if (p.source == f.target && p.target == f.source) return Verdict.reversed;
  }
  for (final PlantedLink a in planted) {
    for (final PlantedLink b in planted) {
      if (a.target != b.source) continue;
      final bool chain = a.source == f.source && b.target == f.target;
      final bool back = a.source == f.target && b.target == f.source;
      if (chain || (!f.directed && back)) return Verdict.mediated;
    }
  }
  return Verdict.falseLink;
}

/// engine.md's strength nearest to [r], a link's mean strength as the streams
/// read it: 0.15 from 0.10, 0.25 from 0.20, 0.40 from 0.325. Null under 0.10
/// or unknown.
double? observedBin(double? r) => switch (r) {
  null => null,
  < 0.10 => null,
  < 0.20 => 0.15,
  < 0.325 => 0.25,
  _ => 0.40,
};

/// What one engine made of one person.
class PersonScore {
  PersonScore(
    this.person,
    List<Finding> raw, {
    this.observed = const <double?>[],
  }) {
    final Map<String, Finding> byKey = <String, Finding>{};
    for (final Finding f in raw) {
      byKey.putIfAbsent(f.key, () => f);
    }
    findings = byKey.values.toList();
    for (final Finding f in findings) {
      final Verdict v = verdictOf(f, person.planted);
      verdicts.add(v);
      if (v == Verdict.hit) {
        for (int i = 0; i < person.planted.length; i++) {
          final PlantedLink p = person.planted[i];
          final bool same = p.source == f.source && p.target == f.target;
          final bool flipped = p.source == f.target && p.target == f.source;
          if (!(same || (!f.directed && flipped))) continue;
          found.add(i);
          if (f.sign == p.sign) signRight.add(i);
          if (f.lag case final TruthLag lag) {
            lagKnown.add(i);
            if ((lag.index - p.lag.index).abs() <= 1) lagNear.add(i);
          }
        }
      }
    }
  }

  final TruthPerson person;

  /// Each planted link's strength as this person's rendered streams read it
  /// ([observedStrength]), by index; null where too few days held it.
  final List<double?> observed;
  late final List<Finding> findings;
  final List<Verdict> verdicts = <Verdict>[];

  /// Indices into [TruthPerson.planted].
  final Set<int> found = <int>{};
  final Set<int> signRight = <int>{};
  final Set<int> lagKnown = <int>{};
  final Set<int> lagNear = <int>{};

  int count(Verdict v) => verdicts.where((Verdict w) => w == v).length;

  /// Directed findings on a planted pair, and those the right way round.
  int get directedOnPlanted {
    int n = 0;
    for (int i = 0; i < findings.length; i++) {
      final Verdict v = verdicts[i];
      if (findings[i].directed && (v == Verdict.hit || v == Verdict.reversed)) {
        n++;
      }
    }
    return n;
  }

  int get directedRight {
    int n = 0;
    for (int i = 0; i < findings.length; i++) {
      if (findings[i].directed && verdicts[i] == Verdict.hit) n++;
    }
    return n;
  }

  /// False findings on a pair a hidden driver ties together.
  int get falseOnDriven {
    int n = 0;
    for (int i = 0; i < findings.length; i++) {
      if (verdicts[i] == Verdict.falseLink &&
          person.drivenPairs.contains(findings[i].pair)) {
        n++;
      }
    }
    return n;
  }
}

/// The three ways a person is drawn for every row of the table.
enum Scenario {
  /// The planted links, no hidden driver.
  planted,

  /// No link anywhere, every other structure kept.
  nullData,

  /// The planted links and a hidden driver.
  hiddenDriver,
}

/// A share with its count, so a row can say what it rests on; [share] is null
/// when nothing could be counted.
class Share {
  const Share(this.hits, this.of);

  final int hits;
  final int of;

  double? get share => of == 0 ? null : hits / of;

  @override
  String toString() =>
      share == null ? '-' : '${(100 * share!).toStringAsFixed(0)}%';
}

/// One engine over one span of days: the figures engine.md section 2 shows.
class TruthFigures {
  TruthFigures({
    required this.engine,
    required this.days,
    required List<PersonScore> planted,
    required List<PersonScore> nullData,
    required List<PersonScore> hiddenDriver,
  }) {
    // Each planted link's read strength, as its mean over these people:
    // binning a person's link by its own reading would bin it by the very
    // noise an engine tests, and fill the strong bin with lucky draws.
    final Map<int, List<double>> reads = <int, List<double>>{};
    for (final PersonScore s in planted) {
      for (int i = 0; i < s.observed.length; i++) {
        if (s.observed[i] case final double r) {
          reads.putIfAbsent(i, () => <double>[]).add(r);
        }
      }
    }
    final Map<int, double?> bins = <int, double?>{
      for (final MapEntry<int, List<double>> e in reads.entries)
        e.key: observedBin(mean(e.value)),
    };
    for (final PersonScore s in planted) {
      for (int i = 0; i < s.person.planted.length; i++) {
        final PlantedLink p = s.person.planted[i];
        final (PlantedLink, int, int) link = _byLink[p.toString()] ?? (p, 0, 0);
        _byLink[p.toString()] = (
          p,
          link.$2 + (s.found.contains(i) ? 1 : 0),
          link.$3 + 1,
        );
        if (!engine.reaches(p)) {
          outOfReach.add(p.toString());
          continue;
        }
        final int hit = s.found.contains(i) ? 1 : 0;
        final (int hits, int of) = _recovery[p.strength] ?? (0, 0);
        _recovery[p.strength] = (hits + hit, of + 1);
        if (bins[i] case final double bin) {
          final (int h, int o) = _byObserved[bin] ?? (0, 0);
          _byObserved[bin] = (h + hit, o + 1);
        }
        if (hit == 0 && engine.whyMissed != null) {
          final Map<String, int> tally = missed.putIfAbsent(
            p.toString(),
            () => <String, int>{},
          );
          for (final String why in engine.whyMissed!(s.person.input, p)) {
            tally[why] = (tally[why] ?? 0) + 1;
          }
        }
      }
      shown += s.findings.length;
      falseShown += s.count(Verdict.falseLink);
      for (int i = 0; i < s.findings.length; i++) {
        if (s.verdicts[i] == Verdict.falseLink) {
          falseKeys[s.findings[i].key] =
              (falseKeys[s.findings[i].key] ?? 0) + 1;
        }
      }
      mediated += s.count(Verdict.mediated);
      reversed += s.count(Verdict.reversed);
      hits += s.found.length;
      signRight += s.signRight.length;
      lagKnown += s.lagKnown.length;
      lagNear += s.lagNear.length;
      directedOnPlanted += s.directedOnPlanted;
      directedRight += s.directedRight;
    }
    for (final PersonScore s in nullData) {
      nullPeople++;
      if (s.findings.isNotEmpty) nullWithAny++;
      nullFindings += s.findings.length;
      for (final Finding f in s.findings) {
        nullKeys[f.key] = (nullKeys[f.key] ?? 0) + 1;
      }
    }
    for (final PersonScore s in hiddenDriver) {
      driverPeople++;
      driverShown += s.findings.length;
      driverFalse += s.count(Verdict.falseLink);
      driverFalseOnDriven += s.falseOnDriven;
      if (s.falseOnDriven > 0) driverWithDrivenFalse++;
    }
  }

  final TruthEngine engine;
  final int days;
  final Map<double, (int, int)> _recovery = <double, (int, int)>{};
  final Map<double, (int, int)> _byObserved = <double, (int, int)>{};
  final Map<String, (PlantedLink, int, int)> _byLink =
      <String, (PlantedLink, int, int)>{};
  final Set<String> outOfReach = <String>{};

  /// False findings with links planted, and every finding with none, by
  /// [Finding.key], to read which pairs an engine is fooled on.
  final Map<String, int> falseKeys = <String, int>{};
  final Map<String, int> nullKeys = <String, int>{};

  /// For each planted link within reach, why the engine missed it, by
  /// [TruthEngine.whyMissed], with how many people.
  final Map<String, Map<String, int>> missed = <String, Map<String, int>>{};
  int shown = 0, falseShown = 0, mediated = 0, reversed = 0;
  int hits = 0, signRight = 0, lagKnown = 0, lagNear = 0;
  int directedOnPlanted = 0, directedRight = 0;
  int nullPeople = 0, nullWithAny = 0, nullFindings = 0;
  int driverPeople = 0, driverShown = 0, driverFalse = 0;
  int driverFalseOnDriven = 0, driverWithDrivenFalse = 0;

  /// The strengths planted within the engine's reach.
  Iterable<double> get strengths => _recovery.keys;

  /// Planted links found, of those of [strength] the engine can express.
  Share recovery(double strength) {
    final (int hits, int of) = _recovery[strength] ?? (0, 0);
    return Share(hits, of);
  }

  /// Planted links of [strength] found, of those [reach] accepts, whether or
  /// not this engine can express them: the reference measured over another
  /// engine's reach.
  Share recoveryWhere(double strength, bool Function(PlantedLink) reach) {
    int hits = 0, of = 0;
    for (final (PlantedLink p, int h, int o) in _byLink.values) {
      if (p.strength != strength || !reach(p)) continue;
      hits += h;
      of += o;
    }
    return Share(hits, of);
  }

  /// Planted links found, of those whose mean strength over these people the
  /// streams read as about [strength] ([observedBin]) and the engine can
  /// express.
  Share recoveryObserved(double strength) {
    final (int hits, int of) = _byObserved[strength] ?? (0, 0);
    return Share(hits, of);
  }

  /// False findings over everything shown, with links planted.
  Share get falseShare => Share(falseShown, shown);
  Share get signAccuracy => Share(signRight, hits);
  Share get directionAccuracy => Share(directedRight, directedOnPlanted);
  Share get lagAccuracy => Share(lagNear, lagKnown);

  /// With no link anywhere: people shown anything.
  Share get nullAny => Share(nullWithAny, nullPeople);
  double get nullPerPersonYear =>
      nullPeople == 0 ? 0 : nullFindings / nullPeople * 365 / days;

  /// With a hidden driver and the planted links.
  Share get driverFalseShare => Share(driverFalse, driverShown);
  double get driverFalseOnDrivenPerPerson =>
      driverPeople == 0 ? 0 : driverFalseOnDriven / driverPeople;
}

/// The acceptance targets for [days] of data (docs/design/mood/stage-3.md,
/// section 10). Recovery is relative (Jack, 2026-12-16): at each gated
/// strength an engine must find at least [relative] of the share the
/// reference engine (every plain correlation) finds at the same span, over the
/// links the engine can express. The other targets are engine.md section 9's.
class TruthGates {
  TruthGates({
    required this.recovery,
    this.relative = 0.5,
    this.falseShare = 0.10,
    this.nullAny = 0.10,
    this.direction = 0.95,
    this.sign = 0.95,
    this.lag = 0.80,
  });

  /// The strengths and spans engine.md section 9 named: strong from 90 days,
  /// medium from 180. Others are reported, not gated.
  factory TruthGates.forDays(int days) => TruthGates(
    recovery: switch (days) {
      >= 180 => <double>{0.40, 0.25},
      >= 90 => <double>{0.40},
      _ => <double>{},
    },
  );

  final Set<double> recovery;

  /// The least share of the reference's recovery an engine must reach.
  final double relative;

  /// At most this share of what is shown is on no planted pair.
  final double falseShare;

  /// With no link anywhere, at most this share of people are shown anything
  /// (the streams family's line, stage-2.md section 4).
  final double nullAny;
  final double direction;
  final double sign;

  /// Right or the window next to it.
  final double lag;

  /// Every gate [f] misses, by name; a gate with nothing to count is not
  /// missed (an engine that shows nothing has no false share).
  /// A gated strength the reference finds none of, or with nothing planted
  /// within [f]'s reach, counts as missed: a bar of zero is no bar.
  List<String> failures(TruthFigures f, {required TruthFigures reference}) {
    final List<String> failed = <String>[];
    void atLeast(String name, Share s, double line) {
      final double? v = s.share;
      if (v != null && v < line) failed.add('$name $s < ${_pct(line)}');
    }

    void atMost(String name, Share s, double line) {
      final double? v = s.share;
      if (v != null && v > line) failed.add('$name $s > ${_pct(line)}');
    }

    for (final double strength in recovery) {
      final Share s = f.recovery(strength);
      final Share ref = reference.recoveryWhere(strength, f.engine.reaches);
      if (s.of == 0) {
        failed.add('recovery $strength: nothing planted within reach');
      } else if (ref.hits == 0) {
        failed.add('recovery $strength: the reference finds none');
      } else {
        final double line = relative * ref.share!;
        final double? v = s.share;
        if (v != null && v < line) {
          failed.add(
            'recovery $strength $s < ${_pct(line)} '
            '(${_pct(relative)} of the reference\'s $ref)',
          );
        }
      }
    }
    atMost('false share', f.falseShare, falseShare);
    atMost('null: people shown any', f.nullAny, nullAny);
    atLeast('sign', f.signAccuracy, sign);
    atLeast('direction', f.directionAccuracy, direction);
    atLeast('lag', f.lagAccuracy, lag);
    return failed;
  }
}

String _pct(double v) => '${(100 * v).toStringAsFixed(0)}%';

/// What one run of the harness measured.
class TruthRun {
  const TruthRun({
    required this.figures,
    required this.reference,
    required this.observed,
    required this.people,
    this.stage2Person = const <String, Share>{},
  });

  /// Per engine, people shown anything among stage 2's own made-up people
  /// with no link (`syntheticPerson`, drawn as its family's null test draws
  /// them); empty unless asked for.
  final Map<String, Share> stage2Person;

  /// Each engine's figures, one per span of days.
  final Map<String, List<TruthFigures>> figures;

  /// The engine recovery is measured against ([TruthGates.relative]).
  final String reference;

  /// Every gate [f] misses, against the reference at [f]'s span.
  List<String> failures(TruthFigures f) => TruthGates.forDays(f.days).failures(
    f,
    reference: figures[reference]!.firstWhere(
      (TruthFigures r) => r.days == f.days,
    ),
  );

  /// Per span, each planted strength as the rendered streams read it
  /// ([observedStrength]), one value per person and link.
  final Map<int, Map<double, List<double>>> observed;
  final int people;
}

/// Draws [people] persons per scenario for each of [days] (seeded, so every
/// engine meets the same people), runs every engine on each, and scores
/// them. Each person is drawn once and run through every engine.
TruthRun runHarness({
  required List<TruthEngine> engines,
  required TruthEngine reference,
  required List<int> days,
  required int people,
  List<PlantedLink> links = TruthLinks.ci,
  int seed = 3000,
  int stage2People = 0,
}) {
  final List<TruthEngine> all = <TruthEngine>[
    ...engines,
    if (!engines.any((TruthEngine e) => e.name == reference.name)) reference,
  ];
  final Map<String, List<TruthFigures>> out = <String, List<TruthFigures>>{
    for (final TruthEngine e in all) e.name: <TruthFigures>[],
  };
  final Map<int, Map<double, List<double>>> observed =
      <int, Map<double, List<double>>>{};
  for (final int span in days) {
    final Map<String, Map<Scenario, List<PersonScore>>> scores =
        <String, Map<Scenario, List<PersonScore>>>{
          for (final TruthEngine e in all)
            e.name: <Scenario, List<PersonScore>>{
              for (final Scenario s in Scenario.values) s: <PersonScore>[],
            },
        };
    final Map<double, List<double>> read = observed[span] =
        <double, List<double>>{};
    for (final Scenario scenario in Scenario.values) {
      final TruthSpec spec = TruthSpec(
        days: span,
        links: scenario == Scenario.nullData ? const <PlantedLink>[] : links,
        hiddenDriver: scenario == Scenario.hiddenDriver,
      );
      for (int p = 0; p < people; p++) {
        final TruthPerson person = truthPerson(
          seed + 100000 * scenario.index + span * 1000 + p,
          spec,
        );
        final Map<String, Map<DateTime, double>> table = observedDays(
          person.input,
        );
        final List<double?> strengths = <double?>[
          for (final PlantedLink l in person.planted)
            observedStrength(person, l, days: table),
        ];
        if (scenario == Scenario.planted) {
          for (int i = 0; i < strengths.length; i++) {
            if (strengths[i] case final double r) {
              read
                  .putIfAbsent(person.planted[i].strength, () => <double>[])
                  .add(r);
            }
          }
        }
        for (final TruthEngine e in all) {
          scores[e.name]![scenario]!.add(
            PersonScore(person, e.run(person.input), observed: strengths),
          );
        }
      }
    }
    for (final TruthEngine e in all) {
      out[e.name]!.add(
        TruthFigures(
          engine: e,
          days: span,
          planted: scores[e.name]![Scenario.planted]!,
          nullData: scores[e.name]![Scenario.nullData]!,
          hiddenDriver: scores[e.name]![Scenario.hiddenDriver]!,
        ),
      );
    }
  }
  final Map<String, Share> stage2Person = <String, Share>{};
  if (stage2People > 0) {
    final Random r = Random(42);
    final Map<String, int> any = <String, int>{
      for (final TruthEngine e in all) e.name: 0,
    };
    for (int p = 0; p < stage2People; p++) {
      final TruthPerson person = truthOfStage2(syntheticPerson(r));
      for (final TruthEngine e in all) {
        if (e.run(person.input).isNotEmpty) any[e.name] = any[e.name]! + 1;
      }
    }
    for (final TruthEngine e in all) {
      stage2Person[e.name] = Share(any[e.name]!, stage2People);
    }
  }
  return TruthRun(
    figures: out,
    reference: reference.name,
    observed: observed,
    people: people,
    stage2Person: stage2Person,
  );
}

String _top(Map<String, int> keys) {
  final List<MapEntry<String, int>> sorted = keys.entries.toList()
    ..sort(
      (MapEntry<String, int> a, MapEntry<String, int> b) =>
          b.value.compareTo(a.value),
    );
  return sorted
      .take(3)
      .map((MapEntry<String, int> e) {
        return '${e.key} ${e.value}';
      })
      .join(', ');
}

/// [run] as a Markdown table with engine.md section 2's columns (and a
/// column for any other strength planted), then the null and hidden-driver
/// columns, then each row's missed gates and what fooled it.
String truthTable(TruthRun run) {
  final Set<double> planted = <double>{0.15, 0.25, 0.40};
  for (final List<TruthFigures> rows in run.figures.values) {
    for (final TruthFigures f in rows) {
      planted.addAll(f.strengths);
    }
  }
  final List<double> strengths = planted.toList()..sort();
  final StringBuffer b = StringBuffer()
    ..writeln(
      '| Engine | Days | '
      '${strengths.map((double s) => 'Found at $s').join(' | ')} '
      '| Found, read as 0.15 | Read as 0.25 | Read as 0.40 '
      '| False share of what is shown | Sign right when found '
      '| Direction right | Lag right or next '
      '| No link: people shown any | No link: per person-year '
      '| Hidden driver: false share | Hidden driver: false on driven pairs '
      'per person |',
    )
    ..writeln('|${' --- |' * (strengths.length + 13)}');
  final List<String> notes = <String>[];
  for (final MapEntry<String, List<TruthFigures>> e in run.figures.entries) {
    for (final TruthFigures f in e.value) {
      b.writeln(
        '| ${e.key} | ${f.days} | '
        '${strengths.map((double s) => '${f.recovery(s)}').join(' | ')} '
        '| ${f.recoveryObserved(0.15)} | ${f.recoveryObserved(0.25)} '
        '| ${f.recoveryObserved(0.40)} '
        '| ${f.falseShare} | ${f.signAccuracy} '
        '| ${f.directionAccuracy} | ${f.lagAccuracy} | ${f.nullAny} '
        '| ${f.nullPerPersonYear.toStringAsFixed(2)} '
        '| ${f.driverFalseShare} '
        '| ${f.driverFalseOnDrivenPerPerson.toStringAsFixed(2)} |',
      );
      final List<String> failed = run.failures(f);
      notes.add(
        '${e.key}, ${f.days} days: '
        '${failed.isEmpty ? 'meets every gate' : 'misses ${failed.join('; ')}'}'
        '${f.outOfReach.isEmpty ? '' : '; out of its reach: ${f.outOfReach.join(', ')}'}'
        '; shown ${f.shown}, reversed ${f.reversed}, mediated ${f.mediated}'
        '${f.falseKeys.isEmpty ? '' : '; most often false: ${_top(f.falseKeys)}'}'
        '${f.nullKeys.isEmpty ? '' : '; with no link: ${_top(f.nullKeys)}'}'
        '${f.missed.isEmpty ? '' : '; why missed: ${f.missed.entries.map((MapEntry<String, Map<String, int>> m) => '${m.key} ${_top(m.value)}').join('; ')}'}',
      );
    }
  }
  b.writeln(
    '\n${run.people} people per scenario and span. Recovery is gated at '
    'half of what ${run.reference} finds over the same links.',
  );
  for (final MapEntry<int, Map<double, List<double>>> span
      in run.observed.entries) {
    final List<double> keys = span.value.keys.toList()..sort();
    b.writeln(
      '- Planted strength as the rendered streams read it, ${span.key} days '
      '(mean partial r, target\'s day before held): '
      '${keys.map((double k) => '$k reads ${mean(span.value[k]!).toStringAsFixed(2)}').join(', ')}',
    );
  }
  for (final MapEntry<String, Share> e in run.stage2Person.entries) {
    b.writeln(
      '- ${e.key}, stage 2\'s own made-up people with no link: '
      '${e.value} of ${e.value.of} shown anything',
    );
  }
  for (final String n in notes) {
    b.writeln('- $n');
  }
  return b.toString();
}
