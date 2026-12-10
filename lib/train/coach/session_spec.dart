// A session as the coach authors it and as a log keeps it: variant ids from
// the menu and their doses, never how-to text (the device looks that up by
// id). docs/fitness/coach-contract.md, "Sessions", says the bounds.

import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/read.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';

enum ZoneType {
  /// Heart rate as whole percent of the person's maximum, 40 to 100.
  hr,

  /// Borg 6 to 20.
  rpe,

  /// Reps in reserve, 0 to 5.
  rir,
}

class Zone {
  const Zone(this.type, this.low, this.high);

  final ZoneType type;
  final int low;
  final int high;

  static ({int min, int max}) bounds(ZoneType t) => switch (t) {
    ZoneType.hr => (min: 40, max: 100),
    ZoneType.rpe => (min: 6, max: 20),
    ZoneType.rir => (min: 0, max: 5),
  };

  Map<String, Object?> toJson() => <String, Object?>{
    'type': type.name,
    'low': low,
    'high': high,
  };

  /// Null unless in bounds with low <= high.
  static Zone? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final ZoneType? t = byName(ZoneType.values, m['type']);
    if (t == null) return null;
    final ({int min, int max}) b = bounds(t);
    final int? low = intIn(m['low'], b.min, b.max);
    final int? high = intIn(m['high'], b.min, b.max);
    if (low == null || high == null || low > high) return null;
    return Zone(t, low, high);
  }
}

/// "8–12", "10", "AMRAP", "20–40 s"; an en dash or hyphen between.
final RegExp repsPattern = RegExp(
  r'^(?:AMRAP|(\d{1,3})(?:[–-](\d{1,3}))?( s)?)$',
);

/// Whether [reps] reads and its numbers are sane: 1 to 50 reps, or a hold of
/// 5 to 180 seconds.
bool repsInBounds(String reps) {
  final RegExpMatch? m = repsPattern.firstMatch(reps);
  if (m == null) return false;
  if (reps == 'AMRAP') return true;
  final int low = int.parse(m[1]!);
  final int high = m[2] == null ? low : int.parse(m[2]!);
  final bool hold = m[3] != null;
  final int min = hold ? 5 : 1;
  final int max = hold ? 180 : 50;
  return low >= min && high <= max && low <= high;
}

/// A timed step's longest length in seconds: a cardio step may run four
/// hours, for long runs and rides; a mobility step two.
const int maxStepSeconds = 14400;
const int maxMobilitySeconds = 7200;

const int minMoves = 2;
const int maxMoves = 8;

/// One move of a timed step that is a sequence: a mobility or cardio menu
/// id and its length, 10 to 600 seconds.
class MoveSpec {
  const MoveSpec({required this.id, required this.seconds});

  final String id;
  final int seconds;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'seconds': seconds,
  };

  static MoveSpec? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final Object? id = m['id'];
    final int? seconds = intIn(m['seconds'], 10, 600);
    // Any id reads: one that is no menu id is refused as off the menu.
    if (id is! String || seconds == null) return null;
    return MoveSpec(id: id, seconds: seconds);
  }

  /// 2 to 8 moves; null for anything else.
  static List<MoveSpec>? listFromJson(Object? json) {
    if (json is! List || json.length < minMoves || json.length > maxMoves) {
      return null;
    }
    final List<MoveSpec> out = <MoveSpec>[];
    for (final Object? raw in json) {
      final MoveSpec? move = MoveSpec.fromJson(raw);
      if (move == null) return null;
      out.add(move);
    }
    return out;
  }
}

/// [moves] stretched or squeezed to add up to [seconds], each keeping its
/// share; empty when a move would leave 10 to 600 seconds, so the step
/// becomes one move.
List<MoveSpec> movesFor(List<MoveSpec> moves, int seconds) {
  final int was = moves.fold(0, (int sum, MoveSpec m) => sum + m.seconds);
  if (moves.isEmpty || was == seconds) return moves;
  final List<int> next = <int>[
    for (final MoveSpec m in moves) m.seconds * seconds ~/ was,
  ];
  // Whole seconds lose a few to rounding: the longest move takes them.
  int longest = 0;
  for (int i = 1; i < next.length; i++) {
    if (next[i] > next[longest]) longest = i;
  }
  next[longest] += seconds - next.fold(0, (int sum, int n) => sum + n);
  if (next.any((int n) => n < 10 || n > 600)) return const <MoveSpec>[];
  return <MoveSpec>[
    for (final (int i, MoveSpec m) in moves.indexed)
      MoveSpec(id: m.id, seconds: next[i]),
  ];
}

/// One step: a strength variant with sets and reps, or a timed variant.
class StepSpec {
  const StepSpec({
    required this.variant,
    this.name,
    this.sets,
    this.reps,
    this.restSec,
    this.seconds,
    this.zone,
    this.cue,
    this.kg,
    this.moves = const <MoveSpec>[],
    this.bounds,
    this.unread,
  });

  /// A menu id.
  final String variant;

  /// The menu's name at the time, filled in by the device when it keeps a
  /// snapshot, so a log still reads if the variant is ever withdrawn.
  final String? name;
  final int? sets;
  final String? reps;
  final int? restSec;
  final int? seconds;
  final Zone? zone;
  final String? cue;

  /// The load of one implement in kilograms (each dumbbell or kettlebell,
  /// a bar with its plates, a machine's stack), on a strength step whose
  /// menu item takes a load.
  final double? kg;

  /// A timed step as a sequence: the moves in turn, their seconds adding up
  /// to [seconds]. Empty for a step that is one move.
  final List<MoveSpec> moves;

  /// The ranges the step is held to during the session.
  final StepBounds? bounds;

  /// The refusal for a load, moves or bounds given that did not read
  /// (`load`, `moves`, `bounds`): [checkStep] returns it. Null on a step
  /// that read whole, and never written.
  final String? unread;

  /// This step with the values given; [moves] empty clears them, and
  /// everything not given stays.
  StepSpec copyWith({
    String? name,
    int? sets,
    String? reps,
    int? restSec,
    int? seconds,
    Zone? zone,
    double? kg,
    List<MoveSpec>? moves,
    StepBounds? bounds,
  }) => StepSpec(
    variant: variant,
    name: name ?? this.name,
    sets: sets ?? this.sets,
    reps: reps ?? this.reps,
    restSec: restSec ?? this.restSec,
    seconds: seconds ?? this.seconds,
    zone: zone ?? this.zone,
    cue: cue,
    kg: kg ?? this.kg,
    moves: moves ?? this.moves,
    bounds: bounds ?? this.bounds,
    unread: unread,
  );

  /// This step as another exercise, named [name]: its sets, reps, rest,
  /// time, effort and moves stay, and what belonged to the old exercise
  /// (its cue, its load and the load's range) goes.
  StepSpec swappedTo(String variant, String? name) => StepSpec(
    variant: variant,
    name: name,
    sets: sets,
    reps: reps,
    restSec: restSec,
    seconds: seconds,
    zone: zone,
    moves: moves,
    bounds: bounds?.withoutKg,
  );

  /// This step without its bounds, as a log keeps it.
  StepSpec get withoutBounds => bounds == null
      ? this
      : StepSpec(
          variant: variant,
          name: name,
          sets: sets,
          reps: reps,
          restSec: restSec,
          seconds: seconds,
          zone: zone,
          cue: cue,
          kg: kg,
          moves: moves,
        );

  Map<String, Object?> toJson() => <String, Object?>{
    'variant': variant,
    'name': ?name,
    'sets': ?sets,
    'reps': ?reps,
    'restSec': ?restSec,
    'seconds': ?seconds,
    'zone': ?zone?.toJson(),
    'cue': ?cue,
    if (kg case final double k) 'kg': (k * 100).round() / 100,
    if (moves.isNotEmpty)
      'moves': <Map<String, Object?>>[
        for (final MoveSpec m in moves) m.toJson(),
      ],
    'bounds': ?bounds?.toJson(),
  };

  /// Null when the variant id does not read or a dose given is out of
  /// bounds; [checkStep] then refuses a step missing a dose it needs. A
  /// load, moves or bounds that do not read leave the step with [unread]
  /// set, so the refusal names what was wrong.
  static StepSpec? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final Object? v = m['variant'];
    if (v is! String ||
        v.length > variantIdMax ||
        !variantIdPattern.hasMatch(v)) {
      return null;
    }
    final Object? reps = m['reps'];
    final double? kg = stepKgIn(m['kg']);
    final List<MoveSpec>? moves = MoveSpec.listFromJson(m['moves']);
    final StepBounds? bounds = StepBounds.fromJson(m['bounds']);
    final StepSpec step = StepSpec(
      variant: v,
      name: textIn(m['name'], 60),
      sets: intIn(m['sets'], 1, 6),
      reps: reps is String && repsInBounds(reps) ? reps : null,
      restSec: intIn(m['restSec'], 0, 600),
      seconds: intIn(m['seconds'], 10, maxStepSeconds),
      zone: Zone.fromJson(m['zone']),
      cue: textIn(m['cue'], 120),
      kg: kg,
      moves: moves ?? const <MoveSpec>[],
      bounds: bounds,
      unread: m['kg'] != null && kg == null
          ? 'load'
          : m['moves'] != null && moves == null
          ? 'moves'
          : m['bounds'] != null && bounds == null
          ? 'bounds'
          : null,
    );
    for (final (String k, Object? read) in <(String, Object?)>[
      ('name', step.name),
      ('sets', step.sets),
      ('reps', step.reps),
      ('restSec', step.restSec),
      ('seconds', step.seconds),
      ('zone', step.zone),
      ('cue', step.cue),
    ]) {
      if (m[k] != null && read == null) return null;
    }
    return step;
  }
}

class GroupSpec {
  const GroupSpec({required this.steps, this.rounds = 1});

  final List<StepSpec> steps;

  /// 1 to 12.
  final int rounds;

  Map<String, Object?> toJson() => <String, Object?>{
    'rounds': rounds,
    'steps': <Map<String, Object?>>[for (final StepSpec s in steps) s.toJson()],
  };

  static GroupSpec? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final int? rounds = intIn(m['rounds'] ?? 1, 1, 12);
    final Object? raw = m['steps'];
    if (rounds == null || raw is! List) return null;
    final List<StepSpec> steps = <StepSpec>[];
    for (final Object? s in raw) {
      final StepSpec? step = StepSpec.fromJson(s);
      if (step == null) return null;
      steps.add(step);
    }
    if (steps.isEmpty || steps.length > 8) return null;
    return GroupSpec(steps: steps, rounds: rounds);
  }
}

/// The kinds the coach authors; snacks stay the engine's.
const List<SessionKind> authoredKinds = <SessionKind>[
  SessionKind.walk,
  SessionKind.easy,
  SessionKind.intervals,
  SessionKind.strength,
];

class SessionSpec {
  const SessionSpec({
    required this.kind,
    required this.title,
    required this.groups,
    this.warmup = const <StepSpec>[],
    this.cooldown = const <StepSpec>[],
    this.why,
    this.hrStop,
    this.unread,
  });

  final SessionKind kind;

  /// 1 to 40 characters: "Strength A", "Long walk".
  final String title;
  final List<StepSpec> warmup;
  final List<GroupSpec> groups;
  final List<StepSpec> cooldown;

  /// Up to 300 characters, shown under the session.
  final String? why;

  /// The heart rate at which the session stops whatever the step: 60 to
  /// 115, whole percent of the person's maximum.
  final int? hrStop;

  /// `bounds` when an [hrStop] was given that did not read: [checkSession]
  /// returns it. Never written.
  final String? unread;

  /// This session with [change] made to each step, by its index in
  /// [steps], and each group's rounds as [rounds] gives them.
  SessionSpec withSteps(
    StepSpec Function(int index, StepSpec step) change, {
    int Function(int group, GroupSpec was, List<StepSpec> now)? rounds,
  }) {
    int index = 0;
    List<StepSpec> each(List<StepSpec> steps) => <StepSpec>[
      for (final StepSpec s in steps) change(index++, s),
    ];
    final List<StepSpec> nextWarmup = each(warmup);
    final List<GroupSpec> nextGroups = <GroupSpec>[
      for (final (int gi, GroupSpec g) in groups.indexed)
        () {
          final List<StepSpec> steps = each(g.steps);
          return GroupSpec(
            rounds: rounds == null ? g.rounds : rounds(gi, g, steps),
            steps: steps,
          );
        }(),
    ];
    return SessionSpec(
      kind: kind,
      title: title,
      warmup: nextWarmup,
      groups: nextGroups,
      cooldown: each(cooldown),
      why: why,
      hrStop: hrStop,
      unread: unread,
    );
  }

  /// This session without its steps' bounds, as a log keeps it: a log's
  /// content has a small budget, and the bounds are the plan's.
  SessionSpec get withoutBounds =>
      withSteps((int _, StepSpec s) => s.withoutBounds);

  /// Every step in order: warm-up, each group's steps once, cool-down. The
  /// index `adjust_dose` names.
  List<StepSpec> get steps => <StepSpec>[
    ...warmup,
    for (final GroupSpec g in groups) ...g.steps,
    ...cooldown,
  ];

  Map<String, Object?> toJson() => <String, Object?>{
    'kind': kind.name,
    'title': title,
    if (warmup.isNotEmpty)
      'warmup': <Map<String, Object?>>[
        for (final StepSpec s in warmup) s.toJson(),
      ],
    'groups': <Map<String, Object?>>[
      for (final GroupSpec g in groups) g.toJson(),
    ],
    if (cooldown.isNotEmpty)
      'cooldown': <Map<String, Object?>>[
        for (final StepSpec s in cooldown) s.toJson(),
      ],
    'why': ?why,
    'hrStop': ?hrStop,
  };

  /// Null unless kind, title, groups and every step read.
  static SessionSpec? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final SessionKind? kind = byName(authoredKinds, m['kind']);
    final String? title = textIn(m['title'], 40);
    if (kind == null || title == null) return null;
    List<StepSpec>? steps(Object? raw, int max) {
      if (raw == null) return const <StepSpec>[];
      if (raw is! List || raw.length > max) return null;
      final List<StepSpec> out = <StepSpec>[];
      for (final Object? s in raw) {
        final StepSpec? step = StepSpec.fromJson(s);
        if (step == null) return null;
        out.add(step);
      }
      return out;
    }

    final List<StepSpec>? warmup = steps(m['warmup'], 4);
    final List<StepSpec>? cooldown = steps(m['cooldown'], 4);
    final Object? rawGroups = m['groups'];
    if (warmup == null || cooldown == null || rawGroups is! List) return null;
    if (rawGroups.isEmpty || rawGroups.length > 8) return null;
    final List<GroupSpec> groups = <GroupSpec>[];
    for (final Object? g in rawGroups) {
      final GroupSpec? group = GroupSpec.fromJson(g);
      if (group == null) return null;
      groups.add(group);
    }
    final Object? why = m['why'];
    final int? hrStop = intIn(m['hrStop'], minHrStopPct, maxHrStopPct);
    return SessionSpec(
      kind: kind,
      title: title,
      warmup: warmup,
      groups: groups,
      cooldown: cooldown,
      why: why == null ? null : textIn(why, 300),
      hrStop: hrStop,
      unread: m['hrStop'] != null && hrStop == null ? 'bounds' : null,
    );
  }
}

/// Most steps a session may list (warm-up, groups' steps and cool-down).
const int maxSessionSteps = 20;
const int minSessionMinutes = 5;
const int maxSessionMinutes = 240;

/// Why [step] cannot be served from [menu], or null. [loads] are the loads
/// the kit can be set to, when the person set them up: a step's load must
/// then be one of its item's. In the order functions/coach_talk.js checks,
/// so both name the same fault of a step with several.
String? checkStep(StepSpec step, CoachMenu menu, {CoachLoads? loads}) {
  final MenuItem? item = menu[step.variant];
  if (item == null) return 'off_menu';
  final bool strength = item.variantClass == VariantClass.strength;
  switch (item.variantClass) {
    case VariantClass.strength:
      if (step.sets == null || step.reps == null) return 'dose';
      if (step.seconds != null) return 'dose';
      final Zone? z = step.zone;
      if (z != null && z.type != ZoneType.rir && z.type != ZoneType.rpe) {
        return 'zone';
      }
    case VariantClass.cardio:
      if (step.seconds == null || step.sets != null || step.reps != null) {
        return 'dose';
      }
      if (step.zone?.type == ZoneType.rir) return 'zone';
    case VariantClass.mobility:
      if (step.seconds == null || step.sets != null) return 'dose';
      final Zone? z = step.zone;
      if (z != null && z.type != ZoneType.rpe) return 'zone';
      if (step.seconds! > maxMobilitySeconds) return 'dose';
  }
  if (step.unread == 'load') return 'load';
  if (step.kg case final double kg) {
    final String? why = checkLoad(kg, item, loads);
    if (why != null) return why;
  }
  if (step.unread == 'moves') return 'moves';
  if (step.moves.isNotEmpty) {
    if (strength) return 'moves';
    for (final MoveSpec m in step.moves) {
      final MenuItem? move = menu[m.id];
      if (move == null) return 'off_menu';
      if (move.variantClass == VariantClass.strength) return 'moves';
    }
    final int sum = step.moves.fold(0, (int n, MoveSpec m) => n + m.seconds);
    if (sum != step.seconds) return 'moves';
  }
  if (step.unread == 'bounds') return 'bounds';
  if (step.bounds case final StepBounds b) {
    if (!boundsSuit(b, item)) return 'bounds';
  }
  return null;
}

/// `load` when a step of [item] cannot be set to [kg]: the item takes no
/// load, or [loads] holds its list and [kg] is not in it.
String? checkLoad(double kg, MenuItem item, CoachLoads? loads) {
  final LoadKind? kind = item.load;
  if (item.variantClass != VariantClass.strength || kind == null) {
    return 'load';
  }
  return loads == null || loads.allows(kind, kg) ? null : 'load';
}

/// Whether [bounds] can hold a step of [item]: a load's and a rep count's
/// ranges are for strength steps only.
bool boundsSuit(StepBounds bounds, MenuItem item) =>
    item.variantClass == VariantClass.strength ||
    (bounds.kg == null && bounds.reps == null);

/// The session's length as the plan shows it: timed steps as they are, each
/// strength set as 40 s of work (both sides when per side; a hold's longest
/// time) plus its rest, groups times their rounds, rounded to 5 minutes as
/// lib/train/programme.dart's strengthMinutes.
int estimateMinutes(SessionSpec spec, CoachMenu menu) {
  int stepSeconds(StepSpec s) {
    final int? t = s.seconds;
    if (t != null) return t;
    final RegExpMatch? m = repsPattern.firstMatch(s.reps ?? '');
    final bool hold = m?[3] != null;
    int work = hold ? int.parse(m![2] ?? m[1]!) : 40;
    if (menu[s.variant]?.perSide ?? false) work *= 2;
    return (s.sets ?? 1) * (work + (s.restSec ?? 60));
  }

  int seconds = 0;
  for (final StepSpec s in spec.warmup) {
    seconds += stepSeconds(s);
  }
  for (final GroupSpec g in spec.groups) {
    for (final StepSpec s in g.steps) {
      seconds += g.rounds * stepSeconds(s);
    }
  }
  for (final StepSpec s in spec.cooldown) {
    seconds += stepSeconds(s);
  }
  final int minutes = (seconds / 60).round();
  return ((minutes + 2) ~/ 5) * 5;
}

/// Why [spec] cannot be served from [menu], or null: a step off the menu or
/// without its doses, a strength step in a cardio session, too many steps,
/// a length outside 5 to 240 minutes, or a load [loads] does not hold.
String? checkSession(SessionSpec spec, CoachMenu menu, {CoachLoads? loads}) {
  final List<StepSpec> all = spec.steps;
  if (all.length > maxSessionSteps) return 'steps';
  for (final StepSpec s in all) {
    final String? why = checkStep(s, menu, loads: loads);
    if (why != null) return why;
  }
  final bool anyStrength = all.any(
    (StepSpec s) => menu[s.variant]!.variantClass == VariantClass.strength,
  );
  if (spec.kind == SessionKind.strength && !anyStrength) return 'kind';
  if (spec.kind != SessionKind.strength && anyStrength) return 'kind';
  if (spec.unread case final String why) return why;
  final int minutes = estimateMinutes(spec, menu);
  if (minutes < minSessionMinutes || minutes > maxSessionMinutes) {
    return 'minutes';
  }
  return null;
}

/// A scheduled session's handle: its day and an ordinal the device gave it
/// when it was placed, never reused that day. "2026-12-10/1".
class SessionRef {
  const SessionRef(this.day, this.ordinal);

  /// Local midnight.
  final DateTime day;
  final int ordinal;

  static final RegExp pattern = RegExp(r'^(\d{4}-\d{2}-\d{2})/(\d{1,2})$');

  static SessionRef? parse(Object? value) {
    if (value is! String) return null;
    final RegExpMatch? m = pattern.firstMatch(value);
    if (m == null) return null;
    final DateTime? day = parseDayKey(m[1]!);
    if (day == null) return null;
    return SessionRef(day, int.parse(m[2]!));
  }

  @override
  String toString() => '${dayKey(day)}/$ordinal';

  @override
  bool operator ==(Object other) =>
      other is SessionRef && other.day == day && other.ordinal == ordinal;

  @override
  int get hashCode => Object.hash(day, ordinal);
}

/// A session as it was served, kept with its log and with its ledger entry
/// so neither is ever rebuilt from the current plan or table.
class SessionSnapshot {
  const SessionSnapshot({
    required this.key,
    required this.spec,
    required this.minutes,
  });

  /// The served plan's key: the table's (`n-w03-int`, with `~easy` or
  /// `~rest` when readiness eased it) or the coach's (`c-20261210-1`).
  final String key;
  final SessionSpec spec;
  final int minutes;

  Map<String, Object?> toJson() => <String, Object?>{
    'key': key,
    'minutes': minutes,
    'spec': spec.toJson(),
  };

  /// This snapshot as a log keeps it: without the steps' bounds.
  SessionSnapshot get forLog =>
      SessionSnapshot(key: key, spec: spec.withoutBounds, minutes: minutes);

  static SessionSnapshot? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final String? key = textIn(m['key'], 60);
    final int? minutes = intIn(m['minutes'], 0, 600);
    final SessionSpec? spec = SessionSpec.fromJson(m['spec']);
    if (key == null || minutes == null || spec == null) return null;
    return SessionSnapshot(key: key, spec: spec, minutes: minutes);
  }
}
