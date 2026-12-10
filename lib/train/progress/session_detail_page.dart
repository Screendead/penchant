import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/session_history_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/debrief/debrief_facts.dart' show debriefOf;
import 'package:tracker/train/debrief/debrief_page.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/progress/session_chart.dart';
import 'package:tracker/train/progress/session_detail_parts.dart';
import 'package:tracker/train/progress/session_words.dart';
import 'package:tracker/train/progress/session_workout_heart.dart';
import 'package:tracker/train/progress/set_fix_sheet.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/session_heart.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/settle_write.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// One logged session: what was done, set by set, each set correctable; the
/// heart rate over it; what the person and the coach said.
class SessionDetailPage extends ConsumerStatefulWidget {
  const SessionDetailPage({super.key, required this.logId});

  /// The session log's document id.
  final String logId;

  static const String deleteLabel = 'Delete this session';
  static const String deleteTitle = 'Delete this session?';
  static const String deleteBody =
      'Its sets, its heart-rate summary and what you said about it go with '
      'it. This can’t be undone.';
  static const String deleteConfirm = 'Delete';
  static const String noKey =
      'Not saved: your journal key has not loaded yet. Try again in a '
      'moment.';
  static const String full =
      'Not saved: a session keeps at most $maxSetResults sets.';
  static const String tooLarge =
      'Not saved: this session holds as much as it can.';

  @override
  ConsumerState<SessionDetailPage> createState() => _SessionDetailPageState();
}

class _SessionDetailPageState extends ConsumerState<SessionDetailPage> {
  // The page is on its way out after a delete: the log vanishing under it
  // is not "this session is gone".
  bool _leaving = false;

  // The moment the graph points at, from a notice tapped.
  double? _selected;

  Future<void> _send(
    Future<SentWrite> Function(TrackerWrites writes) write,
    String what,
  ) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final RejectedWrites rejected = ref.read(rejectedWritesProvider.notifier);
    try {
      final SentWrite sent = await write(ref.read(trackerWritesProvider));
      if (!await rejected.settle(sent, what)) {
        messenger.showSnackBar(const SnackBar(content: Text(queuedMessage)));
      }
    } on FirebaseException catch (e, stack) {
      reportError(e, stack, context: 'while saving a training session');
      messenger.showSnackBar(
        SnackBar(content: Text('Not saved. ${firestoreErrorMessage(e)}')),
      );
    }
  }

  Future<void> _fix(SessionLog log, DidStep did, int set) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final List<SetLog> sets = <SetLog>[
      for (final SetLog r in log.results)
        if (r.step == did.step) r,
    ];
    final SetLog? current = set < sets.length ? sets[set] : null;
    // A set never logged starts from the one before it, else from the plan.
    final SetLog? before = sets.isEmpty ? null : sets.last;
    final SetFixAnswer? answer = await SetFixSheet.show(
      context,
      exercise: did.name,
      set: set + 1,
      loads: did.loads,
      loaded: did.loaded,
      kg: current?.kg ?? before?.kg ?? did.plannedKg,
      reps: current?.reps ?? before?.reps ?? did.plannedCount,
      seconds: did.hold
          ? current?.seconds ?? before?.seconds ?? did.plannedCount ?? 30
          : null,
      pounds: did.pounds,
      canSkip: current != null,
    );
    if (answer == null || !mounted) return;
    final List<SetLog> next = withSetFixed(
      log.results,
      step: did.step,
      set: set,
      answer: answer,
    );
    void say(String words) =>
        messenger.showSnackBar(SnackBar(content: Text(words)));
    if (next.length > maxSetResults) return say(SessionDetailPage.full);
    if (!ref.read(trackerWritesProvider).canCreate) {
      return say(SessionDetailPage.noKey);
    }
    final SessionLog corrected = log.withResults(next);
    if (!fitsSealedLog(corrected)) return say(SessionDetailPage.tooLarge);
    await _send(
      (TrackerWrites w) => w.updateSessionLog(corrected),
      'Not saved: a corrected set',
    );
  }

  Future<void> _delete(SessionLog log) async {
    final bool? sure = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text(SessionDetailPage.deleteTitle),
        content: const Text(SessionDetailPage.deleteBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(SessionDetailPage.deleteConfirm),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _leaving = true);
    final NavigatorState navigator = Navigator.of(context);
    unawaited(
      _send(
        (TrackerWrites w) => w.deleteSessionLog(log.id),
        'Not deleted: a training session',
      ),
    );
    navigator.pop();
  }

  void _change() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (BuildContext context) => DebriefPage(logId: widget.logId),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final AsyncValue<SessionLog?> found = ref.watch(
      sessionLogByIdProvider(widget.logId),
    );
    final AsyncValue<TrainingProfile?> profile = ref.watch(
      trainingProfileProvider,
    );
    final SessionLog? log = found.value;
    if (log == null) {
      return TrainRoute(
        title: found.isLoading || _leaving ? '' : 'Session',
        children: <Widget>[
          if (_leaving)
            const SizedBox.shrink()
          else if (found.hasError)
            const TrainNotice(
              title: 'This session didn’t load',
              body: 'Check your connection and open it again.',
              icon: StrokeIcon(DialGlyph.cloudOff),
            )
          else if (found.isLoading)
            const DetailWaiting()
          else
            const TrainNotice(
              title: 'This session is no longer here',
              body: 'It was deleted, here or on another device.',
            ),
        ],
      );
    }

    final TrainingProfile? person = profile.value;
    final List<DidStep> did = person == null
        ? const <DidStep>[]
        : didSteps(log, person);
    final String title =
        log.served?.spec.title ??
        (person == null ? null : planOfLog(log, person)?.title) ??
        'Session';
    final bool happened = log.outcome != SessionOutcome.skipped;
    final AsyncValue<WorkoutHeart>? heart = happened && person != null
        ? ref.watch(sessionWorkoutHeartProvider(widget.logId))
        : null;
    final WorkoutHeart? read = heart?.value;
    final SessionGraph? graph =
        person != null && read?.workout != null && read!.series.isNotEmpty
        ? sessionGraph(
            log: log,
            hrMax: hrMaxFor(person, log),
            workout: read.workout!,
            series: read.series,
            bucket: WorkoutHeart.bucket,
          )
        : null;
    final bool twentyFour = MediaQuery.alwaysUse24HourFormatOf(context);
    String clock(DateTime t) =>
        formatTime(t, alwaysUse24HourFormat: twentyFour);

    final DateTime? from = read?.workout?.start ?? log.startedAt;
    final DateTime? to =
        read?.workout?.end ?? (log.startedAt == null ? null : log.loggedAt);
    final String eyebrow = <String>[
      sessionDayWords(log.plannedFor),
      if (happened && from != null && to != null && to.isAfter(from))
        '${clock(from)} to ${clock(to)}',
    ].join(' · ');

    final List<StoredMessage> messages =
        ref.watch(coachMessagesProvider).value ?? const <StoredMessage>[];
    final List<CoachMessage> said = <CoachMessage>[
      for (final StoredMessage m in messages) m.message,
    ];
    final CoachMessage? debrief = debriefOf(
      log,
      said,
      logs: ref.watch(everySessionLogProvider).value ?? <SessionLog>[log],
    );
    final bool offline = ref.watch(offlineProvider).value ?? false;

    return TrainRoute(
      eyebrow: eyebrow,
      title: title,
      trailing: OutcomeTag(log.outcome),
      children: <Widget>[
        if (offline) ...<Widget>[
          const TrainNotice(
            title: 'You’re offline',
            body:
                'A change made here is kept on this device and sent when '
                'you’re back online.',
            icon: StrokeIcon(DialGlyph.cloudOff),
          ),
          const SizedBox(height: DialSpace.s),
        ],
        DetailFigures(
          log: log,
          graph: graph,
          workout: read?.workout,
          hrMax: person == null ? null : hrMaxFor(person, log),
        ),
        if (happened && person != null) ...<Widget>[
          const SizedBox(height: DialSpace.xl),
          const TrainSectionLabel('Heart rate'),
          DetailHeart(
            log: log,
            heart: heart!,
            graph: graph,
            hrMax: hrMaxFor(person, log),
            did: did,
            pounds: person.liftsInPounds,
            selected: _selected,
            onSelect: (double? seconds) => setState(() => _selected = seconds),
            clock: clock,
          ),
        ],
        if (did.isNotEmpty) ...<Widget>[
          const SizedBox(height: DialSpace.xl),
          TrainSectionLabel(happened ? 'What you did' : 'What was planned'),
          DetailDid(
            log: log,
            did: did,
            onFix: happened
                ? (DidStep step, int set) => _fix(log, step, set)
                : null,
          ),
        ],
        const SizedBox(height: DialSpace.xl),
        DetailSaid(log: log, onChange: _change),
        if (debrief != null) ...<Widget>[
          const SizedBox(height: DialSpace.xl),
          const TrainSectionLabel('Your coach’s debrief'),
          DetailDebrief(message: debrief, messages: said),
        ],
        const SizedBox(height: DialSpace.xl),
        Center(
          child: TrainButton(
            label: SessionDetailPage.deleteLabel,
            kind: TrainButtonKind.quiet,
            expand: false,
            danger: true,
            onPressed: () => _delete(log),
          ),
        ),
      ],
    );
  }
}
