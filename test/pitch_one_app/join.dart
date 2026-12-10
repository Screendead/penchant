// The join: one thing had, told once. The log bar that says what went with a
// tap, the question asked once, the coach's rows, the entry's sheet and the
// Food page with what each item counted as.

import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/coach/chat_page.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/food/ui/day_nutrients.dart';
import 'package:tracker/train/food/ui/food_calendar.dart';
import 'package:tracker/train/food/ui/food_day.dart';
import 'package:tracker/train/food/ui/food_page.dart';
import 'package:tracker/train/nutrition.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/amount_fields.dart';
import 'package:tracker/widgets/amount_sheet_frame.dart';
import 'package:tracker/widgets/bead_painter.dart';
import 'package:tracker/widgets/time_dial.dart';
import 'package:tracker/widgets/undo_bar.dart';

import 'day.dart';
import 'parts.dart';

/// The log bar as the app draws it, with a second line and up to two steps.
SnackBar joinBar({
  required String what,
  required String detail,
  required List<String> steps,
}) => SnackBar(
  persist: false,
  behavior: SnackBarBehavior.floating,
  duration: undoDuration,
  padding: const EdgeInsets.fromLTRB(18, 6, 6, 6),
  content: Builder(
    builder: (BuildContext context) {
      final Color ink = Theme.of(context).snackBarTheme.actionTextColor!;
      return Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const SizedBox(height: 7),
                Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      const TextSpan(text: 'Logged '),
                      TextSpan(text: what, style: undoBarBold),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: DialTypeScale.bodyS.copyWith(
                    color: ink.withValues(alpha: 0.78),
                  ),
                ),
                Wrap(
                  spacing: 18,
                  children: <Widget>[
                    for (final String s in steps)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        child: Text(
                          s,
                          style: TextStyle(
                            color: ink,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          UndoCountdownButton(window: undoDuration, onPressed: () {}),
        ],
      );
    },
  ),
);

/// Asked the first time a food is logged, and never again for it.
class CountsAs extends StatelessWidget {
  const CountsAs({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    TextStyle head() => DialTypeScale.label.copyWith(color: scheme.onSurface);
    return AmountSheetFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  drink.meal.entry.text,
                  style: DialTypeScale.displayM.copyWith(
                    fontSize: 20,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              SheetCloseButton(onPressed: () {}),
            ],
          ),
          Text(
            '$drinkKcal · $drinkSugar · $drinkCaffeine',
            style: DialTypeScale.bodyS.copyWith(color: colors.muted),
          ),
          const SizedBox(height: 18),
          Text('What does it count as?', style: head()),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final Vice v in habits)
                _HabitPill(v, on: drink.counts.contains(v)),
            ],
          ),
          const SizedBox(height: 20),
          Text('May your coach see each one, with its time?', style: head()),
          const SizedBox(height: 4),
          for (final Vice v in drink.counts)
            Row(
              children: <Widget>[
                HabitPip(mark: marks[v.id]!),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    v.name,
                    style: DialTypeScale.bodyL.copyWith(
                      fontSize: 15,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                Switch(value: true, onChanged: (_) {}),
              ],
            ),
          const SizedBox(height: 4),
          Text(
            'Switch one off and your Food page still adds it up. Your coach '
            'is only told that the day’s total leaves something out.',
            style: DialTypeScale.bodyS.copyWith(color: colors.muted),
          ),
          const SizedBox(height: 18),
          FilledButton(
            onPressed: () {},
            child: Text(
              'Save for next time',
              style: DialTypeScale.label.copyWith(fontSize: 16),
            ),
          ),
        ],
      ),
    );
  }
}

class _HabitPill extends StatelessWidget {
  const _HabitPill(this.vice, {required this.on});

  final Vice vice;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: ShapeDecoration(
        color: on ? colors.surface2 : scheme.surfaceContainerLow,
        shape: StadiumBorder(
          side: BorderSide(
            color: on ? scheme.onSurface : colors.line,
            width: on ? 1.5 : 1,
          ),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          HabitPip(mark: marks[vice.id]!),
          const SizedBox(width: 8),
          Text(
            vice.name,
            style: DialTypeScale.label.copyWith(
              fontSize: 14,
              color: scheme.onSurface,
            ),
          ),
          if (on) ...<Widget>[
            const SizedBox(width: 7),
            StrokeIcon(DialGlyph.check, size: 15, color: scheme.onSurface),
          ],
        ],
      ),
    );
  }
}

/// The coach's chat, as it is now, after the can's label was sent to it.
class CoachTold extends StatelessWidget {
  const CoachTold({super.key, required this.matched});

  /// The drink was tapped first, so the photo is of one already logged.
  final bool matched;

  @override
  Widget build(BuildContext context) {
    final DateTime when = matched ? at(14, 25) : drinkAt;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors dial = DialColors.of(context);
    return TrainScaffold(
      place: TrainPlace.coach,
      onPlace: (_) {},
      onSettings: () {},
      onBack: () {},
      subtitle: 'Changes your plan when you ask',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: ListView(
              reverse: true,
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(right: 24, top: 6),
                  child: _DrinkRow(matched: matched),
                ),
                CoachThreadBubble(
                  message: CoachMessage(
                    role: MessageRole.coach,
                    at: when,
                    trigger: CoachTrigger.message,
                    text: matched
                        ? '160 mg of caffeine and no protein in it. Eat '
                              'something before ${session.plan.title}.'
                        : '55 g of sugar and no protein. Fine before '
                              '${session.plan.title}, but make it the last '
                              'one today.',
                  ),
                ),
                CoachThreadBubble(
                  message: CoachMessage(
                    role: MessageRole.person,
                    at: when,
                    text: matched ? 'Had one of these' : 'Having this now',
                  ),
                  joined: true,
                ),
                const Align(
                  alignment: Alignment.centerRight,
                  child: LabelPhoto(),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
                    child: Text(
                      'YOU · ${matched ? '14:25' : '14:10'}',
                      style: TrainTypeScale.eyebrow.copyWith(color: dial.muted),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Container(
                    height: 48,
                    alignment: Alignment.centerLeft,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: dial.line),
                    ),
                    child: Text(
                      CoachChatPage.hint,
                      style: DialTypeScale.bodyL.copyWith(
                        fontWeight: FontWeight.w400,
                        color: dial.muted,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                TrainRoundButton(
                  icon: const TrainIcon(TrainGlyph.photo, size: 22),
                  tooltip: CoachChatPage.attach,
                  size: 46,
                  onPressed: () {},
                ),
                const SizedBox(width: 6),
                TrainRoundButton(
                  icon: const StrokeIcon(DialGlyph.mic, size: 22),
                  tooltip: 'Speak',
                  size: 46,
                  onPressed: () {},
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DrinkRow extends StatelessWidget {
  const _DrinkRow({required this.matched});

  final bool matched;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors dial = DialColors.of(context);
    Widget action(String label) => Text(
      label,
      style: DialTypeScale.label.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
        decoration: TextDecoration.underline,
      ),
    );
    return TrainChangeRow(
      glyph: TrainGlyph.food,
      what: matched
          ? 'Matched to your 14:10 Energy drink'
          : 'Logged Energy drink, 500 ml',
      below: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            matched
                ? '$drinkKcal, $drinkCaffeine. Counted once.'
                : '$drinkKcal, $drinkCaffeine',
            style: DialTypeScale.bodyS.copyWith(color: dial.muted),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 7),
          child: Wrap(
            spacing: 12,
            children: <Widget>[
              for (final Vice v in drink.counts) CountChip(v, count: 1),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Row(
            children: <Widget>[
              action(matched ? 'It was another' : 'Change'),
              const SizedBox(width: 20),
              action('Undo'),
            ],
          ),
        ),
      ],
    );
  }
}

/// A photo of an invented can's label, drawn rather than taken.
class LabelPhoto extends StatelessWidget {
  const LabelPhoto({super.key});

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(18),
    child: const SizedBox(
      width: 176,
      height: 180,
      child: CustomPaint(painter: _CanPainter()),
    ),
  );
}

class _CanPainter extends CustomPainter {
  const _CanPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Rect all = Offset.zero & size;
    canvas
      ..drawRect(
        all,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[Color(0xFF8B8173), Color(0xFF5B5146)],
          ).createShader(all),
      )
      ..drawRect(
        Rect.fromLTWH(0, size.height * 0.8, size.width, size.height * 0.2),
        Paint()..color = const Color(0xFF3F372E),
      )
      ..save()
      ..translate(size.width / 2, size.height / 2 + 8)
      ..rotate(-0.04);
    final RRect can = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 132, height: 250),
      const Radius.circular(16),
    );
    canvas
      ..drawRRect(
        can.shift(const Offset(5, 6)),
        Paint()
          ..color = const Color(0x66000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      )
      ..drawRRect(
        can,
        Paint()
          ..shader = const LinearGradient(
            colors: <Color>[
              Color(0xFF12342F),
              Color(0xFF2C7A6C),
              Color(0xFF1D554B),
              Color(0xFF0B241F),
            ],
            stops: <double>[0, 0.3, 0.65, 1],
          ).createShader(can.outerRect),
      );
    final Rect label = Rect.fromCenter(
      center: const Offset(0, 4),
      width: 106,
      height: 138,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(label, const Radius.circular(4)),
      Paint()..color = const Color(0xFFF2EFE6),
    );
    void write(String s, double x, double y, double pt, {bool end = false}) {
      final TextPainter t = TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            fontFamily: DialFonts.text,
            fontSize: pt,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1B1A17),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      t.paint(canvas, Offset(end ? x - t.width : x, y));
      t.dispose();
    }

    write('ENERGY DRINK', label.left + 8, label.top + 8, 11);
    write('500 ml', label.left + 8, label.top + 22, 8);
    write('per 100 ml', label.right - 8, label.top + 22, 8, end: true);
    for (final (int i, (String, String) row) in <(String, String)>[
      ('Energy', '47 kcal'),
      ('Fat', '0 g'),
      ('Carbs', '11.6 g'),
      ('Sugars', '11 g'),
      ('Protein', '0 g'),
      ('Caffeine', '32 mg'),
    ].indexed) {
      final double y = label.top + 38 + i * 16;
      canvas.drawLine(
        Offset(label.left + 8, y - 1.5),
        Offset(label.right - 8, y - 1.5),
        Paint()
          ..strokeWidth = 0.7
          ..color = const Color(0xFF8A857A),
      );
      write(row.$1, label.left + 8, y, 9);
      write(row.$2, label.right - 8, y, 9, end: true);
    }
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(-50, -125, max(10, 14), 250),
          const Radius.circular(7),
        ),
        Paint()
          ..color = const Color(0x40FFFFFF)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_CanPainter old) => false;
}

/// The entry's sheet, with the food that went with it over its fields.
class EntryWithFood extends StatefulWidget {
  const EntryWithFood({super.key});

  @override
  State<EntryWithFood> createState() => _EntryWithFoodState();
}

class _EntryWithFoodState extends State<EntryWithFood> {
  final TextEditingController _quantity = TextEditingController(text: '1');
  final TextEditingController _note = TextEditingController();
  final EntryTimeController _time = EntryTimeController(at: drinkAt);

  @override
  void dispose() {
    _quantity.dispose();
    _note.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    return AmountSheetFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SheetHabitHeader(vice: energy, onClose: () {}),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
            decoration: BoxDecoration(
              color: colors.surface2,
              borderRadius: BorderRadius.circular(DialRadius.tile),
            ),
            child: Row(
              children: <Widget>[
                TrainIcon(TrainGlyph.food, size: 20, color: scheme.onSurface),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        drink.meal.entry.text,
                        style: DialTypeScale.label.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                      Text(
                        '$drinkKcal · $drinkSugar · $drinkCaffeine',
                        style: DialTypeScale.bodyS.copyWith(
                          fontSize: 12.5,
                          color: colors.muted,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: <Widget>[
                          Text(
                            'Also counts as ',
                            style: DialTypeScale.bodyS.copyWith(
                              color: colors.muted,
                            ),
                          ),
                          const SizedBox(width: 3),
                          CountChip(junk),
                        ],
                      ),
                    ],
                  ),
                ),
                StrokeIcon(DialGlyph.pencil, size: 17, color: colors.muted),
              ],
            ),
          ),
          const SizedBox(height: 10),
          AmountFields(
            quantityController: _quantity,
            unit: energy.units,
            timeController: _time,
            editing: activitiesAt(
              afternoon,
            ).firstWhere((a) => a.viceID == energy.id).id,
            triggers: const <String>[],
            onTriggersChanged: (_) {},
            viceID: energy.id,
            viceName: energy.name,
            urge: null,
            onUrgeChanged: (_) {},
            noteController: _note,
          ),
        ],
      ),
    );
  }
}

/// "235 kcal · 160 mg caffeine": energy, then what there is of protein and
/// caffeine.
String eatenFigures(Eaten e) {
  final NutrientTotals t = e.meal.entry.totals;
  return <String>[
    figureWords(Nutrient.kcal, t[Nutrient.kcal]!),
    for (final (Nutrient n, String word) in const <(Nutrient, String)>[
      (Nutrient.proteinG, 'protein'),
      (Nutrient.caffeineMg, 'caffeine'),
    ])
      if ((t[n] ?? 0) >= 1) '${figureWords(n, t[n]!)} $word',
  ].join(' · ');
}

/// The Food page's day, each item with what it counted as.
class FoodDayCounted extends StatelessWidget {
  const FoodDayCounted({super.key});

  @override
  Widget build(BuildContext context) => TrainRoute(
    title: FoodPage.title,
    children: <Widget>[
      TrainChoiceChips<FoodTab>(
        even: true,
        options: <(FoodTab, String)>[
          for (final FoodTab t in FoodTab.values) (t, t.label),
        ],
        selected: const <FoodTab>{FoodTab.day},
        onTap: (_) {},
      ),
      const SizedBox(height: DialSpace.s),
      FoodDayPicker(
        day: today,
        today: today,
        first: DateTime(2026, 6),
        logged: <DateTime>{today},
        onDay: (_) {},
      ),
      const SizedBox(height: DialSpace.s),
      DayEnergyCard(
        day: foodDay,
        guide: nutritionFor(profile, strengthDay: false),
      ),
      const SizedBox(height: DialSpace.l),
      const TrainSectionLabel('Meals'),
      TrainCard(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: TrainRows(
          inset: DialSpace.m,
          children: <Widget>[for (final Eaten e in eaten.reversed) _Meal(e)],
        ),
      ),
    ],
  );
}

class _Meal extends StatelessWidget {
  const _Meal(this.eaten);

  final Eaten eaten;

  @override
  Widget build(BuildContext context) {
    final DialColors dial = DialColors.of(context);
    final MealEntry e = eaten.meal.entry;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 9, 12, 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  e.time!,
                  style: DialTypeScale.monoM.copyWith(
                    fontSize: 13,
                    color: dial.muted,
                  ),
                ),
                Text(
                  e.text,
                  style: DialTypeScale.label.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                Text(
                  eatenFigures(eaten),
                  style: DialTypeScale.bodyS.copyWith(color: dial.muted),
                ),
                if (eaten.counts.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Wrap(
                      spacing: 12,
                      children: <Widget>[
                        for (final Vice v in eaten.counts)
                          CountChip(v, count: 1),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          StrokeIcon(DialGlyph.down, size: 18, color: dial.muted),
        ],
      ),
    );
  }
}
