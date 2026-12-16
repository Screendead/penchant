import 'package:tracker/train/model.dart';
import 'package:tracker/train/session_heart.dart';

/// One stretch of a run: a step, or the rest after it, the [nth] time it
/// began. A step that repeats (each round of intervals) has one per round,
/// so a skip or a step taken back cannot line one round up with another.
typedef GhostKey = ({int step, bool rest, int nth});

/// A heart rate at [seconds] from a run's start.
typedef GhostPoint = ({double seconds, double bpm});

/// Each mark's key, in order.
List<GhostKey> ghostKeys(List<StepMark> marks) {
  final Map<(int, bool), int> seen = <(int, bool), int>{};
  return <GhostKey>[
    for (final StepMark m in marks)
      (
        step: m.step,
        rest: m.rest,
        nth: seen.update((m.step, m.rest), (int n) => n + 1, ifAbsent: () => 0),
      ),
  ];
}

/// Where a run stands against last time's at one moment.
class GhostNow {
  const GhostNow({
    required this.points,
    required this.bpm,
    required this.aheadSec,
    required this.intoSec,
  });

  /// Last time's heart rate on this run's clock, stretch by stretch: each
  /// stretch begins where this run's began and is cut where this run's ended
  /// (or now), so time lost or gained earlier never shifts it.
  final List<GhostPoint> points;

  /// Last time's rate at this point of the stretch under way; null when no
  /// reading of last time lies within [GhostTrack.near] of it.
  final double? bpm;

  /// Seconds sooner than last time this stretch began; negative when later.
  /// Null before the first stretch or when last time never reached it.
  final int? aheadSec;

  /// Seconds into the stretch under way.
  final int intoSec;
}

/// Last time's run of a session, ready to be laid under this one.
class GhostTrack {
  GhostTrack._(this._starts, this._segments);

  /// Builds the track from [log]'s timeline and, when Health had one, its
  /// workout's [series] in buckets of [bucket] from [workoutStart].
  factory GhostTrack({
    required SessionLog log,
    List<HeartBucket> series = const <HeartBucket>[],
    DateTime? workoutStart,
    Duration bucket = const Duration(seconds: 10),
  }) {
    final List<StepMark> marks = log.timeline;
    final List<GhostKey> keys = ghostKeys(marks);
    final Map<GhostKey, int> starts = <GhostKey, int>{
      for (final (int i, GhostKey k) in keys.indexed) k: marks[i].atSec,
    };
    final Map<GhostKey, List<GhostPoint>> segments =
        <GhostKey, List<GhostPoint>>{};
    final DateTime? started = log.startedAt;
    if (started != null && workoutStart != null && marks.isNotEmpty) {
      final double offset =
          workoutStart.difference(started).inMilliseconds / 1000;
      final double width = bucket.inMilliseconds / 1000;
      int j = 0;
      for (int i = 0; i < series.length; i++) {
        final double mean = series[i].mean;
        if (!mean.isFinite || mean <= 0) continue;
        final double t = offset + (i + 0.5) * width;
        if (t < marks.first.atSec) continue;
        while (j + 1 < marks.length && marks[j + 1].atSec <= t) {
          j++;
        }
        (segments[keys[j]] ??= <GhostPoint>[]).add((
          seconds: t - marks[j].atSec,
          bpm: mean,
        ));
      }
    }
    return GhostTrack._(starts, segments);
  }

  /// How far from now a reading of last time may lie and still be shown.
  static const double near = 15;

  final Map<GhostKey, int> _starts;
  final Map<GhostKey, List<GhostPoint>> _segments;

  /// Whether last time has any heart rate to draw.
  bool get hasHeart => _segments.isNotEmpty;

  /// Whether last time's timeline says where any step began.
  bool get hasPace => _starts.isNotEmpty;

  /// This run, whose [timeline] counts from its start, [nowSec] seconds in.
  GhostNow at(List<StepMark> timeline, double nowSec) {
    final List<GhostKey> keys = ghostKeys(timeline);
    final List<GhostPoint> points = <GhostPoint>[];
    for (int i = 0; i < timeline.length; i++) {
      final double from = timeline[i].atSec.toDouble();
      final double to = i + 1 < timeline.length
          ? timeline[i + 1].atSec.toDouble()
          : nowSec;
      for (final GhostPoint p in _segments[keys[i]] ?? const <GhostPoint>[]) {
        if (from + p.seconds > to) break;
        points.add((seconds: from + p.seconds, bpm: p.bpm));
      }
    }
    if (timeline.isEmpty) {
      return GhostNow(points: points, bpm: null, aheadSec: null, intoSec: 0);
    }
    final GhostKey key = keys.last;
    final double into = nowSec - timeline.last.atSec;
    double? bpm;
    double best = near;
    for (final GhostPoint p in _segments[key] ?? const <GhostPoint>[]) {
      final double off = (p.seconds - into).abs();
      if (off <= best) {
        best = off;
        bpm = p.bpm;
      }
    }
    final int? then = _starts[key];
    return GhostNow(
      points: points,
      bpm: bpm,
      aheadSec: then == null || timeline.length < 2
          ? null
          : then - timeline.last.atSec,
      intoSec: into < 0 ? 0 : into.floor(),
    );
  }
}

/// Which rule picked last time's run.
enum GhostMatch {
  /// The last run of a session with the same title.
  title,

  /// No run by that title: the last of the same kind and as many steps.
  shape,
}

/// The run before this one: the latest of [logs] begun in the player whose
/// [SessionLog.sessionKey] is [key] or whose title, by [titleOf], is
/// [title], however recent a run of the same shape; failing that, the latest
/// of the same kind and as many steps, by [shapeOf]. Logs from [excludeRef]
/// (this session's own) are passed over.
({SessionLog log, GhostMatch match})? lastRunOf({
  required String key,
  required String title,
  required Object shape,
  required List<SessionLog> logs,
  required String? Function(SessionLog log) titleOf,
  required Object? Function(SessionLog log) shapeOf,
  String? excludeRef,
}) {
  final List<SessionLog> usable = <SessionLog>[
    for (final SessionLog l in logs)
      if (l.startedAt != null &&
          l.timeline.isNotEmpty &&
          l.outcome != SessionOutcome.skipped &&
          !l.isSnack &&
          (excludeRef == null || l.ref != excludeRef))
        l,
  ]..sort((SessionLog a, SessionLog b) => b.startedAt!.compareTo(a.startedAt!));
  final SessionLog? named = usable
      .where((SessionLog l) => l.sessionKey == key || titleOf(l) == title)
      .firstOrNull;
  if (named != null) return (log: named, match: GhostMatch.title);
  final SessionLog? shaped = usable
      .where((SessionLog l) => shapeOf(l) == shape)
      .firstOrNull;
  return shaped == null ? null : (log: shaped, match: GhostMatch.shape);
}
