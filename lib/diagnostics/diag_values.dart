// Firestore values as a Full debug bundle carries them: JSON that reads back
// to the same types, so the app's own parsers run on the Mac
// (tools/debug-bundle/). The export's plain form is for people and loses
// them.

import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

const String _timestamp = r'$ts';
const String _dateTime = r'$dt';
const String _bytes = r'$bytes';
const String _geo = r'$geo';
const String _ref = r'$ref';
const String _double = r'$double';
const String _map = r'$map';

const Set<String> _tags = <String>{
  _timestamp,
  _dateTime,
  _bytes,
  _geo,
  _ref,
  _double,
  _map,
};

/// [value] as JSON: a Timestamp as its seconds and nanoseconds, a DateTime
/// as microseconds and whether UTC, bytes as base64, a double JSON cannot
/// hold by name; a map whose one key is a tag is wrapped so it never reads
/// as one.
Object? diagValueOut(Object? value) => switch (value) {
  null || bool() || int() || String() => value,
  final double d when d.isFinite => d,
  final double d => <String, Object?>{_double: d.toString()},
  final Timestamp t => <String, Object?>{
    _timestamp: <int>[t.seconds, t.nanoseconds],
  },
  final DateTime d => <String, Object?>{
    _dateTime: <Object>[d.microsecondsSinceEpoch, d.isUtc],
  },
  final Blob b => <String, Object?>{_bytes: base64Encode(b.bytes)},
  final Uint8List b => <String, Object?>{_bytes: base64Encode(b)},
  final GeoPoint g => <String, Object?>{
    _geo: <double>[g.latitude, g.longitude],
  },
  final DocumentReference<Object?> r => <String, Object?>{_ref: r.path},
  final List<Object?> l => <Object?>[
    for (final Object? v in l) diagValueOut(v),
  ],
  final Map<Object?, Object?> m => () {
    final Map<String, Object?> out = <String, Object?>{
      for (final MapEntry<Object?, Object?> e in m.entries)
        '${e.key}': diagValueOut(e.value),
    };
    return out.length == 1 && _tags.contains(out.keys.single)
        ? <String, Object?>{_map: out}
        : out;
  }(),
  _ => throw ArgumentError.value(
    value.runtimeType.toString(),
    'value',
    'not a stored value',
  ),
};

/// What [diagValueOut] wrote, as the types it came from: bytes as a [Blob],
/// a document reference as its path.
Object? diagValueIn(Object? json) => switch (json) {
  final List<Object?> l => <Object?>[for (final Object? v in l) diagValueIn(v)],
  final Map<String, Object?> m when m.length == 1 => switch (m.entries.single) {
    MapEntry(key: _timestamp, value: [final int s, final int ns]) => Timestamp(
      s,
      ns,
    ),
    MapEntry(key: _dateTime, value: [final int micros, final bool utc]) =>
      DateTime.fromMicrosecondsSinceEpoch(micros, isUtc: utc),
    MapEntry(key: _bytes, value: final String b) => Blob(base64Decode(b)),
    MapEntry(key: _geo, value: [final num lat, final num lng]) => GeoPoint(
      lat.toDouble(),
      lng.toDouble(),
    ),
    MapEntry(key: _ref, value: final String path) => path,
    MapEntry(key: _double, value: final String d) => double.parse(d),
    MapEntry(key: _map, value: final Map<String, Object?> inner) =>
      <String, Object?>{
        for (final MapEntry<String, Object?> e in inner.entries)
          e.key: diagValueIn(e.value),
      },
    MapEntry(:final String key, :final Object? value) => <String, Object?>{
      key: diagValueIn(value),
    },
  },
  final Map<String, Object?> m => <String, Object?>{
    for (final MapEntry<String, Object?> e in m.entries)
      e.key: diagValueIn(e.value),
  },
  _ => json,
};

/// A stored document as a bundle carries it.
Map<String, Object?> diagDocumentOut(String id, Map<String, Object?> data) =>
    <String, Object?>{'id': id, 'data': diagValueOut(data)};

/// A document [diagDocumentOut] wrote; null for anything else.
({String id, Map<String, dynamic> data})? diagDocumentIn(Object? json) {
  if (json case {'id': final String id, 'data': final Object? data}) {
    if (diagValueIn(data) case final Map<String, Object?> opened) {
      return (id: id, data: opened);
    }
  }
  return null;
}
