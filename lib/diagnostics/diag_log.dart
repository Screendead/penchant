// The on-device event log (docs/architecture/diagnostics.md). Pure Dart:
// tools/diag-replay reads its file on the Mac.

import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:tracker/diagnostics/diag_event.dart';

/// Where the log keeps its file: a sealed device file of the signed-in user
/// (lib/diagnostics/diag_keeper.dart), or memory in a test.
abstract interface class DiagStore {
  /// Null when there is none or it will not open.
  Future<List<int>?> read();

  Future<void> write(List<int> bytes);
}

/// One launch of the app, as the events name it.
typedef DiagRun = ({String? build, DateTime startedAt});

/// The app's one event log: [diag]. Recording never throws, never waits and
/// never reports an error, so a call costs nothing where it stands.
class DiagLog {
  DiagLog({Random? random, this.flushDelay = const Duration(seconds: 10)})
    : run = _runId(random ?? Random.secure()),
      _startedAt = clock.now().toUtc();

  static const int maxEvents = 2000;
  static const int maxTimings = 300;
  static const Duration keep = Duration(days: 14);
  static const int fileVersion = 1;

  /// How long after an event the file is written, so a burst writes once.
  final Duration flushDelay;

  /// This launch.
  final String run;
  final DateTime _startedAt;

  /// This launch's build, set once the package info has loaded.
  String? build;

  int _seq = 0;
  final List<DiagEvent> _events = <DiagEvent>[];
  final List<DiagEvent> _timings = <DiagEvent>[];
  final Map<String, DiagRun> _runs = <String, DiagRun>{};
  String? _owner;
  // Set by [forget]: the next attach starts empty, whoever it is for.
  bool _forgotten = false;
  DiagStore? _store;
  bool _loading = false;
  int _generation = 0;
  Timer? _timer;
  // What memory holds that the file does not.
  bool _dirty = false;
  // One write at a time: two overlapping writes of one sealed file could
  // leave a torn one, which the next read deletes.
  Future<void>? _writing;
  bool _writeAgain = false;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  static String _runId(Random random) {
    const String alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return String.fromCharCodes(<int>[
      for (int i = 0; i < 8; i++)
        alphabet.codeUnitAt(random.nextInt(alphabet.length)),
    ]);
  }

  /// Fires after each event and each load.
  Stream<void> get changes => _changes.stream;

  /// Records [code] with [fields]: values may be bool, int, double, Duration,
  /// an enum, a [DiagId] or a [DiagReason]; anything else is dropped.
  void event(DiagCode code, [Map<String, Object> fields = const {}]) {
    try {
      final DiagEvent e = DiagEvent.record(
        at: clock.now(),
        code: code,
        run: run,
        seq: _seq++,
        fields: fields,
      );
      (code.timing ? _timings : _events).add(e);
      _trim();
      _dirty = true;
      if (!_changes.isClosed) _changes.add(null);
      _schedule();
    } on AssertionError {
      rethrow;
    } catch (_) {
      // The log never breaks what it watches.
    }
  }

  /// Every event kept, newest first.
  List<DiagEvent> get events {
    final List<DiagEvent> all = <DiagEvent>[..._events, ..._timings]
      ..sort((DiagEvent a, DiagEvent b) {
        final int t = b.at.compareTo(a.at);
        return t != 0 ? t : b.seq.compareTo(a.seq);
      });
    return all;
  }

  Map<String, DiagRun> get runs => Map<String, DiagRun>.unmodifiable(
    <String, DiagRun>{..._runs, run: (build: build, startedAt: _startedAt)},
  );

  /// Keeps the log in [store] for [owner], loading what it holds. Events
  /// recorded before belong to [owner], unless another user's were held or
  /// the log was forgotten since.
  Future<void> attach(String owner, DiagStore store) async {
    if (_owner != owner && (_owner != null || _forgotten)) _clear();
    _forgotten = false;
    _owner = owner;
    final bool held = _events.isNotEmpty || _timings.isNotEmpty;
    _store = store;
    final int generation = ++_generation;
    _loading = true;
    try {
      final List<int>? bytes = await store.read();
      if (generation != _generation) return;
      if (bytes != null) _merge(bytes);
    } catch (_) {
      // Starts afresh.
    } finally {
      if (generation == _generation) _loading = false;
    }
    if (generation != _generation) return;
    if (_trim() || held) _dirty = true;
    if (!_changes.isClosed) _changes.add(null);
    await flush();
  }

  /// The key went away: nothing is written until [attach] again, and what
  /// is in memory stays.
  void detach() {
    _generation++;
    _loading = false;
    _store = null;
    _timer?.cancel();
    _timer = null;
  }

  /// Sign-out, account deletion or a test: memory emptied, nothing written.
  void forget() {
    detach();
    _clear();
    _owner = null;
    _forgotten = true;
    _dirty = false;
    if (!_changes.isClosed) _changes.add(null);
  }

  void _clear() {
    _events.clear();
    _timings.clear();
    _runs.clear();
  }

  void _schedule() {
    if (_store == null || _loading || (_timer?.isActive ?? false)) return;
    _timer = Timer(flushDelay, () => unawaited(flush()));
  }

  /// Writes the file now if memory holds anything it lacks. A flush while
  /// one writes waits for it, then writes once more.
  Future<void> flush() {
    _timer?.cancel();
    _timer = null;
    if (_writing case final Future<void> writing) {
      _writeAgain = true;
      return writing;
    }
    return _writing = _drain().whenComplete(() {
      _writing = null;
      if (_writeAgain) unawaited(flush());
    });
  }

  Future<void> _drain() async {
    do {
      _writeAgain = false;
      final DiagStore? store = _store;
      if (store == null || _loading || !_dirty) return;
      _dirty = false;
      try {
        await store.write(utf8.encode(jsonEncode(toJson())));
      } catch (_) {
        // Tried again after the next event.
        _dirty = true;
        return;
      }
    } while (_writeAgain);
  }

  /// Whether anything was dropped.
  bool _trim() {
    final int before = _events.length + _timings.length;
    final DateTime from = clock.now().toUtc().subtract(keep);
    for (final (List<DiagEvent> list, int max) in <(List<DiagEvent>, int)>[
      (_events, maxEvents),
      (_timings, maxTimings),
    ]) {
      list
        ..removeWhere((DiagEvent e) => e.at.isBefore(from))
        ..sort((DiagEvent a, DiagEvent b) => a.at.compareTo(b.at));
      if (list.length > max) list.removeRange(0, list.length - max);
    }
    final Set<String> named = <String>{
      for (final DiagEvent e in _events) e.run,
      for (final DiagEvent e in _timings) e.run,
    };
    _runs.removeWhere((String id, _) => !named.contains(id));
    return _events.length + _timings.length < before;
  }

  void _merge(List<int> bytes) {
    final Object? json = jsonDecode(utf8.decode(bytes));
    if (json is! Map || json['v'] != fileVersion) return;
    final Set<String> held = <String>{
      for (final DiagEvent e in <DiagEvent>[..._events, ..._timings])
        '${e.run}/${e.seq}',
    };
    for (final Object? raw in <Object?>[
      ...?(json['events'] as List<Object?>?),
      ...?(json['timings'] as List<Object?>?),
    ]) {
      final DiagEvent? e = DiagEvent.fromJson(raw);
      if (e == null || !held.add('${e.run}/${e.seq}')) continue;
      (e.code.timing ? _timings : _events).add(e);
    }
    if (json['runs'] case final Map<Object?, Object?> runs) {
      for (final MapEntry<Object?, Object?> r in runs.entries) {
        final Object? v = r.value;
        if (r.key is! String || r.key == run || v is! Map) continue;
        final Object? at = v['at'];
        final Object? b = v['build'];
        if (at is! int) continue;
        _runs[r.key! as String] = (
          build: b is String ? b : null,
          startedAt: DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
        );
      }
    }
  }

  /// The file's contents, and the bundle's `events` section.
  Map<String, Object> toJson() => <String, Object>{
    'v': fileVersion,
    'runs': <String, Object>{
      for (final MapEntry<String, DiagRun> r in runs.entries)
        r.key: <String, Object>{
          'build': ?r.value.build,
          'at': r.value.startedAt.millisecondsSinceEpoch,
        },
    },
    'events': <Object>[for (final DiagEvent e in _events) e.toJson()],
    'timings': <Object>[for (final DiagEvent e in _timings) e.toJson()],
  };
}

/// The app's event log. Code with no `ref` records straight into it; the
/// keeper attaches the signed-in user's sealed file.
final DiagLog diag = DiagLog();
