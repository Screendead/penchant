import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/rewards/medal_glyph.dart';
import 'package:tracker/train/ui/train_ui.dart';

import 'mock_charts.dart';
import 'mock_player.dart';

// Train's four places, drawn still with invented data.

const List<TrainStepSegment> mockEasySteps = <TrainStepSegment>[
  TrainStepSegment(TrainPhase.warmUp, 300),
  TrainStepSegment(TrainPhase.work, 1200),
  TrainStepSegment(TrainPhase.coolDown, 300),
];

const Map<TrainPlace, int> _waiting = <TrainPlace, int>{TrainPlace.today: 4};

TextStyle _body(BuildContext context) =>
    DialTypeScale.body.copyWith(color: Theme.of(context).colorScheme.onSurface);

TextStyle _small(BuildContext context) =>
    DialTypeScale.bodyS.copyWith(color: DialColors.of(context).muted);

TextStyle _title(BuildContext context) => DialTypeScale.displayL.copyWith(
  color: Theme.of(context).colorScheme.onSurface,
);

// The key under a strip: a dot and a word for each phase.
class MockPhaseKey extends StatelessWidget {
  const MockPhaseKey({super.key, required this.items});

  final List<(TrainPhase, String)> items;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    return Wrap(
      spacing: 14,
      runSpacing: 4,
      children: <Widget>[
        for (final (TrainPhase phase, String words) in items)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              SizedBox.square(
                dimension: 8,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: train.phase(phase).fill,
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Text(words, style: _small(context)),
            ],
          ),
      ],
    );
  }
}

// The coach's one line for today. The whole card opens the chat.
class MockCoachLine extends StatelessWidget {
  const MockCoachLine(this.words, {super.key});

  final String words;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    return TrainCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      onTap: () {},
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          DecoratedBox(
            decoration: BoxDecoration(
              color: train.accent.wash,
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(
              dimension: 40,
              child: Center(
                child: TrainIcon(
                  TrainGlyph.coach,
                  size: 20,
                  color: train.accent.ink,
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
                  'YOUR COACH',
                  style: TrainTypeScale.eyebrow.copyWith(
                    color: train.accent.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  words,
                  style: DialTypeScale.bodyL.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: StrokeIcon(
              DialGlyph.right,
              size: 18,
              color: DialColors.of(context).muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _Inbox extends StatelessWidget {
  const _Inbox({required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      TrainSectionLabel('Waiting on you', trailing: TrainTag('${rows.length}')),
      TrainCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: TrainRows(children: rows),
      ),
    ],
  );
}

List<Widget> _inboxRows(BuildContext context, {required bool afterSession}) {
  final TrainColors train = TrainColors.of(context);
  return <Widget>[
    if (!afterSession)
      TrainInboxRow(
        icon: const TrainIcon(TrainGlyph.moon),
        hue: train.dusk,
        title: 'How do you feel this morning?',
        detail: 'After yesterday\'s Easy 30',
        action: 'Answer',
        onTap: () {},
      ),
    TrainInboxRow(
      icon: const TrainIcon(TrainGlyph.flag),
      hue: train.sun,
      title: 'One session owed',
      detail: 'Sunday\'s Easy 30. Make it up by Sunday',
      action: 'Plan it',
      onTap: () {},
    ),
    TrainInboxRow(
      icon: const StrokeIcon(DialGlyph.check),
      hue: train.leaf,
      title: 'You said: a 20-minute walk at lunch',
      detail: 'A promise to your coach, due today',
      action: 'Done?',
      onTap: () {},
    ),
    if (!afterSession)
      TrainInboxRow(
        icon: const TrainIcon(TrainGlyph.watch),
        hue: train.tide,
        title: 'Finished on your Watch',
        detail: 'Outdoor walk, 34 min, this morning',
        action: 'Log it',
        onTap: () {},
      ),
    if (afterSession)
      TrainInboxRow(
        icon: const TrainIcon(TrainGlyph.coach),
        hue: train.flare,
        title: 'Tell your coach about you',
        detail: '38 of about 100 questions answered',
        action: 'Go on',
        onTap: () {},
      ),
  ];
}

const List<(String, TrainSessionState)> _week = <(String, TrainSessionState)>[
  ('M', TrainSessionState.done),
  ('T', TrainSessionState.done),
  ('W', TrainSessionState.today),
  ('T', TrainSessionState.rest),
  ('F', TrainSessionState.planned),
  ('S', TrainSessionState.planned),
  ('S', TrainSessionState.owed),
];

// The week at a glance: a mark a day. It opens Plan.
class MockWeekGlance extends StatelessWidget {
  const MockWeekGlance({super.key, this.todayDone = false});

  final bool todayDone;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      TrainSectionLabel(
        'This week',
        trailing: Text(
          todayDone ? '3 of 5 done' : '2 of 5 done',
          style: _small(context),
        ),
      ),
      TrainCard(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
        onTap: () {},
        child: Row(
          children: <Widget>[
            for (final (String day, TrainSessionState state) in _week)
              Expanded(
                child: Column(
                  children: <Widget>[
                    Text(
                      day,
                      style: DialTypeScale.label.copyWith(
                        fontSize: 12,
                        color: state == TrainSessionState.today
                            ? Theme.of(context).colorScheme.onSurface
                            : DialColors.of(context).muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TrainSessionMark(
                      todayDone && state == TrainSessionState.today
                          ? TrainSessionState.done
                          : state,
                      size: 26,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

// Today's session as the hero: what it is, how long, what is in it, its
// shape as a strip, and Start.
class MockHero extends StatelessWidget {
  const MockHero({super.key});

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final DialColors dial = DialColors.of(context);
    const List<String> figures = <String>[
      'squat',
      'pushUp',
      'row',
      'romanianDeadlift',
      'overheadPress',
    ];
    return TrainCard(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'TODAY · 6:00 PM',
                  style: TrainTypeScale.eyebrow.copyWith(
                    color: train.accent.ink,
                  ),
                ),
              ),
              const TrainTag('Strength', icon: TrainIcon(TrainGlyph.dumbbell)),
            ],
          ),
          const SizedBox(height: 4),
          const TrainTitle('Strength B'),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              const TrainNumeral('42', unit: 'min'),
              const SizedBox(width: 16),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Text(
                    '7 exercises · 21 sets\nLegs first, then push and pull',
                    style: _small(context),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              for (final String figure in figures)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: AspectRatio(
                      aspectRatio: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: dial.surface2,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: LayoutBuilder(
                          builder: (BuildContext context, BoxConstraints box) =>
                              Center(
                                child: MockFigure(
                                  figure,
                                  hue: train.phase(TrainPhase.work),
                                  size: box.maxWidth * 0.86,
                                ),
                              ),
                        ),
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: dial.surface2,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: Text(
                        '+2',
                        style: DialTypeScale.label.copyWith(color: dial.muted),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const TrainStepStrip(
            segments: mockStrengthSteps,
            height: 10,
            semanticsLabel:
                'Warm-up 5 minutes, 21 sets with rests, cool-down 4 minutes',
          ),
          const SizedBox(height: 8),
          const MockPhaseKey(
            items: <(TrainPhase, String)>[
              (TrainPhase.warmUp, 'Warm-up 5'),
              (TrainPhase.work, 'Work'),
              (TrainPhase.rest, 'Rest'),
              (TrainPhase.coolDown, 'Cool-down 4'),
            ],
          ),
          const SizedBox(height: 18),
          TrainButton(
            label: 'Start session',
            large: true,
            hue: train.accent,
            icon: const TrainIcon(TrainGlyph.play),
            onPressed: () {},
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              TrainIcon(TrainGlyph.watch, size: 16, color: dial.muted),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Starts the workout on your Watch too',
                  style: _small(context),
                ),
              ),
            ],
          ),
          Center(
            child: TrainButton(
              label: 'Log it without the player',
              kind: TrainButtonKind.quiet,
              expand: false,
              onPressed: () {},
            ),
          ),
        ],
      ),
    );
  }
}

class MockToday extends StatelessWidget {
  const MockToday({super.key});

  @override
  Widget build(BuildContext context) => TrainScaffold(
    place: TrainPlace.today,
    subtitle: 'Wednesday 9 December · week 6 of 16',
    waiting: _waiting,
    onPlace: (_) {},
    onSettings: () {},
    onBack: () {},
    children: <Widget>[
      TrainColumns(
        main: <Widget>[
          const MockHero(),
          const SizedBox(height: DialSpace.s),
          const MockCoachLine(
            'Monday\'s squats moved well. Take the 12.5s today and stop '
            'two short of failure.',
          ),
          const SizedBox(height: DialSpace.xl),
        ],
        side: <Widget>[
          _Inbox(rows: _inboxRows(context, afterSession: false)),
          const SizedBox(height: DialSpace.xl),
          const MockWeekGlance(),
        ],
      ),
    ],
  );
}

// Today once the session is done: the session with its figures, the coach's
// debrief, what comes next.
class MockTodayDone extends StatelessWidget {
  const MockTodayDone({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    return TrainScaffold(
      place: TrainPlace.today,
      subtitle: 'Wednesday 9 December · week 6 of 16',
      waiting: const <TrainPlace, int>{TrainPlace.today: 3},
      onPlace: (_) {},
      onSettings: () {},
      onBack: () {},
      children: <Widget>[
        TrainColumns(
          main: <Widget>[
            TrainCard(
              onTap: () {},
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const TrainSessionMark(TrainSessionState.done, size: 36),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'DONE · 6:47 PM',
                              style: TrainTypeScale.eyebrow.copyWith(
                                color: train.done.ink,
                              ),
                            ),
                            Text('Strength B', style: _title(context)),
                          ],
                        ),
                      ),
                      StrokeIcon(
                        DialGlyph.right,
                        size: 18,
                        color: DialColors.of(context).muted,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TrainStatRow(
                    children: <Widget>[
                      const TrainStat(label: 'Time', value: 45, unit: 'min'),
                      const TrainStat(label: 'Sets', value: 21),
                      TrainStat(
                        label: 'Standing',
                        value: 660,
                        hue: train.done,
                        note: 'up 20',
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const TrainStepStrip(segments: mockStrengthSteps, height: 10),
                ],
              ),
            ),
            const SizedBox(height: DialSpace.s),
            TrainCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      TrainIcon(
                        TrainGlyph.coach,
                        size: 18,
                        color: train.accent.ink,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'YOUR COACH\'S DEBRIEF',
                        style: TrainTypeScale.eyebrow.copyWith(
                          color: train.accent.ink,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Every squat set hit ten at 12.5 kg and you called it '
                    'about right, so Saturday goes to 15. Push-ups were '
                    'the hard part: I\'ve taken them to two sets of eight '
                    'until they stop grinding.',
                    style: _body(context),
                  ),
                  const SizedBox(height: 12),
                  const MockChange('Goblet squat', '12.5 kg', '15 kg'),
                  const SizedBox(height: 6),
                  const MockChange('Push-up', '3 × 8–12', '2 × 8'),
                  const SizedBox(height: 10),
                  Row(
                    children: <Widget>[
                      TrainButton(
                        label: 'Reply',
                        kind: TrainButtonKind.outline,
                        expand: false,
                        onPressed: () {},
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TrainButton(
                          label: 'See the session',
                          onPressed: () {},
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: DialSpace.xl),
          ],
          side: <Widget>[
            const TrainSectionLabel('Next'),
            TrainCard(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              onTap: () {},
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const TrainSessionMark(TrainSessionState.planned),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              '4 × 4 intervals',
                              style: DialTypeScale.label.copyWith(
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            Text(
                              'Friday, 6:00 PM · 43 min',
                              style: _small(context),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const TrainStepStrip(segments: mockIntervalSteps),
                ],
              ),
            ),
            const SizedBox(height: DialSpace.xl),
            _Inbox(rows: _inboxRows(context, afterSession: true)),
            const SizedBox(height: DialSpace.xl),
            const MockWeekGlance(todayDone: true),
          ],
        ),
      ],
    );
  }
}

// One thing the coach changed: what, from, to.
class MockChange extends StatelessWidget {
  const MockChange(this.what, this.from, this.to, {super.key});

  final String what;
  final String from;
  final String to;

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
    final Widget was = Text(
      from,
      style: DialTypeScale.bodyS.copyWith(
        color: dial.muted,
        decoration: TextDecoration.lineThrough,
      ),
    );
    final Widget now = Text(
      to,
      style: DialTypeScale.label.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: theme.colorScheme.onSurface,
      ),
    );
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
              child: stacked
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        name,
                        Wrap(spacing: 8, children: <Widget>[was, now]),
                      ],
                    )
                  : name,
            ),
            if (!stacked) ...<Widget>[was, const SizedBox(width: 8), now],
          ],
        ),
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({
    required this.day,
    required this.state,
    this.title,
    this.detail,
    this.steps,
  });

  final String day;
  final TrainSessionState state;
  final String? title;
  final String? detail;
  final List<TrainStepSegment>? steps;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final bool today = state == TrainSessionState.today;
    final bool rest = state == TrainSessionState.rest;
    return InkWell(
      onTap: rest ? null : () {},
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: <Widget>[
            SizedBox(
              width: 44,
              child: Text(
                day,
                style: DialTypeScale.label.copyWith(
                  fontSize: 13,
                  height: 18 / 13,
                  color: today ? theme.colorScheme.onSurface : dial.muted,
                  fontWeight: today ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ),
            TrainSessionMark(state),
            const SizedBox(width: 12),
            Expanded(
              child: rest
                  ? Text('Rest', style: _small(context))
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          title!,
                          style: DialTypeScale.label.copyWith(
                            color: theme.colorScheme.onSurface,
                            fontWeight: today
                                ? FontWeight.w700
                                : FontWeight.w600,
                          ),
                        ),
                        Text(detail!, style: _small(context)),
                        const SizedBox(height: 7),
                        TrainStepStrip(segments: steps!, height: 6),
                      ],
                    ),
            ),
            if (!rest) ...<Widget>[
              const SizedBox(width: 8),
              StrokeIcon(DialGlyph.right, size: 18, color: dial.muted),
            ],
          ],
        ),
      ),
    );
  }
}

class MockPlan extends StatelessWidget {
  const MockPlan({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    return TrainScaffold(
      place: TrainPlace.plan,
      subtitle: 'Week 6 of 16 · your coach wrote this week',
      waiting: _waiting,
      onPlace: (_) {},
      onSettings: () {},
      onBack: () {},
      children: <Widget>[
        TrainColumns(
          main: <Widget>[
            const TrainSectionLabel('This week'),
            TrainCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: TrainRows(
                inset: 16,
                children: const <Widget>[
                  _DayRow(
                    day: 'Mon 7',
                    state: TrainSessionState.done,
                    title: 'Strength A',
                    detail: '40 min · felt about right',
                    steps: mockStrengthSteps,
                  ),
                  _DayRow(
                    day: 'Tue 8',
                    state: TrainSessionState.done,
                    title: 'Easy 30',
                    detail: '31 min · 26 in zone 2',
                    steps: mockEasySteps,
                  ),
                  _DayRow(
                    day: 'Wed 9',
                    state: TrainSessionState.today,
                    title: 'Strength B',
                    detail: 'Today, 6:00 PM · 42 min',
                    steps: mockStrengthSteps,
                  ),
                  _DayRow(day: 'Thu 10', state: TrainSessionState.rest),
                  _DayRow(
                    day: 'Fri 11',
                    state: TrainSessionState.planned,
                    title: '4 × 4 intervals',
                    detail: '6:00 PM · 43 min · the hard one',
                    steps: mockIntervalSteps,
                  ),
                  _DayRow(
                    day: 'Sat 12',
                    state: TrainSessionState.planned,
                    title: 'Strength A',
                    detail: '10:00 AM · 40 min',
                    steps: mockStrengthSteps,
                  ),
                  _DayRow(
                    day: 'Sun 13',
                    state: TrainSessionState.owed,
                    title: 'Easy 30, owed',
                    detail: 'From last Sunday. Make it up by tonight',
                    steps: mockEasySteps,
                  ),
                ],
              ),
            ),
            const SizedBox(height: DialSpace.s),
            Row(
              children: <Widget>[
                Expanded(
                  child: TrainButton(
                    label: 'Move a session',
                    kind: TrainButtonKind.outline,
                    onPressed: () {},
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TrainButton(
                    label: 'Ask for changes',
                    kind: TrainButtonKind.outline,
                    onPressed: () {},
                  ),
                ),
              ],
            ),
            const SizedBox(height: DialSpace.xl),
          ],
          side: <Widget>[
            const TrainSectionLabel('The programme'),
            TrainCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      const TrainNumeral('6'),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: Text(
                            'of 16 weeks\nBlock 2 of 4: Base',
                            style: _small(context),
                          ),
                        ),
                      ),
                      TrainTag('On track', hue: train.done),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TrainMeter(
                    value: 5.4 / 16,
                    divisions: 16,
                    hue: train.accent,
                    semanticsLabel: 'Programme',
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Two more weeks of base, then the first hard intervals. '
                    'Week 8 is lighter.',
                    style: _body(context),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TrainButton(
                      label: 'Too easy? Move up a week',
                      kind: TrainButtonKind.quiet,
                      expand: false,
                      flush: true,
                      hue: train.accent,
                      onPressed: () {},
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: DialSpace.xl),
            const TrainSectionLabel('Next week'),
            TrainCard(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final (String day, String what) in <(String, String)>[
                    ('Mon', 'Strength B · 42 min'),
                    ('Tue', 'Easy 35'),
                    ('Thu', 'Strength A · 40 min'),
                    ('Fri', 'Easy 35'),
                    ('Sat', 'Strength B · 42 min'),
                  ])
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: <Widget>[
                          SizedBox(
                            width: 44,
                            child: Text(day, style: _small(context)),
                          ),
                          Expanded(
                            child: Text(
                              what,
                              style: DialTypeScale.body.copyWith(
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: DialSpace.s),
            const TrainNotice(
              icon: TrainIcon(TrainGlyph.bolt),
              title: 'Movement snacks, every day',
              body:
                  'Six two-minute walks through the day at any pace. They '
                  'count toward the week, and they are not sessions.',
            ),
          ],
        ),
      ],
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({
    required this.state,
    required this.title,
    required this.detail,
    required this.steps,
  });

  final TrainSessionState state;
  final String title;
  final String detail;
  final List<TrainStepSegment> steps;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    return InkWell(
      onTap: () {},
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: <Widget>[
            TrainSessionMark(state),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: DialTypeScale.label.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  Text(detail, style: _small(context)),
                  const SizedBox(height: 7),
                  TrainStepStrip(segments: steps, height: 6),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StrokeIcon(DialGlyph.right, size: 18, color: dial.muted),
          ],
        ),
      ),
    );
  }
}

class MockProgress extends StatelessWidget {
  const MockProgress({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    final DialColors dial = DialColors.of(context);
    return TrainScaffold(
      place: TrainPlace.progress,
      subtitle: 'Since you started on 2 November',
      waiting: _waiting,
      onPlace: (_) {},
      onSettings: () {},
      onBack: () {},
      children: <Widget>[
        TrainColumns(
          main: <Widget>[
            TrainCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'STANDING',
                          style: TrainTypeScale.eyebrow.copyWith(
                            color: dial.muted,
                          ),
                        ),
                      ),
                      TrainTag(
                        '4 weeks kept',
                        hue: train.done,
                        icon: const StrokeIcon(DialGlyph.check),
                      ),
                    ],
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      const TrainNumeral('640', size: TrainNumeralSize.xl),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Text(
                            'Steady\n60 to Solid',
                            style: _small(
                              context,
                            ).copyWith(color: theme.colorScheme.onSurface),
                          ),
                        ),
                      ),
                    ],
                  ),
                  TrainMeter(
                    value: 0.7,
                    hue: train.done,
                    semanticsLabel: 'Toward Solid',
                  ),
                ],
              ),
            ),
            const SizedBox(height: DialSpace.s),
            const TrainStatRow(
              children: <Widget>[
                TrainStat(label: 'Sessions', value: 23),
                TrainStat(label: 'Hours', value: 14.5, format: _oneDecimal),
                TrainStat(label: 'Distance', value: 61, unit: 'km'),
              ],
            ),
            const SizedBox(height: DialSpace.xl),
            const TrainSectionLabel('Trends'),
            TrainCard(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              child: TrainRows(
                inset: 0,
                children: <Widget>[
                  _Trend(
                    'Goblet squat',
                    '10 kg',
                    'up 3 kg in 5 weeks',
                    train.flare,
                    const <double>[7, 7, 8, 8, 10, 10, 10],
                  ),
                  _Trend(
                    'Heart rate on an easy walk',
                    '118 bpm',
                    'down 7 at the same pace',
                    train.tide,
                    const <double>[125, 124, 122, 123, 120, 119, 118],
                  ),
                  _Trend(
                    'Resting heart rate',
                    '58 bpm',
                    'down 3 since week 1',
                    train.dusk,
                    const <double>[61, 61, 60, 60, 59, 59, 58],
                  ),
                ],
              ),
            ),
            const SizedBox(height: DialSpace.xl),
          ],
          side: <Widget>[
            TrainSectionLabel(
              'Medals',
              trailing: Text('3 of 21', style: _small(context)),
            ),
            TrainCard(
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
              onTap: () {},
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (final (String id, String name, bool earned)
                      in <(String, String, bool)>[
                        ('first-session', 'First session', true),
                        ('first-full-week', 'First full week', true),
                        ('sessions-10', 'Ten sessions', true),
                        ('hours-25', '25 hours', false),
                      ])
                    Expanded(
                      child: Column(
                        children: <Widget>[
                          MedalGlyph.of(id, earned: earned, size: 56),
                          const SizedBox(height: 6),
                          Text(
                            name,
                            textAlign: TextAlign.center,
                            style: _small(context).copyWith(
                              fontSize: 12,
                              height: 15 / 12,
                              color: earned
                                  ? theme.colorScheme.onSurface
                                  : dial.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: DialSpace.xl),
            const TrainSectionLabel('History'),
            TrainCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: TrainRows(
                inset: 52,
                children: const <Widget>[
                  _HistoryRow(
                    state: TrainSessionState.done,
                    title: 'Easy 30',
                    detail: 'Tue 8 Dec · 31 min · avg 118 bpm',
                    steps: mockEasySteps,
                  ),
                  _HistoryRow(
                    state: TrainSessionState.done,
                    title: 'Strength A',
                    detail: 'Mon 7 Dec · 40 min · 18 sets',
                    steps: mockStrengthSteps,
                  ),
                  _HistoryRow(
                    state: TrainSessionState.partial,
                    title: '4 × 4 intervals',
                    detail: 'Fri 4 Dec · 29 of 43 min · ended early',
                    steps: mockIntervalSteps,
                  ),
                  _HistoryRow(
                    state: TrainSessionState.skipped,
                    title: 'Easy 30',
                    detail: 'Sun 6 Dec · skipped, owed',
                    steps: mockEasySteps,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Center(
              child: TrainButton(
                label: 'All 23 sessions',
                kind: TrainButtonKind.quiet,
                expand: false,
                onPressed: () {},
              ),
            ),
          ],
        ),
      ],
    );
  }
}

String _oneDecimal(double v) => v.toStringAsFixed(1);

class _Trend extends StatelessWidget {
  const _Trend(this.name, this.now, this.change, this.hue, this.values);

  final String name;
  final String now;
  final String change;
  final TrainHue hue;
  final List<double> values;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: <Widget>[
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
                Text(
                  change,
                  style: DialTypeScale.bodyS.copyWith(color: hue.ink),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          MockTrend(values: values, hue: hue),
          const SizedBox(width: 12),
          SizedBox(
            width: 66,
            child: Text(
              now,
              textAlign: TextAlign.right,
              style: DialTypeScale.label.copyWith(
                color: theme.colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
