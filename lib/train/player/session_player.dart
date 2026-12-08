import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/figures/exercise_figure.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/player_effects.dart';
import 'package:tracker/train/player/session_run.dart';
import 'package:tracker/train/widgets/train_words.dart';
import 'package:tracker/widgets/circle_button.dart';

/// The last reps and load done of a variant, to fill a set in with.
typedef LastSet = ({int? reps, double? kg});

/// What the player hands back: how far the session went and its sets.
typedef PlayerResult = ({SessionOutcome outcome, List<SetLog> results});

/// Today's session, one step at a time: the figure doing it, how to do it, a
/// countdown for timed steps and rests, Done for strength sets, each set's
/// reps and load filled in from last time. Pops [SessionOutcome.done] at the
/// end, [SessionOutcome.partial] when ended early, and null when left without
/// logging; [onResults] gets the sets first.
class SessionPlayerPage extends StatefulWidget {
  const SessionPlayerPage({
    super.key,
    required this.plan,
    this.hrMax,
    this.now,
    this.effects = const PlayerEffects(),
    this.lastSets = const <String, LastSet>{},
    this.inPounds = false,
    this.onResults,
  });

  final SessionPlan plan;

  /// For heart-rate targets in beats per minute.
  final int? hrMax;

  /// The clock every timer reads; [clock.now] when null.
  final DateTime Function()? now;
  final PlayerEffects effects;

  /// By variant id: what was done last time, which fills each set in.
  final Map<String, LastSet> lastSets;

  /// Loads shown in pounds; results are kilograms either way.
  final bool inPounds;

  /// The sets confirmed with Done and the holds timed, in order, at most
  /// [maxSetResults]; called before the page pops an outcome.
  final ValueChanged<List<SetLog>>? onResults;

  static const String repsLabel = 'Reps';
  static String setDoneLine(int set) => 'Set $set: as done';
  static const String fewerReps = 'One rep fewer';
  static const String moreReps = 'One rep more';
  static const String lighter = 'Lighter';
  static const String heavier = 'Heavier';

  static const String startLabel = 'Start';
  static const String doneLabel = 'Done';
  static const String skipRestLabel = 'Skip rest';
  static const String addRestLabel = '+15 s';
  static const String endEarlyLabel = 'End early';
  static const String logLabel = 'Log it';
  static const String howToLabel = 'How to do it';
  static const String restTitle = 'Rest';
  static const String upNext = 'Up next';
  static const String getReady = 'Get ready';
  static const String pausedLabel = 'Paused';
  static const String finishedTitle = 'Session done';
  static const String closeTooltip = 'Close';
  static const String pauseTooltip = 'Pause';
  static const String resumeTooltip = 'Resume';
  static const String previousTooltip = 'Previous step';
  static const String nextTooltip = 'Next step';
  static const String leaveTitle = 'Leave this session?';
  static const String leaveLog = 'Log what I did';
  static const String leaveDiscard = 'Leave without logging';
  static const String leaveStay = 'Keep going';

  static Future<PlayerResult?> open(
    BuildContext context, {
    required SessionPlan plan,
    int? hrMax,
    Map<String, LastSet> lastSets = const <String, LastSet>{},
    bool inPounds = false,
  }) async {
    List<SetLog> results = const <SetLog>[];
    final SessionOutcome? outcome = await Navigator.of(context)
        .push<SessionOutcome>(
          MaterialPageRoute<SessionOutcome>(
            fullscreenDialog: true,
            builder: (BuildContext context) => SessionPlayerPage(
              plan: plan,
              hrMax: hrMax,
              lastSets: lastSets,
              inPounds: inPounds,
              onResults: (List<SetLog> r) => results = r,
            ),
          ),
        );
    return outcome == null ? null : (outcome: outcome, results: results);
  }

  @override
  State<SessionPlayerPage> createState() => _SessionPlayerPageState();
}

typedef _Shown = ({
  int index,
  PlayerPhase phase,
  bool paused,
  int? seconds,
  int elapsed,
});

class _SessionPlayerPageState extends State<SessionPlayerPage>
    with WidgetsBindingObserver {
  late final SessionRun _run = SessionRun(
    playerSteps(widget.plan),
    now: widget.now ?? clock.now,
  );
  Timer? _timer;
  late _Shown _shown;
  bool _howToOpen = true;

  // By player step index: each set as filled in, and those confirmed.
  final Map<int, SetLog> _sets = <int, SetLog>{};
  final Set<int> _confirmed = <int>{};
  final Set<int> _passed = <int>{};

  @override
  void initState() {
    super.initState();
    _shown = _snapshot();
    WidgetsBinding.instance.addObserver(this);
    widget.effects.keepAwake(true);
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    widget.effects.keepAwake(false);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  _Shown _snapshot() {
    final Duration? left = _run.remaining;
    return (
      index: _run.index,
      phase: _run.phase,
      paused: _run.paused,
      seconds: left == null ? null : (left.inMilliseconds + 999) ~/ 1000,
      elapsed: _run.elapsed.inSeconds,
    );
  }

  // Ticks only while something counts; repaints only when what is shown
  // changes, so a stopped clock schedules no frames.
  void _refresh() {
    _run.tick();
    final _Shown before = _shown;
    final _Shown now = _snapshot();
    if (now == before) return;
    final int reached = _run.finished ? _run.steps.length : now.index;
    for (int i = before.index; i < reached; i++) {
      if (!_passed.contains(i)) _holdDone(i, _run.steps[i].duration);
    }
    final bool moved = now.index != before.index || now.phase != before.phase;
    if (moved) {
      widget.effects.transition();
    } else if (!now.paused &&
        now.seconds != before.seconds &&
        (now.seconds ?? 0) >= 1 &&
        (now.seconds ?? 0) <= 3 &&
        (now.phase == PlayerPhase.running || now.phase == PlayerPhase.leadIn)) {
      widget.effects.countdown();
    }
    if (_run.finished) {
      _timer?.cancel();
      _timer = null;
    }
    setState(() => _shown = now);
  }

  void _act(void Function() action) {
    action();
    if (_run.started && !_run.finished) {
      _timer ??= Timer.periodic(
        const Duration(milliseconds: 200),
        (_) => _refresh(),
      );
    }
    _refresh();
  }

  // A hold timed to [held]; none for a lead-in skipped through.
  void _holdDone(int i, Duration? held) {
    final PlayerStep step = _run.steps[i];
    if (!step.recordable || step.kind != PlayerStepKind.timed) return;
    if (_confirmed.contains(i) || held == null || held.inSeconds < 1) return;
    _sets[i] = SetLog(step: step.stepIndex!, seconds: held.inSeconds);
    _confirmed.add(i);
  }

  // Next during a hold keeps the seconds held so far; in its lead-in, none.
  void _next() {
    final PlayerStep step = _run.step;
    if (_run.phase == PlayerPhase.running && step.duration != null) {
      final Duration left = _run.remaining ?? Duration.zero;
      _holdDone(_run.index, step.duration! - left);
    }
    _passed.add(_run.index);
    _run.next();
  }

  // Back to a hold times it afresh.
  void _previous() {
    _run.previous();
    for (int i = _run.index; i < _run.steps.length; i++) {
      if (_run.steps[i].kind != PlayerStepKind.timed) continue;
      _passed.remove(i);
      if (_confirmed.remove(i)) _sets.remove(i);
    }
  }

  void _setDone() {
    final int i = _run.index;
    if (_run.step.recordable) {
      _sets[i] = _draft(i);
      _confirmed.add(i);
    }
    _run.done();
  }

  bool _weighted(Block b) => b.needs.any(
    (Equipment e) =>
        e == Equipment.dumbbells ||
        e == Equipment.kettlebell ||
        e == Equipment.gym,
  );

  static final RegExp _firstNumber = RegExp(r'\d+');

  // A set as filled in: its own entry, else this block's last set today,
  // else the variant's last time, else the bottom of its rep range.
  SetLog _draft(int i) {
    final SetLog? had = _sets[i];
    if (had != null) return had;
    final PlayerStep step = _run.steps[i];
    for (int j = i - 1; j >= 0; j--) {
      if (_run.steps[j].stepIndex == step.stepIndex && _confirmed.contains(j)) {
        final SetLog before = _sets[j]!;
        if (before.reps != null) {
          return SetLog(
            step: step.stepIndex!,
            reps: before.reps,
            kg: before.kg,
          );
        }
      }
    }
    final LastSet? last = widget.lastSets[step.block.variant];
    final int reps =
        last?.reps ??
        int.tryParse(_firstNumber.stringMatch(step.block.reps ?? '') ?? '') ??
        10;
    return SetLog(
      step: step.stepIndex!,
      reps: reps,
      kg: _weighted(step.block) ? last?.kg : null,
    );
  }

  void _edit(int i, SetLog to) => setState(() => _sets[i] = to);

  void _pop(SessionOutcome? outcome) {
    if (outcome != null) {
      widget.onResults?.call(
        <SetLog>[
          for (final int i in _confirmed.toList()..sort()) _sets[i]!,
        ].take(maxSetResults).toList(),
      );
    }
    Navigator.of(context).pop(outcome);
  }

  Future<void> _close() async {
    if (!_run.started) {
      Navigator.of(context).pop();
      return;
    }
    if (_run.finished) {
      _pop(SessionOutcome.done);
      return;
    }
    final SessionOutcome? choice = await showDialog<SessionOutcome?>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text(SessionPlayerPage.leaveTitle),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(SessionOutcome.skipped),
            child: const Text(SessionPlayerPage.leaveDiscard),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(SessionPlayerPage.leaveStay),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(SessionOutcome.partial),
            child: const Text(SessionPlayerPage.leaveLog),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    _pop(choice == SessionOutcome.skipped ? null : SessionOutcome.partial);
  }

  void _endEarly() {
    _run.finish();
    _pop(SessionOutcome.partial);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);

    if (_run.steps.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(widget.plan.title)),
        body: const SizedBox.shrink(),
      );
    }

    final Widget top = MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.4,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          DialSpace.xs,
          DialSpace.xs,
          DialSpace.xs,
          DialSpace.xs,
        ),
        child: Row(
          children: <Widget>[
            CircleButton(
              icon: DialGlyph.close,
              tooltip: SessionPlayerPage.closeTooltip,
              onPressed: _close,
            ),
            const SizedBox(width: DialSpace.xs),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    widget.plan.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  Text(
                    _clock(_run.elapsed),
                    style: type.monoS.copyWith(color: colors.muted),
                  ),
                ],
              ),
            ),
            // Timed steps pause from the main button; a set or rest keeps
            // its own buttons there.
            if (_run.started &&
                !_run.finished &&
                !_run.paused &&
                _run.step.kind != PlayerStepKind.timed) ...<Widget>[
              CircleButton(
                icon: DialGlyph.pause,
                tooltip: SessionPlayerPage.pauseTooltip,
                onPressed: () => _act(_run.pause),
              ),
              const SizedBox(width: DialSpace.xxs),
            ],
            if (_run.started && !_run.finished)
              TextButton(
                onPressed: _endEarly,
                child: const Text(SessionPlayerPage.endEarlyLabel),
              ),
          ],
        ),
      ),
    );

    final Widget progress = Padding(
      padding: const EdgeInsets.symmetric(horizontal: DialSpace.gutter),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(DialRadius.pill),
        child: LinearProgressIndicator(
          value: _run.progress,
          minHeight: 4,
          backgroundColor: colors.line,
          semanticsLabel:
              'Step ${math.min(_run.index + 1, _run.steps.length)} of '
              '${_run.steps.length}',
        ),
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            top,
            progress,
            Expanded(
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints box) {
                  final bool wide = box.maxWidth >= 700;
                  if (wide) {
                    final double ring = math.min(
                      math.min(box.maxWidth * 0.38, 420),
                      box.maxHeight - 160,
                    );
                    return Row(
                      children: <Widget>[
                        Expanded(
                          child: Center(
                            child: _Dial(run: _run, size: math.max(ring, 200)),
                          ),
                        ),
                        Expanded(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(
                              0,
                              DialSpace.xxl,
                              DialSpace.xxl,
                              DialSpace.xxl,
                            ),
                            child: _details(context),
                          ),
                        ),
                      ],
                    );
                  }
                  final bool bigText =
                      MediaQuery.textScalerOf(context).scale(10) > 13;
                  final double ring = math.min(
                    box.maxWidth * (bigText ? 0.56 : 0.72),
                    300,
                  );
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(
                      DialSpace.gutter,
                      DialSpace.l,
                      DialSpace.gutter,
                      DialSpace.l,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Center(
                          child: _Dial(run: _run, size: ring),
                        ),
                        const SizedBox(height: DialSpace.l),
                        _details(context),
                      ],
                    ),
                  );
                },
              ),
            ),
            _controls(context),
          ],
        ),
      ),
    );
  }

  Widget _details(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final PlayerStep step = _run.step;
    final bool rest = step.kind == PlayerStepKind.rest;
    // A rest shows what comes after it, to get ready for.
    final PlayerStep? next = _run.nextStep;
    final PlayerStep shownStep = rest && next != null ? next : step;
    final Block block = shownStep.block;
    final TextStyle eyebrow = theme.textTheme.labelMedium!.copyWith(
      color: colors.muted,
    );

    if (_run.finished) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text(SessionPlayerPage.finishedTitle, style: type.displayL),
          ),
          const SizedBox(height: DialSpace.xs),
          Text(
            '${widget.plan.title} · ${_clock(_run.elapsed)}',
            style: theme.textTheme.bodyLarge!.copyWith(color: colors.muted),
          ),
        ],
      );
    }

    final String? dose = rest ? null : _dose(step);
    final String? upNext = _nextLine(rest ? _after(next) : next);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          <String>[
            if (_run.paused) SessionPlayerPage.pausedLabel,
            if (rest)
              SessionPlayerPage.upNext
            else if (_stepLabel(step, withSet: step.kind != PlayerStepKind.set)
                case final String label when label != _name(block))
              label,
          ].join(' · '),
          style: eyebrow,
        ),
        const SizedBox(height: DialSpace.xxs),
        Semantics(
          header: true,
          child: Text(_name(block), style: type.displayL),
        ),
        if (rest && next != null)
          if (_stepLabel(next) case final String label)
            Text(
              label,
              style: theme.textTheme.bodyLarge!.copyWith(color: colors.muted),
            ),
        if (dose != null) ...<Widget>[
          const SizedBox(height: DialSpace.xs),
          Text(dose, style: theme.textTheme.bodyLarge),
        ],
        ?_entry(context),
        if (block.cue case final String cue) ...<Widget>[
          const SizedBox(height: DialSpace.xs),
          Text(
            cue,
            style: theme.textTheme.bodyMedium!.copyWith(color: colors.muted),
          ),
        ],
        if (block.howTo.isNotEmpty) ...<Widget>[
          const SizedBox(height: DialSpace.m),
          _HowTo(
            steps: block.howTo,
            open: _howToOpen,
            onToggle: () => setState(() => _howToOpen = !_howToOpen),
          ),
        ],
        if (upNext != null) ...<Widget>[
          const SizedBox(height: DialSpace.m),
          Text(upNext, style: eyebrow),
        ],
      ],
    );
  }

  // The set being done, or during its rest the set just done: reps and
  // load to confirm or correct.
  Widget? _entry(BuildContext context) {
    if (_run.finished || !_run.started) return null;
    final int i = _run.step.kind == PlayerStepKind.rest
        ? _run.index - 1
        : _run.index;
    if (i < 0) return null;
    final PlayerStep step = _run.steps[i];
    if (!step.recordable || step.kind != PlayerStepKind.set) return null;
    if (_run.step.kind == PlayerStepKind.rest && !_confirmed.contains(i)) {
      return null;
    }
    final SetLog set = _draft(i);
    final bool pounds = widget.inPounds;
    final String unit = pounds ? 'lb' : 'kg';
    final double stepBy = pounds ? 5 : 2.5;
    double? shown(double? kg) =>
        kg == null ? null : ((pounds ? kg / kgPerPound : kg) * 2).round() / 2;
    double stored(double v) => pounds ? v * kgPerPound : v;
    final double? load = shown(set.kg);
    return Padding(
      padding: const EdgeInsets.only(top: DialSpace.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (_run.step.kind == PlayerStepKind.rest)
            Padding(
              padding: const EdgeInsets.only(bottom: DialSpace.xs),
              child: Text(
                SessionPlayerPage.setDoneLine(step.set ?? 1),
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                  color: DialColors.of(context).muted,
                ),
              ),
            ),
          Wrap(
            spacing: DialSpace.l,
            runSpacing: DialSpace.s,
            children: <Widget>[
              _Stepper(
                label: SessionPlayerPage.repsLabel,
                lessTip: SessionPlayerPage.fewerReps,
                moreTip: SessionPlayerPage.moreReps,
                value: '${set.reps ?? 0}',
                onLess: (set.reps ?? 0) <= 0
                    ? null
                    : () => _edit(
                        i,
                        SetLog(
                          step: set.step,
                          reps: (set.reps ?? 0) - 1,
                          kg: set.kg,
                        ),
                      ),
                onMore: (set.reps ?? 0) >= 500
                    ? null
                    : () => _edit(
                        i,
                        SetLog(
                          step: set.step,
                          reps: (set.reps ?? 0) + 1,
                          kg: set.kg,
                        ),
                      ),
              ),
              if (_weighted(step.block))
                _Stepper(
                  label: unit,
                  lessTip: SessionPlayerPage.lighter,
                  moreTip: SessionPlayerPage.heavier,
                  value: load == null ? '–' : _weight(load),
                  onLess: load == null || load <= 0
                      ? null
                      : () => _edit(
                          i,
                          SetLog(
                            step: set.step,
                            reps: set.reps,
                            kg: load - stepBy <= 0
                                ? null
                                : stored(load - stepBy),
                          ),
                        ),
                  onMore: () => _edit(
                    i,
                    SetLog(
                      step: set.step,
                      reps: set.reps,
                      kg: stored((load ?? 0) + stepBy),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _controls(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final PlayerStep step = _run.step;
    final Widget primary;
    if (!_run.started) {
      primary = FilledButton(
        onPressed: () => _act(_run.start),
        child: const Text(SessionPlayerPage.startLabel),
      );
    } else if (_run.finished) {
      primary = FilledButton(
        onPressed: () => _pop(SessionOutcome.done),
        child: const Text(SessionPlayerPage.logLabel),
      );
    } else if (_run.paused) {
      // Done and the countdowns wait while paused, so Resume is the way on.
      primary = FilledButton(
        onPressed: () => _act(_run.resume),
        child: const Text(SessionPlayerPage.resumeTooltip),
      );
    } else if (_run.phase == PlayerPhase.waiting) {
      primary = FilledButton(
        onPressed: () => _act(_setDone),
        child: const Text(SessionPlayerPage.doneLabel),
      );
    } else if (step.kind == PlayerStepKind.rest) {
      primary = Row(
        children: <Widget>[
          Expanded(
            flex: 2,
            child: OutlinedButton(
              onPressed: () => _act(_run.addRest),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(SessionPlayerPage.addRestLabel, maxLines: 1),
              ),
            ),
          ),
          const SizedBox(width: DialSpace.xs),
          Expanded(
            flex: 3,
            child: FilledButton(
              onPressed: () => _act(_next),
              child: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(SessionPlayerPage.skipRestLabel, maxLines: 1),
              ),
            ),
          ),
        ],
      );
    } else {
      primary = FilledButton(
        onPressed: () => _act(_run.pause),
        child: const Text(SessionPlayerPage.pauseTooltip),
      );
    }
    final bool stepping = _run.started && !_run.finished;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: colors.line)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          DialSpace.m,
          DialSpace.s,
          DialSpace.m,
          DialSpace.s,
        ),
        child: Row(
          children: <Widget>[
            if (stepping)
              CircleButton(
                icon: DialGlyph.left,
                tooltip: SessionPlayerPage.previousTooltip,
                onPressed: _run.index == 0 ? null : () => _act(_previous),
              ),
            if (stepping) const SizedBox(width: DialSpace.s),
            Expanded(child: primary),
            if (stepping) const SizedBox(width: DialSpace.s),
            if (stepping)
              CircleButton(
                icon: DialGlyph.right,
                tooltip: SessionPlayerPage.nextTooltip,
                onPressed: () => _act(_next),
              ),
          ],
        ),
      ),
    );
  }

  String? _dose(PlayerStep step) {
    final Block b = step.block;
    final ({String before, String figure, String after}) t = targetWords(
      b.target,
      hrMax: widget.hrMax,
    );
    final String target = '${t.before}${t.figure}${t.after}';
    final String amount = switch (step.kind) {
      PlayerStepKind.timed => durationWords(step.duration!),
      PlayerStepKind.set => _reps(b.reps),
      PlayerStepKind.rest => '',
    };
    final String out = <String>[
      if (amount.isNotEmpty) amount,
      if (target.isNotEmpty) target,
    ].join(' · ');
    return out.isEmpty ? null : out;
  }

  // A rest's next step is the one after the step it leads to, for "then".
  PlayerStep? _after(PlayerStep? step) {
    if (step == null) return null;
    final int i = _run.steps.indexOf(step);
    return i >= 0 && i + 1 < _run.steps.length ? _run.steps[i + 1] : null;
  }

  String? _nextLine(PlayerStep? next) {
    if (next == null) return 'Last step';
    if (next.kind == PlayerStepKind.rest) {
      return 'Then: rest ${durationWords(next.duration!)}';
    }
    final String? label = _stepLabel(next);
    return 'Then: ${_name(next.block)}${label == null ? '' : ', ${label.toLowerCase()}'}';
  }
}

String _clock(Duration d) {
  final int s = d.inSeconds;
  final String ss = (s % 60).toString().padLeft(2, '0');
  if (s >= 3600) {
    final String mm = ((s ~/ 60) % 60).toString().padLeft(2, '0');
    return '${s ~/ 3600}:$mm:$ss';
  }
  return '${s ~/ 60}:$ss';
}

final RegExp _setsSuffix = RegExp(r'\s+\d+×.*$');

String _name(Block b) =>
    b.sets == null ? b.name : b.name.replaceFirst(_setsSuffix, '');

String _reps(String? reps) {
  if (reps == null || reps.isEmpty) return '';
  if (reps.endsWith(' each side')) {
    return '${reps.replaceFirst(' each side', '')} reps each side';
  }
  return '$reps reps';
}

String? _stepLabel(PlayerStep step, {bool withSet = true}) {
  final List<String> parts = <String>[
    if (step.section.isNotEmpty) step.section,
    if (step.set case final int set when withSet) 'Set $set of ${step.sets}',
    if (step.side case final int side) 'Side $side of 2',
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

// The figure inside a ring: a countdown's time gone, or a strength block's
// sets done, with the time or set below.
class _Dial extends StatelessWidget {
  const _Dial({required this.run, required this.size});

  final SessionRun run;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final PlayerStep step = run.step;
    final bool rest = step.kind == PlayerStepKind.rest;
    final PlayerStep shown = rest && run.nextStep != null
        ? run.nextStep!
        : step;
    final bool still = MediaQuery.disableAnimationsOf(context);

    final double sweep;
    int segments = 1;
    int filled = 0;
    if (run.finished) {
      sweep = 1;
    } else if (step.kind == PlayerStepKind.set) {
      segments = step.sets ?? 1;
      filled = (step.set ?? 1) - 1;
      sweep = 0;
    } else {
      sweep = run.stepDone;
    }

    final Duration? left = run.remaining;
    final String big;
    final String? small;
    if (run.finished) {
      big = _clock(run.elapsed);
      small = null;
    } else if (!run.started) {
      big = step.duration != null ? _clock(step.duration!) : '';
      small = null;
    } else if (run.phase == PlayerPhase.leadIn && left != null) {
      big = '${(left.inMilliseconds + 999) ~/ 1000}';
      small = SessionPlayerPage.getReady;
    } else if (left != null) {
      big = _clock(Duration(seconds: (left.inMilliseconds + 999) ~/ 1000));
      small = rest ? SessionPlayerPage.restTitle : null;
    } else if (step.set case final int set) {
      big = '$set/${step.sets}';
      small = 'Set';
    } else {
      big = '';
      small = null;
    }

    final Color fill = rest
        ? theme.colorScheme.onSurfaceVariant
        : theme.colorScheme.primary;
    final String label = <String>[?small, if (big.isNotEmpty) big].join(' ');

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox.square(
          dimension: size,
          child: CustomPaint(
            painter: _RingPainter(
              sweep: sweep,
              segments: segments,
              filled: filled,
              track: colors.line,
              fill: fill,
              width: math.max(6, size / 36),
            ),
            child: Center(
              child: ExerciseFigure(
                key: ValueKey<String>(shown.block.figure ?? 'generic'),
                figure: shown.block.figure ?? 'generic',
                size: size * 0.62,
                animate: !still && !rest && run.started && !run.paused,
              ),
            ),
          ),
        ),
        if (big.isNotEmpty) ...<Widget>[
          const SizedBox(height: DialSpace.s),
          Semantics(
            liveRegion: true,
            label: label,
            child: ExcludeSemantics(
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.4,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (small != null)
                      Text(
                        small,
                        style: theme.textTheme.labelMedium!.copyWith(
                          color: colors.muted,
                        ),
                      ),
                    Text(
                      big,
                      style: type.monoXL.copyWith(
                        fontSize: 56,
                        height: 1.05,
                        color: run.paused ? colors.muted : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.sweep,
    required this.segments,
    required this.filled,
    required this.track,
    required this.fill,
    required this.width,
  });

  final double sweep;
  final int segments;
  final int filled;
  final Color track;
  final Color fill;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = (Offset.zero & size).deflate(width / 2);
    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;
    const double start = -math.pi / 2;
    if (segments <= 1) {
      canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = track);
      if (sweep > 0) {
        canvas.drawArc(
          rect,
          start,
          math.pi * 2 * sweep,
          false,
          paint..color = fill,
        );
      }
      return;
    }
    // One arc per set, a gap between each, the done ones filled.
    final double gap = math.min(0.18, math.pi / segments / 2);
    final double each = math.pi * 2 / segments;
    for (int i = 0; i < segments; i++) {
      canvas.drawArc(
        rect,
        start + i * each + gap / 2,
        each - gap,
        false,
        paint..color = i < filled ? fill : track,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.sweep != sweep ||
      old.segments != segments ||
      old.filled != filled ||
      old.track != track ||
      old.fill != fill ||
      old.width != width;
}

// The numbered steps, folded away under their heading on a tap.
class _HowTo extends StatelessWidget {
  const _HowTo({
    required this.steps,
    required this.open,
    required this.onToggle,
  });

  final List<String> steps;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface2,
        borderRadius: BorderRadius.circular(DialRadius.tile),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            button: true,
            expanded: open,
            child: InkWell(
              borderRadius: BorderRadius.circular(DialRadius.tile),
              onTap: onToggle,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: DialSize.minTapTarget,
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          SessionPlayerPage.howToLabel,
                          style: theme.textTheme.labelLarge,
                        ),
                      ),
                      ExcludeSemantics(
                        child: AnimatedRotation(
                          turns: open ? 0.5 : 0,
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 200),
                          child: StrokeIcon(
                            DialGlyph.down,
                            size: 18,
                            color: colors.muted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (int i = 0; i < steps.length; i++)
                    Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          SizedBox(
                            width: 22,
                            child: Text(
                              '${i + 1}',
                              style: type.monoM.copyWith(
                                fontSize: 14,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              steps[i],
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

String _weight(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// A count with a button either side, for a set's reps or load.
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.lessTip,
    required this.moreTip,
    required this.value,
    required this.onLess,
    required this.onMore,
  });

  final String label;
  final String lessTip;
  final String moreTip;
  final String value;
  final VoidCallback? onLess;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final DialType type = DialType.of(context);
    return Semantics(
      label: label,
      value: value,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ExcludeSemantics(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium!.copyWith(
                color: DialColors.of(context).muted,
              ),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              CircleButton(
                icon: DialGlyph.minus,
                tooltip: lessTip,
                onPressed: onLess,
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 56),
                child: ExcludeSemantics(
                  child: Text(
                    value,
                    textAlign: TextAlign.center,
                    style: type.monoS.copyWith(
                      fontSize: 24,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
              CircleButton(
                icon: DialGlyph.plus,
                tooltip: moreTip,
                onPressed: onMore,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
