// The event log's vocabulary (docs/architecture/diagnostics.md). Pure Dart:
// tools/diag-replay loads it on the Mac.

/// Where an event comes from, for the viewer's filter.
enum DiagArea {
  watch,
  health,
  scheduler,
  claude,
  coach,
  writes,
  sealing,
  insights,
  experiment,
}

/// Every event the app records. A new one goes here, never as a string at
/// the call site, so the log's codes are a closed set.
enum DiagCode {
  watchStartAsked(DiagArea.watch, 'watch.start.asked'),
  watchStarted(DiagArea.watch, 'watch.start.ok'),
  watchStartRefused(DiagArea.watch, 'watch.start.refused'),
  watchStartTimeout(DiagArea.watch, 'watch.start.timeout'),
  watchFailed(DiagArea.watch, 'watch.fail'),
  watchState(DiagArea.watch, 'watch.state'),
  watchEnd(DiagArea.watch, 'watch.end'),
  watchChannelError(DiagArea.watch, 'watch.channel.error'),
  healthSync(DiagArea.health, 'health.sync'),
  healthSyncFailed(DiagArea.health, 'health.sync.failed'),
  healthUnavailable(DiagArea.health, 'health.unavailable'),
  healthStoreUnreadable(DiagArea.health, 'health.store.unreadable'),
  healthStoreWriteFailed(DiagArea.health, 'health.store.writeFailed'),
  schedulerResult(DiagArea.scheduler, 'scheduler.result'),
  schedulerError(DiagArea.scheduler, 'scheduler.error'),
  claudeCall(DiagArea.claude, 'claude.call'),
  claudeCallFailed(DiagArea.claude, 'claude.call.failed'),
  coachTurnFailed(DiagArea.coach, 'coach.turn.failed'),
  coachReplyRefused(DiagArea.coach, 'coach.reply.refused'),
  coachActionRefused(DiagArea.coach, 'coach.action.refused'),
  coachOpen(DiagArea.coach, 'coach.open', timing: true),
  coachStateWrite(DiagArea.coach, 'coach.state.write', timing: true),
  coachEdit(DiagArea.coach, 'coach.edit', timing: true),
  writeRejected(DiagArea.writes, 'writes.rejected'),
  writeHeldRefused(DiagArea.writes, 'writes.heldRefused'),
  sealedOpenFailed(DiagArea.sealing, 'sealing.open.failed'),
  sealedFileUnreadable(DiagArea.sealing, 'sealing.file.unreadable'),
  insightsStage(DiagArea.insights, 'insights.stage', timing: true),
  experimentStarted(DiagArea.experiment, 'experiment.start'),
  experimentStopped(DiagArea.experiment, 'experiment.stop'),
  experimentRunOn(DiagArea.experiment, 'experiment.runOn'),
  experimentSettled(DiagArea.experiment, 'experiment.settled'),
  experimentSaveFailed(DiagArea.experiment, 'experiment.saveFailed');

  const DiagCode(this.area, this.wire, {this.timing = false});

  final DiagArea area;

  /// As stored and shown.
  final String wire;

  /// Recorded every time something runs, not when it goes wrong: kept in
  /// their own smaller ring so they never push a rare failure out.
  final bool timing;

  static DiagCode? fromWire(Object? wire) {
    for (final DiagCode c in values) {
      if (c.wire == wire) return c;
    }
    return null;
  }
}

final RegExp _idPattern = RegExp(r'^[A-Za-z0-9_-]{1,64}$');
final RegExp _reasonPattern = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.:-]{0,63}$');
final RegExp _keyPattern = RegExp(r'^[a-z][A-Za-z0-9]{0,23}$');

/// What an id that fails its pattern is stored as.
const String diagInvalid = '?';

/// A document, session or plan id: letters, digits, `_` and `-` only, so no
/// sentence fits. Anything else is stored as [diagInvalid].
final class DiagId {
  DiagId(String raw) : value = _idPattern.hasMatch(raw) ? raw : diagInvalid;

  final String value;
}

/// A code from somewhere else: a Firebase or platform error code, a server's
/// reason, a stage name. No spaces, so no sentence fits; anything else is
/// stored as [diagInvalid].
final class DiagReason {
  DiagReason(String raw)
    : value = _reasonPattern.hasMatch(raw) ? raw : diagInvalid;

  final String value;
}

/// [value] as an event stores it, or null for a type the log refuses: a raw
/// String above all, which could carry what someone wrote.
Object? diagFieldValue(Object value) => switch (value) {
  bool() || int() => value,
  final double d => d.isFinite ? d : null,
  final Duration d => d.inMilliseconds,
  final Enum e => e.name,
  final DiagId id => id.value,
  final DiagReason r => r.value,
  _ => null,
};

/// One event: when (UTC), what, and ids, counts, durations and enums only.
final class DiagEvent {
  const DiagEvent({
    required this.at,
    required this.code,
    required this.run,
    required this.seq,
    this.fields = const <String, Object>{},
  });

  /// Fields whose key or value the log refuses are dropped, and the event
  /// says how many under `dropped`.
  factory DiagEvent.record({
    required DateTime at,
    required DiagCode code,
    required String run,
    required int seq,
    Map<String, Object> fields = const <String, Object>{},
  }) {
    final Map<String, Object> kept = <String, Object>{};
    int dropped = 0;
    for (final MapEntry<String, Object> f in fields.entries) {
      assert(
        f.value is! String,
        'diag field ${f.key}: wrap a string in DiagId or DiagReason',
      );
      final Object? v = diagFieldValue(f.value);
      if (v == null || !_keyPattern.hasMatch(f.key) || f.key == 'dropped') {
        dropped++;
      } else {
        kept[f.key] = v;
      }
    }
    if (dropped > 0) kept['dropped'] = dropped;
    return DiagEvent(
      at: at.toUtc(),
      code: code,
      run: run,
      seq: seq,
      fields: kept,
    );
  }

  final DateTime at;
  final DiagCode code;

  /// The launch that recorded it, and its place in that launch.
  final String run;
  final int seq;

  /// Values are bool, int, double or String (an enum's name, an id or a
  /// code), as [diagFieldValue] made them.
  final Map<String, Object> fields;

  Map<String, Object> toJson() => <String, Object>{
    't': at.millisecondsSinceEpoch,
    'c': code.wire,
    'r': run,
    's': seq,
    if (fields.isNotEmpty) 'f': fields,
  };

  /// Null for anything [toJson] did not write, or a code this build lacks.
  static DiagEvent? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? t = json['t'];
    final DiagCode? code = DiagCode.fromWire(json['c']);
    final Object? run = json['r'];
    final Object? seq = json['s'];
    final Object? f = json['f'] ?? const <String, Object>{};
    if (t is! int || code == null || run is! String || seq is! int) {
      return null;
    }
    if (f is! Map) return null;
    final Map<String, Object> fields = <String, Object>{};
    for (final MapEntry<Object?, Object?> e in f.entries) {
      final Object? v = e.value;
      if (e.key is String &&
          (v is bool || v is int || v is double || v is String)) {
        fields[e.key! as String] = v!;
      }
    }
    return DiagEvent(
      at: DateTime.fromMillisecondsSinceEpoch(t, isUtc: true),
      code: code,
      run: run,
      seq: seq,
      fields: fields,
    );
  }
}
