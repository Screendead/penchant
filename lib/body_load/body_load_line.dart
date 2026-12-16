import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/body_load/body_load.dart';
import 'package:tracker/body_load/body_load_day.dart';
import 'package:tracker/body_load/body_load_preview.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/widgets/amount_sheet_frame.dart';

/// What the readout and its sheet say. Figures only: no limit, no advice.
abstract final class BodyLoadCopy {
  // The nearest 10 mg, or 5 below 50; whole grams.
  static String amount(LoadKind kind, double value) => switch (kind) {
    LoadKind.caffeine =>
      '${formatCount(value < 50 ? (value / 5).round() * 5 : (value / 10).round() * 10)} mg',
    LoadKind.alcohol => '${formatCount(max(1, value.round()))} g',
  };

  static String noStrength(int n) =>
      '${formatCount(n)} ${pluralWord(n, one: 'entry', other: 'entries')} '
      'with no strength not counted';

  static String method(LoadKind kind) => switch (kind) {
    LoadKind.caffeine =>
      'Worked out from each entry’s strength and time. How fast caffeine '
          'clears differs between people: half of it is gone in about 3 to 7 '
          'hours. The band spans that range; the line is 5 hours.',
    LoadKind.alcohol =>
      'Worked out from each entry’s strength and time. The body clears '
          'about one UK unit (8 g) of alcohol an hour, from about 6 to 10 g '
          'between people. The band spans that range; the line is 8 g.',
  };

  static const String now = 'Now';
  static const String bed = 'Bed';
  static String title(String habit) => '$habit still in you';
}

/// The next bedtime from [now], within a day.
DateTime nextBed(DateTime now, int bedMinute) {
  final DateTime today = startOfDay(now);
  final DateTime tonight = DateTime(
    today.year,
    today.month,
    today.day,
    bedMinute ~/ 60,
    bedMinute % 60,
  );
  return tonight.isAfter(now) ? tonight : addDays(tonight, 1);
}

DateTime _roundTo10(DateTime t) {
  final int over = t.minute % 10;
  final DateTime floor = DateTime(
    t.year,
    t.month,
    t.day,
    t.hour,
    t.minute - over,
  );
  return over >= 5 ? floor.add(const Duration(minutes: 10)) : floor;
}

/// "about 140 mg in you now, 70 mg at 23:00", or for alcohol "about 9 g of
/// alcohol to clear, by about 01:40".
String loadBody(
  HabitLoad load,
  DateTime now,
  DateTime bed, {
  required bool alwaysUse24HourFormat,
}) {
  String time(DateTime t) =>
      formatTime(t, alwaysUse24HourFormat: alwaysUse24HourFormat);
  final LoadCurve curve = load.curve;
  final double gone = clearBelow(load.kind);
  final DateTime? clear = curve.clearAfter(now);
  final String body = switch (load.kind) {
    LoadKind.caffeine =>
      'about ${BodyLoadCopy.amount(load.kind, curve.shown(now))} in you now, '
          '${curve.shown(bed) < gone ? 'clear by about ${time(_roundTo10(clear!))}' : '${BodyLoadCopy.amount(load.kind, curve.shown(bed))} at ${time(bed)}'}',
    LoadKind.alcohol =>
      'about ${BodyLoadCopy.amount(load.kind, curve.shown(now))} of alcohol to '
          'clear${clear == null ? '' : ', by about ${time(_roundTo10(clear))}'}',
  };
  return load.without == 0
      ? body
      : '$body; ${BodyLoadCopy.noStrength(load.without)}';
}

/// Under Today's dial, one line per habit with some still in you; each
/// opens its sheet. Nothing while the preview is off.
class BodyLoadLines extends ConsumerStatefulWidget {
  const BodyLoadLines({super.key});

  @override
  ConsumerState<BodyLoadLines> createState() => _BodyLoadLinesState();
}

class _BodyLoadLinesState extends ConsumerState<BodyLoadLines> {
  Timer? _minute;

  void _tick() {
    final DateTime now = clock.now();
    _minute = Timer(
      Duration(seconds: 60 - now.second, milliseconds: -now.millisecond),
      () {
        if (!mounted) return;
        setState(() {});
        _tick();
      },
    );
  }

  @override
  void initState() {
    super.initState();
    _tick();
  }

  @override
  void dispose() {
    _minute?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final List<HabitLoad>? loads = ref.watch(bodyLoadTodayProvider);
    if (loads == null) return const SizedBox.shrink();
    final DateTime now = clock.now();
    final DateTime bed = nextBed(now, ref.watch(bodyLoadBedProvider));
    final List<HabitLoad> shown = <HabitLoad>[
      for (final HabitLoad l in loads)
        if (l.curve.shown(now) >= clearBelow(l.kind)) l,
    ];
    if (shown.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: DialSpace.xs),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final HabitLoad l in shown)
            _LoadLine(
              key: ValueKey<String>('body-load-${l.vice.id}'),
              load: l,
              now: now,
              bed: bed,
            ),
        ],
      ),
    );
  }
}

class _LoadLine extends StatelessWidget {
  const _LoadLine({
    super.key,
    required this.load,
    required this.now,
    required this.bed,
  });

  final HabitLoad load;
  final DateTime now;
  final DateTime bed;

  @override
  Widget build(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String body = loadBody(
      load,
      now,
      bed,
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final TextStyle words = DialTypeScale.bodyS.copyWith(
      color: colors.muted,
      fontSize: 13.5,
      height: 1.35,
    );
    void open() => showBodyLoadSheet(context, load);
    final Widget swatch = _Swatch(color: colors.habit(load.mark));
    final Widget chevron = StrokeIcon(
      DialGlyph.right,
      size: 14,
      color: colors.muted,
    );
    final TextSpan span = TextSpan(
      style: words,
      children: <InlineSpan>[
        TextSpan(
          text: load.vice.name,
          style: TextStyle(
            color: scheme.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        TextSpan(text: ' · $body'),
      ],
    );
    final Widget text = Text.rich(span);
    return Semantics(
      button: true,
      label: '${load.vice.name}, $body',
      hint: 'Opens how it changes over the day',
      excludeSemantics: true,
      onTap: open,
      child: InkWell(
        onTap: open,
        borderRadius: skinRadius(context, DialRadius.tile),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: DialSize.minTapTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            // One line when a little shrinking fits it, as on the narrowest
            // phone; wrapped when that would make it small to read.
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints c) {
                final TextPainter measure = TextPainter(
                  text: span,
                  textScaler: MediaQuery.textScalerOf(context),
                  textDirection: Directionality.of(context),
                )..layout();
                final bool fits = (measure.width + 41) * 0.88 <= c.maxWidth;
                measure.dispose();
                return !fits
                    ? Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          swatch,
                          const SizedBox(width: 9),
                          Flexible(child: text),
                          const SizedBox(width: 4),
                          chevron,
                        ],
                      )
                    : Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              swatch,
                              const SizedBox(width: 9),
                              text,
                              const SizedBox(width: 4),
                              chevron,
                            ],
                          ),
                        ),
                      );
              },
            ),
          ),
        ),
      ),
    );
  }
}

// A short stretch of the band, in the habit's colour.
class _Swatch extends StatelessWidget {
  const _Swatch({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 14,
    height: 8,
    decoration: BoxDecoration(
      color: color.withValues(alpha: color.a * 0.35),
      border: Border(top: BorderSide(color: color, width: 2)),
      borderRadius: BorderRadius.circular(2),
    ),
  );
}

Future<void> showBodyLoadSheet(BuildContext context, HabitLoad load) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext context) => BodyLoadSheet(load: load),
    );

/// A habit's load over the 24 hours around now: the middle clearer as a
/// line, the fast-to-slow range as a band, now and bedtime marked.
class BodyLoadSheet extends ConsumerWidget {
  const BodyLoadSheet({super.key, required this.load});

  final HabitLoad load;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final DateTime now = clock.now();
    final DateTime bed = nextBed(now, ref.watch(bodyLoadBedProvider));
    final bool h24 = MediaQuery.alwaysUse24HourFormatOf(context);
    final String body = loadBody(load, now, bed, alwaysUse24HourFormat: h24);
    return AmountSheetFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            BodyLoadCopy.title(load.vice.name),
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: DialSpace.xs),
          Text(
            '${body[0].toUpperCase()}${body.substring(1)}.',
            style: DialTypeScale.body.copyWith(
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: DialSpace.m),
          Semantics(
            image: true,
            label: 'Chart of ${load.vice.name} still in you over 24 hours',
            excludeSemantics: true,
            child: SizedBox(
              height: 190,
              child: CustomPaint(
                size: Size.infinite,
                painter: _CurvePainter(
                  load: load,
                  now: now,
                  bed: bed,
                  colour: colors.habit(load.mark),
                  ink: theme.colorScheme.onSurface,
                  muted: colors.muted,
                  line: colors.line,
                  label: DialTypeScale.bodyS.copyWith(
                    color: colors.muted,
                    fontSize: 11.5,
                  ),
                  strong: DialTypeScale.bodyS.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                  textScaler: MediaQuery.textScalerOf(
                    context,
                  ).clamp(maxScaleFactor: 1.5),
                  h24: h24,
                ),
              ),
            ),
          ),
          const SizedBox(height: DialSpace.m),
          Text(
            BodyLoadCopy.method(load.kind),
            style: DialTypeScale.bodyS.copyWith(color: colors.muted),
          ),
        ],
      ),
    );
  }
}

class _CurvePainter extends CustomPainter {
  _CurvePainter({
    required this.load,
    required this.now,
    required this.bed,
    required this.colour,
    required this.ink,
    required this.muted,
    required this.line,
    required this.label,
    required this.strong,
    required this.textScaler,
    required this.h24,
  });

  final HabitLoad load;
  final DateTime now;
  final DateTime bed;
  final Color colour;
  final Color ink;
  final Color muted;
  final Color line;
  final TextStyle label;
  final TextStyle strong;
  final TextScaler textScaler;
  final bool h24;

  TextPainter _text(String s, TextStyle style) => TextPainter(
    text: TextSpan(text: s, style: style),
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
  )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final LoadCurve curve = load.curve;
    // From 16 hours before the hour now to 8 after it: the day so far and
    // the night ahead.
    final DateTime top = DateTime(now.year, now.month, now.day, now.hour);
    final DateTime start = top.subtract(const Duration(hours: 16));
    const int span = 24 * 60;
    final int offset = start.difference(curve.from).inMinutes;
    double v(List<double> s, int m) => s[(offset + m).clamp(0, s.length - 1)];
    double highest = 0;
    for (int m = 0; m <= span; m += 5) {
      highest = max(highest, v(curve.slow, m));
    }
    final double scaleTop = _niceTop(max(highest, clearBelow(load.kind) * 4));

    final TextPainter topLabel = _text(
      BodyLoadCopy.amount(load.kind, scaleTop),
      label,
    );
    final double axisH = _text('00', label).height + 6;
    final double markH = _text(BodyLoadCopy.now, strong).height + 4;
    final Rect plot = Rect.fromLTRB(0, markH, size.width, size.height - axisH);
    double x(int m) => plot.left + plot.width * m / span;
    double y(double value) =>
        plot.bottom - plot.height * min(1, value / scaleTop);

    final Paint rule = Paint()
      ..color = line
      ..strokeWidth = 1;
    canvas.drawLine(plot.bottomLeft, plot.bottomRight, rule);
    canvas.drawLine(
      Offset(plot.left, y(scaleTop)),
      Offset(plot.right, y(scaleTop)),
      rule..color = line.withValues(alpha: line.a * 0.5),
    );
    topLabel.paint(canvas, Offset(plot.left, y(scaleTop) + 3));

    // Every six hours along the foot.
    for (int m = 0; m <= span; m += 60) {
      final DateTime t = start.add(Duration(minutes: m));
      if (t.hour % 6 != 0) continue;
      canvas.drawLine(
        Offset(x(m), plot.bottom),
        Offset(x(m), plot.bottom + 4),
        Paint()
          ..color = line
          ..strokeWidth = 1,
      );
      final TextPainter p = _text(formatClock(t), label);
      final double left = (x(m) - p.width / 2).clamp(0, size.width - p.width);
      p.paint(canvas, Offset(left, plot.bottom + 6));
    }

    Path area(List<double> upper, List<double>? lower) {
      final Path path = Path()..moveTo(x(0), y(v(upper, 0)));
      for (int m = 5; m <= span; m += 5) {
        path.lineTo(x(m), y(v(upper, m)));
      }
      if (lower == null) {
        path
          ..lineTo(x(span), plot.bottom)
          ..lineTo(x(0), plot.bottom);
      } else {
        for (int m = span; m >= 0; m -= 5) {
          path.lineTo(x(m), y(v(lower, m)));
        }
      }
      return path..close();
    }

    canvas.drawPath(
      area(curve.slow, curve.fast),
      Paint()..color = colour.withValues(alpha: colour.a * 0.22),
    );
    canvas.drawPath(
      area(curve.fast, null),
      Paint()..color = colour.withValues(alpha: colour.a * 0.1),
    );
    final Path middle = Path()..moveTo(x(0), y(v(curve.middle, 0)));
    for (int m = 5; m <= span; m += 5) {
      middle.lineTo(x(m), y(v(curve.middle, m)));
    }
    canvas.drawPath(
      middle,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..color = colour,
    );

    void mark(DateTime t, String name, {required bool dashed}) {
      final int m = t.difference(start).inMinutes;
      if (m < 0 || m > span) return;
      final double at = x(m);
      final Paint p = Paint()
        ..color = dashed ? muted : ink
        ..strokeWidth = 1.2;
      if (dashed) {
        for (double yy = plot.top; yy < plot.bottom; yy += 6) {
          canvas.drawLine(
            Offset(at, yy),
            Offset(at, min(yy + 3, plot.bottom)),
            p,
          );
        }
      } else {
        canvas.drawLine(Offset(at, plot.top), Offset(at, plot.bottom), p);
      }
      canvas.drawCircle(
        Offset(at, y(v(curve.middle, m))),
        3.5,
        Paint()..color = dashed ? muted : ink,
      );
      final TextPainter tp = _text(
        '$name ${formatTime(t, alwaysUse24HourFormat: h24)}',
        dashed ? label : strong,
      );
      // Now's label ends at its line and Bed's starts at its own, so the
      // two never cover each other.
      final double left = (dashed ? at + 3 : at - tp.width - 3).clamp(
        0,
        size.width - tp.width,
      );
      tp.paint(canvas, Offset(left, plot.top - tp.height - 2));
    }

    mark(now, BodyLoadCopy.now, dashed: false);
    mark(bed, BodyLoadCopy.bed, dashed: true);
  }

  static double _niceTop(double v) {
    for (final double step in <double>[
      5,
      10,
      20,
      25,
      50,
      100,
      150,
      200,
      250,
      300,
      400,
      500,
      750,
      1000,
    ]) {
      if (v <= step) return step;
    }
    return (v / 500).ceil() * 500;
  }

  @override
  bool shouldRepaint(_CurvePainter old) =>
      old.load != load || old.now != now || old.bed != bed;
}
