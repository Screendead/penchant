import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/call_it/call_it_preview.dart';
import 'package:tracker/call_it/call_it_providers.dart';
import 'package:tracker/call_it/call_scoring.dart';
import 'package:tracker/call_it/call_sheet.dart';
import 'package:tracker/call_it/calls.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/widgets/bead_painter.dart';
import 'package:tracker/widgets/settings_card.dart';

abstract final class CallItWords {
  static const String heading = 'This week’s call';
  static const String make = 'Make your call for this week';
  static const String locksTonight = 'Locks tonight at midnight.';
  static const String yours = 'Your call';
  static const String change = 'Change your call';
  static const String needsKey = 'Calls need your journal key';
  static const String needsKeyBody =
      'It hasn’t loaded on this device yet. Calls are sealed with it.';
  static const String loading = 'Working it out…';
  static const String historyHeading = 'How your calls went';
  static const String chartKey =
      'Bars are your ranges, the line across each your guess, the dot the '
      'week: filled inside the range, hollow outside.';
  static const String foot =
      'Each finished week is scored against its totals as this page counts '
      'them. Kept sealed on this iPhone.';

  static String noCall(DateTime week) =>
      'No call this week. The next opens '
      '${DateFormat.MMMMEEEEd(formatLocale).format(addDays(week, 7))} and '
      'locks that night.';

  static String lockedAt(DateTime week) =>
      'Locked since '
      '${DateFormat.EEEE(formatLocale).format(callLocksAt(week))}.';

  static String guess(CallItem item, String Function(num) label) =>
      '${formatCount(item.lo)} to ${label(item.hi)}, guess '
      '${formatCount(item.mid)}';

  static String soFar(num n) => '${formatCount(n)} so far';

  static String weeks(ItemScore s) {
    final DateFormat day = DateFormat.MMMd(formatLocale);
    return s.n == 1
        ? 'Week of ${day.format(s.weeks.first.weekStart)}'
        : '${formatCount(s.n)} weeks, '
              '${day.format(s.weeks.first.weekStart)} to '
              '${day.format(addDays(s.weeks.last.weekStart, 6))}';
  }
}

/// The weekly review's Call it section, while its preview switch is on: this
/// week's call and how earlier calls went.
class CallItSection extends ConsumerWidget {
  const CallItSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(callItPreviewProvider)) return const SizedBox.shrink();
    if (ref.watch(callStoreProvider) == null) {
      return const DialCard(
        children: <Widget>[
          CardRow(
            label: CallItWords.needsKey,
            subtitle: CallItWords.needsKeyBody,
          ),
        ],
      );
    }
    final AsyncValue<CallHistory> history = ref.watch(callHistoryProvider);
    final List<WeekCall>? calls = ref.watch(callsProvider).value;
    final CallHistory? h = history.value;
    // A journal that will not load is the page's own error to show.
    if (history.hasError) return const SizedBox.shrink();
    if (h == null || calls == null) {
      return const DialCard(
        children: <Widget>[CardRow(label: CallItWords.loading)],
      );
    }
    final WeekCall? current = calls
        .where((WeekCall c) => c.weekStart == h.week)
        .firstOrNull;
    final List<ItemScore> scores = scoreCalls(
      calls: calls,
      totals: h.totals,
      currentWeek: h.week,
      order: <String>[for (final CallSubject s in h.listed) s.id],
    ).where((ItemScore s) => h.known.containsKey(s.id)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const CardSectionLabel(CallItWords.heading),
        _ThisWeek(history: h, call: current),
        if (scores.isNotEmpty) ...<Widget>[
          const CardSectionLabel(CallItWords.historyHeading),
          for (final (int i, ItemScore s) in scores.indexed)
            _ScoreCard(
              score: s,
              subject: h.known[s.id]!,
              top: i == 0 ? 0 : DialSpace.s,
            ),
          const CardFoot(CallItWords.chartKey),
        ],
        const CardFoot(CallItWords.foot),
      ],
    );
  }
}

class _ThisWeek extends StatelessWidget {
  const _ThisWeek({required this.history, required this.call});

  final CallHistory history;
  final WeekCall? call;

  @override
  Widget build(BuildContext context) {
    final bool open = callOpen(history.week, clock.now());
    final WeekCall? made = call;
    if (made == null) {
      return DialCard(
        top: 0,
        children: <Widget>[
          if (open)
            CardRow(
              label: CallItWords.make,
              subtitle: CallItWords.locksTonight,
              glyph: DialGlyph.right,
              onTap: () => showCallSheet(context),
            )
          else
            CardRow(label: CallItWords.noCall(history.week)),
        ],
      );
    }
    return DialCard(
      top: 0,
      children: <Widget>[
        for (final CallItem item in made.items)
          if (history.known[item.id] case final CallSubject s)
            _CallRow(
              subject: s,
              item: item,
              soFar: history.totals[item.id]?[history.week] ?? 0,
            ),
        if (open)
          CardRow(
            label: CallItWords.change,
            subtitle: CallItWords.locksTonight,
            glyph: DialGlyph.right,
            onTap: () => showCallSheet(context),
          )
        else
          CardRow(label: CallItWords.lockedAt(history.week)),
      ],
    );
  }
}

class _CallRow extends StatelessWidget {
  const _CallRow({
    required this.subject,
    required this.item,
    required this.soFar,
  });

  final CallSubject subject;
  final CallItem item;
  final num soFar;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    return MergeSemantics(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          child: Row(
            children: <Widget>[
              _Mark(subject: subject),
              const SizedBox(width: DialSpace.s),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      subject.name,
                      style: DialTypeScale.bodyL.copyWith(
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      CallItWords.guess(item, subject.label),
                      style: DialTypeScale.bodyS.copyWith(color: colors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: DialSpace.s),
              Text(
                CallItWords.soFar(soFar),
                style: DialTypeScale.bodyS.copyWith(
                  fontFeatures: DialFonts.tabular,
                  color: colors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// A habit's pip; sessions, which take no habit colour, an ink ring.
class _Mark extends StatelessWidget {
  const _Mark({required this.subject});

  final CallSubject subject;

  @override
  Widget build(BuildContext context) {
    if (subject.mark case final mark?) return HabitPip(mark: mark);
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: Theme.of(context).colorScheme.onSurface,
          width: 1.5,
        ),
      ),
    );
  }
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({
    required this.score,
    required this.subject,
    required this.top,
  });

  final ItemScore score;
  final CallSubject subject;
  final double top;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final Color colour = subject.mark == null
        ? colors.muted
        : colors.data[subject.mark!.slot];
    final String? ranges = CallWords.ranges(score);
    final bool early = score.n < callFloorWeeks;
    return DialCard(
      top: top,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              MergeSemantics(
                child: Row(
                  children: <Widget>[
                    _Mark(subject: subject),
                    const SizedBox(width: DialSpace.xs),
                    Expanded(
                      child: Text(
                        subject.name,
                        style: DialTypeScale.bodyL.copyWith(
                          fontWeight: FontWeight.w500,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: DialSpace.xs),
              ExcludeSemantics(
                child: SizedBox(
                  height: 104,
                  child: CustomPaint(
                    painter: _ScorePainter(
                      weeks: score.weeks.length > 12
                          ? score.weeks.sublist(score.weeks.length - 12)
                          : score.weeks,
                      colour: colour,
                      ink: scheme.onSurface,
                      ground: scheme.surfaceContainerLow,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: DialSpace.xxs),
              Text(
                CallItWords.weeks(score),
                style: DialTypeScale.label.copyWith(color: colors.muted),
              ),
              const SizedBox(height: DialSpace.s),
              Text(
                early
                    ? CallWords.early(score)
                    : CallWords.lean(score, subject.name, subject.label),
                style: DialTypeScale.bodyL.copyWith(color: scheme.onSurface),
              ),
              if (ranges != null) ...<Widget>[
                const SizedBox(height: DialSpace.xs),
                Text(
                  ranges,
                  style: DialTypeScale.body.copyWith(color: colors.muted),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// Week by week, oldest at the left: the range as a bar, the guess a line
// across it, the week's total a dot, filled inside the range and hollow
// outside, so the two read apart without colour.
class _ScorePainter extends CustomPainter {
  const _ScorePainter({
    required this.weeks,
    required this.colour,
    required this.ink,
    required this.ground,
  });

  final List<ScoredWeek> weeks;
  final Color colour;
  final Color ink;
  final Color ground;

  static const double dot = 4.5;

  @override
  void paint(Canvas canvas, Size size) {
    if (weeks.isEmpty) return;
    // The span of the ranges and weeks shown, a step either side, so
    // narrow ranges stay readable; zero need not be on it.
    num least = weeks.first.lo;
    num most = weeks.first.hi;
    for (final ScoredWeek w in weeks) {
      least = min(least, min(w.lo, w.actual));
      most = max(most, max(w.hi, w.actual));
    }
    final double bottom = max(0, least - 1).toDouble();
    final double span = max(2, most + 1 - bottom).toDouble();
    final double usable = size.height - 2 * (dot + 2);
    double y(num v) => size.height - (dot + 2) - usable * (v - bottom) / span;
    final double slot = size.width / max(weeks.length, 8);
    final double barWidth = min(18, slot * 0.5);
    final Paint bar = Paint()..color = colour.withValues(alpha: 0.4);
    final Paint guess = Paint()
      ..color = colour
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;
    for (final (int i, ScoredWeek w) in weeks.indexed) {
      final double x = slot * (i + 0.5);
      final double lo = y(w.lo);
      final double hi = y(w.hi);
      canvas.drawRRect(
        RRect.fromLTRBR(
          x - barWidth / 2,
          min(hi, lo - 4),
          x + barWidth / 2,
          max(lo, hi + 4),
          const Radius.circular(4),
        ),
        bar,
      );
      canvas.drawLine(
        Offset(x - barWidth / 2, y(w.mid)),
        Offset(x + barWidth / 2, y(w.mid)),
        guess,
      );
      final Offset at = Offset(x, y(w.actual));
      canvas.drawCircle(at, dot + 1.5, Paint()..color = ground);
      if (w.inside) {
        canvas.drawCircle(at, dot, Paint()..color = ink);
      } else {
        canvas.drawCircle(
          at,
          dot - 0.75,
          Paint()
            ..color = ink
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_ScorePainter old) =>
      old.weeks != weeks ||
      old.colour != colour ||
      old.ink != ink ||
      old.ground != ground;
}
