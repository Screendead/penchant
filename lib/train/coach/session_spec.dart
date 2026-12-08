// A session as the coach authors it and as a log keeps it: variant ids from
// the menu and their doses, never how-to text (the device looks that up by
// id). docs/fitness/coach-contract.md, "Sessions", says the bounds.

import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/read.dart';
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

  Map<String, Object?> toJson() => <String, Object?>{
    'variant': variant,
    'name': ?name,
    'sets': ?sets,
    'reps': ?reps,
    'restSec': ?restSec,
    'seconds': ?seconds,
    'zone': ?zone?.toJson(),
    'cue': ?cue,
  };

  /// Null when the variant id does not read or a dose given is out of
  /// bounds; [checkStep] then refuses a step missing a dose it needs.
  static StepSpec? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final Object? v = m['variant'];
    if (v is! String ||
        v.length > variantIdMax ||
        !variantIdPattern.hasMatch(v)) {
      return null;
    }
    final Object? reps = m['reps'];
    final StepSpec step = StepSpec(
      variant: v,
      name: textIn(m['name'], 60),
      sets: intIn(m['sets'], 1, 6),
      reps: reps is String && repsInBounds(reps) ? reps : null,
      restSec: intIn(m['restSec'], 0, 600),
      seconds: intIn(m['seconds'], 10, 7200),
      zone: Zone.fromJson(m['zone']),
      cue: textIn(m['cue'], 120),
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
  });

  final SessionKind kind;

  /// 1 to 40 characters: "Strength A", "Long walk".
  final String title;
  final List<StepSpec> warmup;
  final List<GroupSpec> groups;
  final List<StepSpec> cooldown;

  /// Up to 300 characters, shown under the session.
  final String? why;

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
    return SessionSpec(
      kind: kind,
      title: title,
      warmup: warmup,
      groups: groups,
      cooldown: cooldown,
      why: why == null ? null : textIn(why, 300),
    );
  }
}

/// Most steps a session may list (warm-up, groups' steps and cool-down).
const int maxSessionSteps = 20;
const int minSessionMinutes = 5;
const int maxSessionMinutes = 150;

/// Why [step] cannot be served from [menu], or null.
String? checkStep(StepSpec step, CoachMenu menu) {
  final MenuItem? item = menu[step.variant];
  if (item == null) return 'off_menu';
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
  }
  return null;
}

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
/// or a length outside 5 to 150 minutes.
String? checkSession(SessionSpec spec, CoachMenu menu) {
  final List<StepSpec> all = spec.steps;
  if (all.length > maxSessionSteps) return 'steps';
  for (final StepSpec s in all) {
    final String? why = checkStep(s, menu);
    if (why != null) return why;
  }
  final bool anyStrength = all.any(
    (StepSpec s) => menu[s.variant]!.variantClass == VariantClass.strength,
  );
  if (spec.kind == SessionKind.strength && !anyStrength) return 'kind';
  if (spec.kind != SessionKind.strength && anyStrength) return 'kind';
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

  static SessionSnapshot? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final String? key = textIn(m['key'], 60);
    final int? minutes = intIn(m['minutes'], 0, 600);
    final SessionSpec? spec = SessionSpec.fromJson(m['spec']);
    if (key == null || minutes == null || spec == null) return null;
    return SessionSnapshot(key: key, spec: spec, minutes: minutes);
  }
}
