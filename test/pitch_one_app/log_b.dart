// The one Log button open: the app's fan with Food as a paper wedge among
// the habits, and what that wedge opens.

import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/fan_layout.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/amount_sheet_frame.dart';

import 'day.dart';
import 'join.dart' show eatenFigures;
import 'parts.dart';
import 'today_b.dart';

class LogOpen extends StatelessWidget {
  const LogOpen({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final Size size = MediaQuery.sizeOf(context);
    final Offset disc = Offset(size.width / 2, size.height - 71);
    final Offset centre = disc - const Offset(0, 196);
    final int n = habits.length + 1;
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: <Widget>[
          const TodayB(),
          Positioned.fill(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
              child: ColoredBox(color: colors.scrim),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            top: centre.dy - FanGeometry.outer - 62,
            child: Center(
              child: DecoratedBox(
                decoration: ShapeDecoration(
                  color: scheme.surfaceContainerLow,
                  shape: const StadiumBorder(),
                  shadows: DialShadows.pop(Theme.of(context).brightness),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 10,
                  ),
                  child: Text(
                    'Tap to log now · hold for amount and time',
                    style: DialTypeScale.bodyS.copyWith(
                      fontWeight: FontWeight.w500,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned.fromRect(
            rect: Rect.fromCircle(center: centre, radius: 170),
            child: CustomPaint(
              painter: _FanPainter(
                colors: colors,
                paper: scheme.surfaceContainerLow,
                ground: scheme.surface,
                ink: scheme.onSurface,
              ),
            ),
          ),
          for (int k = 0; k < n; k++)
            _label(
              context,
              centre + wedgeLabelPoint(k, n, 1) * 1.05,
              k < habits.length ? habits[k] : null,
            ),
          Positioned.fromRect(
            rect: Rect.fromCircle(center: centre, radius: 38),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                shape: BoxShape.circle,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  StrokeIcon(DialGlyph.mic, size: 22, color: scheme.onSurface),
                  Text(
                    'Say it',
                    style: DialTypeScale.bodyS.copyWith(
                      fontSize: 11,
                      height: 1.3,
                      color: colors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned.fromRect(
            rect: Rect.fromCircle(center: disc, radius: 27),
            child: const LogDisc(open: true),
          ),
        ],
      ),
    );
  }

  Widget _label(BuildContext context, Offset middle, Vice? vice) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    return Positioned(
      left: middle.dx - 52,
      top: middle.dy - 19,
      width: 104,
      child: Column(
        children: <Widget>[
          if (vice == null)
            Padding(
              padding: const EdgeInsets.only(bottom: 1),
              child: TrainIcon(
                TrainGlyph.food,
                size: 18,
                color: scheme.onSurface,
              ),
            ),
          Text(
            vice?.name ?? 'Food',
            style: DialTypeScale.label.copyWith(
              fontSize: (vice?.name.length ?? 0) > 11 ? 11 : 12.5,
              height: 1.2,
              color: vice == null ? scheme.onSurface : colors.wedgeInk,
            ),
          ),
          if (vice != null)
            Text(
              '+${vice.units.label(1)}',
              style: DialTypeScale.monoM.copyWith(
                fontSize: 11,
                height: 1.3,
                color: colors.wedgeInk,
              ),
            ),
        ],
      ),
    );
  }
}

class _FanPainter extends CustomPainter {
  _FanPainter({
    required this.colors,
    required this.paper,
    required this.ground,
    required this.ink,
  });

  final DialColors colors;
  final Color paper;
  final Color ground;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    final int n = habits.length + 1;
    for (int k = 0; k < n; k++) {
      final Path path = wedgePath(k, n, 1);
      final bool food = k == habits.length;
      final Color rim = food
          ? ink
          : colors
                .habitInk(marks[habits[k].id]!)
                .withValues(alpha: colors.bead.rimAlpha);
      canvas
        ..drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = 3
            ..color = ground,
        )
        ..drawPath(
          path,
          Paint()..color = food ? paper : colors.habit(marks[habits[k].id]!),
        )
        ..save()
        ..clipPath(path)
        ..drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3 + 2 * (food ? 1.25 : colors.bead.rimWidth)
            ..color = rim,
        )
        ..drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = ground,
        )
        ..restore();
    }
    for (int k = 0; k < n; k++) {
      final double a = wedgeStart(k, n);
      canvas.drawLine(
        Offset.fromDirection(a, FanGeometry.inner),
        Offset.fromDirection(a, FanGeometry.outer + 16),
        Paint()
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = ink.withValues(alpha: 0.45),
      );
    }
  }

  @override
  bool shouldRepaint(_FanPainter old) => true;
}

/// What Food opens: the foods already known by tap, or a photo, or words.
class FoodPicker extends StatelessWidget {
  const FoodPicker({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final List<(Eaten, String)> rows = <(Eaten, String)>[
      (drink, '500 ml'),
      (eaten.first, '200 ml'),
      (porridge, 'as this morning'),
      (lunch, '220 g'),
    ];
    return AmountSheetFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Food',
                  style: DialTypeScale.displayM.copyWith(
                    fontSize: 20,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              SheetCloseButton(onPressed: () {}),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              for (final (int i, (TrainGlyph?, String) way)
                  in const <(TrainGlyph?, String)>[
                    (TrainGlyph.camera, 'Photo'),
                    (null, 'Say or type it'),
                  ].indexed) ...<Widget>[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: TrainButton(
                    label: way.$2,
                    kind: TrainButtonKind.outline,
                    icon: way.$1 == null
                        ? const StrokeIcon(DialGlyph.mic)
                        : TrainIcon(way.$1!),
                    onPressed: () {},
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 18),
          const TrainSectionLabel('One tap, no signal needed'),
          for (final (int i, (Eaten e, String amount))
              in rows.indexed) ...<Widget>[
            if (i > 0)
              SizedBox(height: 1, child: ColoredBox(color: colors.line)),
            _SavedFood(e, amount),
          ],
        ],
      ),
    );
  }
}

class _SavedFood extends StatelessWidget {
  const _SavedFood(this.food, this.amount);

  final Eaten food;
  final String amount;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final MealEntry e = food.meal.entry;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  e.text.split(',').first,
                  style: DialTypeScale.label.copyWith(color: scheme.onSurface),
                ),
                Text(
                  '$amount · ${eatenFigures(food)}',
                  style: DialTypeScale.bodyS.copyWith(color: colors.muted),
                ),
                if (food.counts.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Wrap(
                      spacing: 12,
                      children: <Widget>[
                        for (final Vice v in food.counts) CountChip(v),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Container(
            width: 32,
            height: 32,
            decoration: ShapeDecoration(
              color: scheme.surfaceContainerHigh,
              shape: CircleBorder(side: BorderSide(color: colors.line)),
            ),
            child: Center(
              child: StrokeIcon(
                DialGlyph.plus,
                size: 16,
                color: scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
