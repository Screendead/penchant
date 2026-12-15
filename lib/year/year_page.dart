import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/providers/year_provider.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_sheet.dart' show weighWords;
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/widgets/circle_button.dart';
import 'package:tracker/widgets/info_box.dart';
import 'package:tracker/widgets/settings_card.dart';
import 'package:tracker/year/year_data.dart';
import 'package:tracker/year/year_painters.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// The year as a short run of cards, each one dial: the whole journal on the
/// first, then each habit, training and weigh-ins where there is enough to
/// draw. Worked out on the device from reads the app already makes.
class YearPage extends ConsumerStatefulWidget {
  const YearPage({super.key});

  static const String route = '/insights/year';
  static String title(int year) => 'Your $year';
  static const String rowSubtitle =
      'The year on one dial, worked out on this device';
  static const String loading = 'Working out your year';
  static const String failed = 'Your journal couldn’t be loaded.';
  static String empty(int year) => 'Nothing was logged in $year.';
  static const String foot =
      'Worked out on this device from your journal; nothing is sent. A total '
      'is what you logged, not a score.';
  static const String busiest = 'Busiest month';
  static const String quietest = 'Quietest month';
  static const String daysWith = 'Days with an entry';
  static const String clearDays = 'Days with nothing logged';
  static const String training = 'Training';
  static const String weighIns = 'Weigh-ins';
  static const String trained = 'Time trained';
  static const String firstSession = 'First session';
  static const String firstWeighIn = 'First';
  static const String latestWeighIn = 'Latest';
  static const String change = 'Change';

  /// "Since 14 October, so far", "January to today".
  static String span(YearSummary s) {
    final String since = DateFormat.MMMMd(formatLocale).format(s.start);
    return switch ((s.beganLate, s.running)) {
      (true, true) => 'Since $since, so far',
      (true, false) => 'Since $since',
      (false, true) => 'January to today',
      (false, false) => 'January to December',
    };
  }

  /// The year, or when it began after January, the day it began.
  static String since(YearSummary s, DateTime first) => first.month > 1
      ? 'Since ${DateFormat.MMMMd(formatLocale).format(first)}'
      : '${s.year}';

  static String month(int m) =>
      DateFormat.MMMM(formatLocale).format(DateTime(2000, m));

  static String perDay(MonthAverage a, String Function(num) label) =>
      '${month(a.month)} · ${label((a.perDay * 10).round() / 10)} a day';

  static String ofDays(int n, int span) =>
      '${formatCount(n)} of ${formatCount(span)}';

  static String time(int minutes) => minutes >= 120
      ? '${formatCount((minutes / 60).round())} hours'
      : '${formatCount(minutes)} minutes';

  /// Every timed session, or which of them the time is for.
  static String trainedTime(TrainingYear t) => t.timed == t.sessions
      ? time(t.minutes)
      : '${time(t.minutes)} over ${formatCount(t.timed)} timed '
            '${sessions(t.timed)}';

  static String daysLogged(int n) =>
      pluralWord(n, one: 'day logged', other: 'days logged');

  static String sessions(int n) =>
      pluralWord(n, one: 'session', other: 'sessions');

  static String onDays(int n) =>
      'on ${formatCount(n)} ${pluralWord(n, one: 'day', other: 'days')}';

  @override
  ConsumerState<YearPage> createState() => _YearPageState();
}

class _YearPageState extends ConsumerState<YearPage> {
  final PageController _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _step(int by, int count) {
    final int to = (_page + by).clamp(0, count - 1);
    if (to == _page) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(to);
    } else {
      _pages.animateToPage(
        to,
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final DateTime today = ref.watch(todayProvider);
    final int year = reviewYearFor(today) ?? today.year;
    final AsyncValue<YearSummary?> summary = ref.watch(
      yearSummaryProvider(year),
    );
    final List<Widget>? cards = switch (summary) {
      AsyncData(value: final YearSummary s) => _cards(s),
      _ => null,
    };
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 58,
        leadingWidth: 56,
        automaticallyImplyLeading: false,
        leading: Padding(
          padding: const EdgeInsets.only(left: DialSpace.m),
          child: Center(
            child: CircleButton(
              icon: DialGlyph.close,
              tooltip: 'Close',
              onPressed: () => Navigator.of(context).maybePop(),
            ),
          ),
        ),
        titleSpacing: DialSpace.m,
        title: cards == null || cards.length < 2
            ? null
            : _Segments(count: cards.length, at: _page),
        actions: const <Widget>[SizedBox(width: DialSpace.gutter)],
      ),
      body: switch (summary) {
        AsyncError() => Padding(
          padding: const EdgeInsets.all(DialSpace.gutter),
          child: InfoBox(
            message: YearPage.failed,
            isError: true,
            onRetry: () {
              ref.invalidate(viceActivityRangeForUserProvider);
              ref.invalidate(viceListForUserProvider);
            },
          ),
        ),
        AsyncData(value: null) => Padding(
          padding: const EdgeInsets.all(DialSpace.gutter),
          child: InfoBox(message: YearPage.empty(year)),
        ),
        _ when cards != null => LayoutBuilder(
          builder: (BuildContext context, BoxConstraints box) =>
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                // A tap on either edge steps, as a story does.
                onTapUp: (TapUpDetails tap) {
                  final double x = tap.localPosition.dx;
                  if (x > box.maxWidth * 0.7) _step(1, cards.length);
                  if (x < box.maxWidth * 0.3) _step(-1, cards.length);
                },
                child: PageView(
                  controller: _pages,
                  onPageChanged: (int i) => setState(() => _page = i),
                  children: <Widget>[
                    for (int i = 0; i < cards.length; i++)
                      _ActiveCard(active: i == _page, child: cards[i]),
                  ],
                ),
              ),
        ),
        _ => const Center(child: _Working()),
      },
    );
  }

  List<Widget> _cards(YearSummary s) {
    final Map<String, HabitMark> marks = habitMarks(
      ref.watch(viceListProvider).value ?? const [],
    );
    final bool pounds =
        ref.watch(trainingProfileProvider).value?.liftsInPounds ?? false;
    return <Widget>[
      _CoverCard(summary: s, marks: marks),
      for (final HabitYear h in s.habits)
        _HabitCard(
          summary: s,
          habit: h,
          mark: marks[h.vice.id] ?? const HabitMark(0),
        ),
      if (s.training case final TrainingYear t)
        _TrainingCard(summary: s, training: t),
      if (s.weight case final WeightYear w)
        _WeightCard(summary: s, weight: w, pounds: pounds),
    ];
  }
}

class _Working extends StatelessWidget {
  const _Working();

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: <Widget>[
      const SizedBox.square(
        dimension: 22,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      const SizedBox(height: DialSpace.s),
      Text(
        YearPage.loading,
        style: DialTypeScale.body.copyWith(color: DialColors.of(context).muted),
      ),
    ],
  );
}

/// Story progress: one hairline per card, filled up to the one shown.
class _Segments extends StatelessWidget {
  const _Segments({required this.count, required this.at});

  final int count;
  final int at;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    return Semantics(
      label: 'Card ${at + 1} of $count',
      child: Row(
        children: <Widget>[
          for (int i = 0; i < count; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: AnimatedContainer(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 240),
                height: 3,
                decoration: BoxDecoration(
                  color: i <= at ? scheme.onSurface : colors.line,
                  borderRadius: skinRadius(context, DialRadius.pill),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Tells a card's dial when its card is the one shown.
class _ActiveCard extends InheritedWidget {
  const _ActiveCard({required this.active, required super.child});

  final bool active;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_ActiveCard>()?.active ?? true;

  @override
  bool updateShouldNotify(_ActiveCard old) => old.active != active;
}

/// A card's frame: kicker, title, the dial with its centre, then rows.
class _Card extends StatelessWidget {
  const _Card({
    required this.kicker,
    required this.title,
    required this.dial,
    required this.rows,
    this.titleColor,
    this.foot,
  });

  final String kicker;
  final String title;
  final Color? titleColor;
  final Widget dial;
  final List<Widget> rows;
  final String? foot;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final double side = min(box.maxWidth - 2 * DialSpace.gutter, 360);
        return ListView(
          padding: const EdgeInsets.fromLTRB(
            DialSpace.gutter,
            DialSpace.xs,
            DialSpace.gutter,
            DialSpace.xxxl,
          ),
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: DialSpace.xxs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    kicker,
                    style: DialTypeScale.label.copyWith(color: colors.muted),
                  ),
                  const SizedBox(height: DialSpace.xxs),
                  Semantics(
                    header: true,
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.6,
                      child: Text(
                        title,
                        style: CardStyles.heading(
                          context,
                        ).copyWith(color: titleColor ?? scheme.onSurface),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: DialSpace.m),
            Center(
              child: SizedBox.square(dimension: side, child: dial),
            ),
            if (rows.isNotEmpty) DialCard(top: DialSpace.m, children: rows),
            if (foot case final String text) CardFoot(text),
          ],
        );
      },
    );
  }
}

/// The dial, drawn round once when its card first shows; under reduce
/// motion it fades in whole over 150 ms.
class _YearDial extends StatefulWidget {
  const _YearDial({
    required this.painter,
    required this.centre,
    required this.semantics,
  });

  final YearDialPainter Function(double progress) painter;
  final Widget centre;
  final String semantics;

  @override
  State<_YearDial> createState() => _YearDialState();
}

class _YearDialState extends State<_YearDial>
    with SingleTickerProviderStateMixin {
  // Preserved, so reduce motion's 150 ms fade is not cut to a twentieth.
  late final AnimationController _draw = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bool reduced = MediaQuery.disableAnimationsOf(context);
    _draw.duration = reduced
        ? const Duration(milliseconds: 150)
        : const Duration(milliseconds: 1600);
    if (!_started && _ActiveCard.of(context)) {
      _started = true;
      _draw.forward();
    }
  }

  @override
  void dispose() {
    _draw.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool reduced = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _draw,
      builder: (BuildContext context, Widget? centre) {
        final double t = reduced
            ? 1
            : Curves.easeInOutCubic.transform(_draw.value);
        final double centreIn = reduced
            ? 1
            : Curves.easeOut.transform(
                ((_draw.value - 0.55) / 0.45).clamp(0.0, 1.0),
              );
        final Widget dial = Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Semantics(
              image: true,
              label: widget.semantics,
              child: CustomPaint(painter: widget.painter(t)),
            ),
            Center(
              child: Opacity(opacity: centreIn, child: centre),
            ),
          ],
        );
        return reduced ? Opacity(opacity: _draw.value, child: dial) : dial;
      },
      child: widget.centre,
    );
  }
}

/// The figure in the middle of a dial, kept inside its hub at any text size.
class _Centre extends StatelessWidget {
  const _Centre({
    required this.figure,
    required this.words,
    this.under,
    this.width = 0.4,
  });

  final String figure;
  final String words;
  final String? under;

  /// Of the dial's side: the hub left inside the innermost ring.
  final double width;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    return FractionallySizedBox(
      widthFactor: width,
      heightFactor: width,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.4,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                figure,
                style: DialTypeScale.monoXL.copyWith(color: scheme.onSurface),
              ),
              Text(
                words,
                style: DialTypeScale.bodyL.copyWith(color: scheme.onSurface),
              ),
              if (under case final String text)
                Text(
                  text,
                  style: DialTypeScale.bodyS.copyWith(color: colors.muted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

YearDialPainter Function(double) _painter(
  BuildContext context,
  YearSummary s, {
  List<YearRing> rings = const <YearRing>[],
  List<(int, double)> trace = const <(int, double)>[],
  MonthAverage? busiest,
  MonthAverage? quietest,
  Color? mark,
}) {
  final ThemeData theme = Theme.of(context);
  final DialColors colors = DialColors.of(context);
  final DialType type = DialType.of(context);
  final DateFormat letter = DateFormat('MMMMM', formatLocale);
  final List<String> letters = <String>[
    for (int m = 1; m <= 12; m++) letter.format(DateTime(2000, m)),
  ];
  final TextStyle labels = type.dialNumeral.copyWith(
    fontSize: MediaQuery.textScalerOf(
      context,
    ).clamp(maxScaleFactor: 1.3).scale(12),
  );
  final int startDay = daysBetween(s.yearStart, s.start);
  final int endDay = daysBetween(s.yearStart, s.end);
  return (double progress) => YearDialPainter(
    year: s.year,
    rings: rings,
    startDay: startDay,
    endDay: endDay,
    ink: theme.colorScheme.onSurface,
    spoke: colors.spoke,
    line: colors.line,
    ground: theme.scaffoldBackgroundColor,
    labelStyle: labels,
    monthLetters: letters,
    busiestMonth: busiest?.month,
    quietestMonth: quietest?.month,
    markColor: mark,
    todayDay: s.running ? endDay - 1 : null,
    trace: trace,
    progress: progress,
  );
}

class _CoverCard extends StatelessWidget {
  const _CoverCard({required this.summary, required this.marks});

  final YearSummary summary;
  final Map<String, HabitMark> marks;

  @override
  Widget build(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final YearSummary s = summary;
    return _Card(
      kicker: YearPage.span(s),
      title: YearPage.title(s.year),
      dial: _YearDial(
        semantics:
            '${s.year} as a dial, one ring for each habit, oldest outside',
        painter: _painter(
          context,
          s,
          rings: <YearRing>[
            for (final HabitYear h in s.habits)
              YearRing(
                daily: h.daily,
                color: colors.habit(marks[h.vice.id] ?? const HabitMark(0)),
              ),
          ],
        ),
        centre: _Centre(
          figure: formatCount(s.daysLogged),
          words: YearPage.daysLogged(s.daysLogged),
          width: s.habits.length > 1 ? 0.22 : 0.4,
        ),
      ),
      rows: <Widget>[
        for (final HabitYear h in s.habits)
          _HabitRow(
            habit: h,
            color: colors.habit(marks[h.vice.id] ?? const HabitMark(0)),
          ),
        if (s.clearDays > 0)
          CardRow(
            label: YearPage.clearDays,
            value: Text(YearPage.ofDays(s.clearDays, s.spanDays)),
          ),
      ],
      foot: YearPage.foot,
    );
  }
}

class _HabitRow extends StatelessWidget {
  const _HabitRow({required this.habit, required this.color});

  final HabitYear habit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    // Stacked at accessibility sizes, as CardRow is.
    final bool stacked = MediaQuery.textScalerOf(context).scale(16) > 16 * 1.5;
    final Widget name = Text(
      habit.vice.name,
      style: DialTypeScale.label.copyWith(color: scheme.onSurface),
    );
    final Widget total = Text(
      habit.vice.units.label(habit.total),
      style: TextStyle(
        fontFamily: DialFonts.text,
        fontSize: 14,
        height: 1.2,
        color: colors.muted,
      ),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        child: Row(
          crossAxisAlignment: stacked
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: <Widget>[
            Padding(
              // On the first line's centre when the total goes under it.
              padding: EdgeInsets.only(
                top: stacked
                    ? (MediaQuery.textScalerOf(context).scale(20) - 10) / 2
                    : 0,
              ),
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: color,
                  shape: Skin.of(context).disc,
                ),
              ),
            ),
            const SizedBox(width: DialSpace.s),
            Expanded(
              child: stacked
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[name, total],
                    )
                  : Row(
                      children: <Widget>[
                        Expanded(child: name),
                        const SizedBox(width: DialSpace.s),
                        total,
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HabitCard extends StatelessWidget {
  const _HabitCard({
    required this.summary,
    required this.habit,
    required this.mark,
  });

  final YearSummary summary;
  final HabitYear habit;
  final HabitMark mark;

  @override
  Widget build(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final Color color = colors.habit(mark);
    final HabitYear h = habit;
    final String name = h.vice.name;
    return _Card(
      kicker: YearPage.since(summary, summary.start),
      title: name,
      titleColor: colors.habitInk(mark),
      dial: _YearDial(
        semantics: <String>[
          '$name through ${summary.year}',
          if (h.busiest case final MonthAverage b)
            'busiest in ${YearPage.month(b.month)}',
          if (h.quietest case final MonthAverage q)
            'quietest in ${YearPage.month(q.month)}',
        ].join(', '),
        painter: _painter(
          context,
          summary,
          rings: <YearRing>[YearRing(daily: h.daily, color: color)],
          busiest: h.busiest,
          quietest: h.quietest,
          mark: colors.habitInk(mark),
        ),
        centre: _Centre(
          figure: formatCount(h.total),
          words: h.vice.units.nameFor(h.total),
          // "63 times on 63 days" says one thing twice.
          under: h.total == h.daysLogged ? null : YearPage.onDays(h.daysLogged),
        ),
      ),
      rows: <Widget>[
        if (h.busiest case final MonthAverage b)
          CardRow(
            label: YearPage.busiest,
            subtitle: YearPage.perDay(b, h.vice.units.label),
            trailing: _MonthMark(color: colors.habitInk(mark), filled: true),
          ),
        if (h.quietest case final MonthAverage q)
          CardRow(
            label: YearPage.quietest,
            subtitle: YearPage.perDay(q, h.vice.units.label),
            trailing: _MonthMark(color: colors.habitInk(mark), filled: false),
          ),
        CardRow(
          label: YearPage.daysWith,
          value: Text(YearPage.ofDays(h.daysLogged, summary.spanDays)),
        ),
      ],
    );
  }
}

/// The key to the dial's month marks: filled for busiest, hollow for
/// quietest, drawn as the dial draws them.
class _MonthMark extends StatelessWidget {
  const _MonthMark({required this.color, required this.filled});

  final Color color;
  final bool filled;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: const Size(28, 12),
      painter: _MonthMarkPainter(
        color: color,
        filled: filled,
        ground: Theme.of(context).colorScheme.surfaceContainerLow,
      ),
    ),
  );
}

class _MonthMarkPainter extends CustomPainter {
  _MonthMarkPainter({
    required this.color,
    required this.filled,
    required this.ground,
  });

  final Color color;
  final bool filled;
  final Color ground;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect arc = Rect.fromCircle(
      center: Offset(size.width / 2, size.height * 2.6),
      radius: size.height * 2.2,
    );
    for (final (double width, Color c) in <(double, Color)>[
      (6, color),
      if (!filled) (3, ground),
    ]) {
      canvas.drawArc(
        arc,
        -pi / 2 - 0.5,
        1,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = width
          ..color = c,
      );
    }
  }

  @override
  bool shouldRepaint(_MonthMarkPainter old) =>
      old.color != color || old.filled != filled || old.ground != ground;
}

class _TrainingCard extends StatelessWidget {
  const _TrainingCard({required this.summary, required this.training});

  final YearSummary summary;
  final TrainingYear training;

  @override
  Widget build(BuildContext context) {
    final TrainingYear t = training;
    final List<double> minutes = List<double>.filled(summary.dayCount, 0);
    for (final MapEntry<int, int> e in t.minutesOn.entries) {
      minutes[e.key] = max(1, e.value).toDouble();
    }
    return _Card(
      kicker: YearPage.since(summary, t.first),
      title: YearPage.training,
      dial: _YearDial(
        semantics:
            '${formatCount(t.sessions)} ${YearPage.sessions(t.sessions)} '
            'marked on ${summary.year}',
        painter: _painter(
          context,
          summary,
          rings: <YearRing>[
            YearRing(
              daily: minutes,
              color: Theme.of(context).colorScheme.onSurface,
              full: 60,
              reach: 0.5,
              wash: false,
            ),
          ],
        ),
        centre: _Centre(
          figure: formatCount(t.sessions),
          words: YearPage.sessions(t.sessions),
        ),
      ),
      rows: <Widget>[
        if (t.minutes > 0)
          CardRow(
            label: YearPage.trained,
            value: Text(YearPage.trainedTime(t)),
          ),
        CardRow(
          label: YearPage.firstSession,
          value: Text(DateFormat.MMMMd(formatLocale).format(t.first)),
        ),
      ],
    );
  }
}

class _WeightCard extends StatelessWidget {
  const _WeightCard({
    required this.summary,
    required this.weight,
    required this.pounds,
  });

  final YearSummary summary;
  final WeightYear weight;
  final bool pounds;

  @override
  Widget build(BuildContext context) {
    final WeightYear w = weight;
    final DateFormat day = DateFormat.MMMMd(formatLocale);
    final double change = w.latest.kg - w.first.kg;
    final String latest = weighWords(w.latest.kg, pounds: pounds);
    final int split = latest.lastIndexOf(' ');
    final double low = w.all.map((e) => e.kg).reduce(min);
    final double high = w.all.map((e) => e.kg).reduce(max);
    return _Card(
      kicker: YearPage.since(summary, w.first.at),
      title: YearPage.weighIns,
      dial: _YearDial(
        semantics:
            '${formatCount(w.days.length)} weigh-ins marked on '
            '${summary.year}',
        painter: _painter(
          context,
          summary,
          trace: <(int, double)>[
            for (final WeighIn e in w.all)
              (
                daysBetween(summary.yearStart, e.at),
                high == low ? 0.5 : (e.kg - low) / (high - low),
              ),
          ],
        ),
        centre: _Centre(
          figure: latest.substring(0, split),
          words: latest.substring(split + 1),
          under: day.format(w.latest.at),
        ),
      ),
      rows: <Widget>[
        CardRow(
          label: YearPage.firstWeighIn,
          subtitle: day.format(w.first.at),
          value: Text(weighWords(w.first.kg, pounds: pounds)),
        ),
        CardRow(
          label: YearPage.latestWeighIn,
          subtitle: day.format(w.latest.at),
          value: Text(latest),
        ),
        CardRow(
          label: YearPage.change,
          value: Text(
            change.abs() < 0.05
                ? 'No change'
                : '${weighWords(change.abs(), pounds: pounds)} '
                      '${change < 0 ? 'less' : 'more'}',
          ),
        ),
      ],
    );
  }
}
