import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/rewards/medal_glyph.dart';
import 'package:tracker/train/ui/train_ui.dart';

import 'mock_places.dart';
import 'mock_player.dart';
import 'mock_session.dart';

// After a session (the celebration, the questions, the coach's debrief),
// the loads editor, and Train's settings.

TextStyle _small(BuildContext context) =>
    DialTypeScale.bodyS.copyWith(color: DialColors.of(context).muted);

TextStyle _body(BuildContext context) =>
    DialTypeScale.body.copyWith(color: Theme.of(context).colorScheme.onSurface);

TextStyle _label(BuildContext context) => DialTypeScale.label.copyWith(
  color: Theme.of(context).colorScheme.onSurface,
);

String _thousands(double v) {
  final String digits = v.round().toString();
  return digits.length > 3
      ? '${digits.substring(0, digits.length - 3)},'
            '${digits.substring(digits.length - 3)}'
      : digits;
}

// The moment a session ends: the burst, the closed ring, what it came to,
// and what it earned.
class MockDebriefDone extends StatelessWidget {
  const MockDebriefDone({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TrainColors train = TrainColors.of(context);
    return ColoredBox(
      color: theme.scaffoldBackgroundColor,
      child: TrainBurst(
        t: 0.42,
        origin: const Alignment(0, -0.45),
        child: TrainRoute(
          ground: scheme.surface.withValues(alpha: 0),
          close: true,
          eyebrow: 'Wed 9 Dec · Strength B',
          title: 'Done. Every set.',
          onBack: () {},
          pinned: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              TrainButton(
                label: 'Tell your coach how it went',
                large: true,
                hue: train.accent,
                onPressed: () {},
              ),
              Center(
                child: TrainButton(
                  label: 'Later',
                  kind: TrainButtonKind.quiet,
                  expand: false,
                  onPressed: () {},
                ),
              ),
            ],
          ),
          children: <Widget>[
            Center(
              child: TrainRing.sweep(
                value: 1,
                hue: train.done,
                size: 208,
                semanticsLabel: 'Session complete',
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    StrokeIcon(
                      DialGlyph.check,
                      size: 36,
                      color: train.done.ink,
                    ),
                    const TrainNumeral('45', unit: 'min'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: DialSpace.l),
            TrainStatRow(
              children: <Widget>[
                const TrainStat(label: 'Sets', value: 21, countFrom: 0, t: 1),
                const TrainStat(
                  label: 'Kg lifted',
                  value: 2940,
                  countFrom: 0,
                  format: _thousands,
                  t: 1,
                ),
                TrainStat(
                  label: 'Average',
                  value: mockMean(mockStrengthTrace).toDouble(),
                  unit: 'bpm',
                  hue: train.zone(2),
                  countFrom: 60,
                  t: 1,
                ),
              ],
            ),
            const SizedBox(height: DialSpace.s),
            TrainCard(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Row(
                children: <Widget>[
                  MedalGlyph(
                    look: medalLook('sessions-10'),
                    size: 60,
                    glow: 0.5,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          'NEW MEDAL',
                          style: TrainTypeScale.eyebrow.copyWith(
                            color: train.accent.ink,
                          ),
                        ),
                        Text(
                          'Ten sessions',
                          style: DialTypeScale.displayM.copyWith(
                            color: scheme.onSurface,
                          ),
                        ),
                        Text('Fifty is the next one.', style: _small(context)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: DialSpace.s),
            TrainCard(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      TrainCountUp(
                        value: 660,
                        from: 640,
                        size: TrainNumeralSize.m,
                        color: train.done.ink,
                        t: 1,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: Text(
                            'Standing, up 20 · 40 to Solid',
                            style: _small(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TrainMeter(
                    value: 0.8,
                    hue: train.done,
                    semanticsLabel: 'Toward Solid',
                  ),
                ],
              ),
            ),
            const SizedBox(height: DialSpace.s),
            TrainNotice(
              icon: const TrainIcon(TrainGlyph.up),
              hue: train.done,
              title: 'Your best goblet squat yet',
              body: 'Three sets of 10 at 12.5 kg, up from 10 kg.',
            ),
          ],
        ),
      ),
    );
  }
}

class _Question extends StatelessWidget {
  const _Question(this.words, this.answer, {this.hint});

  final String words;
  final String? hint;
  final Widget answer;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: DialSpace.xl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Text(
            words,
            style: DialTypeScale.displayM.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
        if (hint != null)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(hint!, style: _small(context)),
          ),
        const SizedBox(height: 10),
        answer,
      ],
    ),
  );
}

class _FeelRow extends StatelessWidget {
  const _FeelRow(this.figure, this.name, this.done, this.feel);

  final String figure;
  final String name;
  final String done;
  final int feel;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final DialColors dial = DialColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              DecoratedBox(
                decoration: BoxDecoration(
                  color: dial.surface2,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SizedBox.square(
                  dimension: 36,
                  child: Center(
                    child: MockFigure(
                      figure,
                      hue: train.phase(TrainPhase.work),
                      size: 31,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(name, style: _label(context)),
                    Text(done, style: _small(context)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TrainChoiceChips<int>(
            options: const <(int, String)>[
              (0, 'Easy'),
              (1, 'Right'),
              (2, 'Hard'),
              (3, 'Failed'),
            ],
            selected: <int>{feel},
            dense: true,
            even: true,
            hue: train.accent,
            onTap: (_) {},
          ),
        ],
      ),
    );
  }
}

// The questions after a session: one page, every answer a tap, all of them
// optional, sent in one go.
class MockDebriefFeedback extends StatelessWidget {
  const MockDebriefFeedback({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    final DialColors dial = DialColors.of(context);
    return TrainRoute(
      close: true,
      eyebrow: 'Strength B · 6 quick questions',
      title: 'How was it?',
      onBack: () {},
      pinned: TrainButton(
        label: 'Send to your coach',
        large: true,
        hue: train.accent,
        onPressed: () {},
      ),
      children: <Widget>[
        _Question(
          'The whole session',
          TrainChoiceChips<int>(
            options: const <(int, String)>[
              (0, 'Too easy'),
              (1, 'About right'),
              (2, 'Too hard'),
            ],
            selected: const <int>{1},
            even: true,
            hue: train.accent,
            onTap: (_) {},
          ),
        ),
        _Question(
          'Did you enjoy it?',
          TrainScale(
            value: 4,
            lowLabel: 'Not at all',
            highLabel: 'Loved it',
            hue: train.accent,
            onChanged: (_) {},
          ),
        ),
        _Question(
          'Each exercise',
          hint: 'Leave any that felt right.',
          TrainCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TrainRows(
              inset: 16,
              children: const <Widget>[
                _FeelRow('squat', 'Goblet squat', '3 × 10 at 12.5 kg', 1),
                _FeelRow('pushUp', 'Push-up', '10 · 8 · 6', 2),
                _FeelRow('row', 'One-arm row', '12 · 12 · 11 at 10 kg', 1),
                _FeelRow(
                  'romanianDeadlift',
                  'Romanian deadlift',
                  '3 × 12 at 12.5 kg',
                  0,
                ),
              ],
            ),
          ),
        ),
        _Question(
          'Did anything hurt?',
          hint: 'Pain, not effort. Pick every place.',
          TrainChoiceChips<String>(
            options: const <(String, String)>[
              ('none', 'Nothing'),
              ('neck', 'Neck'),
              ('shoulder', 'Shoulder'),
              ('elbow', 'Elbow'),
              ('wrist', 'Wrist'),
              ('back', 'Lower back'),
              ('hip', 'Hip'),
              ('knee', 'Knee'),
              ('ankle', 'Ankle'),
              ('other', 'Somewhere else'),
            ],
            selected: const <String>{'none'},
            hue: train.accent,
            onTap: (_) {},
          ),
        ),
        _Question(
          'Did anything get in the way?',
          TrainChoiceChips<String>(
            options: const <(String, String)>[
              ('none', 'Nothing'),
              ('time', 'Short on time'),
              ('tired', 'Tired'),
              ('kit', 'Kit'),
              ('space', 'Space'),
              ('interrupted', 'Interrupted'),
              ('mood', 'Not in the mood'),
            ],
            selected: const <String>{'time'},
            hue: train.accent,
            onTap: (_) {},
          ),
        ),
        _Question(
          'Next time?',
          TrainChoiceChips<int>(
            options: const <(int, String)>[
              (0, 'Less'),
              (1, 'The same'),
              (2, 'More'),
            ],
            selected: const <int>{1},
            even: true,
            hue: train.accent,
            onTap: (_) {},
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(DialRadius.tile),
            border: Border.all(color: dial.line),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
            child: Text(
              'Anything else for your coach?',
              style: DialTypeScale.body.copyWith(color: dial.muted),
            ),
          ),
        ),
      ],
    );
  }
}

// The coach's answer to the session and the answers: what it made of it and
// what it changed.
class MockDebriefCoach extends StatelessWidget {
  const MockDebriefCoach({super.key});

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    return TrainRoute(
      close: true,
      eyebrow: 'Your coach on Strength B',
      title: 'Good work. Two changes.',
      onBack: () {},
      pinned: Row(
        children: <Widget>[
          TrainButton(
            label: 'Reply',
            kind: TrainButtonKind.outline,
            expand: false,
            icon: const TrainIcon(TrainGlyph.coach),
            onPressed: () {},
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TrainButton(label: 'Done', large: true, onPressed: () {}),
          ),
        ],
      ),
      children: <Widget>[
        TrainCard(
          hue: train.accent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Every squat set hit ten at 12.5 kg and you called it '
                'about right, so Saturday goes to 15.',
                style: DialTypeScale.bodyL.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Push-ups were the hard part: ten, eight, six, with the '
                'last set grinding. I\'ve taken them to two sets of eight '
                'until they stop. You were short on time, so I\'ve cut the '
                'rests on Saturday\'s rows to 60 seconds; the session '
                'should fit in 38 minutes.',
                style: _body(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: DialSpace.xl),
        const TrainSectionLabel('What changed'),
        const MockChange('Goblet squat', '12.5 kg', '15 kg'),
        const SizedBox(height: 6),
        const MockChange('Push-up', '3 × 8–12', '2 × 8'),
        const SizedBox(height: 6),
        const MockChange('Rests on rows', '90 s', '60 s'),
        Align(
          alignment: Alignment.centerLeft,
          child: TrainButton(
            label: 'Undo these changes',
            kind: TrainButtonKind.quiet,
            expand: false,
            flush: true,
            onPressed: () {},
          ),
        ),
        const SizedBox(height: DialSpace.l),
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
                        Text('4 × 4 intervals', style: _label(context)),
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
      ],
    );
  }
}

class _CountRow extends StatelessWidget {
  const _CountRow(this.what, this.counts, this.index, {this.plate});

  final String what;
  final List<String> counts;
  final int index;
  final double? plate;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
      child: Row(
        children: <Widget>[
          if (plate != null) ...<Widget>[
            TrainLoadGlyph(
              plates: <double>[plate!],
              hue: train.accent,
              size: const Size(52, 34),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(child: Text(what, style: _label(context))),
          SizedBox(
            width: 148,
            child: TrainSnapStepper(
              values: counts,
              index: index,
              compact: true,
              onChanged: (_) {},
            ),
          ),
        ],
      ),
    );
  }
}

class _Loads extends StatelessWidget {
  const _Loads(this.title, this.loads, this.note);

  final String title;
  final List<String> loads;
  final String note;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Text(title, style: _label(context)),
      const SizedBox(height: 8),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: <Widget>[for (final String load in loads) TrainTag(load)],
      ),
      const SizedBox(height: 8),
      Text(note, style: _small(context)),
    ],
  );
}

const List<String> _evens = <String>['0', '2', '4', '6', '8'];
const List<String> _ones = <String>['0', '1', '2', '3', '4'];

// The loads editor for plates on handles: what there is, and so every load
// that can be made.
class MockLoadsPlates extends StatelessWidget {
  const MockLoadsPlates({super.key});

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    return TrainRoute(
      eyebrow: 'Kit and loads',
      title: 'Dumbbells',
      onBack: () {},
      pinned: TrainButton(label: 'Save', large: true, onPressed: () {}),
      children: <Widget>[
        TrainChoiceChips<int>(
          options: const <(int, String)>[
            (0, 'Plates on handles'),
            (1, 'Fixed weights'),
          ],
          selected: const <int>{0},
          even: true,
          onTap: (_) {},
        ),
        const SizedBox(height: DialSpace.xl),
        const TrainSectionLabel('Handles'),
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: TrainRows(
            inset: 16,
            children: const <Widget>[
              _CountRow('How many', <String>['1', '2'], 1),
              _CountRow('Each weighs, kg', <String>[
                '1',
                '1.5',
                '2',
                '2.5',
                '3',
              ], 2),
            ],
          ),
        ),
        const SizedBox(height: DialSpace.xl),
        const TrainSectionLabel('Plates'),
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: TrainRows(
            inset: 16,
            children: const <Widget>[
              _CountRow('0.5 kg', _evens, 2, plate: 0.5),
              _CountRow('1.25 kg', _evens, 2, plate: 1.25),
              _CountRow('2.5 kg', _evens, 2, plate: 2.5),
              _CountRow('5 kg', _evens, 1, plate: 5),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TrainButton(
            label: 'Add a plate size',
            kind: TrainButtonKind.quiet,
            expand: false,
            flush: true,
            icon: const StrokeIcon(DialGlyph.plus),
            onPressed: () {},
          ),
        ),
        const SizedBox(height: DialSpace.l),
        const TrainSectionLabel('Loads you can make'),
        TrainCard(
          hue: train.accent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  TrainLoadGlyph(
                    plates: const <double>[2.5, 1.25, 0.5],
                    hue: train.accent,
                    size: const Size(132, 48),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: TrainNumeral(
                      '10.5',
                      unit: 'kg',
                      size: TrainNumeralSize.m,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const _Loads(
                'A pair, each hand',
                <String>['2', '3', '4.5', '5.5', '7', '8', '9.5', '10.5 kg'],
                'The 5 kg plates need both ends of one handle, so a pair '
                    'stops at 10.5.',
              ),
              const SizedBox(height: 16),
              const _Loads('One alone', <String>[
                '2 to 29 kg',
                '33 loads',
              ], 'Every plate on one handle.'),
            ],
          ),
        ),
        const SizedBox(height: DialSpace.s),
        const TrainNotice(
          icon: TrainIcon(TrainGlyph.dumbbell),
          title: 'The player offers only these',
          body:
              'Its load stepper snaps from one load you can make to the '
              'next, and your coach plans with the same list.',
        ),
      ],
    );
  }
}

// The loads editor for weights that come whole: pick the ones on the floor.
class MockLoadsList extends StatelessWidget {
  const MockLoadsList({super.key});

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    return TrainRoute(
      eyebrow: 'Kit and loads',
      title: 'Kettlebells',
      onBack: () {},
      pinned: TrainButton(label: 'Save', large: true, onPressed: () {}),
      children: <Widget>[
        TrainChoiceChips<int>(
          options: const <(int, String)>[
            (0, 'Plates on handles'),
            (1, 'Fixed weights'),
          ],
          selected: const <int>{1},
          even: true,
          onTap: (_) {},
        ),
        const SizedBox(height: DialSpace.xl),
        const TrainSectionLabel('Which do you have? kg'),
        TrainChoiceChips<int>(
          options: const <(int, String)>[
            (4, '4'),
            (6, '6'),
            (8, '8'),
            (10, '10'),
            (12, '12'),
            (16, '16'),
            (20, '20'),
            (24, '24'),
            (28, '28'),
            (32, '32'),
          ],
          selected: const <int>{8, 12, 16},
          hue: train.accent,
          onTap: (_) {},
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TrainButton(
            label: 'Another weight',
            kind: TrainButtonKind.quiet,
            expand: false,
            flush: true,
            icon: const StrokeIcon(DialGlyph.plus),
            onPressed: () {},
          ),
        ),
        const SizedBox(height: DialSpace.l),
        const TrainSectionLabel('How many of each'),
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: TrainRows(
            inset: 16,
            children: const <Widget>[
              _CountRow('8 kg', _ones, 2),
              _CountRow('12 kg', _ones, 1),
              _CountRow('16 kg', _ones, 1),
            ],
          ),
        ),
        const SizedBox(height: DialSpace.xl),
        const TrainSectionLabel('Loads you can make'),
        TrainCard(
          hue: train.accent,
          child: const Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _Loads('One', <String>[
                '8',
                '12',
                '16 kg',
              ], 'For swings, goblet squats and carries.'),
              SizedBox(height: 16),
              _Loads('A pair', <String>[
                '8 kg each',
              ], 'For anything that takes one in each hand.'),
            ],
          ),
        ),
      ],
    );
  }
}

class MockSettings extends StatelessWidget {
  const MockSettings({super.key});

  @override
  Widget build(BuildContext context) => TrainRoute(
    eyebrow: 'Train',
    title: 'Settings',
    onBack: () {},
    children: <Widget>[
      TrainCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: TrainRows(
          children: <Widget>[
            TrainInboxRow(
              icon: const TrainIcon(TrainGlyph.dumbbell),
              title: 'Kit and loads',
              detail: 'Dumbbells, kettlebells, bands, a bench',
              onTap: () {},
            ),
            TrainInboxRow(
              icon: const TrainIcon(TrainGlyph.plan),
              title: 'Schedule',
              detail: 'Mon, Wed, Fri and Sat · evenings',
              onTap: () {},
            ),
            TrainInboxRow(
              icon: const TrainIcon(TrainGlyph.coach),
              title: 'Coach',
              detail: 'Direct · reads your Health data',
              onTap: () {},
            ),
            TrainInboxRow(
              icon: const TrainIcon(TrainGlyph.swap),
              title: 'Units',
              detail: 'Kilograms and kilometres',
              onTap: () {},
            ),
            TrainInboxRow(
              icon: const TrainIcon(TrainGlyph.watch),
              title: 'Watch',
              detail: 'Connected · workouts start on it',
              onTap: () {},
            ),
          ],
        ),
      ),
      const SizedBox(height: DialSpace.xl),
      Center(
        child: TrainButton(
          label: 'Start the programme again',
          kind: TrainButtonKind.quiet,
          expand: false,
          onPressed: () {},
        ),
      ),
    ],
  );
}

class MockSettingsKit extends StatelessWidget {
  const MockSettingsKit({super.key});

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    return TrainRoute(
      eyebrow: 'Train settings',
      title: 'Kit and loads',
      onBack: () {},
      children: <Widget>[
        const TrainSectionLabel('Where you train'),
        TrainChoiceChips<int>(
          options: const <(int, String)>[
            (0, 'Home'),
            (1, 'Gym'),
            (2, 'Outdoors'),
          ],
          selected: const <int>{0, 2},
          even: true,
          hue: train.accent,
          onTap: (_) {},
        ),
        const SizedBox(height: DialSpace.xl),
        const TrainSectionLabel('What you have'),
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: TrainRows(
            children: <Widget>[
              TrainInboxRow(
                icon: const TrainIcon(TrainGlyph.dumbbell),
                hue: train.accent,
                title: 'Dumbbells',
                detail: 'A pair to 10.5 kg, one to 29 kg',
                action: 'Edit',
                onTap: () {},
              ),
              TrainInboxRow(
                icon: const TrainIcon(TrainGlyph.dumbbell),
                hue: train.accent,
                title: 'Kettlebells',
                detail: '8 kg (two), 12 kg, 16 kg',
                action: 'Edit',
                onTap: () {},
              ),
              TrainInboxRow(
                icon: const StrokeIcon(DialGlyph.check),
                title: 'Resistance bands',
                detail: 'Light, medium and heavy',
                onTap: () {},
              ),
              TrainInboxRow(
                icon: const StrokeIcon(DialGlyph.check),
                title: 'Bench',
                detail: 'Flat',
                onTap: () {},
              ),
              TrainInboxRow(
                icon: const StrokeIcon(DialGlyph.check),
                title: 'Mat',
                onTap: () {},
              ),
            ],
          ),
        ),
        const SizedBox(height: DialSpace.s),
        TrainButton(
          label: 'Add kit',
          kind: TrainButtonKind.outline,
          icon: const StrokeIcon(DialGlyph.plus),
          onPressed: () {},
        ),
        const SizedBox(height: DialSpace.l),
        const TrainNotice(
          icon: TrainIcon(TrainGlyph.coach),
          title: 'Your coach plans with what is here',
          body:
              'Change your kit and the sessions ahead that used it are '
              'written again.',
        ),
      ],
    );
  }
}
