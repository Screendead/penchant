import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/debrief/debrief_words.dart';
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/figures/exercise_figure.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/progress/session_chart.dart';
import 'package:tracker/train/progress/session_words.dart';
import 'package:tracker/train/progress/session_workout_heart.dart';
import 'package:tracker/train/session_heart.dart';
import 'package:tracker/train/ui/train_heart_chart.dart';
import 'package:tracker/train/ui/train_ui.dart';

// The parts of a session's detail, top to bottom.

TextStyle _small(BuildContext context) =>
    DialTypeScale.bodyS.copyWith(color: DialColors.of(context).muted);

TextStyle _body(BuildContext context) =>
    DialTypeScale.body.copyWith(color: Theme.of(context).colorScheme.onSurface);

/// One step of a logged session as the detail lists it. [step] is its index
/// among the session's steps, the one a logged set carries.
class DidStep {
  const DidStep({
    required this.step,
    required this.name,
    required this.phase,
    this.figure,
    this.duration,
    this.rounds = 1,
    this.plannedSets = 1,
    this.hold = false,
    this.eachSide = false,
    this.loaded = false,
    this.loads = const <double>[],
    this.plannedKg,
    this.plannedCount,
    this.pounds = false,
  });

  final int step;
  final String name;
  final TrainPhase phase;
  final String? figure;

  /// A timed step's length; null for one done in sets.
  final Duration? duration;
  final int rounds;
  final int plannedSets;

  /// Its sets are holds, counted in seconds.
  final bool hold;
  final bool eachSide;

  /// Whether its sets carry a load, and the loads the kit can make for it.
  final bool loaded;
  final List<double> loads;
  final double? plannedKg;
  final int? plannedCount;
  final bool pounds;

  bool get timed => duration != null;
}

/// [log]'s steps in order: the warm-up, each group's steps once, the
/// cool-down. Empty when the session it was served as cannot be rebuilt.
List<DidStep> didSteps(SessionLog log, TrainingProfile profile) {
  final SessionPlan? plan = planOfLog(log, profile);
  if (plan == null) return const <DidStep>[];
  final CoachMenu menu = coachMenu(
    Equipment.values.toSet(),
    cardio: profile.cardio,
  );
  final SessionSpec? spec = log.served?.spec;
  final List<StepSpec> steps = spec?.steps ?? const <StepSpec>[];
  final List<DidStep> out = <DidStep>[];
  void add(Block b, TrainPhase phase, int rounds) {
    final int at = out.length;
    final StepSpec? s = at < steps.length ? steps[at] : null;
    final bool logged = log.results.any(
      (SetLog r) => r.step == at && r.kg != null,
    );
    out.add(
      DidStep(
        step: at,
        name: menu[b.variant ?? '']?.name ?? s?.name ?? b.name,
        phase: spec != null && phase == TrainPhase.work
            ? phaseOfStep(spec, at)
            : phase,
        figure: b.figure,
        duration: b.duration,
        rounds: rounds,
        plannedSets: (b.sets ?? 1) * rounds,
        hold: isHold(b.reps),
        eachSide: b.reps?.endsWith('each side') ?? false,
        loaded: b.load != null || b.kg != null || logged,
        loads: loadsFor(b.load, profile.kit),
        plannedKg: b.kg,
        plannedCount: plannedCount(b.reps),
        pounds: profile.liftsInPounds,
      ),
    );
  }

  for (final Block b in plan.warmup) {
    add(b, TrainPhase.warmUp, 1);
  }
  for (final BlockGroup g in plan.groups) {
    for (final Block b in g.blocks) {
      add(b, TrainPhase.work, g.iterations);
    }
  }
  for (final Block b in plan.cooldown) {
    add(b, TrainPhase.coolDown, 1);
  }
  return out;
}

/// Done, ended early or skipped, beside the back button.
class OutcomeTag extends StatelessWidget {
  const OutcomeTag(this.outcome, {super.key});

  final SessionOutcome outcome;

  @override
  Widget build(BuildContext context) => switch (outcome) {
    SessionOutcome.done => TrainTag(
      outcomeWords(outcome),
      icon: const StrokeIcon(DialGlyph.check),
    ),
    SessionOutcome.partial => TrainTag(
      outcomeWords(outcome),
      hue: TrainColors.of(context).sun,
    ),
    SessionOutcome.skipped => TrainTag(outcomeWords(outcome)),
  };
}

class _Block extends StatelessWidget {
  const _Block({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: DialColors.of(context).surface2,
        borderRadius: BorderRadius.circular(DialRadius.tile),
      ),
    ),
  );
}

/// The page's shape while its log loads: still blocks where the figures,
/// the graph and the list will be.
class DetailWaiting extends StatelessWidget {
  const DetailWaiting({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading this session',
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _Block(height: 84),
        SizedBox(height: DialSpace.xl),
        _Block(height: 260),
        SizedBox(height: DialSpace.xl),
        _Block(height: 200),
      ],
    ),
  );
}

/// Time, average and peak; for a session with no heart rate, its time and
/// how many sets were logged.
class DetailFigures extends StatelessWidget {
  const DetailFigures({
    super.key,
    required this.log,
    required this.graph,
    required this.workout,
    required this.hrMax,
  });

  final SessionLog log;
  final SessionGraph? graph;
  final WorkoutSpan? workout;
  final int? hrMax;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final ({int average, int peak, double peakAt})? drawn = graph == null
        ? null
        : heartStats(graph!.readings);
    final int? minutes =
        minutesOf(log) ??
        (workout == null || log.outcome == SessionOutcome.skipped
            ? null
            : spanMinutes(workout!));
    final int? planned = log.served?.minutes;
    final int? average = log.heart?.avgBpm ?? drawn?.average;
    final int? peak = drawn?.peak ?? log.heart?.maxBpm;
    TrainHue? zone(int bpm) =>
        hrMax == null ? null : train.zone(trainZoneOf(bpm / hrMax!));
    final List<Widget> stats = <Widget>[
      if (minutes != null)
        TrainStat(
          label: 'Time',
          value: minutes.toDouble(),
          unit: 'min',
          countFrom: 0,
        )
      else if (planned != null && planned > 0)
        TrainStat(label: 'Planned', value: planned.toDouble(), unit: 'min'),
      if (average != null)
        TrainStat(
          label: 'Average',
          value: average.toDouble(),
          unit: 'bpm',
          hue: zone(average),
          countFrom: 0,
        ),
      if (peak != null)
        TrainStat(
          label: 'Peak',
          value: peak.toDouble(),
          unit: 'bpm',
          hue: zone(peak),
          countFrom: 0,
        ),
      if (average == null && peak == null && log.results.isNotEmpty)
        TrainStat(
          label: log.results.length == 1 ? 'Set' : 'Sets',
          value: log.results.length.toDouble(),
          countFrom: 0,
        ),
    ];
    return stats.isEmpty
        ? const SizedBox.shrink()
        : TrainStatRow(children: stats);
  }
}

/// The graph of the session's heart rate, or plainly why there is none, and
/// a notice for each bound that was broken.
class DetailHeart extends StatelessWidget {
  const DetailHeart({
    super.key,
    required this.log,
    required this.heart,
    required this.graph,
    required this.hrMax,
    required this.did,
    required this.pounds,
    required this.selected,
    required this.onSelect,
    required this.clock,
  });

  final SessionLog log;
  final AsyncValue<WorkoutHeart> heart;
  final SessionGraph? graph;
  final int hrMax;
  final List<DidStep> did;
  final bool pounds;
  final double? selected;
  final ValueChanged<double?> onSelect;
  final String Function(DateTime) clock;

  static const Map<TrainPhase, String> _strengthWords = <TrainPhase, String>{
    TrainPhase.warmUp: 'Warm-up',
    TrainPhase.work: 'Sets',
    TrainPhase.rest: 'Rests',
    TrainPhase.coolDown: 'Cool-down',
  };

  static const Map<TrainPhase, String> _words = <TrainPhase, String>{
    TrainPhase.warmUp: 'Warm-up',
    TrainPhase.work: 'Work',
    TrainPhase.rest: 'Recovery',
    TrainPhase.coolDown: 'Cool-down',
  };

  Widget _missing(BuildContext context, HeartMissing why) {
    const Widget icon = TrainIcon(TrainGlyph.heart);
    final String day = sessionDayWords(log.plannedFor);
    return switch (why) {
      HeartMissing.notOnThisDevice => const TrainNotice(
        icon: icon,
        title: 'The graph is on your iPhone',
        body:
            'Heart rate is read from Health, which lives on the iPhone and '
            'is not copied anywhere else.',
      ),
      HeartMissing.healthSilent => const TrainNotice(
        icon: icon,
        title: 'Health gave no heart rate',
        body:
            'Nothing came back for this session. If Penchant may not read '
            'workouts and heart rate, you can allow it in the Health app, '
            'under Sharing.',
      ),
      HeartMissing.noWorkout => TrainNotice(
        icon: icon,
        title: 'No heart rate for this session',
        body:
            'The graph is drawn from a workout recorded in Health, by a '
            'Watch or another tracker. There is none for $day that fits '
            'this session.',
      ),
      HeartMissing.noReadings => const TrainNotice(
        icon: icon,
        title: 'The workout holds no heart rate',
        body:
            'Health has a workout for this session, but no heart rate was '
            'recorded during it.',
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    final SessionGraph? graph = this.graph;
    final SessionSpec? spec = log.served?.spec;
    final List<HeartMark?> marks = <HeartMark?>[
      for (final BreachRecord b in log.breaches)
        graph == null ? null : markOf(b, graph.spans, graph.readings),
    ];
    final bool strength =
        spec?.kind == SessionKind.strength ||
        did.any((DidStep d) => !d.timed && d.phase == TrainPhase.work);
    final ({int average, int peak, double peakAt})? stats = graph == null
        ? null
        : heartStats(graph.readings);

    final Widget top;
    if (graph != null) {
      top = TrainCard(
        padding: const EdgeInsets.fromLTRB(14, 16, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TrainHeartChart(
              readings: graph.readings,
              hrMax: graph.hrMax,
              spans: <HeartSpan>[for (final StepSpan s in graph.spans) s.span],
              marks: <HeartMark>[...marks.nonNulls],
              stopBpm: graph.stopBpm,
              end: graph.end,
              gap: graph.gap,
              selected: selected,
              phaseWords: strength ? _strengthWords : _words,
              semanticsLabel: heartSummary(
                graph.readings,
                graph.hrMax,
                gap: graph.gap,
                average: log.heart?.avgBpm,
                peak: stats?.peak,
              ),
            ),
            if (graph.spans.isEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Text(
                  'Not shaded by step: this session was logged without a '
                  'record of when each step began.',
                  style: _small(context),
                ),
              ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: TrainZoneBar(
                minutes: heartZoneMinutes(
                  graph.readings,
                  graph.hrMax,
                  gap: graph.gap,
                ),
              ),
            ),
          ],
        ),
      );
    } else if (heart.value?.missing case final HeartMissing why) {
      top = _missing(context, why);
    } else {
      top = Semantics(
        label: 'Reading this session’s heart rate from Health',
        child: const _Block(height: 260),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        top,
        for (final (int i, BreachRecord b) in log.breaches.indexed) ...<Widget>[
          const SizedBox(height: DialSpace.s),
          Builder(
            builder: (BuildContext context) {
              final HeartMark? mark = marks[i];
              final ({double? low, double? high})? range = spec == null
                  ? null
                  : rangeOfStep(spec, b.step, hrMax);
              final Widget notice = TrainNotice(
                icon: TrainIcon(
                  b.kind.heart ? TrainGlyph.heart : TrainGlyph.dumbbell,
                ),
                hue: b.kind == BreachKind.hrStop || !b.kind.heart
                    ? null
                    : train.zone(trainZoneOf(b.value / hrMax)),
                danger: b.kind == BreachKind.hrStop,
                title: breachTitle(
                  b.kind,
                  at: mark == null ? null : clock(graph!.at(mark.seconds)),
                ),
                body: breachBody(
                  b,
                  step: b.step < did.length ? did[b.step].name : 'a step',
                  pounds: pounds,
                  low: range?.low,
                  high: range?.high,
                  stop: authoredStopBpm(spec, hrMax),
                ),
              );
              if (mark == null) return notice;
              final bool on = selected == mark.seconds;
              return Semantics(
                button: true,
                onTapHint: 'show the moment on the graph',
                child: InkWell(
                  borderRadius: BorderRadius.circular(DialRadius.tile),
                  onTap: () => onSelect(on ? null : mark.seconds),
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(DialRadius.tile),
                      border: Border.all(
                        color: on
                            ? theme.colorScheme.onSurface
                            : theme.colorScheme.onSurface.withValues(alpha: 0),
                        width: 1.5,
                      ),
                    ),
                    child: notice,
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

/// What was done, a row for each step. A step done in sets opens to its
/// sets, and each set opens the sheet that fixes it ([onFix], with the set
/// counted from 0); with no [onFix] the rows only tell.
class DetailDid extends StatelessWidget {
  const DetailDid({
    super.key,
    required this.log,
    required this.did,
    required this.onFix,
  });

  final SessionLog log;
  final List<DidStep> did;
  final void Function(DidStep step, int set)? onFix;

  @override
  Widget build(BuildContext context) {
    // How many times the session began each step, when its timeline says.
    final Map<int, int>? begun = log.timeline.isEmpty ? null : <int, int>{};
    for (final StepMark m in log.timeline) {
      if (!m.rest) begun![m.step] = (begun[m.step] ?? 0) + 1;
    }
    return TrainCard(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: TrainRows(
        inset: 72,
        children: <Widget>[
          for (final DidStep d in did)
            _DidRow(
              step: d,
              sets: <SetLog>[
                for (final SetLog r in log.results)
                  if (r.step == d.step) r,
              ],
              feel: log.feedback?.steps
                  .where((StepFeedback f) => f.step == d.step)
                  .firstOrNull
                  ?.feel,
              begun: begun == null ? null : begun[d.step] ?? 0,
              onFix: onFix == null || d.timed
                  ? null
                  : (int set) => onFix!(d, set),
            ),
        ],
      ),
    );
  }
}

class _DidRow extends StatefulWidget {
  const _DidRow({
    required this.step,
    required this.sets,
    required this.feel,
    required this.begun,
    required this.onFix,
  });

  final DidStep step;
  final List<SetLog> sets;
  final StepFeel? feel;
  // Times the session began the step; null when it kept no timeline.
  final int? begun;
  final ValueChanged<int>? onFix;

  @override
  State<_DidRow> createState() => _DidRowState();
}

class _DidRowState extends State<_DidRow> {
  bool _open = false;

  String get _line {
    final DidStep d = widget.step;
    if (d.timed) {
      final String length = lengthWords(d.duration!);
      final int? begun = widget.begun;
      final String? phase = switch (d.phase) {
        TrainPhase.warmUp => 'Warm-up',
        TrainPhase.rest => 'Recovery',
        TrainPhase.coolDown => 'Cool-down',
        TrainPhase.work => null,
      };
      return <String>[
        if (phase != null && phase.toLowerCase() != d.name.toLowerCase()) phase,
        if (d.rounds > 1 && begun != null && begun > 0 && begun < d.rounds)
          '$begun of ${d.rounds} × $length'
        else if (d.rounds > 1)
          '${d.rounds} × $length'
        else
          length,
        if (begun == 0) 'not reached',
      ].join(' · ');
    }
    if (widget.sets.isEmpty && widget.onFix == null) {
      return '${d.plannedSets} '
          '${pluralWord(d.plannedSets, one: 'set', other: 'sets')}';
    }
    return setsLine(widget.sets, pounds: d.pounds, eachSide: d.eachSide);
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    final DialColors dial = DialColors.of(context);
    final DidStep d = widget.step;
    final bool fixes = widget.onFix != null;
    final StepFeel? feel = widget.feel;
    final int shown = widget.sets.length > d.plannedSets
        ? widget.sets.length
        : d.plannedSets;

    final Widget head = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: <Widget>[
          DecoratedBox(
            decoration: BoxDecoration(
              color: dial.surface2,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SizedBox.square(
              dimension: 44,
              child: Center(
                child: d.figure == null
                    ? TrainIcon(
                        d.timed ? TrainGlyph.today : TrainGlyph.dumbbell,
                        size: 22,
                        color: train.phase(d.phase).ink,
                      )
                    : ExerciseFigureFrame(
                        figure: d.figure!,
                        size: 38,
                        accent: train.phase(d.phase).fill,
                      ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  d.name,
                  style: DialTypeScale.label.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                Text(_line, style: _small(context)),
              ],
            ),
          ),
          if (feel != null) ...<Widget>[
            const SizedBox(width: 8),
            TrainTag(
              stepFeelWord(feel),
              hue: switch (feel) {
                StepFeel.easy => train.tide,
                StepFeel.right => null,
                StepFeel.hard || StepFeel.pain => train.flare,
              },
              filled: feel == StepFeel.pain,
            ),
          ],
          if (fixes) ...<Widget>[
            const SizedBox(width: 4),
            AnimatedRotation(
              turns: _open ? 0.5 : 0,
              duration: trainDuration(context, TrainMotion.inboxResolve),
              curve: DialMotion.travel,
              child: StrokeIcon(DialGlyph.down, size: 18, color: dial.muted),
            ),
          ],
        ],
      ),
    );
    if (!fixes) return head;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          button: true,
          expanded: _open,
          child: InkWell(
            onTap: () => setState(() => _open = !_open),
            child: head,
          ),
        ),
        AnimatedSize(
          duration: trainDuration(context, TrainMotion.inboxResolve),
          curve: DialMotion.travel,
          alignment: Alignment.topCenter,
          child: !_open
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.fromLTRB(72, 0, 8, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (int i = 0; i < shown; i++)
                        _SetRow(
                          number: i + 1,
                          set: i < widget.sets.length ? widget.sets[i] : null,
                          pounds: d.pounds,
                          onTap: () => widget.onFix!(i),
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

class _SetRow extends StatelessWidget {
  const _SetRow({
    required this.number,
    required this.set,
    required this.pounds,
    required this.onTap,
  });

  final int number;
  final SetLog? set;
  final bool pounds;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final SetLog? set = this.set;
    return Semantics(
      button: true,
      label:
          'Set $number: '
          '${set == null ? 'not logged' : setWords(set, pounds: pounds)}',
      hint: set == null ? 'Add it' : 'Correct it',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Row(
              children: <Widget>[
                Text(
                  'Set $number',
                  style: DialTypeScale.bodyS.copyWith(color: dial.muted),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    set == null ? 'Not logged' : setWords(set, pounds: pounds),
                    style: DialTypeScale.label.copyWith(
                      color: set == null
                          ? dial.muted
                          : theme.colorScheme.onSurface,
                      fontWeight: set == null ? FontWeight.w500 : null,
                    ),
                  ),
                ),
                StrokeIcon(
                  set == null ? DialGlyph.plus : DialGlyph.pencil,
                  size: 18,
                  color: dial.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What the person said of the session, with the way to change it.
class DetailSaid extends StatelessWidget {
  const DetailSaid({super.key, required this.log, required this.onChange});

  final SessionLog log;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final SessionFeedback? f = log.feedback;
    final List<Widget> tags = <Widget>[
      if (f?.load case final LoadFeel load)
        TrainTag(
          loadFeelWord(load),
          hue: switch (load) {
            LoadFeel.easy => train.tide,
            LoadFeel.right => train.leaf,
            LoadFeel.hard => train.flare,
          },
        ),
      if (f?.enjoy case final int enjoy)
        TrainTag(
          'Enjoyed it: $enjoy of 5',
          hue: enjoy >= 4
              ? train.leaf
              : enjoy <= 2
              ? train.sun
              : null,
        ),
      if (f != null && f.pain.isNotEmpty)
        TrainTag(
          'Hurt: ${f.pain.toSet().map((PainArea p) => painAreaWord(p).toLowerCase()).join(', ')}',
          hue: train.flare,
        ),
      if (f != null && f.blockers.isNotEmpty)
        TrainTag(
          'In the way: ${f.blockers.toSet().map((Blocker b) => blockerWord(b).toLowerCase()).join(', ')}',
          hue: train.sun,
        ),
      if (f?.next case final NextWish next)
        TrainTag('Next time: ${nextWishWord(next).toLowerCase()}'),
      if (log.effort case final int effort) TrainTag('Effort: $effort of 20'),
      if (log.feltAfter case final Felt felt)
        TrainTag('Afterwards: ${feltWords(felt)}'),
      if (log.feltNextDay case final Felt felt)
        TrainTag('Next day: ${feltWords(felt)}'),
    ];
    final String? note = log.note?.trim();
    final bool any = tags.isNotEmpty || (note != null && note.isNotEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TrainSectionLabel(
          'What you said',
          trailing: TrainButton(
            label: any ? 'Change' : 'Add',
            kind: TrainButtonKind.quiet,
            expand: false,
            onPressed: onChange,
          ),
        ),
        TrainCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (!any)
                Text(
                  'Nothing yet. A few taps on how it went are sent to your '
                  'coach with the session.',
                  style: _small(context),
                ),
              if (tags.isNotEmpty)
                Wrap(spacing: 8, runSpacing: 8, children: tags),
              if (note != null && note.isNotEmpty) ...<Widget>[
                if (tags.isNotEmpty) const SizedBox(height: 12),
                Text(note, style: _body(context)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// One thing the coach changed. With [was] and [now] it reads as the old
/// value struck through beside the new; with only [what], as a line.
class TrainChangeRow extends StatelessWidget {
  const TrainChangeRow(this.what, {super.key, this.was, this.now});

  final String what;
  final String? was;
  final String? now;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final bool stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final Widget name = Text(
      what,
      style: DialTypeScale.label.copyWith(
        fontSize: 14,
        color: theme.colorScheme.onSurface,
      ),
    );
    final List<Widget> values = <Widget>[
      if (was != null)
        Text(
          was!,
          style: DialTypeScale.bodyS.copyWith(
            color: dial.muted,
            decoration: TextDecoration.lineThrough,
          ),
        ),
      if (now != null)
        Text(
          now!,
          style: DialTypeScale.label.copyWith(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurface,
          ),
        ),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: dial.surface2,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: <Widget>[
            TrainIcon(TrainGlyph.swap, size: 16, color: dial.muted),
            const SizedBox(width: 8),
            Expanded(
              child: stacked && values.isNotEmpty
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        name,
                        Wrap(spacing: 8, children: values),
                      ],
                    )
                  : name,
            ),
            if (!stacked)
              for (final Widget v in values) ...<Widget>[
                const SizedBox(width: 8),
                v,
              ],
          ],
        ),
      ),
    );
  }
}

/// The coach's words after the session, and what it changed.
class DetailDebrief extends StatelessWidget {
  const DetailDebrief({super.key, required this.message});

  final CoachMessage message;

  @override
  Widget build(BuildContext context) {
    final List<String> changes = <String>[
      for (final ActionOutcome o in message.outcomes)
        if (o.applied && o.summary != null) o.summary!,
    ];
    final String? text = message.text?.trim();
    return TrainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (text != null && text.isNotEmpty)
            Text(text, style: _body(context)),
          for (final (int i, String change) in changes.indexed) ...<Widget>[
            SizedBox(height: i == 0 ? 12 : 6),
            TrainChangeRow(change),
          ],
        ],
      ),
    );
  }
}
