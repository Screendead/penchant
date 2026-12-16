import 'dart:convert';

import 'package:tracker/data/day.dart';
import 'package:tracker/insights/weekly_review.dart';

/// The item id for training sessions done. Habit ids are Firestore's
/// generated 20-character ids, so none is this word.
const String sessionsItem = 'sessions';

/// The sealed device file holding every call.
const String callsFile = 'call-it';

const int callsVersion = 1;

/// One guess: [mid] the central guess, [lo] to [hi] the range the person is
/// fairly sure of. [id] is a habit's id or [sessionsItem].
class CallItem {
  const CallItem({
    required this.id,
    required this.lo,
    required this.mid,
    required this.hi,
  });

  final String id;
  final num lo;
  final num mid;
  final num hi;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'lo': lo,
    'mid': mid,
    'hi': hi,
  };

  static CallItem? read(Object? json) {
    if (json is! Map) return null;
    final Object? id = json['id'];
    final Object? lo = json['lo'];
    final Object? mid = json['mid'];
    final Object? hi = json['hi'];
    if (id is! String || id.isEmpty) return null;
    if (lo is! num || mid is! num || hi is! num) return null;
    if (!lo.isFinite || !mid.isFinite || !hi.isFinite) return null;
    if (lo < 0 || lo > mid || mid > hi) return null;
    return CallItem(id: id, lo: lo, mid: mid, hi: hi);
  }
}

/// The call for the Monday-to-Sunday week starting [weekStart], a local
/// midnight.
class WeekCall {
  const WeekCall({
    required this.weekStart,
    required this.madeAt,
    required this.items,
  });

  final DateTime weekStart;
  final DateTime madeAt;
  final List<CallItem> items;

  CallItem? item(String id) {
    for (final CallItem i in items) {
      if (i.id == id) return i;
    }
    return null;
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'weekStart': _day(weekStart),
    'madeAt': madeAt.toUtc().toIso8601String(),
    'items': <Object?>[for (final CallItem i in items) i.toJson()],
  };

  static WeekCall? read(Object? json) {
    if (json is! Map) return null;
    final DateTime? week = _parseDay(json['weekStart']);
    final Object? made = json['madeAt'];
    final DateTime? madeAt = made is String ? DateTime.tryParse(made) : null;
    final Object? items = json['items'];
    if (week == null || madeAt == null || items is! List) return null;
    final Set<String> seen = <String>{};
    final List<CallItem> kept = <CallItem>[
      for (final Object? raw in items)
        if (CallItem.read(raw) case final CallItem i when seen.add(i.id)) i,
    ];
    return WeekCall(weekStart: week, madeAt: madeAt.toLocal(), items: kept);
  }

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime? _parseDay(Object? raw) {
    if (raw is! String) return null;
    final RegExpMatch? m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(raw);
    if (m == null) return null;
    final DateTime d = DateTime(
      int.parse(m[1]!),
      int.parse(m[2]!),
      int.parse(m[3]!),
    );
    // A Monday only, so every call lines up with the weeks it is scored on;
    // an impossible date such as 02-31 rolls into the next month.
    if (d.weekday != DateTime.monday || d.month != int.parse(m[2]!)) {
      return null;
    }
    return d;
  }
}

/// The calls in [bytes], oldest week first, one per week. Never throws: an
/// unreadable file is no calls, a malformed call or item is dropped.
List<WeekCall> readCalls(List<int>? bytes) {
  if (bytes == null) return const <WeekCall>[];
  try {
    final Object? json = jsonDecode(utf8.decode(bytes));
    if (json is! Map) return const <WeekCall>[];
    final Object? calls = json['calls'];
    if (calls is! List) return const <WeekCall>[];
    final Map<DateTime, WeekCall> byWeek = <DateTime, WeekCall>{
      for (final Object? raw in calls)
        if (WeekCall.read(raw) case final WeekCall c) c.weekStart: c,
    };
    return byWeek.values.toList()
      ..sort((a, b) => a.weekStart.compareTo(b.weekStart));
  } catch (_) {
    return const <WeekCall>[];
  }
}

List<int> writeCalls(List<WeekCall> calls) => utf8.encode(
  jsonEncode(<String, Object?>{
    'v': callsVersion,
    'calls': <Object?>[for (final WeekCall c in calls) c.toJson()],
  }),
);

/// The Monday starting the week that holds [today]: the week a call made
/// today is for.
DateTime callWeekStart(DateTime today) => reviewWeek(today).end;

/// A week's call can be made or changed until the end of its first day.
DateTime callLocksAt(DateTime weekStart) => addDays(weekStart, 1);

bool callOpen(DateTime weekStart, DateTime now) =>
    now.isBefore(callLocksAt(weekStart)) && !now.isBefore(weekStart);
