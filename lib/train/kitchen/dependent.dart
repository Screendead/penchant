// A child the household cooks for (docs/fitness/coach-kitchen.md,
// "Children"): what the parent recorded, kept as the sealed content of one
// `dependents` document, or in a household one at
// `households/{hid}/dependents/{id}` under the household key. This file is
// the only guard of what is inside. The app plans from it; the child's
// clinician decides what goes in it.

import 'package:tracker/data/day_note.dart' show dayKey, parseDayKey;
import 'package:tracker/train/kitchen/child_food.dart';

/// How the allergy shows, as the parent was told.
enum AllergyKind {
  ige,
  nonIge,
  unknown;

  String get wire => switch (this) {
    ige => 'ige',
    nonIge => 'non_ige',
    unknown => 'unknown',
  };

  static AllergyKind? read(Object? v) =>
      values.where((AllergyKind k) => k.wire == v).firstOrNull;
}

/// "May contain" labels, as their clinician said.
enum MayContain {
  avoid,
  allow,
  ask;

  static MayContain? read(Object? v) =>
      values.where((MayContain m) => m.name == v).firstOrNull;
}

/// Who set the milk-ladder step the parent reports.
enum LadderBy {
  dietitian,
  doctor,
  parent;

  static LadderBy? read(Object? v) =>
      values.where((LadderBy b) => b.name == v).firstOrNull;
}

/// The child's main milk.
enum MilkKind {
  breast,
  formula,
  plant,
  cows,
  none;

  static MilkKind? read(Object? v) =>
      values.where((MilkKind k) => k.name == v).firstOrNull;
}

/// A plant drink. Rice drink is none of them: never a main milk under 5
/// (NHS), and the app offers it to nobody.
enum PlantDrink {
  oat,
  soya,
  pea,
  coconut,
  almond,
  hemp,
  other;

  static PlantDrink? read(Object? v) =>
      values.where((PlantDrink p) => p.name == v).firstOrNull;
}

/// What the child eats now.
enum FoodTexture {
  smooth,
  mashed,
  soft,
  family;

  static FoodTexture? read(Object? v) =>
      values.where((FoodTexture t) => t.name == v).firstOrNull;
}

abstract final class DependentBounds {
  static const int name = 40;
  static const int allergies = 12;
  static const int allergyName = 40;
  static const int aliases = 20;
  static const int supplements = 6;
  static const int supplement = 40;
  static const int formula = 40;
  static const int maxMl = 1500;
  static const int dislikes = 200;
  static const int notes = 300;
  static const int checked = 30;
  static const int checkedName = 60;
  static const int maxLadderStep = 6;

  /// The coach plans for at most this many children (`c1` to `c4`).
  static const int children = 4;

  /// Snacks a day a parent may set.
  static const int maxSnacks = maxChildSnacks;

  /// From this age a child's snacks default to [defaultSnacks] (NHS: from
  /// 12 months, 3 meals and maybe 2 healthy snacks); younger, none.
  static const int snackAgeMonths = 12;
  static const int defaultSnacks = 2;

  /// 17 years 11 months: the request's bound.
  static const int maxAgeMonths = 215;
}

final RegExp _control = RegExp(r'[\u0000-\u001F\u007F\u0080-\u009F]');

String? _text(Object? v, int max) {
  if (v is! String) return null;
  final String t = v.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (t.isEmpty || t.length > max || _control.hasMatch(t)) return null;
  return t;
}

class ChildAllergyEntry {
  const ChildAllergyEntry({
    required this.name,
    this.kind = AllergyKind.unknown,
    this.aliases = const <String>[],
  });

  /// "milk" for cow's milk protein; else the parent's word.
  final String name;
  final AllergyKind kind;
  final List<String> aliases;

  bool get milk => canonicalAllergen(name) == 'milk';

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'kind': kind.wire,
    if (aliases.isNotEmpty) 'aliases': aliases,
  };

  static ChildAllergyEntry? fromJson(Object? json) {
    if (json is! Map) return null;
    final String? name = _text(json['name'], DependentBounds.allergyName);
    final AllergyKind? kind = AllergyKind.read(json['kind']);
    final Object? raw = json['aliases'];
    if (name == null || kind == null) return null;
    final List<String> aliases = <String>[];
    if (raw != null) {
      if (raw is! List || raw.length > DependentBounds.aliases) return null;
      for (final Object? a in raw) {
        final String? t = _text(a, DependentBounds.allergyName);
        if (t == null) return null;
        aliases.add(t);
      }
    }
    return ChildAllergyEntry(name: name, kind: kind, aliases: aliases);
  }
}

class LadderStep {
  const LadderStep({required this.step, this.at, this.by});

  final int step;
  final DateTime? at;
  final LadderBy? by;

  Map<String, Object?> toJson() => <String, Object?>{
    'step': step,
    if (at case final DateTime d) 'at': dayKey(d),
    'by': ?by?.name,
  };

  static LadderStep? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? step = json['step'];
    if (step is! int || step < 0 || step > DependentBounds.maxLadderStep) {
      return null;
    }
    final DateTime? at = json['at'] is String
        ? parseDayKey(json['at']! as String)
        : null;
    if (json['at'] != null && at == null) return null;
    final LadderBy? by = LadderBy.read(json['by']);
    if (json['by'] != null && by == null) return null;
    return LadderStep(step: step, at: at, by: by);
  }
}

class MainMilk {
  const MainMilk({required this.kind, this.formula, this.ml, this.plant});

  final MilkKind kind;

  /// The formula's name, as the parent gives it.
  final String? formula;

  /// About how much a day.
  final int? ml;
  final PlantDrink? plant;

  Map<String, Object?> toJson() => <String, Object?>{
    'kind': kind.name,
    'formula': ?formula,
    'ml': ?ml,
    'plant': ?plant?.name,
  };

  static MainMilk? fromJson(Object? json) {
    if (json is! Map) return null;
    final MilkKind? kind = MilkKind.read(json['kind']);
    if (kind == null) return null;
    final String? formula = _text(json['formula'], DependentBounds.formula);
    if (json['formula'] != null && formula == null) return null;
    final Object? ml = json['ml'];
    if (ml != null && (ml is! int || ml < 0 || ml > DependentBounds.maxMl)) {
      return null;
    }
    final PlantDrink? plant = PlantDrink.read(json['plant']);
    if (json['plant'] != null && plant == null) return null;
    return MainMilk(kind: kind, formula: formula, ml: ml as int?, plant: plant);
  }
}

class Dependent {
  const Dependent({
    required this.name,
    required this.born,
    required this.at,
    this.allergies = const <ChildAllergyEntry>[],
    this.mayContain,
    this.soya,
    this.bakedMilk,
    this.ladder,
    this.mainMilk,
    this.supplements = const <String>[],
    this.texture,
    this.dislikes,
    this.notes,
    this.checked = const <String>[],
    this.eats = true,
    this.nameToCoach = false,
    this.snacks,
  });

  /// Their name or a label ("Our youngest"); sent to the coach only with
  /// [nameToCoach].
  final String name;

  /// The day they were born; the coach is sent their age in months.
  final DateTime born;
  final List<ChildAllergyEntry> allergies;
  final MayContain? mayContain;

  /// Whether their clinician allows soya; null when not said.
  final bool? soya;

  /// Whether their clinician allows baked milk; kept out of the plan either
  /// way.
  final bool? bakedMilk;

  /// The milk-ladder step the parent reports. The coach never sets it.
  final LadderStep? ladder;
  final MainMilk? mainMilk;
  final List<String> supplements;
  final FoodTexture? texture;
  final String? dislikes;

  /// What their clinician said, in the parent's words.
  final String? notes;

  /// Products whose labels the parent checked.
  final List<String> checked;

  /// Whether the plan feeds them.
  final bool eats;

  /// Snacks a day the parent set, 0 to 2; null follows [snacksADay]'s
  /// default by age.
  final int? snacks;
  final bool nameToCoach;

  /// When it was last saved, the device clock.
  final DateTime at;

  bool get allergicToMilk => allergies.any((ChildAllergyEntry a) => a.milk);

  /// The snacks a day the plan gives them as of [now]: the parent's number,
  /// else 2 from 12 months and none before.
  int snacksADay(DateTime now) =>
      snacks ??
      (ageMonths(now) >= DependentBounds.snackAgeMonths
          ? DependentBounds.defaultSnacks
          : 0);

  /// Whole months from [born] to [now], 0 to the request's bound.
  int ageMonths(DateTime now) {
    int months = (now.year - born.year) * 12 + now.month - born.month;
    if (now.day < born.day) months -= 1;
    return months.clamp(0, DependentBounds.maxAgeMonths);
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'v': 1,
    'name': name,
    'born': dayKey(born),
    if (allergies.isNotEmpty)
      'allergies': <Object?>[
        for (final ChildAllergyEntry a in allergies) a.toJson(),
      ],
    'mayContain': ?mayContain?.name,
    'soya': ?soya,
    'bakedMilk': ?bakedMilk,
    'ladder': ?ladder?.toJson(),
    'mainMilk': ?mainMilk?.toJson(),
    if (supplements.isNotEmpty) 'supplements': supplements,
    'texture': ?texture?.name,
    'dislikes': ?dislikes,
    'notes': ?notes,
    if (checked.isNotEmpty) 'checked': checked,
    'eats': eats,
    'snacks': ?snacks,
    'nameToCoach': nameToCoach,
    'at': at.millisecondsSinceEpoch,
  };

  /// As the coach's request carries them, by [ref], as of [now]: age in
  /// months, never the date of birth; the name only when the parent chose.
  Map<String, Object?> toRequestJson(String ref, DateTime now) =>
      <String, Object?>{
        'ref': ref,
        if (nameToCoach) 'name': name,
        'ageMonths': ageMonths(now),
        'eats': eats,
        if (allergies.isNotEmpty)
          'allergies': <Object?>[
            for (final ChildAllergyEntry a in allergies) a.toJson(),
          ],
        'mayContain': ?mayContain?.name,
        'soya': ?soya,
        'bakedMilk': ?bakedMilk,
        'ladder': ?ladder?.toJson(),
        'mainMilk': ?mainMilk?.toJson(),
        if (supplements.isNotEmpty) 'supplements': supplements,
        'texture': ?texture?.name,
        'dislikes': ?dislikes,
        'notes': ?notes,
        if (checked.isNotEmpty) 'checked': checked,
        'snacks': snacksADay(now),
      };

  /// What the plan checks need of them, by [ref], as of [now].
  ChildCheck check(String ref, DateTime now) => ChildCheck(
    ref: ref,
    ageMonths: ageMonths(now),
    eats: eats,
    allergies: <ChildAllergy>[
      for (final ChildAllergyEntry a in allergies)
        (name: a.name, aliases: a.aliases),
    ],
    soya: soya,
    checked: checked,
    snacks: snacksADay(now),
  );

  /// The child as stored, or null when any field is out of bounds.
  static Dependent? fromJson(Object? json) {
    if (json is! Map || json['v'] != 1) return null;
    final String? name = _text(json['name'], DependentBounds.name);
    final DateTime? born = json['born'] is String
        ? parseDayKey(json['born']! as String)
        : null;
    final Object? at = json['at'];
    if (name == null || born == null || at is! int) return null;
    List<String>? texts(Object? raw, int count, int max) {
      if (raw == null) return const <String>[];
      if (raw is! List || raw.length > count) return null;
      final List<String> out = <String>[];
      for (final Object? x in raw) {
        final String? t = _text(x, max);
        if (t == null) return null;
        out.add(t);
      }
      return out;
    }

    final List<ChildAllergyEntry> allergies = <ChildAllergyEntry>[];
    final Object? rawAllergies = json['allergies'];
    if (rawAllergies != null) {
      if (rawAllergies is! List ||
          rawAllergies.length > DependentBounds.allergies) {
        return null;
      }
      for (final Object? raw in rawAllergies) {
        final ChildAllergyEntry? a = ChildAllergyEntry.fromJson(raw);
        if (a == null) return null;
        allergies.add(a);
      }
    }
    final List<String>? supplements = texts(
      json['supplements'],
      DependentBounds.supplements,
      DependentBounds.supplement,
    );
    final List<String>? checked = texts(
      json['checked'],
      DependentBounds.checked,
      DependentBounds.checkedName,
    );
    final MayContain? mayContain = MayContain.read(json['mayContain']);
    final LadderStep? ladder = LadderStep.fromJson(json['ladder']);
    final MainMilk? milk = MainMilk.fromJson(json['mainMilk']);
    final FoodTexture? texture = FoodTexture.read(json['texture']);
    final String? dislikes = _text(json['dislikes'], DependentBounds.dislikes);
    final String? notes = _text(json['notes'], DependentBounds.notes);
    bool bad(String key, Object? read) => json[key] != null && read == null;
    if (supplements == null ||
        checked == null ||
        bad('mayContain', mayContain) ||
        bad('ladder', ladder) ||
        bad('mainMilk', milk) ||
        bad('texture', texture) ||
        bad('dislikes', dislikes) ||
        bad('notes', notes) ||
        (json['soya'] != null && json['soya'] is! bool) ||
        (json['bakedMilk'] != null && json['bakedMilk'] is! bool) ||
        json['eats'] is! bool ||
        (json['snacks'] != null &&
            (json['snacks'] is! int ||
                (json['snacks']! as int) < 0 ||
                (json['snacks']! as int) > DependentBounds.maxSnacks)) ||
        json['nameToCoach'] is! bool) {
      return null;
    }
    return Dependent(
      name: name,
      born: born,
      at: DateTime.fromMillisecondsSinceEpoch(at),
      allergies: allergies,
      mayContain: mayContain,
      soya: json['soya'] as bool?,
      bakedMilk: json['bakedMilk'] as bool?,
      ladder: ladder,
      mainMilk: milk,
      supplements: supplements,
      texture: texture,
      dislikes: dislikes,
      notes: notes,
      checked: checked,
      eats: json['eats']! as bool,
      snacks: json['snacks'] as int?,
      nameToCoach: json['nameToCoach']! as bool,
    );
  }
}

/// A child as stored: the document and what it holds.
class LoggedDependent {
  const LoggedDependent(
    this.entry, {
    required this.id,
    required this.createdAt,
    this.rev,
  });

  final Dependent entry;
  final String id;
  final DateTime createdAt;

  /// A household document's `rev` as read.
  final int? rev;
}

/// Oldest first: the order the request's handles `c1` to `c4` follow.
List<LoggedDependent> oldestFirst(Iterable<LoggedDependent> all) =>
    all.toList()..sort((LoggedDependent a, LoggedDependent b) {
      final int t = a.createdAt.compareTo(b.createdAt);
      return t != 0 ? t : a.id.compareTo(b.id);
    });
