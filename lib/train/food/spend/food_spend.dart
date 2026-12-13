// A food shop's total (docs/architecture/data-model.md, "Food spend"): what
// was paid, in which currency, and optionally where and a note. The whole of
// it is the sealed content of one `foodSpend` document; this file is the only
// guard of what is inside.

import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;

/// How a shop's total was entered.
enum SpendVia {
  typed,

  /// Read from a photo of the receipt on the device, then confirmed.
  receipt;

  static SpendVia read(Object? value) =>
      values.where((SpendVia v) => v.name == value).firstOrNull ?? typed;
}

const double minShopTotal = 0.01;
const double maxShopTotal = 10000;
const int maxShopName = 60;
const int maxShopNote = 200;

final RegExp _currencyCode = RegExp(r'^[A-Z]{3}$');

/// [total] to two places, or null outside [minShopTotal] to [maxShopTotal].
double? boundedTotal(Object? total) {
  if (total is! num || !total.isFinite) return null;
  final double v = (total * 100).roundToDouble() / 100;
  return v >= minShopTotal && v <= maxShopTotal ? v : null;
}

String? _text(Object? value, int max) {
  if (value is! String) return null;
  final String t = value.trim();
  if (t.isEmpty) return null;
  return t.length <= max ? t : t.substring(0, max);
}

class FoodSpend {
  const FoodSpend({
    required this.at,
    required this.total,
    required this.currency,
    this.shop,
    this.note,
    this.via = SpendVia.typed,
  });

  /// When the shop was: the day the person picks, at the time it was logged.
  final DateTime at;
  final double total;

  /// An ISO 4217 code: "GBP".
  final String currency;
  final String? shop;
  final String? note;
  final SpendVia via;

  Map<String, Object?> toJson() => <String, Object?>{
    'v': 1,
    'at': at.millisecondsSinceEpoch,
    'total': total,
    'currency': currency,
    'shop': ?_text(shop, maxShopName),
    'note': ?_text(note, maxShopNote),
    'via': via.name,
  };

  /// Null when [json] has no time, no total in bounds or no currency code.
  static FoodSpend? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? at = json['at'];
    final double? total = boundedTotal(json['total']);
    final Object? currency = json['currency'];
    if (at is! int ||
        total == null ||
        currency is! String ||
        !_currencyCode.hasMatch(currency)) {
      return null;
    }
    return FoodSpend(
      at: DateTime.fromMillisecondsSinceEpoch(at),
      total: total,
      currency: currency,
      shop: _text(json['shop'], maxShopName),
      note: _text(json['note'], maxShopNote),
      via: SpendVia.read(json['via']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is FoodSpend &&
      other.at == at &&
      other.total == total &&
      other.currency == currency &&
      other.shop == shop &&
      other.note == note &&
      other.via == via;

  @override
  int get hashCode => Object.hash(at, total, currency, shop, note, via);
}

/// A shop as stored: its document and what it holds.
class LoggedFoodSpend {
  const LoggedFoodSpend(
    this.entry, {
    required this.id,
    required this.createdAt,
  });

  final FoodSpend entry;
  final String id;

  /// The document's plaintext time, fixed at its first write; [FoodSpend.at]
  /// is the shop's own, which an edit may move.
  final DateTime createdAt;

  DateTime get at => entry.at;

  @override
  bool operator ==(Object other) =>
      other is LoggedFoodSpend &&
      other.id == id &&
      other.entry == entry &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, entry, createdAt);
}

/// [all] newest first by their own time.
List<LoggedFoodSpend> spendNewestFirst(Iterable<LoggedFoodSpend> all) =>
    all.toList()..sort((LoggedFoodSpend a, LoggedFoodSpend b) {
      final int byTime = b.at.compareTo(a.at);
      return byTime != 0 ? byTime : b.id.compareTo(a.id);
    });

DateTime spendWeekOf(DateTime day) =>
    addDays(startOfDay(day), -(day.weekday - DateTime.monday));

/// One Monday-to-Sunday week's shops in one currency.
typedef SpendWeek = ({DateTime weekStart, double total, int shops});

/// The currency the totals are in: the latest shop's, else [fallback].
String spendCurrency(List<LoggedFoodSpend> newestFirst, String fallback) =>
    newestFirst.firstOrNull?.entry.currency ?? fallback;

/// [weeks] weeks oldest first, the last being [today]'s, each summing the
/// shops in [currency]; a shop in another currency counts in none.
List<SpendWeek> spendWeeks(
  Iterable<LoggedFoodSpend> all, {
  required DateTime today,
  required String currency,
  int weeks = 5,
}) {
  final DateTime first = addDays(spendWeekOf(today), -7 * (weeks - 1));
  final List<int> pence = List<int>.filled(weeks, 0);
  final List<int> shops = List<int>.filled(weeks, 0);
  for (final LoggedFoodSpend s in all) {
    if (s.entry.currency != currency) continue;
    final int i = daysBetween(first, spendWeekOf(s.at)) ~/ 7;
    if (i < 0 || i >= weeks || s.at.isBefore(first)) continue;
    pence[i] += (s.entry.total * 100).round();
    shops[i] += 1;
  }
  return <SpendWeek>[
    for (int i = 0; i < weeks; i++)
      (
        weekStart: addDays(first, 7 * i),
        total: pence[i] / 100,
        shops: shops[i],
      ),
  ];
}

/// How many shops in the weeks [spendWeeks] covers are in another currency
/// than [currency], and so left out of its totals.
int otherCurrencyShops(
  Iterable<LoggedFoodSpend> all, {
  required DateTime today,
  required String currency,
  int weeks = 5,
}) {
  final DateTime first = addDays(spendWeekOf(today), -7 * (weeks - 1));
  return all
      .where(
        (LoggedFoodSpend s) =>
            s.entry.currency != currency && !s.at.isBefore(first),
      )
      .length;
}

/// What the coach is told of the spend: the four weeks before [today]'s and
/// this week so far, in the latest shop's currency, numbers only. Null with
/// no shop in those weeks.
Map<String, Object?>? coachSpendJson(
  List<LoggedFoodSpend> newestFirst, {
  required DateTime today,
  required String fallbackCurrency,
  double? budget,
}) {
  final String currency = spendCurrency(newestFirst, fallbackCurrency);
  final List<SpendWeek> weeks = spendWeeks(
    newestFirst,
    today: today,
    currency: currency,
  );
  if (weeks.every((SpendWeek w) => w.shops == 0)) return null;
  return <String, Object?>{
    'currency': currency,
    'weeks': <Map<String, Object?>>[
      for (final SpendWeek w in weeks.take(weeks.length - 1))
        <String, Object?>{'weekStart': dayKey(w.weekStart), 'total': w.total},
    ],
    'thisWeek': weeks.last.total,
    'budget': ?budget,
  };
}
