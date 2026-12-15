// The debug bundle's format (docs/architecture/diagnostics.md). Pure Dart:
// tools/debug-bundle/ reads bundles on the Mac.

import 'dart:convert';

/// What a bundle holds. [state] holds nothing the person wrote: counts,
/// dates, switches, codes, and Insights' working with habits numbered, not
/// named. [full] adds what the person wrote, opened.
enum DiagScope {
  state('state'),
  full('full');

  const DiagScope(this.wire);

  final String wire;

  bool includes(DiagScope other) => index >= other.index;

  static DiagScope? fromWire(Object? wire) {
    for (final DiagScope s in values) {
      if (s.wire == wire) return s;
    }
    return null;
  }
}

/// Raised with any change a reader must know of; a section's own shape
/// changes go in that section's `v`.
const int diagBundleSchemaVersion = 1;

/// A section that could not be collected holds only this key, with the
/// error's type name (never its message).
const String diagSectionError = 'error';

class DiagBundle {
  const DiagBundle({
    required this.version,
    required this.build,
    required this.os,
    required this.osVersion,
    required this.createdAt,
    required this.scope,
    required this.sections,
    this.schemaVersion = diagBundleSchemaVersion,
    int? utcOffsetMinutes,
  }) : _utcOffsetMinutes = utcOffsetMinutes;

  final int schemaVersion;
  final String version;
  final String build;
  final String os;
  final String osVersion;
  final DateTime createdAt;
  final DiagScope scope;

  final int? _utcOffsetMinutes;

  /// The phone's offset from UTC when it made the bundle: days are local
  /// midnights, so a replay runs in a zone with the same offset.
  int get utcOffsetMinutes =>
      _utcOffsetMinutes ?? createdAt.timeZoneOffset.inMinutes;

  /// By section id, each a JSON value.
  final Map<String, Object?> sections;

  Map<String, Object?> toJson() => <String, Object?>{
    'schemaVersion': schemaVersion,
    'app': <String, Object?>{'version': version, 'build': build},
    'platform': <String, Object?>{'os': os, 'version': osVersion},
    'createdAt': createdAt.toUtc().toIso8601String(),
    'utcOffsetMinutes': utcOffsetMinutes,
    'scope': scope.wire,
    'sections': sections,
  };

  String encode() => const JsonEncoder.withIndent(' ').convert(toJson());

  /// Throws [FormatException] for anything [toJson] did not write.
  static DiagBundle decode(String text) {
    final Object? json = jsonDecode(text);
    if (json is! Map<String, Object?>) {
      throw const FormatException('not a debug bundle');
    }
    final Object? schema = json['schemaVersion'];
    final DiagScope? scope = DiagScope.fromWire(json['scope']);
    final Object? app = json['app'];
    final Object? platform = json['platform'];
    final Object? created = json['createdAt'];
    final Object? sections = json['sections'];
    final Object? offset = json['utcOffsetMinutes'];
    if (schema is! int ||
        schema > diagBundleSchemaVersion ||
        scope == null ||
        app is! Map ||
        platform is! Map ||
        created is! String ||
        sections is! Map<String, Object?>) {
      throw const FormatException('not a debug bundle this build reads');
    }
    return DiagBundle(
      schemaVersion: schema,
      version: '${app['version']}',
      build: '${app['build']}',
      os: '${platform['os']}',
      osVersion: '${platform['version']}',
      createdAt: DateTime.parse(created),
      scope: scope,
      sections: sections,
      utcOffsetMinutes: offset is int ? offset : null,
    );
  }
}

String _two(int n) => n.toString().padLeft(2, '0');

/// `penchant-debug-<build>-<yyyymmdd-hhmm>-<scope>.json`, in local time.
String diagBundleFileName({
  required String build,
  required DateTime at,
  required DiagScope scope,
}) {
  final DateTime l = at.toLocal();
  final String safeBuild = build.replaceAll(RegExp(r'[^A-Za-z0-9.]'), '');
  return 'penchant-debug-${safeBuild.isEmpty ? 'unknown' : safeBuild}-'
      '${l.year}${_two(l.month)}${_two(l.day)}-${_two(l.hour)}${_two(l.minute)}'
      '-${scope.wire}.json';
}
