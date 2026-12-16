import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/ghost/ghost_chip.dart';
import 'package:tracker/train/ghost/ghost_preview.dart';
import 'package:tracker/train/ghost/ghost_track.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/session_run.dart';
import 'package:tracker/train/progress/session_workout_heart.dart';
import 'package:tracker/train/session_heart.dart';
import 'package:tracker/train/ui/train_heart_chart.dart' as chart;

/// Last time's run of the session the player has open, while the preview
/// switch is on: the log is picked once, and its heart rate read once from
/// Health and held for the page's life, never stored.
class GhostLoader {
  GhostLoader({
    required WidgetRef ref,
    required ScheduledSession session,
    required void Function() onChange,
  }) : _onChange = onChange {
    _switch = ref.listenManual<bool>(ghostPreviewProvider, (bool? _, bool on) {
      if (on && _log == null) _pick(ref, session);
    }, fireImmediately: true);
  }

  final void Function() _onChange;
  ProviderSubscription<bool>? _switch;
  ProviderSubscription<AsyncValue<WorkoutHeart>>? _heart;
  SessionLog? _log;
  GhostTrack? _track;
  HeartMissing? _missing;

  void _pick(WidgetRef ref, ScheduledSession session) {
    final TrainingProfile? profile = ref.read(trainingProfileProvider).value;
    final List<SessionLog> logs =
        ref.read(sessionLogsProvider).value ?? const <SessionLog>[];
    final SessionPlan plan = session.plan;
    final SessionLog? log = lastRunOf(
      key: plan.key,
      shape: (plan.kind, playerSteps(plan).length),
      logs: logs,
      excludeRef: session.ref,
      shapeOf: (SessionLog l) {
        final SessionPlan? p = profile == null ? null : planOfLog(l, profile);
        return p == null ? null : (p.kind, playerSteps(p).length);
      },
    );
    if (log == null) return;
    _log = log;
    _track = GhostTrack(log: log);
    _heart = ref.listenManual<AsyncValue<WorkoutHeart>>(
      sessionWorkoutHeartProvider(log.id),
      (AsyncValue<WorkoutHeart>? _, AsyncValue<WorkoutHeart> next) {
        final WorkoutHeart? heart = next.value;
        if (heart == null) return;
        _missing = heart.missing;
        _track = GhostTrack(
          log: log,
          series: heart.series,
          workoutStart: heart.workout?.start,
        );
        _onChange();
      },
      fireImmediately: true,
    );
    _onChange();
  }

  /// Where [run] stands against last time at [now]; null with no last time,
  /// before Start and after the end.
  GhostRead? read(
    SessionRun run,
    DateTime now, {
    required String title,
    int? bpm,
  }) {
    final SessionLog? log = _log;
    final GhostTrack? track = _track;
    final DateTime? started = run.startedAt;
    if (log == null || track == null || started == null || run.finished) {
      return null;
    }
    return GhostRead(
      now: track.at(
        run.timeline,
        now.difference(started).inMilliseconds / 1000,
      ),
      title: title,
      then: log.plannedFor,
      today: now,
      bpm: bpm,
      missing: _missing,
      lead: run.step.kind == PlayerStepKind.timed
          ? SessionRun.leadIn.inSeconds
          : 0,
    );
  }

  /// [read]'s line as the live chart takes it.
  static List<chart.HeartReading> line(GhostRead? read) =>
      read == null || read.missing != null
      ? const <chart.HeartReading>[]
      : <chart.HeartReading>[
          for (final GhostPoint p in read.now.points)
            chart.HeartReading(p.seconds, p.bpm),
        ];

  void close() {
    _switch?.close();
    _heart?.close();
  }
}
