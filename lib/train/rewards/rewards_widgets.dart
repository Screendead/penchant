import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/coach/actions.dart' show Grade;
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/rewards/medal_glyph.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/settings_card.dart';

/// A thin bar for how far through the level the standing is.
class StandingBar extends StatelessWidget {
  const StandingBar(this.progress, {super.key, this.height = 6});

  final double progress;
  final double height;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            ColoredBox(color: DialColors.of(context).line),
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: progress.clamp(0.0, 1.0),
              child: ColoredBox(color: theme.colorScheme.primary),
            ),
          ],
        ),
      ),
    );
  }
}

/// "▲ 40 this week", "▼ 120 this week", or "Level this week".
String changeWords(int change) => change == 0
    ? 'No change this week'
    : '${change > 0 ? '▲' : '▼'} ${change.abs()} this week';

/// "180 to Consistent", or the top level's line.
String nextLevelWords(CoachStats s) {
  final int? next = s.nextLevelFrom;
  return next == null
      ? 'The top level'
      : '${next - s.points} to ${standingLevels[s.level + 1].name}';
}

String weeksWords(int n) => '$n ${pluralWord(n, one: 'week', other: 'weeks')}';

/// "Week of 30 Nov".
String weekWords(DateTime monday) => 'Week of ${formatShortDay(monday)}';

/// The compact record for the Train page: standing with its bar and change,
/// the streak, what is owed and the latest medal. Tapping opens the record.
class RewardsStrip extends StatelessWidget {
  const RewardsStrip({super.key, required this.stats, this.latest, this.onTap});

  final CoachStats stats;
  final MedalAward? latest;
  final VoidCallback? onTap;

  static const String label = 'Standing';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final TextStyle quiet = theme.textTheme.bodySmall!.copyWith(
      color: colors.muted,
    );
    final bool falling = stats.changeThisWeek < 0;

    Widget figure(String value, String word, {bool loud = false}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          value,
          style: type.monoM.copyWith(
            color: loud ? theme.colorScheme.primary : null,
            fontWeight: loud ? FontWeight.w700 : null,
          ),
        ),
        Text(word, style: quiet),
      ],
    );

    final MedalAward? latest = this.latest;
    return DialCard(
      children: <Widget>[
        InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            label,
                            style: quiet.copyWith(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: DialSpace.xxs),
                          Text(
                            stats.levelName,
                            style: type.displayM.copyWith(
                              fontSize: 22,
                              height: 1.15,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (latest != null) ...<Widget>[
                      const SizedBox(width: DialSpace.s),
                      Semantics(
                        label: 'Latest medal: ${ruleTitle(latest.id)}',
                        child: MedalGlyph.of(latest.id, size: 48),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: DialSpace.s),
                StandingBar(stats.levelProgress),
                const SizedBox(height: DialSpace.xs),
                Wrap(
                  spacing: DialSpace.s,
                  runSpacing: DialSpace.xxs,
                  children: <Widget>[
                    Text(
                      changeWords(stats.changeThisWeek),
                      style: quiet.copyWith(
                        color: falling ? theme.colorScheme.onSurface : null,
                        fontWeight: falling ? FontWeight.w600 : null,
                      ),
                    ),
                    Text(nextLevelWords(stats), style: quiet),
                  ],
                ),
                const SizedBox(height: DialSpace.m),
                Divider(height: 1, color: colors.line),
                const SizedBox(height: DialSpace.s),
                Wrap(
                  spacing: DialSpace.xxl,
                  runSpacing: DialSpace.s,
                  children: <Widget>[
                    figure('${stats.streak}', 'Week streak'),
                    figure('${stats.longestStreak}', 'Longest'),
                    figure('${stats.owed}', 'Owed', loud: stats.owed > 0),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

String ruleTitle(String id) => ruleFor(id).title;

/// Owed sessions: missed and not yet made up. Three are listed, then a count.
/// They stay until made up or written off by the coach.
class OwedCard extends StatelessWidget {
  const OwedCard({
    super.key,
    required this.owed,
    required this.today,
    this.onMakeUp,
  });

  final List<OwedSession> owed;
  final DateTime today;
  final ValueChanged<OwedSession>? onMakeUp;

  static const String title = 'Owed';
  static const String line =
      'Missed and not made up. They stay here until you do them.';
  static const String makeUpLabel = 'Make it up';

  static String fromWords(DateTime day, DateTime today) {
    final int ago = daysBetween(day, today);
    if (ago >= 0 && ago < 7) return 'From ${dayWord(day, today)}';
    return 'From ${formatShortDay(day)}';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final TextStyle quiet = theme.textTheme.bodySmall!.copyWith(
      color: colors.muted,
    );
    final List<OwedSession> shown = owed.take(3).toList();
    final int more = owed.length - shown.length;
    return DialCard(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      title,
                      style: type.displayM.copyWith(fontSize: 20, height: 1.2),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      borderRadius: BorderRadius.circular(DialRadius.pill),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 2,
                      ),
                      child: Text(
                        '${owed.length}',
                        style: type.monoM.copyWith(
                          color: theme.colorScheme.onPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: DialSpace.xxs),
              Text(line, style: quiet),
            ],
          ),
        ),
        for (final OwedSession o in shown) ...<Widget>[
          Divider(height: 1, indent: 18, color: colors.line),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: DialSpace.s,
              runSpacing: DialSpace.xs,
              children: <Widget>[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      o.title ?? 'Session',
                      style: theme.textTheme.bodyLarge!.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      <String>[
                        fromWords(o.ref.day, today),
                        if (o.minutes != null) '${o.minutes} min',
                      ].join(' · '),
                      style: quiet,
                    ),
                  ],
                ),
                if (onMakeUp != null)
                  OutlinedButton(
                    onPressed: () => onMakeUp!(o),
                    child: const Text(makeUpLabel),
                  ),
              ],
            ),
          ),
        ],
        if (more > 0) ...<Widget>[
          Divider(height: 1, indent: 18, color: colors.line),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
            child: Text('and $more more', style: quiet),
          ),
        ] else
          const SizedBox(height: DialSpace.xs),
      ],
    );
  }
}

/// A week's grade as a square badge. The letter carries it; the colour only
/// repeats it: A on leaf, B on leaf's wash, C on sun's, D on flare's and F
/// on flare.
class GradeBadge extends StatelessWidget {
  const GradeBadge(this.grade, {super.key, this.size = 40});

  final Grade grade;
  final double size;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final (Color fill, Color ink) = switch (grade) {
      Grade.a => (train.leaf.fill, train.onFill),
      Grade.b => (train.leaf.wash, train.leaf.ink),
      Grade.c => (train.sun.wash, train.sun.ink),
      Grade.d => (train.flare.wash, train.flare.ink),
      Grade.f => (train.flare.fill, train.onFill),
    };
    return Semantics(
      label: 'Grade ${grade.letter}',
      child: ExcludeSemantics(
        child: SizedBox.square(
          dimension: size,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(size * 0.3),
            ),
            child: Center(
              child: MediaQuery.withNoTextScaling(
                child: Text(
                  grade.letter,
                  style: TrainTypeScale.numeralM.copyWith(
                    fontSize: size * 0.5,
                    height: 1,
                    color: ink,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Standing week by week (the last 26), with the level lines behind it. The
/// line draws in from the left once, over TrainMotion.graphDraw; [t] fixes
/// the moment.
class StandingChart extends StatelessWidget {
  const StandingChart(this.history, {super.key, this.height = 132, this.t});

  final List<StandingPoint> history;
  final double height;
  final double? t;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final List<StandingPoint> shown = history.length > 26
        ? history.sublist(history.length - 26)
        : history;
    return Semantics(
      label:
          'Standing over ${weeksWords(shown.length)}, '
          'now ${shown.isEmpty ? 0 : shown.last.points} points',
      image: true,
      child: ExcludeSemantics(
        child: TrainOnce(
          duration: TrainMotion.graphDraw,
          curve: DialMotion.travel,
          t: t,
          builder: (BuildContext context, double t, Widget? _) => SizedBox(
            height: height,
            width: double.infinity,
            child: CustomPaint(
              painter: _StandingPainter(
                points: <int>[for (final StandingPoint p in shown) p.points],
                line: train.done.fill,
                grid: colors.line,
                paper: theme.colorScheme.surfaceContainerLow,
                reveal: t,
                textStyle: DialTypeScale.monoS.copyWith(
                  color: colors.muted,
                  fontSize: 11,
                  height: 14 / 11,
                ),
                scaler: MediaQuery.textScalerOf(
                  context,
                ).clamp(maxScaleFactor: TrainTypeScale.numeralMaxScale),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StandingPainter extends CustomPainter {
  const _StandingPainter({
    required this.points,
    required this.line,
    required this.grid,
    required this.paper,
    required this.reveal,
    required this.textStyle,
    required this.scaler,
  });

  final List<int> points;
  final Color line;
  final Color grid;
  final Color paper;
  final double reveal;
  final TextStyle textStyle;
  final TextScaler scaler;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final int top = points.reduce(math.max);
    final int level = standingLevel(top);
    final int ceiling = level + 1 < standingLevels.length
        ? standingLevels[level + 1].from
        : standingMax;
    const double pad = 6;
    final double h = size.height - pad * 2;
    double y(num p) => pad + h - h * p / ceiling;

    // The level names sit in a gutter on the right, clear of the line.
    final List<({double y, TextPainter name})> levels =
        <({double y, TextPainter name})>[
          for (final ({String name, int from}) l in standingLevels)
            if (l.from > 0 && l.from <= ceiling)
              (
                y: y(l.from),
                name: TextPainter(
                  text: TextSpan(text: l.name, style: textStyle),
                  textDirection: TextDirection.ltr,
                  textScaler: scaler,
                )..layout(),
              ),
        ];
    final double gutter = levels.isEmpty
        ? 0
        : levels
                  .map((({double y, TextPainter name}) l) => l.name.width)
                  .reduce(math.max) +
              8;
    final double width = size.width - gutter;

    final Paint gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    double below = double.infinity;
    for (final ({double y, TextPainter name}) l in levels) {
      canvas.drawLine(Offset(0, l.y), Offset(width, l.y), gridPaint);
      final double top = (l.y - l.name.height / 2).clamp(
        0,
        size.height - l.name.height,
      );
      // Lowest first: a name that would run into the one below is left out.
      if (top + l.name.height <= below) {
        l.name.paint(canvas, Offset(size.width - l.name.width, top));
        below = top;
      }
    }
    canvas.drawLine(Offset(0, y(0)), Offset(width, y(0)), gridPaint);

    final double step = points.length < 2
        ? 0
        : (width - 10) / (points.length - 1);
    final Path path = Path();
    for (int i = 0; i < points.length; i++) {
      final Offset o = Offset(5 + i * step, y(points[i]));
      i == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
    }
    final double edge = 5 + (width - 10) * reveal;
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(0, 0, edge + 1, size.height));
    if (points.length > 1) {
      final Path area = Path.from(path)
        ..lineTo(5 + (points.length - 1) * step, y(0))
        ..lineTo(5, y(0))
        ..close();
      canvas.drawPath(area, Paint()..color = line.withValues(alpha: 0.16));
    }
    canvas
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = line,
      )
      ..restore();
    if (reveal >= 1 || points.length < 2) {
      final Offset last = Offset(
        5 + (points.length - 1) * step,
        y(points.last),
      );
      canvas
        ..drawCircle(last, 6, Paint()..color = paper)
        ..drawCircle(last, 4, Paint()..color = line);
    }
  }

  @override
  bool shouldRepaint(_StandingPainter old) =>
      old.points != points ||
      old.line != line ||
      old.grid != grid ||
      old.reveal != reveal;
}

/// A medal in the cabinet: earned with its date, or locked with its rule.
class MedalTile extends StatelessWidget {
  const MedalTile({
    super.key,
    required this.id,
    required this.title,
    this.award,
    this.onTap,
  });

  final String id;
  final String title;
  final MedalAward? award;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final MedalAward? award = this.award;
    return Semantics(
      button: onTap != null,
      label:
          '$title, ${award == null ? 'not yet earned' : 'earned ${formatDate(award.at)}'}',
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(DialRadius.tile),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                MedalGlyph.of(id, earned: award != null, size: 56),
                const SizedBox(height: 6),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: DialTypeScale.bodyS.copyWith(
                    fontSize: 12,
                    height: 15 / 12,
                    fontWeight: FontWeight.w600,
                    color: award == null
                        ? colors.muted
                        : theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  award == null ? 'Not yet' : formatShortDay(award.at),
                  textAlign: TextAlign.center,
                  style: DialTypeScale.bodyS.copyWith(
                    fontSize: 12,
                    height: 15 / 12,
                    color: colors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The cabinet's tiles in rule order: each fixed medal earned or locked, and
/// for a counted one (blocks, personal bests) each earned instance, or one
/// locked tile when there is none.
List<({String id, String title, MedalAward? award, MedalRule rule})> cabinet(
  List<MedalAward> medals,
) {
  final Map<String, MedalAward> byId = <String, MedalAward>{
    for (final MedalAward a in medals) a.id: a,
  };
  return <({String id, String title, MedalAward? award, MedalRule rule})>[
    for (final MedalRule r in medalRules)
      if (r.id.endsWith(
        '-',
      )) ...<({String id, String title, MedalAward? award, MedalRule rule})>[
        for (final MedalAward a in medals.where(
          (MedalAward a) => a.id.startsWith(r.id),
        ))
          (id: a.id, title: a.detail ?? r.title, award: a, rule: r),
        if (!medals.any((MedalAward a) => a.id.startsWith(r.id)))
          (id: '${r.id}0', title: r.title, award: null, rule: r),
      ] else
        (id: r.id, title: r.title, award: byId[r.id], rule: r),
  ];
}

/// The cabinet's sheet for one medal: what it is, the rule that earns it,
/// and when it was earned.
Future<void> showMedalSheet(
  BuildContext context, {
  required String id,
  required MedalRule rule,
  MedalAward? award,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Colors.transparent,
  elevation: 0,
  builder: (BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    return SingleChildScrollView(
      child: TrainSheet(
        title: rule.title,
        children: <Widget>[
          Center(child: MedalGlyph.of(id, earned: award != null, size: 128)),
          const SizedBox(height: DialSpace.m),
          if (award?.detail != null && award!.detail != rule.title) ...<Widget>[
            Text(
              award.detail!,
              textAlign: TextAlign.center,
              style: DialTypeScale.label.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: DialSpace.xxs),
          ],
          Text(
            rule.rule,
            textAlign: TextAlign.center,
            style: DialTypeScale.body.copyWith(color: colors.muted),
          ),
          const SizedBox(height: DialSpace.m),
          Center(
            child: award == null
                ? const TrainTag('Not yet')
                : TrainTag(
                    'Earned ${formatDate(award.at)}',
                    hue: train.done,
                    icon: const StrokeIcon(DialGlyph.check),
                  ),
          ),
        ],
      ),
    );
  },
);
