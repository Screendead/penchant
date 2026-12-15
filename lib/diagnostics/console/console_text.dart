// How the Diagnostics console prints: plain text a pasted result can be read
// from, with no layout to lose (docs/architecture/diagnostics.md).

import 'package:tracker/diagnostics/diag_event.dart';

/// The most rows a table prints; the rest are counted.
const int consoleMaxRows = 200;

/// The widest a cell prints by default, so one long note leaves the table
/// readable.
const int consoleMaxCell = 60;

String _two(int n) => n.toString().padLeft(2, '0');

/// [at] as `yyyy-mm-dd hh:mm` in local time with its UTC offset.
String consoleTime(DateTime at) {
  final DateTime l = at.toLocal();
  final Duration o = l.timeZoneOffset;
  final String sign = o.isNegative ? '-' : '+';
  final int m = o.inMinutes.abs();
  return '${l.year}-${_two(l.month)}-${_two(l.day)} '
      '${_two(l.hour)}:${_two(l.minute)} $sign${_two(m ~/ 60)}:${_two(m % 60)}';
}

/// [d]'s date as `yyyy-mm-dd`.
String consoleDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';

/// The first line of every result, so a pasted one says where and when it
/// came from.
String consoleHeader({
  required String version,
  required String build,
  required DateTime now,
  required String probe,
}) => '# Penchant $version ($build) · ${consoleTime(now)} · $probe';

/// [v] as a cell: numbers without float noise, null as `-`, at most
/// [maxCell] characters.
String consoleCell(Object? v, {int maxCell = consoleMaxCell}) {
  final String text = switch (v) {
    null => '-',
    final double d when d.isNaN || d.isInfinite => '$d',
    final double d when d == d.roundToDouble() && d.abs() < 1e15 =>
      d.toInt().toString(),
    final double d => _trim(d.toStringAsFixed(d.abs() < 1 ? 4 : 2)),
    final bool b => b ? 'yes' : 'no',
    _ => '$v',
  }.replaceAll(RegExp(r'[\r\n\t]+'), ' ');
  return text.length > maxCell ? '${text.substring(0, maxCell - 1)}…' : text;
}

String _trim(String fixed) => fixed.contains('.')
    ? fixed.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '')
    : fixed;

/// [rows] under [columns], aligned, at most [maxRows] of them; a last line
/// counts the rows, or is [footer].
String consoleTable(
  List<String> columns,
  List<List<Object?>> rows, {
  int maxRows = consoleMaxRows,
  int maxCell = consoleMaxCell,
  String? footer,
}) {
  final List<List<String>> cells = <List<String>>[
    for (final List<Object?> r in rows.take(maxRows))
      <String>[for (final Object? v in r) consoleCell(v, maxCell: maxCell)],
  ];
  final List<int> widths = <int>[
    for (int i = 0; i < columns.length; i++)
      <int>[
        columns[i].length,
        for (final List<String> r in cells)
          if (i < r.length) r[i].length,
      ].reduce((int a, int b) => a > b ? a : b),
  ];
  String line(List<String> r) => <String>[
    for (int i = 0; i < columns.length; i++)
      (i < r.length ? r[i] : '').padRight(widths[i]),
  ].join('  ').trimRight();
  final StringBuffer out = StringBuffer()
    ..writeln(line(columns))
    ..writeln(line(<String>[for (final int w in widths) '-' * w]));
  for (final List<String> r in cells) {
    out.writeln(line(r));
  }
  out.write(
    footer ??
        (rows.length > maxRows
            ? '(${rows.length} rows; the first $maxRows shown)'
            : '(${rows.length} ${rows.length == 1 ? 'row' : 'rows'})'),
  );
  return out.toString();
}

/// [pairs] as two aligned columns.
String consolePairs(List<(String, Object?)> pairs) {
  final int w = pairs.fold<int>(
    0,
    (int m, (String, Object?) p) => p.$1.length > m ? p.$1.length : m,
  );
  return <String>[
    for (final (String k, Object? v) in pairs)
      '${k.padRight(w)}  ${consoleCell(v)}',
  ].join('\n');
}

/// An event's fields on one line, in key order.
String diagEventFields(DiagEvent e) {
  final List<String> keys = e.fields.keys.toList()..sort();
  return <String>[for (final String k in keys) '$k ${e.fields[k]}'].join(' · ');
}
