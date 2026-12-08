// Readers for the coach's JSON (docs/fitness/coach-contract.md). Every one
// returns null for a value it will not read, never throws.

import 'package:tracker/data/day_note.dart' show dayKey, parseDayKey;

export 'package:tracker/data/day_note.dart' show dayKey, parseDayKey;

T? byName<T extends Enum>(List<T> values, Object? value) =>
    value is String ? values.where((T v) => v.name == value).firstOrNull : null;

int? intIn(Object? value, int min, int max) =>
    value is int && value >= min && value <= max ? value : null;

/// A string of 1 to [max] characters once trimmed, with no control or format
/// characters beyond the newline.
String? textIn(Object? value, int max, {bool allowNewlines = false}) {
  if (value is! String) return null;
  final String t = value.trim();
  if (t.isEmpty || t.length > max) return null;
  if (_control.hasMatch(allowNewlines ? t.replaceAll('\n', '') : t)) {
    return null;
  }
  return t;
}

final RegExp _control = RegExp(r'[\p{Cc}\p{Cf}]', unicode: true);

/// A `yyyy-MM-dd` key as its local midnight.
DateTime? dayIn(Object? value) => value is String ? parseDayKey(value) : null;

/// UTC milliseconds as a local instant.
DateTime? instantIn(Object? value) => value is int && value >= 0
    ? DateTime.fromMillisecondsSinceEpoch(value, isUtc: true).toLocal()
    : null;

int instantOut(DateTime at) => at.toUtc().millisecondsSinceEpoch;

String dayOut(DateTime day) => dayKey(day);

List<Object?> listIn(Object? value) =>
    value is List ? value.cast<Object?>() : const <Object?>[];

Map<String, Object?> mapIn(Object? value) => value is Map
    ? <String, Object?>{
        for (final MapEntry<Object?, Object?> e in value.entries)
          if (e.key is String) e.key! as String: e.value,
      }
    : const <String, Object?>{};

/// The values of [value] that [read] makes something of, at most [max].
List<T> listOf<T>(Object? value, T? Function(Object?) read, {int? max}) {
  final List<T> out = <T>[];
  for (final Object? v in listIn(value)) {
    final T? t = read(v);
    if (t != null) out.add(t);
    if (max != null && out.length == max) break;
  }
  return out;
}
