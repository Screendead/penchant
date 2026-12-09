import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/ui/train_ui.dart';

import 'mock_charts.dart';
import 'mock_places.dart';
import 'mock_player.dart';

// A finished session's page, the sheet that fixes one set, and the panel the
// player shows when the heart rate leaves its range.

const int mockHrMax = 185;

List<MockSpan> mockSpans(List<TrainStepSegment> steps) {
  double at = 0;
  return <MockSpan>[
    for (final TrainStepSegment step in steps)
      MockSpan(step.phase, at, at += step.seconds),
  ];
}

// The strength session as it went: the plan's steps stretched to 45 minutes.
final List<TrainStepSegment> mockStrengthDone = <TrainStepSegment>[
  for (final TrainStepSegment step in mockStrengthSteps)
    TrainStepSegment(step.phase, step.seconds * 2700 / 2544),
];

// A heart rate for each ten seconds of the strength session: it climbs in a
// set and falls in a rest, and goes over the range once, 12 minutes in.
final List<double> mockStrengthTrace = () {
  final List<double> targets = <double>[];
  int set = 0;
  double carry = 0;
  for (final TrainStepSegment step in mockStrengthDone) {
    carry += step.seconds / 10;
    final int samples = carry.floor();
    carry -= samples;
    if (step.phase == TrainPhase.work) {
      set++;
    }
    final double target = switch (step.phase) {
      TrainPhase.warmUp => 108,
      TrainPhase.work => 150 + (set % 3) * 3,
      TrainPhase.rest => 112,
      TrainPhase.coolDown => 98,
    };
    targets.addAll(List<double>.filled(samples, target));
  }
  final List<double> trace = mockTrace(targets, seed: 4, lag: 0.34);
  const List<double> over = <double>[150, 155, 158, 157, 151];
  for (int i = 0; i < over.length; i++) {
    trace[73 + i] = over[i];
  }
  return trace;
}();

int mockPeak(List<double> bpm) => bpm.reduce(math.max).round();

int mockMean(List<double> bpm) =>
    (bpm.reduce((double a, double b) => a + b) / bpm.length).round();

// Minutes in zones 1 to 5, a sample being ten seconds.
List<double> mockZoneMinutes(List<double> bpm) {
  final List<double> minutes = List<double>.filled(5, 0);
  for (final double v in bpm) {
    minutes[trainZoneOf(v / mockHrMax) - 1] += 1 / 6;
  }
  return minutes;
}

TextStyle _small(BuildContext context) =>
    DialTypeScale.bodyS.copyWith(color: DialColors.of(context).muted);

TextStyle _body(BuildContext context) =>
    DialTypeScale.body.copyWith(color: Theme.of(context).colorScheme.onSurface);

class _SetsRow extends StatelessWidget {
  const _SetsRow(this.figure, this.name, this.sets, this.feel, [this.hue]);

  final String figure;
  final String name;
  final String sets;
  final String feel;
  final TrainHue? hue;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    final DialColors dial = DialColors.of(context);
    return InkWell(
      onTap: () {},
      child: Padding(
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
                  child: MockFigure(
                    figure,
                    hue: train.phase(TrainPhase.work),
                    size: 38,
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
                    name,
                    style: DialTypeScale.label.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  Text(sets, style: _small(context)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            TrainTag(feel, hue: hue),
            const SizedBox(width: 4),
            StrokeIcon(DialGlyph.pencil, size: 18, color: dial.muted),
          ],
        ),
      ),
    );
  }
}

class MockDetail extends StatelessWidget {
  const MockDetail({super.key});

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final int peak = mockPeak(mockStrengthTrace);
    final int mean = mockMean(mockStrengthTrace);
    return TrainRoute(
      eyebrow: 'Wed 9 Dec · 6:02 to 6:47 PM',
      title: 'Strength B',
      onBack: () {},
      trailing: const TrainTag('Done', icon: StrokeIcon(DialGlyph.check)),
      children: <Widget>[
        TrainStatRow(
          children: <Widget>[
            const TrainStat(label: 'Time', value: 45, unit: 'min'),
            TrainStat(
              label: 'Average',
              value: mean.toDouble(),
              unit: 'bpm',
              hue: train.zone(trainZoneOf(mean / mockHrMax)),
            ),
            TrainStat(
              label: 'Peak',
              value: peak.toDouble(),
              unit: 'bpm',
              hue: train.zone(trainZoneOf(peak / mockHrMax)),
            ),
          ],
        ),
        const SizedBox(height: DialSpace.xl),
        const TrainSectionLabel('Heart rate'),
        TrainCard(
          padding: const EdgeInsets.fromLTRB(14, 16, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              MockHeartChart(
                bpm: mockStrengthTrace,
                spans: mockSpans(mockStrengthDone),
                hrMax: mockHrMax,
              ),
              const SizedBox(height: 10),
              const Padding(
                padding: EdgeInsets.only(left: 6),
                child: MockPhaseKey(
                  items: <(TrainPhase, String)>[
                    (TrainPhase.warmUp, 'Warm-up'),
                    (TrainPhase.work, 'Sets'),
                    (TrainPhase.rest, 'Rests'),
                    (TrainPhase.coolDown, 'Cool-down'),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: TrainZoneBar(
                  minutes: mockZoneMinutes(mockStrengthTrace),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: DialSpace.s),
        TrainNotice(
          icon: const TrainIcon(TrainGlyph.heart),
          hue: train.zone(trainZoneOf(peak / mockHrMax)),
          title: 'Over your range once, at 6:14 PM',
          body:
              '$peak bpm in the second set of push-ups, above the 148 your '
              'coach set. Your coach said to rest another minute, and you '
              'did.',
        ),
        const SizedBox(height: DialSpace.xl),
        const TrainSectionLabel('What you did'),
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: TrainRows(
            inset: 72,
            children: <Widget>[
              const _SetsRow(
                'squat',
                'Goblet squat',
                '10 · 10 · 10 at 12.5 kg',
                'Right',
              ),
              _SetsRow('pushUp', 'Push-up', '10 · 8 · 6', 'Hard', train.flare),
              const _SetsRow(
                'row',
                'One-arm row',
                '12 · 12 · 11 at 10 kg',
                'Right',
              ),
              _SetsRow(
                'romanianDeadlift',
                'Romanian deadlift',
                '12 · 12 · 12 at 12.5 kg',
                'Easy',
                train.tide,
              ),
              const _SetsRow(
                'overheadPress',
                'Overhead press',
                '10 · 9 · 8 at 7 kg',
                'Right',
              ),
              const _SetsRow(
                'reverseLunge',
                'Reverse lunge',
                '10 · 10 · 10 each side',
                'Right',
              ),
              const _SetsRow('plank', 'Plank', '40 s · 40 s · 35 s', 'Right'),
            ],
          ),
        ),
        const SizedBox(height: DialSpace.xl),
        TrainSectionLabel(
          'What you said',
          trailing: TrainButton(
            label: 'Change',
            kind: TrainButtonKind.quiet,
            expand: false,
            onPressed: () {},
          ),
        ),
        TrainCard(
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              TrainTag('Load: about right', hue: train.leaf),
              TrainTag('Enjoyed it: 4 of 5', hue: train.leaf),
              const TrainTag('Nothing hurt'),
              TrainTag('In the way: short on time', hue: train.sun),
              const TrainTag('Next time: the same'),
            ],
          ),
        ),
        const SizedBox(height: DialSpace.xl),
        const TrainSectionLabel('Your coach\'s debrief'),
        TrainCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Every squat set hit ten at 12.5 kg and you called it '
                'about right, so Saturday goes to 15. Push-ups were the '
                'hard part: I\'ve taken them to two sets of eight until '
                'they stop grinding.',
                style: _body(context),
              ),
              const SizedBox(height: 12),
              const MockChange('Goblet squat', '12.5 kg', '15 kg'),
              const SizedBox(height: 6),
              const MockChange('Push-up', '3 × 8–12', '2 × 8'),
            ],
          ),
        ),
        const SizedBox(height: DialSpace.xl),
        Center(
          child: TrainButton(
            label: 'Delete this session',
            kind: TrainButtonKind.quiet,
            expand: false,
            danger: true,
            onPressed: () {},
          ),
        ),
      ],
    );
  }
}

// The sheet that fixes one logged set, over the rest it was opened from.
class MockSetFix extends StatelessWidget {
  const MockSetFix({super.key});

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    return Stack(
      children: <Widget>[
        const MockPlayerRest(),
        Positioned.fill(child: ColoredBox(color: DialColors.of(context).scrim)),
        Align(
          alignment: Alignment.bottomCenter,
          child: Material(
            type: MaterialType.transparency,
            child: TrainSheet(
              title: 'Goblet squat, set 2',
              onClose: () {},
              children: <Widget>[
                const SizedBox(height: 4),
                TrainSnapStepper(
                  values: mockLoads,
                  index: 3,
                  unit: 'kg',
                  label: 'Load',
                  hue: train.phase(TrainPhase.work),
                  onChanged: (_) {},
                ),
                const SizedBox(height: 4),
                TrainSnapStepper(
                  values: mockReps,
                  index: 9,
                  label: 'Reps',
                  compact: true,
                  onChanged: (_) {},
                ),
                const SizedBox(height: 16),
                TrainButton(label: 'Save', onPressed: () {}),
                Center(
                  child: TrainButton(
                    label: 'I didn\'t do this set',
                    kind: TrainButtonKind.quiet,
                    expand: false,
                    onPressed: () {},
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

enum MockBreachStage { asking, verdict, stop }

// The player's whole screen when the heart rate leaves the range: the
// number, where it sits against the range, and then the coach's call. Its
// ground is the wash of the zone the heart rate is in, or the danger tone
// when the session's ceiling ended it.
class MockBreach extends StatelessWidget {
  const MockBreach(this.stage, {super.key});

  final MockBreachStage stage;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TrainColors train = TrainColors.of(context);
    final DialColors dial = DialColors.of(context);
    final bool stop = stage == MockBreachStage.stop;
    final int bpm = stop ? 178 : 152;
    final TrainHue hue = train.zone(trainZoneOf(bpm / mockHrMax));
    final Color ground = stop
        ? Color.alphaBlend(scheme.error.withValues(alpha: 0.14), scheme.surface)
        : hue.wash;
    final Color strong = stop ? scheme.error : hue.ink;

    final Widget panel = switch (stage) {
      MockBreachStage.asking => TrainCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                TrainLiveDot(hue: train.accent, size: 12, t: 0.3),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Asking your coach',
                    style: DialTypeScale.displayM.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'It has your heart rate, today\'s plan and how the session '
              'has gone. The session is paused; keep moving gently.',
              style: _body(context),
            ),
            const SizedBox(height: 14),
            TrainMeter(
              value: 0.3,
              hue: train.accent,
              height: 6,
              semanticsLabel: 'Waiting for your coach',
            ),
            const SizedBox(height: 8),
            Text(
              'No answer in 30 seconds and the player makes the usual '
              'call: rest for a minute, then carry on.',
              style: _small(context),
            ),
          ],
        ),
      ),
      MockBreachStage.verdict => TrainCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                TrainIcon(TrainGlyph.coach, size: 18, color: train.accent.ink),
                const SizedBox(width: 6),
                Text(
                  'YOUR COACH SAYS',
                  style: TrainTypeScale.eyebrow.copyWith(
                    color: train.accent.ink,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Rest for 2 minutes',
              style: DialTypeScale.displayL.copyWith(color: scheme.onSurface),
            ),
            const SizedBox(height: 6),
            Text(
              'Easy days only build your base if they stay easy, and '
              'you slept short last night.',
              style: _body(context),
            ),
            const SizedBox(height: 6),
            Text(
              'Walk it down, then pick the jog back up a little slower.',
              style: _body(context),
            ),
          ],
        ),
      ),
      MockBreachStage.stop => TrainCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                TrainIcon(TrainGlyph.coach, size: 18, color: train.accent.ink),
                const SizedBox(width: 6),
                Text(
                  'YOUR COACH SAYS',
                  style: TrainTypeScale.eyebrow.copyWith(
                    color: train.accent.ink,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'That\'s the session',
              style: DialTypeScale.displayL.copyWith(color: scheme.onSurface),
            ),
            const SizedBox(height: 6),
            Text(
              '178 is over the ceiling I set for today, and it held for '
              '20 seconds. Three bouts done is a good day\'s work.',
              style: _body(context),
            ),
            const SizedBox(height: 6),
            Text(
              'Walk it down. What you did is saved as ended early.',
              style: _small(context),
            ),
          ],
        ),
      ),
    };

    final List<Widget> actions = switch (stage) {
      MockBreachStage.asking => <Widget>[
        Center(
          child: TrainButton(
            label: 'End the session',
            kind: TrainButtonKind.quiet,
            expand: false,
            onPressed: () {},
          ),
        ),
      ],
      MockBreachStage.verdict => <Widget>[
        TrainButton(
          label: 'Start the 2:00 rest',
          large: true,
          hue: train.phase(TrainPhase.rest),
          icon: const TrainIcon(TrainGlyph.play),
          onPressed: () {},
        ),
      ],
      MockBreachStage.stop => <Widget>[
        TrainButton(label: 'See what you did', large: true, onPressed: () {}),
      ],
    };

    return Scaffold(
      backgroundColor: ground,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          stop ? '4 × 4 intervals' : 'Easy 30',
                          style: DialTypeScale.displayM.copyWith(
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      Text(
                        stop ? '27:10' : '14:20',
                        style: DialTypeScale.monoM.copyWith(
                          color: dial.muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      TrainTag(stop ? 'Ended early' : 'Paused'),
                    ],
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (BuildContext context, BoxConstraints box) =>
                        SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: box.maxHeight,
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                const SizedBox(height: 12),
                                Text(
                                  stop
                                      ? 'OVER TODAY\'S CEILING'
                                      : 'ABOVE YOUR RANGE FOR 40 SECONDS',
                                  style: TrainTypeScale.eyebrow.copyWith(
                                    color: strong,
                                  ),
                                ),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: <Widget>[
                                    TrainNumeral(
                                      '$bpm',
                                      size: TrainNumeralSize.xl,
                                      unit: 'bpm',
                                      color: stop ? scheme.error : null,
                                    ),
                                    const SizedBox(width: 12),
                                    if (!stop)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 18,
                                        ),
                                        child: TrainTag.zone(
                                          context,
                                          4,
                                          filled: true,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                TrainRangeBar(
                                  min: 90,
                                  max: 190,
                                  value: bpm.toDouble(),
                                  low: stop ? 157 : 111,
                                  high: stop ? 170 : 130,
                                  stop: 176,
                                  hue: stop
                                      ? train.phase(TrainPhase.work)
                                      : train.zone(2),
                                ),
                                const SizedBox(height: 22),
                                panel,
                                const SizedBox(height: 20),
                              ],
                            ),
                          ),
                        ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: actions,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
