import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/widgets/train_words.dart';
import 'package:tracker/widgets/settings_card.dart';

/// What the strip knows of a session: still to come, or how its log ended.
enum SessionMarkState { planned, done, partial, skipped }

/// The seven days from [today]: each day's sessions as small ink marks by
/// kind, filled once done, ringed when partly done, struck through when
/// skipped. Movement snacks show only on a day that has nothing else.
class WeekStrip extends StatelessWidget {
  const WeekStrip({
    super.key,
    required this.sessions,
    required this.logs,
    required this.today,
    this.onSelected,
  });

  final List<ScheduledSession> sessions;
  final List<SessionLog> logs;
  final DateTime today;

  /// A tap on a day that has a session, with its first.
  final ValueChanged<ScheduledSession>? onSelected;

  static const int days = 7;

  static SessionMarkState stateOf(
    ScheduledSession session,
    List<SessionLog> logs,
  ) => switch (logFor(session, logs)?.outcome) {
    null => SessionMarkState.planned,
    SessionOutcome.done => SessionMarkState.done,
    SessionOutcome.partial => SessionMarkState.partial,
    SessionOutcome.skipped => SessionMarkState.skipped,
  };

  static String dayLabel(
    DateTime day,
    DateTime today,
    List<ScheduledSession> of,
    List<SessionLog> logs,
  ) {
    final String name = sameDay(day, today) ? 'Today' : formatDay(day);
    if (of.isEmpty) {
      return '$name, rest';
    }
    return <String>[
      name,
      for (final ScheduledSession s in of)
        switch (stateOf(s, logs)) {
          SessionMarkState.planned =>
            '${s.plan.title}, ${s.plan.minutes} minutes',
          SessionMarkState.done => '${s.plan.title}, done',
          SessionMarkState.partial => '${s.plan.title}, partly done',
          SessionMarkState.skipped => '${s.plan.title}, skipped',
        },
    ].join(', ');
  }

  List<ScheduledSession> _on(DateTime day) {
    final List<ScheduledSession> all = <ScheduledSession>[
      for (final ScheduledSession s in sessions)
        if (sameDay(s.at, day)) s,
    ];
    final List<ScheduledSession> main = <ScheduledSession>[
      for (final ScheduledSession s in all)
        if (s.plan.kind != SessionKind.snack) s,
    ];
    final List<ScheduledSession> shown = main.isEmpty
        ? all.take(1).toList()
        : main;
    return shown
      ..sort((ScheduledSession a, ScheduledSession b) => a.at.compareTo(b.at));
  }

  @override
  Widget build(BuildContext context) {
    final List<DateTime> week = <DateTime>[
      for (int i = 0; i < days; i++)
        DateTime(today.year, today.month, today.day + i),
    ];
    final List<List<ScheduledSession>> byDay = <List<ScheduledSession>>[
      for (final DateTime d in week) _on(d),
    ];
    final int rows = byDay.fold<int>(
      1,
      (int a, List<ScheduledSession> b) => max(a, b.length),
    );

    return DialCard(
      top: 0,
      children: <Widget>[
        // Seven columns leave each about 48 pt: the letters grow a little
        // with the text size and the spoken labels carry the rest.
        MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.5,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (int i = 0; i < days; i++)
                  Expanded(
                    child: _Day(
                      day: week[i],
                      isToday: i == 0,
                      sessions: byDay[i],
                      rows: rows,
                      logs: logs,
                      label: dayLabel(week[i], today, byDay[i], logs),
                      onTap: onSelected == null || byDay[i].isEmpty
                          ? null
                          : () => onSelected!(byDay[i].first),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({
    required this.day,
    required this.isToday,
    required this.sessions,
    required this.rows,
    required this.logs,
    required this.label,
    required this.onTap,
  });

  final DateTime day;
  final bool isToday;
  final List<ScheduledSession> sessions;
  final int rows;
  final List<SessionLog> logs;
  final String label;
  final VoidCallback? onTap;

  static const double _mark = 30;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);

    final Widget column = Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          formatWeekdayShort(day),
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.clip,
          style: theme.textTheme.labelMedium!.copyWith(
            fontSize: 12,
            height: 16 / 12,
            color: colors.muted,
          ),
        ),
        const SizedBox(height: 6),
        DecoratedBox(
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            color: isToday ? scheme.primary : null,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              child: Text(
                '${day.day}',
                textAlign: TextAlign.center,
                style: type.monoM.copyWith(
                  color: isToday ? scheme.onPrimary : scheme.onSurface,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: DialSpace.xs),
        for (int r = 0; r < rows; r++)
          Padding(
            padding: EdgeInsets.only(top: r == 0 ? 0 : 6),
            child: SizedBox.square(
              dimension: _mark,
              child: r < sessions.length
                  ? CustomPaint(
                      painter: SessionMarkPainter(
                        kind: sessions[r].plan.kind,
                        state: WeekStrip.stateOf(sessions[r], logs),
                        ink: scheme.onSurface,
                        paper: scheme.surfaceContainerLow,
                        faint: colors.spoke,
                      ),
                    )
                  : r == 0
                  ? Center(
                      child: Container(
                        width: 4,
                        height: 4,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colors.line,
                        ),
                      ),
                    )
                  : null,
            ),
          ),
      ],
    );

    return Semantics(
      label: label,
      button: onTap != null,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(DialRadius.tile),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: column,
        ),
      ),
    );
  }
}

/// A session's kind as an ink mark in a 30 pt square: a walk is a low wave,
/// easy a steady line, intervals a row of peaks, strength a bar with plates,
/// a snack a dot. Done sits reversed on an ink disc, partly done inside a
/// ring, skipped fainter under a stroke.
class SessionMarkPainter extends CustomPainter {
  SessionMarkPainter({
    required this.kind,
    required this.state,
    required this.ink,
    required this.paper,
    required this.faint,
  });

  final SessionKind kind;
  final SessionMarkState state;
  final Color ink;
  final Color paper;
  final Color faint;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = size.center(Offset.zero);
    final double r = size.shortestSide / 2;
    final Color glyph = switch (state) {
      SessionMarkState.done => paper,
      SessionMarkState.skipped => faint,
      SessionMarkState.planned || SessionMarkState.partial => ink,
    };
    if (state == SessionMarkState.done) {
      canvas.drawCircle(c, r - 1, Paint()..color = ink);
    } else {
      canvas.drawCircle(
        c,
        r - 1.5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = state == SessionMarkState.partial ? 1.6 : 1
          ..color = state == SessionMarkState.partial ? ink : faint,
      );
    }

    final Paint stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 1.8
      ..color = glyph;
    // Glyphs are drawn in a 16-unit box about the centre.
    final double u = r / 15 * 1.0;
    Offset p(double x, double y) => c + Offset(x, y) * u;

    switch (kind) {
      case SessionKind.walk:
        canvas.drawPath(
          Path()
            ..moveTo(p(-7, 1).dx, p(-7, 1).dy)
            ..cubicTo(
              p(-4, -4).dx,
              p(-4, -4).dy,
              p(-2, -4).dx,
              p(-2, -4).dy,
              p(0, 0).dx,
              p(0, 0).dy,
            )
            ..cubicTo(
              p(2, 4).dx,
              p(2, 4).dy,
              p(4, 4).dx,
              p(4, 4).dy,
              p(7, -1).dx,
              p(7, -1).dy,
            ),
          stroke,
        );
      case SessionKind.easy:
        canvas.drawLine(p(-7, 0), p(7, 0), stroke);
      case SessionKind.intervals:
        canvas.drawPath(
          Path()
            ..moveTo(p(-7.5, 4).dx, p(-7.5, 4).dy)
            ..lineTo(p(-5, -5).dx, p(-5, -5).dy)
            ..lineTo(p(-2.5, 4).dx, p(-2.5, 4).dy)
            ..lineTo(p(0, -5).dx, p(0, -5).dy)
            ..lineTo(p(2.5, 4).dx, p(2.5, 4).dy)
            ..lineTo(p(5, -5).dx, p(5, -5).dy)
            ..lineTo(p(7.5, 4).dx, p(7.5, 4).dy),
          stroke,
        );
      case SessionKind.strength:
        canvas.drawLine(p(-7, 0), p(7, 0), stroke);
        final Paint plate = Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 2.6
          ..color = glyph;
        canvas.drawLine(p(-5, -4.5), p(-5, 4.5), plate);
        canvas.drawLine(p(5, -4.5), p(5, 4.5), plate);
      case SessionKind.snack:
        canvas.drawCircle(c, 2.2 * u, Paint()..color = glyph);
    }

    if (state == SessionMarkState.skipped) {
      canvas.drawLine(
        c + Offset(-r * 0.62, r * 0.62),
        c + Offset(r * 0.62, -r * 0.62),
        Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.6
          ..color = ink,
      );
    }
  }

  @override
  bool shouldRepaint(SessionMarkPainter old) =>
      old.kind != kind ||
      old.state != state ||
      old.ink != ink ||
      old.paper != paper ||
      old.faint != faint;
}
