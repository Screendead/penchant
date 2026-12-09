import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/figures/exercise_figure.dart';
import 'package:tracker/train/ui/train_ui.dart';

import 'mock_charts.dart';

// The Train 2 player, drawn still at four moments. Layout only: no clock, no
// run. The real player is built to these.

// Seven exercises of three sets: 42 minutes.
const List<TrainStepSegment> mockStrengthSteps = <TrainStepSegment>[
  TrainStepSegment(TrainPhase.warmUp, 300),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 54),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 54),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 68),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 54),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 54),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 68),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 54),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 54),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 68),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 54),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 54),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 68),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 54),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 54),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 68),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 54),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 54),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 68),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 54),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.rest, 54),
  TrainStepSegment(TrainPhase.work, 40),
  TrainStepSegment(TrainPhase.coolDown, 240),
];

const List<TrainStepSegment> mockIntervalSteps = <TrainStepSegment>[
  TrainStepSegment(TrainPhase.warmUp, 600),
  TrainStepSegment(TrainPhase.work, 240),
  TrainStepSegment(TrainPhase.rest, 180),
  TrainStepSegment(TrainPhase.work, 240),
  TrainStepSegment(TrainPhase.rest, 180),
  TrainStepSegment(TrainPhase.work, 240),
  TrainStepSegment(TrainPhase.rest, 180),
  TrainStepSegment(TrainPhase.work, 240),
  TrainStepSegment(TrainPhase.coolDown, 480),
];

// A figure with its working limbs in the phase's hue. Until ExerciseFigure
// takes an accent colour, the mocks set it through the theme's primary.
class MockFigure extends StatelessWidget {
  const MockFigure(
    this.figure, {
    super.key,
    required this.hue,
    this.size = 140,
  });

  final String figure;
  final TrainHue hue;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(primary: hue.fill),
      ),
      child: ExerciseFigureFrame(figure: figure, size: size),
    );
  }
}

// The live heart rate docked on the seam between the stage and the body: the
// dot, the rate, its zone, the step's target and the last few minutes.
class MockPulseBar extends StatelessWidget {
  const MockPulseBar({
    super.key,
    required this.bpm,
    required this.zone,
    required this.trace,
    required this.low,
    required this.high,
  });

  final int bpm;
  final int zone;
  final List<double> trace;
  final double low;
  final double high;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainHue hue = TrainColors.of(context).zone(zone);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(DialRadius.pill),
        border: Border.all(color: dial.line),
        boxShadow: DialShadows.card(theme.brightness),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 16, 8),
        child: Row(
          children: <Widget>[
            TrainLiveDot(hue: hue, t: 0.35),
            const SizedBox(width: 4),
            TrainNumeral('$bpm', size: TrainNumeralSize.m, unit: 'bpm'),
            const SizedBox(width: 10),
            TrainTag.zone(context, zone),
            const Spacer(),
            MockHeartSpark(bpm: trace, low: low, high: high, hue: hue),
          ],
        ),
      ),
    );
  }
}

// The player's frame: a stage in the phase's wash (header, the session's
// strip, the ring) over a body on paper, with the actions pinned below.
class MockPlayerFrame extends StatelessWidget {
  const MockPlayerFrame({
    super.key,
    required this.phase,
    required this.title,
    required this.elapsed,
    required this.steps,
    required this.progress,
    required this.ring,
    required this.body,
    required this.actions,
    this.pulse,
    this.paused = false,
  });

  final TrainPhase phase;
  final String title;
  final String elapsed;
  final List<TrainStepSegment> steps;
  final double progress;
  final Widget ring;
  final List<Widget> body;
  final Widget actions;
  final Widget? pulse;
  final bool paused;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainHue hue = TrainColors.of(context).phase(phase);
    final bool wide = MediaQuery.sizeOf(context).width >= 840;

    final Widget header = Row(
      children: <Widget>[
        TrainRoundButton(
          icon: const StrokeIcon(DialGlyph.close),
          tooltip: 'End',
          onPressed: () {},
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DialTypeScale.displayM.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
              Text(
                elapsed,
                style: DialTypeScale.monoM.copyWith(
                  color: hue.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        TrainRoundButton(
          icon: const StrokeIcon(DialGlyph.mic),
          tooltip: 'Talk to your coach',
          onPressed: () {},
        ),
        const SizedBox(width: 8),
        TrainRoundButton(
          icon: const StrokeIcon(DialGlyph.pause),
          tooltip: 'Pause',
          onPressed: () {},
        ),
      ],
    );

    final Widget stage = DecoratedBox(
      decoration: BoxDecoration(
        color: hue.wash,
        borderRadius: wide
            ? BorderRadius.circular(DialRadius.sheet)
            : const BorderRadius.vertical(
                bottom: Radius.circular(DialRadius.sheet),
              ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 10, 16, pulse == null ? 20 : 40),
        child: Column(
          mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min,
          children: <Widget>[
            header,
            const SizedBox(height: 12),
            TrainStepStrip(segments: steps, progress: progress),
            if (wide)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(36),
                  child: FittedBox(child: ring),
                ),
              )
            else ...<Widget>[const SizedBox(height: 12), ring],
          ],
        ),
      ),
    );

    final Widget stageAndPulse = Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.only(bottom: pulse == null ? 0 : 26),
          child: stage,
        ),
        if (pulse != null)
          Positioned(left: 20, right: 20, bottom: 0, child: pulse!),
      ],
    );

    final Widget details = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: body,
    );

    final Widget bar = DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(top: BorderSide(color: dial.line)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: actions,
      ),
    );

    if (wide) {
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(flex: 5, child: stageAndPulse),
                const SizedBox(width: 28),
                Expanded(
                  flex: 4,
                  child: Column(
                    children: <Widget>[
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.only(top: 24),
                          child: details,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: actions,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    stageAndPulse,
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                      child: details,
                    ),
                  ],
                ),
              ),
            ),
            bar,
          ],
        ),
      ),
    );
  }
}

// The words every step opens with: the phase and place in capitals in the
// phase's ink, then the name, then the dose.
class MockStepHead extends StatelessWidget {
  const MockStepHead({
    super.key,
    required this.phase,
    required this.eyebrow,
    required this.name,
    this.dose,
  });

  final TrainPhase phase;
  final String eyebrow;
  final String name;
  final String? dose;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TrainHue hue = TrainColors.of(context).phase(phase);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          eyebrow.toUpperCase(),
          style: TrainTypeScale.eyebrow.copyWith(color: hue.ink),
        ),
        const SizedBox(height: 2),
        Text(
          name,
          style: DialTypeScale.displayL.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        if (dose != null)
          Text(
            dose!,
            style: DialTypeScale.body.copyWith(
              color: DialColors.of(context).muted,
            ),
          ),
      ],
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.main, this.second});

  final Widget main;
  final Widget? second;

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      TrainRoundButton(
        icon: const StrokeIcon(DialGlyph.left),
        tooltip: 'Back a step',
        size: 48,
        onPressed: () {},
      ),
      const SizedBox(width: 12),
      if (second != null) ...<Widget>[second!, const SizedBox(width: 10)],
      Expanded(child: main),
      const SizedBox(width: 12),
      TrainRoundButton(
        icon: const StrokeIcon(DialGlyph.right),
        tooltip: 'Skip this step',
        size: 48,
        onPressed: () {},
      ),
    ],
  );
}

const List<String> mockLoads = <String>[
  '5',
  '7.5',
  '10',
  '12.5',
  '15',
  '17.5',
  '20',
  '22.5',
  '25',
];

const List<String> mockReps = <String>[
  '6',
  '7',
  '8',
  '9',
  '10',
  '11',
  '12',
  '13',
  '14',
  '15',
];

// On a set: the figure in a ring of sets, the load on its reel, the reps.
class MockPlayerSet extends StatelessWidget {
  const MockPlayerSet({super.key});

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final TrainHue hue = train.phase(TrainPhase.work);
    final DialColors dial = DialColors.of(context);
    return MockPlayerFrame(
      phase: TrainPhase.work,
      title: 'Strength B',
      elapsed: '6:40',
      steps: mockStrengthSteps,
      progress: 0.157,
      pulse: MockPulseBar(
        bpm: 118,
        zone: 2,
        low: 105,
        high: 132,
        trace: mockTrace(<double>[
          for (int i = 0; i < 30; i++) i < 8 ? 126 : (i < 20 ? 108 : 120),
        ]),
      ),
      ring: TrainRing.sets(
        done: 1,
        total: 3,
        hue: hue,
        size: 216,
        semanticsLabel: 'Set 2 of 3',
        child: MockFigure('squat', hue: hue, size: 138),
      ),
      body: <Widget>[
        const MockStepHead(
          phase: TrainPhase.work,
          eyebrow: 'Work · set 2 of 3',
          name: 'Goblet squat',
          dose: '8–12 reps · stop with 2 left in you',
        ),
        const SizedBox(height: 14),
        TrainSnapStepper(
          label: 'Load',
          values: mockLoads,
          index: 3,
          unit: 'kg',
          hue: hue,
          lessTooltip: 'Lighter',
          moreTooltip: 'Heavier',
          onChanged: (_) {},
        ),
        const SizedBox(height: 12),
        TrainSnapStepper(
          label: 'Reps',
          values: mockReps,
          index: 4,
          hue: hue,
          compact: true,
          lessTooltip: 'Fewer reps',
          moreTooltip: 'More reps',
          onChanged: (_) {},
        ),
        const SizedBox(height: 12),
        Text(
          'One dumbbell held at your chest. Sit down between your heels.',
          style: DialTypeScale.body.copyWith(color: dial.muted),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TrainButton(
            label: 'How to do it',
            kind: TrainButtonKind.quiet,
            expand: false,
            flush: true,
            onPressed: () {},
          ),
        ),
      ],
      actions: _Actions(
        main: TrainButton(
          label: 'Done',
          large: true,
          hue: hue,
          icon: const StrokeIcon(DialGlyph.check),
          onPressed: () {},
        ),
      ),
    );
  }
}

const List<TrainMove> mockMoves = <TrainMove>[
  TrainMove('Brisk march', 60),
  TrainMove('Reverse lunges', 60),
  TrainMove('Easy squats', 90),
  TrainMove('Reach and stretch', 90),
];

// On a timed step made of several moves: the ring is the sequence, an arc a
// move; the figure is the current move's; the countdown is the move's own.
class MockPlayerMoves extends StatelessWidget {
  const MockPlayerMoves({super.key});

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final TrainHue hue = train.phase(TrainPhase.warmUp);
    return MockPlayerFrame(
      phase: TrainPhase.warmUp,
      title: 'Strength B',
      elapsed: '1:38',
      steps: mockStrengthSteps,
      progress: 0.045,
      pulse: MockPulseBar(
        bpm: 104,
        zone: 1,
        low: 96,
        high: 115,
        trace: mockTrace(<double>[for (int i = 0; i < 30; i++) 88 + i * 0.8]),
      ),
      ring: TrainRing(
        arcs: trainMoveArcs(mockMoves, current: 1, progress: 0.63, hue: hue),
        size: 216,
        semanticsLabel: 'Move 2 of 4',
        child: MockFigure('reverseLunge', hue: hue, size: 138),
      ),
      body: <Widget>[
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: <Widget>[
            const Expanded(
              child: MockStepHead(
                phase: TrainPhase.warmUp,
                eyebrow: 'Warm-up · move 2 of 4',
                name: 'Reverse lunges',
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 120,
              child: Align(
                alignment: Alignment.bottomRight,
                child: TrainNumeral(
                  '0:22',
                  size: TrainNumeralSize.l,
                  color: hue.ink,
                  semanticsLabel: '22 seconds left',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Step back, drop the back knee, stand tall. Swap legs each rep.',
          style: DialTypeScale.body.copyWith(
            color: DialColors.of(context).muted,
          ),
        ),
        const SizedBox(height: 14),
        TrainMoveSequence(
          moves: mockMoves,
          current: 1,
          secondsLeft: 22,
          hue: hue,
        ),
      ],
      actions: _Actions(
        main: TrainButton(
          label: 'Pause',
          large: true,
          hue: hue,
          icon: const StrokeIcon(DialGlyph.pause),
          onPressed: () {},
        ),
      ),
    );
  }
}

// In a rest: the countdown in the ring over the breath, what is next, and
// the set just done, still open to a fix.
class MockPlayerRest extends StatelessWidget {
  const MockPlayerRest({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final TrainHue hue = train.phase(TrainPhase.rest);
    final TrainHue work = train.phase(TrainPhase.work);
    return MockPlayerFrame(
      phase: TrainPhase.rest,
      title: 'Strength B',
      elapsed: '7:33',
      steps: mockStrengthSteps,
      progress: 0.178,
      pulse: MockPulseBar(
        bpm: 126,
        zone: 2,
        low: 105,
        high: 132,
        trace: mockTrace(<double>[
          for (int i = 0; i < 30; i++)
            i < 18 ? 112 + i * 1.6 : 141 - (i - 18) * 1.6,
        ]),
      ),
      ring: TrainBreath(
        hue: hue,
        size: 216,
        t: 0.3,
        child: TrainRing.sweep(
          value: 0.76,
          hue: hue,
          size: 216,
          semanticsLabel: 'Rest, 1 minute 13 seconds left',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'REST',
                style: TrainTypeScale.eyebrow.copyWith(color: hue.ink),
              ),
              TrainNumeral(
                '0:41',
                size: TrainNumeralSize.xl,
                color: theme.colorScheme.onSurface,
              ),
            ],
          ),
        ),
      ),
      body: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: const MockStepHead(
                phase: TrainPhase.work,
                eyebrow: 'Up next · set 3 of 3',
                name: 'Goblet squat',
                dose: '12.5 kg · 8–12 reps',
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: work.wash,
                borderRadius: BorderRadius.circular(DialRadius.tile),
              ),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: MockFigure('squat', hue: work, size: 64),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        TrainCard(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Row(
            children: <Widget>[
              const TrainSessionMark(TrainSessionState.done, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Set 2: 10 reps at 12.5 kg',
                      style: DialTypeScale.label.copyWith(
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      'Last time: 10, 9, 9 at 10 kg',
                      style: DialTypeScale.bodyS.copyWith(color: dial.muted),
                    ),
                  ],
                ),
              ),
              TrainButton(
                label: 'Fix',
                kind: TrainButtonKind.quiet,
                expand: false,
                icon: const StrokeIcon(DialGlyph.pencil),
                onPressed: () {},
              ),
            ],
          ),
        ),
      ],
      actions: _Actions(
        second: TrainButton(
          label: '+15 s',
          large: true,
          expand: false,
          kind: TrainButtonKind.outline,
          onPressed: () {},
        ),
        main: TrainButton(
          label: 'Skip rest',
          large: true,
          hue: hue,
          onPressed: () {},
        ),
      ),
    );
  }
}

// A hard interval with the heart rate opened out: the rate against the
// step's range, and the last five minutes.
class MockPlayerHeart extends StatelessWidget {
  const MockPlayerHeart({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final TrainHue hue = train.phase(TrainPhase.work);
    final TrainHue zone = train.zone(5);
    final List<double> trace = mockTrace(<double>[
      for (int i = 0; i < 30; i++) i < 9 ? 132 : 172,
    ], lag: 0.22);
    return MockPlayerFrame(
      phase: TrainPhase.work,
      title: '4 × 4 intervals',
      elapsed: '18:19',
      steps: mockIntervalSteps,
      progress: 0.426,
      ring: TrainRing.sweep(
        value: 0.33,
        hue: hue,
        size: 216,
        semanticsLabel: 'Hard effort, 2 minutes 41 seconds left',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            MockFigure('run', hue: hue, size: 92),
            TrainNumeral('2:41', size: TrainNumeralSize.l),
          ],
        ),
      ),
      body: <Widget>[
        const MockStepHead(
          phase: TrainPhase.work,
          eyebrow: 'Work · round 2 of 4',
          name: 'Hard effort',
          dose: 'Too hard to hold a conversation',
        ),
        const SizedBox(height: 16),
        TrainCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  TrainLiveDot(hue: zone, t: 0.35),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Heart rate, live from your Watch',
                      style: DialTypeScale.bodyS.copyWith(color: dial.muted),
                    ),
                  ),
                  TrainTag(
                    'In range',
                    hue: train.done,
                    icon: const StrokeIcon(DialGlyph.check),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  TrainNumeral('168', size: TrainNumeralSize.xl, unit: 'bpm'),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        TrainTag.zone(context, 5, filled: true),
                        const SizedBox(height: 6),
                        Text(
                          'Range 162–171',
                          style: DialTypeScale.label.copyWith(
                            fontSize: 13,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              LayoutBuilder(
                builder: (BuildContext context, BoxConstraints box) =>
                    MockHeartSpark(
                      bpm: trace,
                      low: 162,
                      high: 171,
                      hue: zone,
                      size: Size(box.maxWidth, 64),
                    ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    '5 min ago',
                    style: DialTypeScale.bodyS.copyWith(color: dial.muted),
                  ),
                  Text(
                    'now',
                    style: DialTypeScale.bodyS.copyWith(color: dial.muted),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
      actions: _Actions(
        main: TrainButton(
          label: 'Pause',
          large: true,
          hue: hue,
          icon: const StrokeIcon(DialGlyph.pause),
          onPressed: () {},
        ),
      ),
    );
  }
}
