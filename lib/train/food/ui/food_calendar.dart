import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// The day shown, with the days either side and the calendar behind its
/// date.
class FoodDayPicker extends StatelessWidget {
  const FoodDayPicker({
    super.key,
    required this.day,
    required this.today,
    required this.first,
    required this.logged,
    required this.onDay,
  });

  final DateTime day;
  final DateTime today;

  /// The earliest day the log follows.
  final DateTime first;
  final Set<DateTime> logged;
  final ValueChanged<DateTime> onDay;

  static const String previous = 'Previous day';
  static const String next = 'Next day';
  static const String choose = 'Choose a day';

  Future<void> _choose(BuildContext context) async {
    final DateTime? picked = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      // The sheet inside draws its own frame; this clear host has none.
      shape: const RoundedRectangleBorder(),
      builder: (BuildContext context) => SingleChildScrollView(
        child: _Calendar(day: day, today: today, first: first, logged: logged),
      ),
    );
    if (picked != null) onDay(picked);
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors dial = DialColors.of(context);
    return Row(
      children: <Widget>[
        TrainRoundButton(
          icon: const StrokeIcon(DialGlyph.left),
          tooltip: previous,
          onPressed: day.isAfter(first) ? () => onDay(addDays(day, -1)) : null,
        ),
        const SizedBox(width: DialSpace.xs),
        Expanded(
          child: Semantics(
            button: true,
            label: '${dayWord(day, today)}, ${dayPillDate(day, today)}',
            hint: choose,
            excludeSemantics: true,
            onTap: () => _choose(context),
            child: InkWell(
              onTap: () => _choose(context),
              borderRadius: skinRadius(context, DialRadius.tile),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Center(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: <Widget>[
                      Text(
                        dayWord(day, today),
                        style: DialTypeScale.displayM.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 6,
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              dayPillDate(day, today),
                              style: foodSmall(context),
                            ),
                          ),
                          StrokeIcon(
                            DialGlyph.down,
                            size: 14,
                            color: dial.muted,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: DialSpace.xs),
        TrainRoundButton(
          icon: const StrokeIcon(DialGlyph.right),
          tooltip: next,
          onPressed: day.isBefore(today) ? () => onDay(addDays(day, 1)) : null,
        ),
      ],
    );
  }
}

/// A month, Monday first, with a dot under each day that has a meal.
class _Calendar extends StatefulWidget {
  const _Calendar({
    required this.day,
    required this.today,
    required this.first,
    required this.logged,
  });

  final DateTime day;
  final DateTime today;
  final DateTime first;
  final Set<DateTime> logged;

  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  late DateTime _month = DateTime(widget.day.year, widget.day.month);

  void _turn(int by) =>
      setState(() => _month = DateTime(_month.year, _month.month + by));

  @override
  Widget build(BuildContext context) {
    final MaterialLocalizations l10n = MaterialLocalizations.of(context);
    final int lead = _month.weekday - 1;
    final int days = DateTime(_month.year, _month.month + 1, 0).day;
    final TextStyle small = foodSmall(context);
    return TrainSheet(
      title: FoodDayPicker.choose,
      children: <Widget>[
        Row(
          children: <Widget>[
            TrainRoundButton(
              icon: const StrokeIcon(DialGlyph.left),
              tooltip: 'Previous month',
              onPressed: _month.isAfter(widget.first) ? () => _turn(-1) : null,
            ),
            Expanded(
              child: Text(
                formatMonth(_month),
                textAlign: TextAlign.center,
                style: foodTitle(context),
              ),
            ),
            TrainRoundButton(
              icon: const StrokeIcon(DialGlyph.right),
              tooltip: 'Next month',
              onPressed:
                  DateTime(_month.year, _month.month + 1).isAfter(widget.today)
                  ? null
                  : () => _turn(1),
            ),
          ],
        ),
        const SizedBox(height: DialSpace.s),
        ExcludeSemantics(
          child: Row(
            children: <Widget>[
              for (int i = 1; i <= 7; i++)
                Expanded(
                  child: Text(
                    l10n.narrowWeekdays[i % 7],
                    textAlign: TextAlign.center,
                    style: small,
                  ),
                ),
            ],
          ),
        ),
        for (int week = 0; week * 7 < lead + days; week++)
          Row(
            children: <Widget>[
              for (int i = 0; i < 7; i++)
                Expanded(
                  child: switch (week * 7 + i - lead + 1) {
                    final int n when n >= 1 && n <= days => _cell(n),
                    _ => const SizedBox.shrink(),
                  },
                ),
            ],
          ),
        const SizedBox(height: DialSpace.s),
        Text(
          'A dot marks a day with a meal. It goes back 100 days.',
          textAlign: TextAlign.center,
          style: small,
        ),
      ],
    );
  }

  Widget _cell(int n) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DateTime date = DateTime(_month.year, _month.month, n);
    final bool open =
        !date.isBefore(widget.first) && !date.isAfter(widget.today);
    final bool selected = date == widget.day;
    final bool dot = widget.logged.contains(date);
    return Opacity(
      opacity: open ? 1 : 0.3,
      child: Semantics(
        button: open,
        selected: selected,
        label: '${formatDay(date)}${dot ? ', has a meal' : ''}',
        excludeSemantics: true,
        onTap: open ? () => Navigator.of(context).pop(date) : null,
        child: InkWell(
          customBorder: Skin.of(context).circle(),
          onTap: open ? () => Navigator.of(context).pop(date) : null,
          child: SizedBox(
            height: 52,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                DecoratedBox(
                  decoration: ShapeDecoration(
                    color: selected ? scheme.primary : null,
                    shape: Skin.of(context).circle(
                      date == widget.today && !selected
                          ? BorderSide(color: scheme.primary, width: 1.5)
                          : BorderSide.none,
                    ),
                  ),
                  child: SizedBox.square(
                    dimension: 36,
                    child: Center(
                      child: Text(
                        '$n',
                        textScaler: MediaQuery.textScalerOf(
                          context,
                        ).clamp(maxScaleFactor: 1.4),
                        style: DialTypeScale.monoM.copyWith(
                          color: selected ? scheme.onPrimary : scheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 3),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: dot
                        ? TrainColors.of(context).sun.fill
                        : Colors.transparent,
                    shape: Skin.of(context).disc,
                  ),
                  child: const SizedBox.square(dimension: 5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
