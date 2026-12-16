// Words the urge and check-in comparisons share. Each comparison's own
// sentences are beside it.

import 'package:intl/intl.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/what_follows.dart' show InsightGates;

// A refusal for too few days counts towards the gates the app runs with.
const InsightGates _gates = InsightGates();

/// The days a comparison asks for.
int get urgeMinDays => _gates.minDays;

/// "70%".
String urgePercent(double share, String locale) =>
    NumberFormat.percentPattern(locale).format(share);

String urgeCount(int count, String locale) =>
    NumberFormat.decimalPattern(locale).format(count);

/// "3.1", or "12" from 10 up.
String urgeNumber(double v, String locale) =>
    NumberFormat(v >= 10 ? '0' : '0.#', locale).format(v);

/// "3.1 drinks": a day's mean total in the habit's unit.
String urgeAmount(double v, Unit unit, String locale) {
  final String number = urgeNumber(v, locale);
  final double rounded = double.parse(v.toStringAsFixed(v >= 10 ? 0 : 1));
  final String word = unit == Unit.time
      ? (rounded == 1 ? 'use' : 'uses')
      : unit.nameFor(rounded);
  return '$number $word';
}

/// A clock time of [minutes] after a day's midnight, as [locale] writes it;
/// past midnight, as the clock reads then.
String urgeClock(int minutes, LinkNames names) =>
    (names.hour24
            ? DateFormat.Hm(names.locale)
            : DateFormat('h:mm a', names.locale))
        .format(DateTime(2026, 1, 1, minutes ~/ 60 % 24, minutes % 60));

/// What every comparison here holds fixed, ending with its own
/// [dayBefore].
String urgeHeldFixed(String dayBefore) =>
    'Weekday, month and $dayBefore are held fixed.';

/// Why [link] has too few days, by the first count it falls short on:
/// [none], when given, with no day to compare, else the [rows] it has of
/// [urgeMinDays], the [exposed] side of [exposedNeed] (the gates' own when
/// null), or the [other] side.
String urgeTooFew(
  Link link, {
  String? none,
  required String rows,
  required String exposed,
  required String other,
  int? exposedNeed,
}) {
  final int without = link.units - link.exposed;
  final int need = exposedNeed ?? _gates.minExposedDays;
  if (link.units == 0 && none != null) return none;
  if (link.units < urgeMinDays) {
    return 'too few $rows yet: ${link.units} of $urgeMinDays';
  }
  if (link.exposed < need) {
    return 'too few $exposed yet: ${link.exposed} of $need';
  }
  if (without < _gates.minUnexposedDays) {
    return 'too few $other yet: $without of ${_gates.minUnexposedDays}';
  }
  return 'too few days yet for what is held fixed';
}
