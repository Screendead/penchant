// After a session: what was done, celebrated once; the person's answers
// about it; the coach's debrief. One route in three parts, opened by the
// player on a session it has just saved and by Today or a session's page on
// one from before.

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/coach_place.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/proactive.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/debrief/debrief_ask.dart';
import 'package:tracker/train/debrief/debrief_changes.dart';
import 'package:tracker/train/debrief/debrief_coach.dart';
import 'package:tracker/train/debrief/debrief_done.dart';
import 'package:tracker/train/debrief/debrief_facts.dart';
import 'package:tracker/train/debrief/debrief_feedback.dart';
import 'package:tracker/train/debrief/debrief_vitals.dart';
import 'package:tracker/train/debrief/debrief_words.dart';
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/heart.dart';
import 'package:tracker/train/home/train_shell.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/rewards/award_moment.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/session_heart.dart';
import 'package:tracker/train/settings/train_settings_page.dart';
import 'package:tracker/train/ui/train_ui.dart';

enum _Part { done, feedback, coach }

/// After a session: what was done, the person's feedback, and the coach's
/// debrief.
class DebriefPage extends ConsumerStatefulWidget {
  const DebriefPage({super.key, required this.logId, this.celebrate = false});

  /// The saved session log's document id.
  final String logId;

  /// Open on what was done and celebrate it: true only from the player,
  /// just after the session. A log is celebrated once in a launch.
  final bool celebrate;

  /// How long a log the page was given may take to show among the logs.
  static const Duration waitForLog = Duration(seconds: 6);

  @override
  ConsumerState<DebriefPage> createState() => _DebriefPageState();
}

class _DebriefPageState extends ConsumerState<DebriefPage> {
  _Part? _part;
  bool _celebrate = false;
  bool _editing = false;
  bool _justSaved = false;
  bool _undoing = false;
  String? _undoError;
  bool _waitedOut = false;
  Timer? _wait;

  // Standing without this session, worked out once per set of inputs.
  RewardsInputs? _standingFor;
  int? _pointsBefore;

  @override
  void initState() {
    super.initState();
    _wait = Timer(DebriefPage.waitForLog, () {
      if (mounted) setState(() => _waitedOut = true);
    });
  }

  @override
  void dispose() {
    _wait?.cancel();
    super.dispose();
  }

  DebriefAsks get _asks => ref.read(debriefAsksProvider.notifier);

  void _show(_Part part, {bool editing = false}) => setState(() {
    _part = part;
    _editing = editing;
    _undoError = null;
  });

  void _close() => Navigator.of(context).maybePop();

  void _done() {
    ref.read(debriefLeftForProvider.notifier).go(TrainPlace.today);
    Navigator.of(context).maybePop();
  }

  Future<void>? _medals;

  // The session's medals are worked out and stored by Train's open; with no
  // turn here, since the debrief asks its own once the answers are in.
  // Started as the celebration starts, so they are stored even when the
  // person moves on before it lands.
  Future<void> _storeMedals() =>
      _medals ??= ref.read(proactiveCoachProvider.notifier).open(turn: false);

  Future<void> _landed() async {
    await _storeMedals();
    while (true) {
      // A medal's moment belongs to the celebration: past it, the medal
      // waits for Train's home.
      if (!mounted ||
          _part != _Part.done ||
          !(ModalRoute.of(context)?.isCurrent ?? false)) {
        return;
      }
      final AwardMomentData? award = ref
          .read(awardQueueProvider.notifier)
          .take();
      if (award == null) return;
      await showAwardMoment(context, award);
    }
  }

  Future<String?> _send(SessionFeedback feedback, String? note) async {
    final bool editing = _editing;
    final String? error = await _asks.save(widget.logId, feedback, note);
    if (error != null || !mounted) return error;
    setState(() {
      _justSaved = true;
      _part = _Part.coach;
      _editing = false;
    });
    if (!editing) unawaited(_asks.afterFeedback(widget.logId));
    return null;
  }

  Future<void> _undo(CoachMessage message) async {
    setState(() {
      _undoing = true;
      _undoError = null;
    });
    final String? refused = await _asks.undo(message.outcomes);
    if (!mounted) return;
    setState(() {
      _undoing = false;
      _undoError = refused == null ? null : debriefUndoWords(refused);
    });
  }

  void _reply() {
    final NavigatorState navigator = Navigator.of(context);
    final Route<Object?>? here = ModalRoute.of(context);
    navigator.push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => CoachPlace(
          shell: TrainShell(
            // Another place is Train's home: leave the debrief for it.
            onPlace: (TrainPlace place) {
              if (place == TrainPlace.coach) return;
              ref.read(debriefLeftForProvider.notifier).go(place);
              navigator.popUntil((Route<Object?> r) => r == here || r.isFirst);
              if (here != null && here.isCurrent) navigator.maybePop();
            },
            onSettings: () => navigator.push(
              MaterialPageRoute<void>(
                builder: (BuildContext context) => const TrainSettingsPage(),
              ),
            ),
            onBack: navigator.maybePop,
          ),
        ),
      ),
    );
  }

  int? _before(RewardsInputs inputs, SessionLog log) {
    if (!identical(_standingFor, inputs)) {
      _standingFor = inputs;
      final LogFact mine = logFact(log);
      final int at = inputs.logs.indexWhere(
        (LogFact f) => f.key == mine.key && f.loggedAt == mine.loggedAt,
      );
      _pointsBefore = at < 0
          ? null
          : rewardsReport(
              state: inputs.state,
              logs: <LogFact>[...inputs.logs]..removeAt(at),
              now: inputs.now,
              workoutKm: inputs.workoutKm,
              nameOf: inputs.nameOf,
            ).stats.points;
    }
    return _pointsBefore;
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<SessionLog>> every = ref.watch(
      everySessionLogProvider,
    );
    final List<SessionLog> logs = every.value ?? const <SessionLog>[];
    SessionLog? log;
    for (final SessionLog l in logs) {
      if (l.id == widget.logId) log = l;
    }
    if (log == null) {
      final bool waiting = !every.hasError && (!every.hasValue || !_waitedOut);
      return TrainRoute(
        close: true,
        title: waiting ? 'Your session' : 'Not found',
        children: <Widget>[
          if (waiting)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Text(
                'Loading…',
                style: DialTypeScale.body.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            )
          else
            TrainNotice(
              title: every.hasError
                  ? 'Your sessions could not be read'
                  : 'That session is no longer here',
              body: every.hasError
                  ? 'Close this and try again.'
                  : 'It may have been deleted on another device.',
              icon: const StrokeIcon(DialGlyph.alert),
            ),
        ],
      );
    }
    final SessionLog session = log;
    final DateTime now = clock.now();
    final TrainingProfile? profile = ref.watch(trainingProfileProvider).value;
    final bool inPounds = profile?.liftsInPounds ?? false;
    final CoachMenu menu = coachMenu(
      profile?.equipment ?? Equipment.values.toSet(),
      cardio: profile?.cardio ?? CardioActivity.walking,
    );
    final SessionFacts facts = SessionFacts.of(
      session,
      menu: menu,
      inPounds: inPounds,
    );
    final CoachState? coach = ref.watch(coachStateProvider).value;
    final List<CoachMessage> messages = <CoachMessage>[
      for (final StoredMessage m
          in (ref.watch(coachMessagesProvider).value ?? const <StoredMessage>[])
              .reversed)
        m.message,
    ];
    final DebriefAsk? ask = ref.watch(debriefAsksProvider)[widget.logId];
    final bool coachOn = ref.watch(coachCallProvider) != null;
    final CoachMessage? debrief = debriefOf(session, messages) ?? ask?.reply;
    final bool said = saidAnything(session);

    if (_part == null) {
      _celebrate = widget.celebrate && _asks.takeCelebration(widget.logId);
      _part = _celebrate
          ? _Part.done
          : said || debrief != null || ask != null
          ? _Part.coach
          : _Part.feedback;
      if (_celebrate) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_storeMedals());
        });
      }
      if (_part == _Part.coach && said) {
        // Answers saved and no debrief yet, from a launch that ended first.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) unawaited(_asks.afterFeedback(widget.logId));
        });
      }
    }

    final String day = DateFormat(
      'EEE d MMM',
      formatLocale,
    ).format(session.loggedAt ?? session.plannedFor);
    final List<StepSpec> steps =
        session.served?.spec.steps ?? const <StepSpec>[];

    final Widget part = switch (_part!) {
      _Part.done => _donePart(
        session,
        facts,
        logs: logs,
        day: day,
        profile: profile,
        coachOn: coachOn,
        said: said,
        now: now,
      ),
      _Part.feedback => DebriefFeedbackForm(
        key: const ValueKey<_Part>(_Part.feedback),
        title: facts.title,
        exercises: facts.exercises,
        initial: session.feedback,
        initialNote: session.note,
        toCoach: coachOn,
        editing: _editing,
        onSend: _send,
        onLater: _editing ? null : _close,
        onClose: _editing ? () => _show(_Part.coach) : _close,
      ),
      _Part.coach => DebriefCoach(
        key: const ValueKey<_Part>(_Part.coach),
        stage: ask?.running ?? false
            ? DebriefStage.waiting
            : debrief != null
            ? DebriefStage.reply
            : ask?.failure != null
            ? DebriefStage.failed
            : coachOn && canAskDebrief(session, now)
            ? DebriefStage.ask
            : DebriefStage.none,
        facts: facts,
        day: day,
        message: debrief?.text,
        changes: debrief == null
            ? const <DebriefChange>[]
            : debriefChanges(debrief, messages: messages),
        refused: debrief == null ? 0 : debriefRefused(debrief),
        failure: ask?.failure,
        answers: feedbackPhrases(
          session.feedback ?? const SessionFeedback(),
          stepName: (int i) => i < 0 || i >= steps.length
              ? null
              : steps[i].name ?? menu[steps[i].variant]?.name,
        ),
        note: session.note,
        justSaved: _justSaved,
        inPounds: inPounds,
        next: debrief == null ? null : _next(session, now),
        canUndo:
            debrief != null &&
            undoOrder(
              debrief.outcomes,
              coach?.undos ?? const <UndoRecord>[],
            ).isNotEmpty,
        undoing: _undoing,
        undoError: _undoError,
        onAsk: () => unawaited(_asks.ask(widget.logId)),
        onUndo: debrief == null ? null : () => unawaited(_undo(debrief)),
        onReply: coachOn ? _reply : null,
        onChangeAnswers: () => _show(_Part.feedback, editing: true),
        onDone: _done,
        onClose: _close,
      ),
    };

    return PopScope(
      canPop: !(_part == _Part.feedback && _editing),
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (didPop) {
          // Left with the questions unanswered: the coach, where it runs
          // the plan, still looks at the session, once.
          unawaited(_asks.afterFeedback(widget.logId));
        } else {
          _show(_Part.coach);
        }
      },
      child: AnimatedSwitcher(
        duration: trainDuration(context, TrainMotion.stepChange),
        switchInCurve: DialMotion.enter,
        switchOutCurve: DialMotion.exit,
        child: part,
      ),
    );
  }

  Widget _donePart(
    SessionLog session,
    SessionFacts facts, {
    required List<SessionLog> logs,
    required String day,
    required TrainingProfile? profile,
    required bool coachOn,
    required bool said,
    required DateTime now,
  }) {
    final bool inPounds = profile?.liftsInPounds ?? false;
    final RewardsInputs? inputs = ref.watch(rewardsInputsProvider).value;
    final RewardsView? view = ref.watch(rewardsViewProvider).value;
    DebriefStanding? standing;
    if (inputs != null && view != null) {
      final CoachStats stats = view.stats;
      final int? before = _before(inputs, session);
      final int? next = stats.nextLevelFrom;
      standing = DebriefStanding(
        points: stats.points,
        up: before == null ? 0 : stats.points - before,
        progress: stats.levelProgress,
        nextLevel: next == null ? null : standingLevels[stats.level + 1].name,
        toNext: next == null ? null : next - stats.points,
      );
    }
    return DebriefDone(
      key: const ValueKey<_Part>(_Part.done),
      facts: facts,
      eyebrow: '$day · ${facts.title}',
      celebrate: _celebrate,
      primary: said
          ? 'Next'
          : coachOn
          ? 'Tell your coach how it went'
          : 'Say how it went',
      onPrimary: () => _show(said ? _Part.coach : _Part.feedback),
      onLater: said ? null : _close,
      onClose: _close,
      vitals:
          ref.watch(debriefVitalsProvider(widget.logId)).value ??
          DebriefVitals(
            avgBpm: session.heart?.avgBpm,
            peakBpm: session.heart?.maxBpm,
          ),
      hrMax: profile == null ? null : hrMax(profile.birthYear, now),
      inPounds: inPounds,
      bests: sessionBests(
        session,
        logs,
        nameOf: (String id) => variantName(id) ?? id,
        inPounds: inPounds,
      ),
      medals: view == null
          ? const <MedalAward>[]
          : medalsOf(session, view.medals, logs),
      standing: standing,
      onLanded: _celebrate ? () => unawaited(_landed()) : null,
    );
  }

  DebriefNext? _next(SessionLog session, DateTime now) {
    final List<ScheduledSession> upcoming =
        ref.watch(upcomingSessionsProvider).value ?? const <ScheduledSession>[];
    final Set<String> logged = <String>{
      for (final SessionLog l
          in ref.watch(sessionLogsProvider).value ?? const <SessionLog>[])
        sessionIdOfLog(l),
    };
    final DateTime today = startOfDay(now);
    for (final ScheduledSession s in upcoming) {
      if (startOfDay(s.at).isBefore(today) || logged.contains(s.id)) continue;
      final String when = switch (daysBetween(today, startOfDay(s.at))) {
        0 => 'Today',
        1 => 'Tomorrow',
        _ => DateFormat.EEEE(formatLocale).format(s.at),
      };
      final String time = formatTime(
        s.at,
        alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
      );
      return DebriefNext(
        title: s.plan.title,
        when: '$when, $time · ${s.plan.minutes} min',
        segments: planSegments(s.plan),
      );
    }
    return null;
  }
}

/// [plan] as the step strip draws it: the warm-up, each round's work and
/// rests, the cool-down. A step with no set length (a strength exercise)
/// counts 40 seconds a set, and in a round of timed steps the gentler ones
/// are its rests.
List<TrainStepSegment> planSegments(SessionPlan plan) {
  double seconds(Block b) =>
      (b.duration?.inSeconds ?? (b.sets ?? 1) * 40).toDouble();
  final List<TrainStepSegment> out = <TrainStepSegment>[
    for (final Block b in plan.warmup)
      TrainStepSegment(TrainPhase.warmUp, seconds(b)),
  ];
  for (final BlockGroup g in plan.groups) {
    double hardest = 0;
    for (final Block b in g.blocks) {
      if (b.duration != null && b.target.high > hardest) {
        hardest = b.target.high;
      }
    }
    for (int round = 0; round < g.iterations; round++) {
      for (final Block b in g.blocks) {
        final bool easy =
            b.duration != null && hardest > 0 && b.target.high < hardest;
        out.add(
          TrainStepSegment(
            easy ? TrainPhase.rest : TrainPhase.work,
            seconds(b),
          ),
        );
        final int rest = (b.restSeconds ?? 0) * (b.sets ?? 1);
        if (rest > 0) {
          out.add(TrainStepSegment(TrainPhase.rest, rest.toDouble()));
        }
      }
    }
  }
  return <TrainStepSegment>[
    ...out,
    for (final Block b in plan.cooldown)
      TrainStepSegment(TrainPhase.coolDown, seconds(b)),
  ];
}
