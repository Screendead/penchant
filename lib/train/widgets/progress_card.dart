import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/widgets/settings_card.dart';

/// Where he is in the programme: the week of 16 as a quiet arc of ticks
/// (lighter weeks as open dots), sessions done, and a line when this week is
/// a lighter one or the plan is paused. With no [weeks], or 0 (the pacing track,
/// which has no calendar) the arc is left out.
class ProgressCard extends StatelessWidget {
  const ProgressCard({
    super.key,
    required this.week,
    required this.weeks,
    required this.sessionsDone,
    this.lighterWeek = false,
    this.lighterWeeks = const <int>{8, 12, 16},
    this.pausedWhy,
  });

  /// 1-based.
  final int week;
  final int? weeks;
  final int sessionsDone;
  final bool lighterWeek;

  /// The programme's lighter weeks, marked on the arc.
  final Set<int> lighterWeeks;

  /// Set while the plan is paused; shown in place of the lighter-week line.
  final String? pausedWhy;

  static const String lighterLine =
      'A lighter week, on purpose: less work, and a look at how the last '
      'few went.';
  static const String pacingTitle = 'Pacing';
  static const String pacingLine =
      'No calendar here. You move on by how you feel the day after, not by '
      'the week.';

  static String sessionsLine(int n) =>
      '${pluralWord(n, one: 'session', other: 'sessions')} done';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final int? weeks = (this.weeks ?? 0) > 0 ? this.weeks : null;
    // Past the programme's end the cycle repeats; the arc stays full.
    final int shown = weeks == null ? week : min(week, weeks);
    final TextStyle quiet = theme.textTheme.bodySmall!.copyWith(
      color: colors.muted,
    );
    final String? note =
        pausedWhy ??
        (weeks == null
            ? pacingLine
            : lighterWeek
            ? lighterLine
            : null);

    final Widget words = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          weeks == null ? pacingTitle : 'Week $week of $weeks',
          style: type.displayM.copyWith(fontSize: 20, height: 1.2),
        ),
        const SizedBox(height: DialSpace.xxs),
        Text.rich(
          TextSpan(
            style: theme.textTheme.bodyMedium,
            children: <InlineSpan>[
              TextSpan(text: '$sessionsDone', style: type.monoM),
              TextSpan(text: ' ${sessionsLine(sessionsDone)}'),
            ],
          ),
        ),
        if (note != null) ...<Widget>[
          const SizedBox(height: DialSpace.xs),
          Text(note, style: quiet),
        ],
      ],
    );

    final Widget? arc = weeks == null
        ? null
        : Semantics(
            label:
                'Week $week of $weeks'
                '${lighterWeek ? ', a lighter week' : ''}',
            image: true,
            child: ExcludeSemantics(
              child: SizedBox(
                width: 104,
                height: 104,
                child: CustomPaint(
                  painter: _WeeksPainter(
                    week: shown,
                    weeks: weeks,
                    lighterWeeks: lighterWeeks,
                    ink: theme.colorScheme.onSurface,
                    faint: colors.spoke,
                    line: colors.line,
                    paper: theme.colorScheme.surfaceContainerLow,
                  ),
                  child: Center(
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      child: Text('$shown', style: type.monoL),
                    ),
                  ),
                ),
              ),
            ),
          );

    final bool stacked = MediaQuery.textScalerOf(context).scale(1) > 1.4;
    return DialCard(
      top: 0,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.all(18),
          child: arc == null
              ? words
              : stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    arc,
                    const SizedBox(height: DialSpace.s),
                    words,
                  ],
                )
              : Row(
                  children: <Widget>[
                    arc,
                    const SizedBox(width: DialSpace.m),
                    Expanded(child: MergeSemantics(child: words)),
                  ],
                ),
        ),
      ],
    );
  }
}

// An open arc, a week to each step: the weeks behind as one ink stroke, the
// weeks ahead as faint ticks, this week a ringed tip as the dial's hand has.
// A lighter week is an open dot.
class _WeeksPainter extends CustomPainter {
  _WeeksPainter({
    required this.week,
    required this.weeks,
    required this.lighterWeeks,
    required this.ink,
    required this.faint,
    required this.line,
    required this.paper,
  });

  final int week;
  final int weeks;
  final Set<int> lighterWeeks;
  final Color ink;
  final Color faint;
  final Color line;
  final Color paper;

  // The arc opens downward, 60 degrees wide.
  static const double _start = pi * 7 / 6;
  static const double _sweep = pi * 5 / 3;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = size.center(Offset.zero);
    final double r = size.shortestSide / 2 - 6;
    Offset at(double a, double radius) => c + Offset(sin(a), -cos(a)) * radius;
    double angle(int w) =>
        _start + (weeks == 1 ? 0 : _sweep * (w - 1) / (weeks - 1));

    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      _start - pi / 2,
      _sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = line,
    );
    if (week > 1) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        _start - pi / 2,
        angle(week) - _start,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 3
          ..color = ink,
      );
    }
    for (int w = 1; w <= weeks; w++) {
      if (w == week) {
        continue;
      }
      final double a = angle(w);
      final bool behind = w < week;
      if (lighterWeeks.contains(w)) {
        canvas.drawCircle(at(a, r), 3.2, Paint()..color = paper);
        canvas.drawCircle(
          at(a, r),
          3.2,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = behind ? ink : faint,
        );
      } else if (!behind) {
        canvas.drawLine(
          at(a, r - 5),
          at(a, r - 1),
          Paint()
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 1.2
            ..color = faint,
        );
      }
    }
    final Offset tip = at(angle(week), r);
    final bool lighterNow = lighterWeeks.contains(week);
    canvas.drawCircle(tip, 5.5, Paint()..color = lighterNow ? paper : ink);
    canvas.drawCircle(
      tip,
      5.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = ink,
    );
  }

  @override
  bool shouldRepaint(_WeeksPainter old) =>
      old.week != week ||
      old.weeks != weeks ||
      old.lighterWeeks != lighterWeeks ||
      old.ink != ink ||
      old.faint != faint ||
      old.line != line ||
      old.paper != paper;
}
