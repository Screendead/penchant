// One thing in the person's kitchen (docs/fitness/coach-kitchen.md): what the
// coach saw in a photo or was told, kept as the sealed content of one
// `kitchenItems` document. This file is the only guard of what is inside.

import 'package:tracker/data/day_note.dart' show dayKey, parseDayKey;

/// Where in the kitchen it is.
enum KitchenPlace {
  fridge,
  freezer,
  cupboard;

  static KitchenPlace? read(Object? value) =>
      values.where((KitchenPlace p) => p.name == value).firstOrNull;
}

/// The unit a kitchen amount is in.
enum KitchenUnit {
  g,
  ml,
  item;

  static KitchenUnit? read(Object? value) =>
      values.where((KitchenUnit u) => u.name == value).firstOrNull;
}

/// Who made the item as it is now.
enum KitchenVia {
  coach,
  person;

  static KitchenVia read(Object? value) =>
      values.where((KitchenVia v) => v.name == value).firstOrNull ?? coach;
}

const int maxKitchenName = 60;
const double maxKitchenAmount = 100000;

/// The whole kitchen, every place.
const int maxKitchenItems = 300;

/// [name] trimmed with its spaces single, or null outside 1 to
/// [maxKitchenName] UTF-16 units or holding a control character.
String? kitchenName(Object? name) {
  if (name is! String) return null;
  final String v = name.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (v.isEmpty || v.length > maxKitchenName) return null;
  if (RegExp(r'[\u0000-\u001F\u007F]').hasMatch(v)) return null;
  return v;
}

/// The key two names are the same by: case and spacing ignored.
String sameName(String name) =>
    name.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

/// [amount] when a number above 0 to [max], else null.
double? kitchenAmount(Object? amount, {double max = maxKitchenAmount}) {
  if (amount is! num || !amount.isFinite) return null;
  final double v = amount.toDouble();
  return v > 0 && v <= max ? v : null;
}

/// A day as yyyy-MM-dd that is a real date, else null.
DateTime? kitchenDay(Object? day) => day is String ? parseDayKey(day) : null;

class KitchenItem {
  const KitchenItem({
    required this.name,
    required this.place,
    required this.at,
    this.amount,
    this.unit,
    this.opened = false,
    this.useBy,
    this.via = KitchenVia.coach,
  }) : assert((amount == null) == (unit == null));

  final String name;
  final KitchenPlace place;

  /// With [unit], or neither: "some".
  final double? amount;
  final KitchenUnit? unit;

  /// Seen opened.
  final bool opened;

  /// The date a photo showed, as a local midnight.
  final DateTime? useBy;

  /// When it was last set, the device clock.
  final DateTime at;
  final KitchenVia via;

  KitchenItem copyWith({
    String? name,
    KitchenPlace? place,
    (double, KitchenUnit)? Function()? measure,
    bool? opened,
    DateTime? Function()? useBy,
    DateTime? at,
    KitchenVia? via,
  }) {
    final (double, KitchenUnit)? m = measure == null
        ? (amount == null ? null : (amount!, unit!))
        : measure();
    return KitchenItem(
      name: name ?? this.name,
      place: place ?? this.place,
      amount: m?.$1,
      unit: m?.$2,
      opened: opened ?? this.opened,
      useBy: useBy == null ? this.useBy : useBy(),
      at: at ?? this.at,
      via: via ?? this.via,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'v': 1,
    'name': name,
    'place': place.name,
    'amount': ?amount,
    'unit': ?unit?.name,
    if (opened) 'opened': true,
    if (useBy case final DateTime d) 'useBy': dayKey(d),
    'at': at.millisecondsSinceEpoch,
    'via': via.name,
  };

  /// Null without a name, a place or a time; an amount without its unit, or
  /// out of bounds, reads as none.
  static KitchenItem? fromJson(Object? json) {
    if (json is! Map) return null;
    final String? name = kitchenName(json['name']);
    final KitchenPlace? place = KitchenPlace.read(json['place']);
    final Object? at = json['at'];
    if (name == null || place == null || at is! int) return null;
    final double? amount = kitchenAmount(json['amount']);
    final KitchenUnit? unit = KitchenUnit.read(json['unit']);
    final bool measured = amount != null && unit != null;
    return KitchenItem(
      name: name,
      place: place,
      amount: measured ? amount : null,
      unit: measured ? unit : null,
      opened: json['opened'] == true,
      useBy: kitchenDay(json['useBy']),
      at: DateTime.fromMillisecondsSinceEpoch(at),
      via: KitchenVia.read(json['via']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is KitchenItem &&
      other.name == name &&
      other.place == place &&
      other.amount == amount &&
      other.unit == unit &&
      other.opened == opened &&
      other.useBy == useBy &&
      other.at == at &&
      other.via == via;

  @override
  int get hashCode =>
      Object.hash(name, place, amount, unit, opened, useBy, at, via);
}

/// An item as stored: its document and what it holds.
class LoggedKitchenItem {
  const LoggedKitchenItem(
    this.entry, {
    required this.id,
    required this.createdAt,
    this.rev,
  });

  final KitchenItem entry;
  final String id;

  /// The document's plaintext time, when it was first recorded.
  final DateTime createdAt;

  /// A household item's `rev` as read; a change made from this copy carries
  /// it ([KitchenWrite.baseRev]), so it is refused if the other member's
  /// change landed first. Null for a personal item.
  final int? rev;

  String get name => entry.name;
  KitchenPlace get place => entry.place;

  @override
  bool operator ==(Object other) =>
      other is LoggedKitchenItem &&
      other.id == id &&
      other.entry == entry &&
      other.createdAt == createdAt &&
      other.rev == rev;

  @override
  int get hashCode => Object.hash(id, entry, createdAt, rev);
}

/// [all] by place (fridge, freezer, cupboard), then name ignoring case.
List<LoggedKitchenItem> byPlace(Iterable<LoggedKitchenItem> all) =>
    all.toList()..sort((LoggedKitchenItem a, LoggedKitchenItem b) {
      final int place = a.place.index.compareTo(b.place.index);
      if (place != 0) return place;
      final int name = sameName(a.name).compareTo(sameName(b.name));
      return name != 0 ? name : a.id.compareTo(b.id);
    });
