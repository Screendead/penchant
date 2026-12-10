// What the one-app pitch adds to the app's own widgets: the dial with food
// and the session on its rim, the one bar, the day's line of figures.

import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/dial_layout.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/home/session_preview_page.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/bead_painter.dart';
import 'package:tracker/widgets/day_dial.dart';
import 'package:tracker/widgets/day_picker.dart';
import 'package:tracker/widgets/penchant_mark.dart';
import 'package:tracker/widgets/tally_row.dart';

import 'day.dart';

class OneDial extends StatelessWidget {
  const OneDial({super.key, this.side = 320});

  final double side;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: side,
      child: FittedBox(
        child: SizedBox.square(
          dimension: DialFace.side,
          child: Stack(
            children: <Widget>[
              DayDial(
                day: today,
                today: today,
                entries: beads(afternoon),
                semanticsLabel: null,
                onBeadTap: (_) {},
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _RimPainter(
                      ink: scheme.onSurface,
                      ground: scheme.surface,
                      meals: rimMeals,
                      from: minuteOfDay(session.at),
                      minutes: session.plan.minutes.toDouble(),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Food with no bead of its own as an ink dot on the rim, and the session as
// an arc as long as it lasts: hollow until it is done.
class _RimPainter extends CustomPainter {
  _RimPainter({
    required this.ink,
    required this.ground,
    required this.meals,
    required this.from,
    required this.minutes,
  });

  final Color ink;
  final Color ground;
  final List<double> meals;
  final double from;
  final double minutes;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    for (final double m in meals) {
      final Offset p = dialPoint(dialAngle(m), DialFace.disc);
      canvas
        ..drawCircle(p, 6, Paint()..color = ground)
        ..drawCircle(p, 4, Paint()..color = ink);
    }
    final Rect rim = Rect.fromCircle(
      center: Offset.zero,
      radius: DialFace.disc,
    );
    final double start = dialAngle(from);
    final double sweep = minutes / minutesPerDay * 2 * pi;
    for (final (double width, Color color) in <(double, Color)>[
      (13, ground),
      (9, ink),
      (5, ground),
    ]) {
      canvas.drawArc(
        rim,
        start,
        sweep,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = width
          ..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_RimPainter old) => old.ink != ink;
}

/// The rim's dot and arc again, as the key beside the line and the session.
class RimKey extends StatelessWidget {
  const RimKey.food({super.key}) : hollow = false;
  const RimKey.session({super.key}) : hollow = true;

  final bool hollow;

  @override
  Widget build(BuildContext context) {
    final Color ink = Theme.of(context).colorScheme.onSurface;
    return hollow
        ? Container(
            width: 20,
            height: 9,
            decoration: ShapeDecoration(
              shape: StadiumBorder(side: BorderSide(color: ink, width: 2)),
            ),
          )
        : Container(
            width: 8,
            height: 8,
            decoration: ShapeDecoration(
              shape: const CircleBorder(),
              color: ink,
            ),
          );
  }
}

/// "1,306 kcal · 66 g protein · 320 mg caffeine", its numbers as the
/// tallies set theirs.
class DayLine extends StatelessWidget {
  const DayLine({super.key});

  @override
  Widget build(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final TextStyle words = DialTypeScale.bodyS.copyWith(
      color: colors.muted,
      fontSize: 13.5,
    );
    return InkWell(
      onTap: () {},
      child: SizedBox(
        height: 36,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            const RimKey.food(),
            const SizedBox(width: 9),
            Text.rich(
              TextSpan(
                style: words,
                children: <InlineSpan>[
                  for (final (int i, (Nutrient n, String unit))
                      in const <(Nutrient, String)>[
                        (Nutrient.kcal, 'kcal'),
                        (Nutrient.proteinG, 'g protein'),
                        (Nutrient.caffeineMg, 'mg caffeine'),
                      ].indexed) ...<InlineSpan>[
                    if (i > 0) const TextSpan(text: '   '),
                    TextSpan(
                      text: dayFigure(foodDay, n),
                      style: type.monoM.copyWith(fontSize: 17),
                    ),
                    TextSpan(text: ' $unit'),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 4),
            StrokeIcon(DialGlyph.right, size: 14, color: colors.muted),
          ],
        ),
      ),
    );
  }
}

/// The habits' tallies, the app's own tiles.
List<Widget> tallies(DateTime now) => <Widget>[
  for (final Vice v in habits)
    TallyRow(
      vice: v,
      mark: marks[v.id]!,
      total: totalOf(v, now),
      day: today,
      onLog: (_) {},
    ),
];

/// Today's session and, under a hairline, the coach's latest line.
class SessionAndCoach extends StatelessWidget {
  const SessionAndCoach({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border.all(color: colors.line),
        borderRadius: BorderRadius.circular(DialRadius.tile),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 7, 4),
            child: Row(
              children: <Widget>[
                const RimKey.session(),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        session.plan.title,
                        style: DialTypeScale.label.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                      Text(
                        '${formatClock(session.at)} · '
                        '${session.plan.minutes} min',
                        style: DialTypeScale.bodyS.copyWith(
                          color: colors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                TrainRoundButton(
                  icon: const TrainIcon(TrainGlyph.play),
                  tooltip: SessionPreviewPage.startLabel,
                  hue: train.accent,
                  size: 38,
                  onPressed: () {},
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 42),
            child: SizedBox(height: 1, child: ColoredBox(color: colors.line)),
          ),
          const CoachWordsRow(),
        ],
      ),
    );
  }
}

class CoachWordsRow extends StatelessWidget {
  const CoachWordsRow({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 7, 14, 8),
    child: Row(
      children: <Widget>[
        SizedBox(
          width: 20,
          child: TrainIcon(
            TrainGlyph.coach,
            size: 18,
            color: TrainColors.of(context).accent.ink,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            coachWords,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: DialTypeScale.body.copyWith(
              fontSize: 14,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
        const SizedBox(width: 6),
        StrokeIcon(
          DialGlyph.right,
          size: 16,
          color: DialColors.of(context).muted,
        ),
      ],
    ),
  );
}

/// Today's day picker with the menu beside it, in one row.
class OneHeader extends StatelessWidget {
  const OneHeader({super.key});

  @override
  Widget build(BuildContext context) => Row(
    children: <Widget>[
      const PenchantMark(size: 30),
      const SizedBox(width: 3),
      StrokeIcon(DialGlyph.down, size: 15, color: DialColors.of(context).muted),
      const SizedBox(width: 14),
      Expanded(child: oneDayPicker()),
    ],
  );
}

Widget oneDayPicker() => DayPicker(
  day: today,
  today: today,
  onSelect: (_) {},
  marks: marks,
  habits: habits,
);

/// The whole app's frame: Train's bar, ink where Train's is pink, with the
/// one Log button in the middle of it; a rail in a wide window.
class OneFrame extends StatelessWidget {
  const OneFrame({
    super.key,
    required this.child,
    this.place = TrainPlace.today,
    this.logOpen = false,
  });

  final Widget child;
  final TrainPlace place;
  final bool logOpen;

  static const int waiting = 1;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    if (trainIsWide(context)) {
      return Scaffold(
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Container(
              width: 196,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                border: Border(right: BorderSide(color: colors.line)),
              ),
              padding: const EdgeInsets.fromLTRB(12, 22, 12, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 20),
                    child: Row(
                      children: <Widget>[
                        const PenchantMark(size: 28),
                        const SizedBox(width: 9),
                        Text(
                          'Penchant',
                          style: DialTypeScale.displayL.copyWith(
                            fontSize: 21,
                            color: scheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (final TrainPlace p in TrainPlace.values)
                    _Place(p, on: p == place, row: true),
                  const SizedBox(height: 18),
                  TrainButton(
                    label: 'Log',
                    icon: const StrokeIcon(DialGlyph.plus),
                    onPressed: () {},
                  ),
                  const Spacer(),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    child: Row(
                      children: <Widget>[
                        SizedBox(
                          width: 48,
                          child: Center(
                            child: StrokeIcon(
                              DialGlyph.gear,
                              size: 22,
                              color: colors.muted,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Settings',
                          style: DialTypeScale.label.copyWith(
                            color: colors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: child),
          ],
        ),
      );
    }
    return Scaffold(
      body: SafeArea(bottom: false, child: child),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          border: Border(top: BorderSide(color: colors.line)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 0),
            child: Row(
              children: <Widget>[
                for (final TrainPlace p in TrainPlace.values) ...<Widget>[
                  if (p == TrainPlace.progress)
                    SizedBox(
                      width: 76,
                      child: Center(
                        heightFactor: 1,
                        child: LogDisc(open: logOpen),
                      ),
                    ),
                  Expanded(child: _Place(p, on: p == place)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class LogDisc extends StatelessWidget {
  const LogDisc({super.key, this.open = false, this.size = 54});

  final bool open;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: open ? scheme.surfaceContainerLow : scheme.primary,
        border: open ? Border.all(color: DialColors.of(context).line) : null,
      ),
      child: Center(
        child: StrokeIcon(
          open ? DialGlyph.close : DialGlyph.plus,
          size: size * 0.46,
          color: open ? scheme.onSurface : scheme.onPrimary,
        ),
      ),
    );
  }
}

class _Place extends StatelessWidget {
  const _Place(this.place, {required this.on, this.row = false});

  final TrainPlace place;
  final bool on;
  final bool row;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final Color ink = on ? scheme.onSurface : colors.muted;
    final bool counts = place == TrainPlace.coach;
    final Widget badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: scheme.onSurface,
      ),
      child: Text(
        '${OneFrame.waiting}',
        style: DialTypeScale.monoS.copyWith(
          color: scheme.surface,
          fontSize: 11,
          height: 14 / 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    final Widget pill = Container(
      width: row ? 48 : 52,
      height: 32,
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: on ? colors.surface2 : colors.surface2.withValues(alpha: 0),
      ),
      child: Center(child: TrainIcon(place.glyph, size: 22, color: ink)),
    );
    final Widget label = Text(
      place.label,
      maxLines: 1,
      style: DialTypeScale.label.copyWith(
        color: ink,
        fontSize: row ? 15 : 12,
        height: row ? 20 / 15 : 16 / 12,
        fontWeight: on ? FontWeight.w700 : FontWeight.w600,
      ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 6, horizontal: row ? 8 : 0),
      child: row
          ? Row(
              children: <Widget>[
                pill,
                const SizedBox(width: 10),
                Expanded(child: label),
                if (counts) badge,
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    pill,
                    if (counts) Positioned(right: -2, top: -4, child: badge),
                  ],
                ),
                const SizedBox(height: 3),
                label,
              ],
            ),
    );
  }
}

/// A habit as a small chip: its bead, its name, how many.
class CountChip extends StatelessWidget {
  const CountChip(this.vice, {super.key, this.count});

  final Vice vice;
  final int? count;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      HabitPip(mark: marks[vice.id]!, size: 9),
      const SizedBox(width: 5),
      Text(
        count == null ? vice.name : '$count ${vice.name}',
        style: DialTypeScale.bodyS.copyWith(
          fontWeight: FontWeight.w500,
          color: DialColors.of(context).habitInk(marks[vice.id]!),
        ),
      ),
    ],
  );
}
