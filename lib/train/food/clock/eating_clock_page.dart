import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/train/food/clock/eating_clock.dart';
import 'package:tracker/train/food/clock/eating_clock_preview.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/ui/food_parts.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/chart_text.dart';

final Provider<AsyncValue<EatingClock>> eatingClockProvider =
    Provider.autoDispose<AsyncValue<EatingClock>>((ref) {
      final DateTime today = ref.watch(todayProvider);
      return ref
          .watch(foodLogProvider)
          .whenData((List<LoggedMeal> log) => EatingClock.of(log, today));
    });

abstract final class EatingClockCopy {
  static const String title = 'When you eat';
  static const String entryDetail = 'Your eating window, day by day';
  static const String failed = 'Your meals didn’t load';
  static const String offlineTitle = 'You’re offline';
  static const String offlineBody =
      'These are the meals saved on this device. Any logged elsewhere count '
      'once you are back online.';
  static const String emptyTitle = 'Not enough days yet';
  static String emptyBody(int counted) =>
      'This page needs $clockMinDays days that each have two or more meals '
      'logged. ${counted == 0
          ? 'None so far'
          : counted == 1
          ? 'One so far'
          : '$counted so far'}.';
  static const String days = 'Every day';
  static const String keyWindow = 'First to last meal';
  static const String keyMeal = 'A meal';
  static const String keyUsual = 'Your usual window';
  static const String keyWeekend = 'Weekend';
  static const String keyOne = 'One meal only';
  static const String before = 'the 4 weeks before';
}

/// Minutes as "11 h 35", "1 h", "50 min", rounded to 5.
String clockSpan(double minutes) {
  final int m = (minutes.abs() / 5).round() * 5;
  // No-break spaces: "11 h 35" never wraps inside itself.
  if (m < 60) return '$m\u00a0min';
  final int h = m ~/ 60, r = m % 60;
  return r == 0
      ? '$h\u00a0h'
      : '$h\u00a0h\u00a0${r.toString().padLeft(2, '0')}';
}

/// Minutes past midnight as "08:40", rounded to 5.
String clockTime(double minute, {bool exact = false}) {
  final int m =
      (exact ? minute.round() : (minute / 5).round() * 5) % minutesInDay;
  return '${(m ~/ 60).toString().padLeft(2, '0')}:'
      '${(m % 60).toString().padLeft(2, '0')}';
}

String _shift(double minutes, String later, String earlier) =>
    '${clockSpan(minutes)} ${minutes >= 0 ? later : earlier}';

// "an 11 h 35", "a 12 h": eight, eleven and eighteen are said with a vowel.
String _a(String words) =>
    '${RegExp(r'^(8|11|18)\D').hasMatch(words) ? 'an' : 'a'} $words';

bool _none(double minutes) => (minutes.abs() / 5).round() == 0;

/// "between 1 h 10 and 2 h 30 later", or across zero "between 20 min earlier
/// and 40 min later".
String _between(Spread s, String later, String earlier) {
  if (s.low >= 0 || s.high <= 0) {
    final String word = s.high <= 0 ? earlier : later;
    final (double a, double b) = s.high <= 0
        ? (s.high, s.low)
        : (s.low, s.high);
    return 'between ${clockSpan(a)} and ${clockSpan(b)} $word';
  }
  return 'between ${_shift(s.low, later, earlier)} and '
      '${_shift(s.high, later, earlier)}';
}

/// The row on Food's Trends that opens [EatingClockPage], there only while
/// its preview is on.
class EatingClockRow extends ConsumerWidget {
  const EatingClockRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(eatingClockPreviewProvider)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: DialSpace.s),
      child: TrainCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: TrainInboxRow(
          icon: const TrainIcon(TrainGlyph.today),
          hue: TrainColors.of(context).sun,
          title: EatingClockCopy.title,
          detail: EatingClockCopy.entryDetail,
          onTap: () => unawaited(
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (BuildContext context) => const EatingClockPage(),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// When the person eats: the usual window, how much the first meal moves,
/// the weekend shift, and every day as a bar from first to last meal. It
/// describes and never advises: no target window.
class EatingClockPage extends ConsumerStatefulWidget {
  const EatingClockPage({super.key});

  static const String route = '/train/food/when';

  @override
  ConsumerState<EatingClockPage> createState() => _EatingClockPageState();
}

class _EatingClockPageState extends ConsumerState<EatingClockPage> {
  DateTime? _open;

  @override
  Widget build(BuildContext context) {
    final AsyncValue<EatingClock> clock = ref.watch(eatingClockProvider);
    final bool locked = ref.watch(sealerProvider) == null;
    final bool offline = ref.watch(offlineProvider).value ?? false;
    final TrainHue sun = TrainColors.of(context).sun;
    final EatingClock? c = clock.value;
    return TrainRoute(
      title: EatingClockCopy.title,
      eyebrow: 'Food',
      children: <Widget>[
        if (offline) ...<Widget>[
          const TrainNotice(
            title: EatingClockCopy.offlineTitle,
            body: EatingClockCopy.offlineBody,
            icon: StrokeIcon(DialGlyph.cloudOff),
          ),
          const SizedBox(height: DialSpace.s),
        ],
        if (clock case AsyncError<EatingClock>(:final Object error))
          TrainNotice(
            title: EatingClockCopy.failed,
            body: firestoreErrorMessage(error),
          )
        // Without the journal key every meal reads as missing.
        else if (locked || c == null)
          const Padding(
            padding: EdgeInsets.only(top: 96),
            child: Center(child: CircularProgressIndicator.adaptive()),
          )
        else ...<Widget>[
          if (c.usual case final Usual usual)
            _Figures(clock: c, usual: usual)
          else
            TrainEmpty(
              art: InkArt.dial,
              hue: sun,
              title: EatingClockCopy.emptyTitle,
              body: EatingClockCopy.emptyBody(c.countedDays),
            ),
          if (c.days.isNotEmpty) ...<Widget>[
            const SizedBox(height: DialSpace.l),
            const TrainSectionLabel(EatingClockCopy.days),
            TrainCard(
              padding: const EdgeInsets.fromLTRB(
                DialSpace.s,
                DialSpace.m,
                DialSpace.m,
                DialSpace.m,
              ),
              child: _Chart(
                clock: c,
                today: ref.watch(todayProvider),
                open: _open,
                onOpen: (DateTime d) =>
                    setState(() => _open = _open == d ? null : d),
              ),
            ),
            const SizedBox(height: DialSpace.s),
            _Key(usual: c.usual != null),
          ],
        ],
        const SizedBox(height: DialSpace.xl),
      ],
    );
  }
}

class _Figures extends StatelessWidget {
  const _Figures({required this.clock, required this.usual});

  final EatingClock clock;
  final Usual usual;

  @override
  Widget build(BuildContext context) {
    final ClockChanges ch = clock.changes;
    String? change(Spread? s, String more, String less) =>
        s != null && s.clear && !_none(s.value)
        ? _shift(s.value, more, less)
        : null;
    final List<String> usualChanges = <String>[
      if (change(ch.first, 'later', 'earlier') case final String c)
        'first meal $c',
      if (change(ch.last, 'later', 'earlier') case final String c)
        'last meal $c',
      if (change(ch.window, 'longer', 'shorter') case final String c)
        'window $c',
    ];
    final String? movesChange = change(ch.moves, 'more', 'less');
    final Spread? weekend = clock.weekend;
    final String weekendLine = weekend == null
        ? clock.weekendDays < minWeekendDays
              ? 'Too few weekend days logged to compare yet '
                    '(${clock.weekendDays} of $minWeekendDays)'
              : 'Too few weekdays logged to compare yet '
                    '(${clock.weekdays} of $minWeekdays)'
        : _none(weekend.value)
        ? 'Weekends run about the same as weekdays'
        : 'Weekends run ${_shift(weekend.value, 'later', 'earlier')} than weekdays';
    return TrainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _Figure(
            line:
                'Usually ${clockTime(usual.first)} to ${clockTime(usual.last)}, '
                '${_a(clockSpan(usual.window))} window',
            detail: usualChanges.isEmpty
                ? 'First and last meal, the middle of your last '
                      '${math.min(usualDays, clock.countedDays)} days'
                : 'Against ${EatingClockCopy.before}: '
                      '${usualChanges.join(', ')}.',
          ),
          const _Rule(),
          _Figure(
            line: weekendLine,
            detail: weekend == null
                ? 'Saturdays and Sundays need $minWeekendDays days, '
                      'weekdays $minWeekdays, each with two meals or more'
                : 'The middle of the day’s eating, '
                      '${_between(weekend, 'later', 'earlier')} '
                      '(90% sure)',
          ),
          const _Rule(),
          _Figure(
            line:
                'Your first meal moves about '
                '${clockSpan(usual.moves).replaceFirst('\u00a0min', '\u00a0minutes')} '
                'day to day',
            detail: movesChange == null
                ? 'Its usual spread, weekends included'
                : '$movesChange than ${EatingClockCopy.before}.',
          ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.line, required this.detail});

  final String line;
  final String detail;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: <Widget>[
      Text(
        line,
        style: DialTypeScale.bodyL.copyWith(
          color: Theme.of(context).colorScheme.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 2),
      Text(detail, style: foodSmall(context)),
    ],
  );
}

class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: DialSpace.s),
    child: Divider(height: 1, thickness: 1, color: DialColors.of(context).line),
  );
}

// The axis runs from [dayStartsAt] to the same time the next day.
double _x(double minute, double width) =>
    (minute - dayStartsAt) / minutesInDay * width;

const List<int> _hours = <int>[6, 12, 18, 24];

/// One row a day, newest first, each a bar from first to last meal on a 24
/// hour axis with a tick per meal, weekends banded and the usual window
/// behind them all. A row opens to that day's meals.
class _Chart extends StatelessWidget {
  const _Chart({
    required this.clock,
    required this.today,
    required this.open,
    required this.onOpen,
  });

  final EatingClock clock;
  final DateTime today;
  final DateTime? open;
  final ValueChanged<DateTime> onOpen;

  static const double rowHeight = 12;
  static const double _gap = 8;

  String _label(DateTime day) => day == today ? 'Today' : formatShortDay(day);

  @override
  Widget build(BuildContext context) {
    final TextStyle axis = DialType.of(
      context,
    ).monoS.copyWith(color: DialColors.of(context).muted);
    final double labels =
        <double>[
          chartLabelSize(context, 'Today', axis).width,
          for (final ClockDay d in clock.days)
            if (d.day.weekday == DateTime.monday)
              chartLabelSize(context, _label(d.day), axis).width,
        ].reduce(math.max) +
        _gap;
    final Usual? usual = clock.usual;
    Widget hours() => Padding(
      padding: EdgeInsets.only(left: labels),
      child: SizedBox(
        height: chartLabelSize(context, '00', axis).height,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints box) => Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              for (final int h in _hours)
                Positioned(
                  left: _x(h * 60.0, box.maxWidth) - 20,
                  width: 40,
                  child: Text(
                    (h % 24).toString().padLeft(2, '0'),
                    style: axis,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ExcludeSemantics(child: hours()),
        const SizedBox(height: 4),
        for (final ClockDay d in clock.days) ...<Widget>[
          _DayRow(
            key: ValueKey<DateTime>(d.day),
            day: d,
            usual: usual,
            labels: labels,
            label: d.day == today || d.day.weekday == DateTime.monday
                ? _label(d.day)
                : null,
            axis: axis,
            open: open == d.day,
            spoken: _spoken(d),
            onTap: () => onOpen(d.day),
          ),
          _Detail(day: open == d.day ? d : null, labels: labels),
        ],
        const SizedBox(height: 4),
        ExcludeSemantics(child: hours()),
      ],
    );
  }

  String _spoken(ClockDay d) {
    final String day = d.day == today ? 'Today' : formatDay(d.day);
    return switch (d.meals.length) {
      0 => '$day, no meals logged',
      1 => '$day, one meal, at ${clockTime(d.first * 1.0, exact: true)}',
      final int n =>
        '$day, $n meals, ${clockTime(d.first * 1.0, exact: true)} to '
            '${clockTime(d.last * 1.0, exact: true)}',
    };
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({
    super.key,
    required this.day,
    required this.usual,
    required this.labels,
    required this.label,
    required this.axis,
    required this.open,
    required this.spoken,
    required this.onTap,
  });

  final ClockDay day;
  final Usual? usual;
  final double labels;
  final String? label;
  final TextStyle axis;
  final bool open;
  final String spoken;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors dial = DialColors.of(context);
    return Semantics(
      button: true,
      selected: open,
      label: spoken,
      excludeSemantics: true,
      onTap: day.meals.isEmpty ? null : onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: day.meals.isEmpty ? null : onTap,
        child: SizedBox(
          height: _Chart.rowHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                width: labels,
                // A week's label stands on its Monday and rises over the
                // rows above, which are weekdays.
                child: Stack(
                  clipBehavior: Clip.none,
                  children: <Widget>[
                    if (label case final String text)
                      Positioned(
                        left: 0,
                        right: 4,
                        bottom: -2,
                        child: Text(
                          text,
                          style: open
                              ? axis.copyWith(color: scheme.onSurface)
                              : axis,
                          maxLines: 1,
                          softWrap: false,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: CustomPaint(
                  painter: _RowPainter(
                    day: day,
                    usual: usual,
                    ink: scheme.onSurface,
                    muted: dial.muted,
                    line: dial.line,
                    wash: TrainColors.of(context).sun.wash,
                    open: open,
                    square: skinSquare(context),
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

class _RowPainter extends CustomPainter {
  const _RowPainter({
    required this.day,
    required this.usual,
    required this.ink,
    required this.muted,
    required this.line,
    required this.wash,
    required this.open,
    required this.square,
  });

  final ClockDay day;
  final Usual? usual;
  final Color ink;
  final Color muted;
  final Color line;
  final Color wash;
  final bool open;
  final bool square;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width, h = size.height, mid = h / 2;
    if (usual case final Usual u) {
      double onAxis(double m) => m < dayStartsAt ? m + minutesInDay : m;
      canvas.drawRect(
        Rect.fromLTRB(_x(onAxis(u.first), w), 0, _x(onAxis(u.last), w), h),
        Paint()..color = wash,
      );
    }
    if (day.weekend || open) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..color = ink.withValues(alpha: open ? 0.12 : 0.06),
      );
    }
    final Paint grid = Paint()
      ..color = line
      ..strokeWidth = 1;
    for (final int hr in _hours) {
      final double x = _x(hr * 60.0, w);
      canvas.drawLine(Offset(x, 0), Offset(x, h), grid);
    }
    if (day.meals.isEmpty) return;
    if (!day.counted) {
      canvas.drawCircle(
        Offset(_x(day.first * 1.0, w), mid),
        2.5,
        Paint()..color = ink,
      );
      return;
    }
    final double a = _x(day.first * 1.0, w), b = _x(day.last * 1.0, w);
    canvas.drawRRect(
      RRect.fromLTRBR(
        a,
        mid - 1.5,
        b,
        mid + 1.5,
        Radius.circular(square ? 0 : 1.5),
      ),
      Paint()..color = ink.withValues(alpha: 0.38),
    );
    final Paint tick = Paint()
      ..color = ink
      ..strokeWidth = 1.75
      ..strokeCap = square ? StrokeCap.butt : StrokeCap.round;
    for (final ClockMeal m in day.meals) {
      final double x = _x(m.minute * 1.0, w);
      canvas.drawLine(Offset(x, mid - 4), Offset(x, mid + 4), tick);
    }
  }

  @override
  bool shouldRepaint(_RowPainter old) =>
      old.day != day ||
      old.usual != usual ||
      old.ink != ink ||
      old.wash != wash ||
      old.line != line ||
      old.open != open ||
      old.square != square;
}

/// The open day's meals and their times, under its row.
class _Detail extends StatelessWidget {
  const _Detail({required this.day, required this.labels});

  final ClockDay? day;
  final double labels;

  @override
  Widget build(BuildContext context) {
    final bool still = trainStill(context);
    final ClockDay? d = day;
    return AnimatedSize(
      duration: still ? Duration.zero : DialMotion.fadeThrough,
      curve: DialMotion.travel,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: trainDuration(context, DialMotion.fadeThrough),
        child: d == null
            ? const SizedBox(width: double.infinity)
            : _meals(context, d),
      ),
    );
  }

  Widget _meals(BuildContext context, ClockDay d) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TextStyle time = DialType.of(
      context,
    ).monoS.copyWith(color: scheme.onSurface);
    final String head = <String>[
      DateFormat.MMMMEEEEd(formatLocale).format(d.day),
      if (d.counted)
        '${clockSpan(d.window * 1.0)} from first to last'
      else
        'one meal',
    ].join(' · ');
    return Padding(
      key: ValueKey<DateTime>(d.day),
      padding: EdgeInsets.fromLTRB(labels, DialSpace.s, 0, DialSpace.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(head, style: foodSmall(context)),
          const SizedBox(height: DialSpace.xxs),
          for (final ClockMeal m in d.meals)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(clockTime(m.minute * 1.0, exact: true), style: time),
                  const SizedBox(width: DialSpace.s),
                  Expanded(
                    child: Text(_what(m.meal.entry), style: foodTitle(context)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static String _what(MealEntry e) => e.text.trim().isNotEmpty
      ? e.text
      : e.items.map((MealItem i) => i.name).join(', ');
}

/// What the chart's marks are.
class _Key extends StatelessWidget {
  const _Key({required this.usual});

  final bool usual;

  @override
  Widget build(BuildContext context) {
    final Color ink = Theme.of(context).colorScheme.onSurface;
    Widget mark(Widget m) =>
        SizedBox(width: 18, height: 12, child: Center(child: m));
    Widget block(Color c) => mark(
      DecoratedBox(
        decoration: BoxDecoration(
          color: c,
          borderRadius: skinRadius(context, 2),
        ),
        child: const SizedBox(width: 16, height: 11),
      ),
    );
    Widget entry(Widget m, String words) => Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        m,
        const SizedBox(width: 6),
        Flexible(child: Text(words, style: foodSmall(context))),
      ],
    );
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Wrap(
          spacing: 16,
          runSpacing: 4,
          children: <Widget>[
            entry(
              mark(
                ColoredBox(
                  color: ink.withValues(alpha: 0.38),
                  child: const SizedBox(width: 16, height: 3),
                ),
              ),
              EatingClockCopy.keyWindow,
            ),
            entry(
              mark(
                ColoredBox(
                  color: ink,
                  child: const SizedBox(width: 2, height: 9),
                ),
              ),
              EatingClockCopy.keyMeal,
            ),
            entry(
              mark(
                DecoratedBox(
                  decoration: BoxDecoration(color: ink, shape: BoxShape.circle),
                  child: const SizedBox.square(dimension: 5),
                ),
              ),
              EatingClockCopy.keyOne,
            ),
            if (usual)
              entry(
                block(TrainColors.of(context).sun.wash),
                EatingClockCopy.keyUsual,
              ),
            entry(
              block(ink.withValues(alpha: 0.06)),
              EatingClockCopy.keyWeekend,
            ),
          ],
        ),
      ),
    );
  }
}
