// Option C's Today: one box that takes anything, what it made of the day,
// and the dial and taps underneath.

import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/bead_painter.dart';

import 'day.dart';
import 'join.dart' show eatenFigures;
import 'parts.dart';

class TodayC extends StatelessWidget {
  const TodayC({super.key});

  @override
  Widget build(BuildContext context) => OneFrame(
    child: Column(
      children: <Widget>[
        const Padding(
          padding: EdgeInsets.fromLTRB(18, 5, 18, 0),
          child: OneHeader(),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            children: <Widget>[
              const _Box(),
              const SizedBox(height: 14),
              const _DialAndCounts(),
              const SizedBox(height: 6),
              const DayLine(),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  border: Border.all(color: DialColors.of(context).line),
                  borderRadius: BorderRadius.circular(DialRadius.tile),
                ),
                child: TrainRows(
                  inset: 66,
                  children: <Widget>[
                    for (final Eaten e in eaten.reversed) _Sorted(e),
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

class _Box extends StatelessWidget {
  const _Box();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: TrainIcon(
                  TrainGlyph.coach,
                  size: 20,
                  color: train.accent.ink,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${session.plan.title} at 18:00. $coachWords',
                  style: DialTypeScale.bodyL.copyWith(color: scheme.onSurface),
                ),
              ),
              const SizedBox(width: 8),
              TrainRoundButton(
                icon: const TrainIcon(TrainGlyph.play),
                tooltip: 'Start',
                hue: train.accent,
                size: 38,
                onPressed: () {},
              ),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            border: Border.all(color: scheme.onSurface, width: 1.5),
            borderRadius: BorderRadius.circular(DialRadius.card),
            boxShadow: DialShadows.card(Theme.of(context).brightness),
          ),
          padding: const EdgeInsets.fromLTRB(18, 15, 10, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Say, type or photograph anything',
                style: DialTypeScale.bodyL.copyWith(
                  fontWeight: FontWeight.w400,
                  color: colors.muted,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  TrainRoundButton(
                    icon: const TrainIcon(TrainGlyph.camera, size: 22),
                    tooltip: 'Photo',
                    onPressed: () {},
                  ),
                  const Spacer(),
                  TrainRoundButton(
                    icon: const StrokeIcon(DialGlyph.mic, size: 22),
                    tooltip: 'Speak',
                    onPressed: () {},
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DialAndCounts extends StatelessWidget {
  const _DialAndCounts();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    return Row(
      children: <Widget>[
        const OneDial(side: 186),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            children: <Widget>[
              for (final Vice v in habits)
                SizedBox(
                  height: 37,
                  child: Row(
                    children: <Widget>[
                      HabitPip(
                        mark: marks[v.id]!,
                        dim: totalOf(v, afternoon) == 0,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          v.name,
                          maxLines: 1,
                          softWrap: false,
                          style: DialTypeScale.body.copyWith(
                            fontSize: 13.5,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                      Text(
                        '${totalOf(v, afternoon)}',
                        style: type.monoM.copyWith(
                          fontSize: 16,
                          color: totalOf(v, afternoon) == 0
                              ? colors.muted
                              : colors.habitInk(marks[v.id]!),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 28,
                        height: 28,
                        decoration: ShapeDecoration(
                          color: scheme.surfaceContainerHigh,
                          shape: CircleBorder(
                            side: BorderSide(color: colors.line),
                          ),
                        ),
                        child: Center(
                          child: StrokeIcon(
                            DialGlyph.plus,
                            size: 14,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 6),
      ],
    );
  }
}

class _Sorted extends StatelessWidget {
  const _Sorted(this.eaten);

  final Eaten eaten;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final MealEntry e = eaten.meal.entry;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 52,
            child: Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Text(
                e.time!,
                style: DialTypeScale.monoM.copyWith(
                  fontSize: 13,
                  color: colors.muted,
                ),
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  e.text,
                  style: DialTypeScale.label.copyWith(color: scheme.onSurface),
                ),
                Text(
                  eatenFigures(eaten),
                  style: DialTypeScale.bodyS.copyWith(color: colors.muted),
                ),
                if (eaten.counts.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Wrap(
                      spacing: 12,
                      children: <Widget>[
                        for (final Vice v in eaten.counts) CountChip(v),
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
