// A household member's shared summary (docs/design/household.md, "Data" and
// "Each person's switches"): written by the member's own phone, sealed with
// the household key at `households/{hid}/summaries/{uid}`, and read by the
// other member's phone for its coach. Each part is present only while its
// switch is on and the person has agreed to the switches' words; what the
// member took from the shared kitchen in the last 48 hours always goes, as
// the kitchen is the household's. A summary read from the other phone is
// parsed into these bounded types and never forwarded as it came.

import 'dart:convert';
import 'dart:typed_data';

import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/household/household_cook.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/plan_check.dart';
import 'package:tracker/train/model.dart';

/// How long a take from the kitchen stays in the summary.
const Duration recentUsesFor = Duration(hours: 48);

/// The most takes a summary keeps, newest first: the summary's envelope is
/// at most 4096 bytes (firestore.rules' validSealed).
const int maxSummaryUses = 16;

/// The largest summary plaintext the file envelope takes, less its length
/// prefix.
const int maxSummaryBytes = 4096 - 4;

final RegExp _control = RegExp(r'[\u0000-\u001F\u007F\u0080-\u009F]');

String? _text(Object? v, int max) {
  if (v is! String) return null;
  final String t = v.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (t.isEmpty || _control.hasMatch(t)) return null;
  return t.length <= max ? t : t.substring(0, max).trim();
}

int? _int(Object? v, int min, int max) =>
    v is int && v >= min && v <= max ? v : null;

class SummaryDiet {
  const SummaryDiet({
    this.way,
    this.pattern,
    this.meals,
    this.avoid,
    this.dairyFree = false,
  });

  final String? way;
  final String? pattern;
  final int? meals;

  /// Their own words for what they won't or can't eat or are allergic to.
  final String? avoid;

  /// They cut out dairy for their baby (intakeDairyFree): every meal they
  /// eat is planned milk-free.
  final bool dairyFree;

  Map<String, Object?> toJson() => <String, Object?>{
    'way': ?way,
    'pattern': ?pattern,
    'meals': ?meals,
    'avoid': ?avoid,
    if (dairyFree) 'dairyFree': true,
  };

  static SummaryDiet? fromJson(Object? json) {
    if (json is! Map) return null;
    return SummaryDiet(
      way: _text(json['way'], 40),
      pattern: _text(json['pattern'], 80),
      meals: _int(json['meals'], 1, 8),
      avoid: _text(json['avoid'], 300),
      dairyFree: json['dairyFree'] == true,
    );
  }
}

class SummaryTargets {
  const SummaryTargets(this.targets, {this.kcal});

  final MealTargets targets;

  /// The daily energy target of the last plan their coach set for them.
  final int? kcal;

  Map<String, Object?> toJson() => <String, Object?>{
    ...targets.toJson(),
    'kcal': ?kcal,
  };

  static SummaryTargets? fromJson(Object? json) {
    final MealTargets? t = MealTargets.fromJson(json);
    if (t == null || json is! Map) return null;
    return SummaryTargets(t, kcal: _int(json['kcal'], 1200, 6000));
  }
}

class SummaryCooking {
  const SummaryCooking({
    this.share,
    this.skill,
    this.weekday,
    this.weekend,
    this.kit = const <String>[],
    this.leftovers,
  });

  /// diet.cook: how much of their food they cook, 1 to 5.
  final int? share;
  final String? skill;
  final String? weekday;
  final String? weekend;
  final List<String> kit;
  final String? leftovers;

  Map<String, Object?> toJson() => <String, Object?>{
    'share': ?share,
    'skill': ?skill,
    'weekday': ?weekday,
    'weekend': ?weekend,
    if (kit.isNotEmpty) 'kit': kit,
    'leftovers': ?leftovers,
  };

  static SummaryCooking? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? kit = json['kit'];
    return SummaryCooking(
      share: _int(json['share'], 1, 5),
      skill: _text(json['skill'], 80),
      weekday: _text(json['weekday'], 40),
      weekend: _text(json['weekend'], 40),
      kit: <String>[
        if (kit is List)
          for (final Object? k in kit.take(8)) ?_text(k, 40),
      ],
      leftovers: _text(json['leftovers'], 80),
    );
  }
}

class HouseholdSummary {
  const HouseholdSummary({
    required this.at,
    this.name,
    this.diet,
    this.targets,
    this.cooking,
    this.uses = const <KitchenTaken>[],
    this.words = 0,
  });

  /// The day it last changed, a local midnight.
  final DateTime at;
  final String? name;
  final SummaryDiet? diet;
  final SummaryTargets? targets;
  final SummaryCooking? cooking;

  /// What they took from the shared kitchen, newest first.
  final List<KitchenTaken> uses;

  /// The switches' words they agreed to.
  final int words;

  Map<String, Object?> toJson() => <String, Object?>{
    'v': 1,
    'name': ?name,
    if (diet case final SummaryDiet d) 'diet': d.toJson(),
    if (targets case final SummaryTargets t) 'targets': t.toJson(),
    if (cooking case final SummaryCooking c) 'cooking': c.toJson(),
    if (uses.isNotEmpty)
      'uses': <Object?>[for (final KitchenTaken u in uses) _useJson(u)],
    'words': words,
    'at': dayKey(at),
  };

  /// What the other member's coach is sent: the parts, never the uses (the
  /// request's recentUses carries those) or anything else.
  Map<String, Object?> toRequestJson() => <String, Object?>{
    'name': ?name,
    if (diet case final SummaryDiet d) 'diet': d.toJson(),
    if (targets case final SummaryTargets t) 'targets': t.toJson(),
    if (cooking case final SummaryCooking c) 'cooking': c.toJson(),
    'at': dayKey(at),
  };

  /// Whether [o] says the same, whenever it was written.
  bool sameAs(HouseholdSummary o) {
    Map<String, Object?> body(HouseholdSummary s) => s.toJson()..remove('at');
    return jsonEncode(body(this)) == jsonEncode(body(o));
  }

  HouseholdSummary withUses(List<KitchenTaken> uses, DateTime now) =>
      HouseholdSummary(
        at: startOfDay(now),
        name: name,
        diet: diet,
        targets: targets,
        cooking: cooking,
        uses: uses,
        words: words,
      );

  /// The summary [json] holds, every part bounded, or null.
  static HouseholdSummary? fromJson(Object? json) {
    if (json is! Map) return null;
    final DateTime? at = kitchenDay(json['at']);
    if (at == null) return null;
    final Object? uses = json['uses'];
    return HouseholdSummary(
      at: at,
      name: _text(json['name'], 40),
      diet: SummaryDiet.fromJson(json['diet']),
      targets: SummaryTargets.fromJson(json['targets']),
      cooking: SummaryCooking.fromJson(json['cooking']),
      uses: <KitchenTaken>[
        if (uses is List)
          for (final Object? u in uses.take(maxSummaryUses)) ?_use(u),
      ],
      words: _int(json['words'], 0, 100) ?? 0,
    );
  }
}

Map<String, Object?> _useJson(KitchenTaken u) => <String, Object?>{
  'item': u.item,
  'name': u.name,
  'amount': ?u.amount,
  'unit': ?u.unit?.name,
  'dish': ?u.dish,
  'at': u.at.millisecondsSinceEpoch,
};

KitchenTaken? _use(Object? json) {
  if (json is! Map) return null;
  final Object? item = json['item'];
  final String? name = kitchenName(json['name']);
  final Object? at = json['at'];
  if (item is! String || item.isEmpty || item.length > 128) return null;
  if (name == null || at is! int) return null;
  final double? amount = kitchenAmount(json['amount']);
  final KitchenUnit? unit = KitchenUnit.values
      .where((KitchenUnit u) => u.name == json['unit'])
      .firstOrNull;
  if (amount != null && unit == null) return null;
  return KitchenTaken(
    item: item,
    name: name,
    amount: amount,
    unit: amount == null ? null : unit,
    dish: _text(json['dish'], 60),
    at: DateTime.fromMillisecondsSinceEpoch(at),
  );
}

/// [uses] then [had], newest first, those within [recentUsesFor] of [now]
/// and at most [maxSummaryUses].
List<KitchenTaken> recentUses(
  Iterable<KitchenTaken> uses,
  Iterable<KitchenTaken> had,
  DateTime now,
) {
  final DateTime since = now.subtract(recentUsesFor);
  return (<KitchenTaken>[...uses, ...had]
        ..sort((KitchenTaken a, KitchenTaken b) => b.at.compareTo(a.at)))
      .where((KitchenTaken u) => u.at.isAfter(since))
      .take(maxSummaryUses)
      .toList();
}

String? _answer(IntakeState intake, String id, int max) {
  final IntakeAnswer? a = intake.answers[id];
  if (a == null || a.skipped) return null;
  final List<String>? choices = a.choices;
  return _text(
    a.text ?? (choices == null || choices.isEmpty ? null : choices.join(', ')),
    max,
  );
}

/// What [profile]'s switches let the other member's coach see, from the
/// intake's diet answers and [targets], the meal guide's figures with [kcal]
/// (the last plan's), as of [now], keeping [uses].
HouseholdSummary summaryOf({
  required TrainingProfile profile,
  required IntakeState intake,
  required MealTargets targets,
  required DateTime now,
  int? kcal,
  List<KitchenTaken> uses = const <KitchenTaken>[],
}) {
  final num? meals = intakeNumber(intake, 'diet.meals');
  final num? share = intakeNumber(intake, 'diet.cook');
  return HouseholdSummary(
    at: startOfDay(now),
    name: _text(profile.householdName, 40),
    diet: profile.sharesWithHousehold(HouseholdShare.diet)
        ? SummaryDiet(
            way: _answer(intake, 'diet.way', 40),
            pattern: _answer(intake, 'diet.pattern', 80),
            meals: meals != null && meals >= 1 && meals <= 8
                ? meals.round()
                : null,
            avoid: _answer(intake, 'diet.avoid', 300),
            dairyFree: intakeDairyFree(intake),
          )
        : null,
    targets: profile.sharesWithHousehold(HouseholdShare.targets)
        ? SummaryTargets(targets, kcal: kcal)
        : null,
    cooking: profile.sharesWithHousehold(HouseholdShare.cooking)
        ? SummaryCooking(
            share: share != null && share >= 1 && share <= 5
                ? share.round()
                : null,
            skill: _answer(intake, 'diet.skill', 80),
            weekday: _answer(intake, 'diet.weekday', 40),
            weekend: _answer(intake, 'diet.weekend', 40),
            kit: intakeChoices(
              intake,
              'diet.kit',
            ).map((String k) => _text(k, 40)).nonNulls.take(8).toList(),
            leftovers: _answer(intake, 'diet.leftovers', 80),
          )
        : null,
    uses: uses,
    words: profile.householdShareSeen,
  );
}

/// [summary] as the envelope stored for [uid], dropping the oldest uses
/// until it fits.
Future<Uint8List> sealSummary(
  HouseholdOpen household,
  String uid,
  HouseholdSummary summary,
) {
  HouseholdSummary s = summary;
  List<int> bytes = utf8.encode(jsonEncode(s.toJson()));
  while (bytes.length > maxSummaryBytes && s.uses.isNotEmpty) {
    s = s.withUses(s.uses.sublist(0, s.uses.length - 1), s.at);
    bytes = utf8.encode(jsonEncode(s.toJson()));
  }
  return household.sealer.sealFile(
    bytes,
    context: householdSummaryContext(household.hid, uid),
  );
}

/// The summary in [r], [uid]'s, or null when it will not open or read.
Future<HouseholdSummary?> openSummary(
  HouseholdOpen household,
  String uid,
  SealedRecord r,
) async {
  try {
    final Uint8List bytes = await household.sealer.openFile(
      r.sealed,
      context: householdSummaryContext(household.hid, uid),
    );
    return HouseholdSummary.fromJson(jsonDecode(utf8.decode(bytes)));
  } catch (e, stack) {
    // The member's uid stays out: it is the other person's.
    diag.event(DiagCode.sealedOpenFailed, <String, Object>{
      'collection': DiagReason('household.summaries'),
      'error': DiagReason(e.runtimeType.toString()),
    });
    reportError(e, stack, context: 'while opening a household summary');
    return null;
  }
}
