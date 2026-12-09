import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/home/home_model.dart';
import 'package:tracker/train/home/home_providers.dart';
import 'package:tracker/train/home/session_bits.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/train_watch.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/widgets/train_words.dart';

/// What the person chose on a session's preview.
enum SessionPreviewChoice { start, log, watch }

/// A session before it is done: how long, what it is made of, and each step
/// with its figure, sets and reps, the load it starts at, its time and its
/// heart-rate range, a step of several moves with its moves in order. Start
/// is pinned under it; the page pops with what was chosen.
class SessionPreviewPage extends ConsumerWidget {
  const SessionPreviewPage({
    super.key,
    required this.session,
    required this.loads,
    this.hrMax,
    this.inPounds = false,
    this.makeUp = false,
    this.readOnly = false,
  });

  final ScheduledSession session;

  /// The load each step starts at, by its index among the plan's steps
  /// (`plannedLoads`).
  final Map<int, double> loads;
  final int? hrMax;
  final bool inPounds;

  /// The session is owed from [ScheduledSession.at]'s day and is done now.
  final bool makeUp;

  /// Shows what the session held, with nothing to start.
  final bool readOnly;

  static const String startLabel = 'Start session';
  static const String logLabel = 'Log it without the player';
  static const String watchLabel = 'Send to Watch';
  static const String watchLine = 'Starts the workout on your Watch too';

  static String whenWords(DateTime at, DateTime today, {required bool h24}) {
    final DateTime day = startOfDay(at);
    final int ahead = daysBetween(today, day);
    final String name = switch (ahead) {
      0 => 'Today',
      1 => 'Tomorrow',
      -1 => 'Yesterday',
      _ => '${formatWeekdayShort(day)} ${day.day}',
    };
    return '$name · ${formatTime(at, alwaysUse24HourFormat: h24)}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final SessionPlan plan = session.plan;
    final DateTime today = startOfDay(clock.now());
    final bool live = !readOnly && ref.watch(liveWatchReadyProvider);
    final bool canSend =
        !readOnly &&
        plan.kind != SessionKind.snack &&
        ref.watch(trainWatchProvider.select((TrainWatchState w) => w.allowed));
    final ({String first, String? second}) lines = sessionLines(
      plan,
      hrMax: hrMax,
    );

    int index = 0;
    List<Widget> section(
      String label,
      List<Block> blocks, {
      required TrainPhase phase,
      BlockGroup? group,
      int rounds = 1,
    }) {
      final int from = index;
      index += blocks.length;
      if (blocks.isEmpty) return const <Widget>[];
      return <Widget>[
        TrainSectionLabel(
          label,
          trailing: rounds > 1 ? TrainTag('$rounds rounds') : null,
        ),
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: TrainRows(
            inset: 84,
            children: <Widget>[
              for (final (int i, Block b) in blocks.indexed)
                _StepRow(
                  block: b,
                  phase: group != null && isRecovery(b, group)
                      ? TrainPhase.rest
                      : phase,
                  hrMax: hrMax,
                  load: loads[from + i] == null
                      ? null
                      : loadWords(loads[from + i]!, inPounds: inPounds),
                ),
            ],
          ),
        ),
        const SizedBox(height: DialSpace.l),
      ];
    }

    return TrainRoute(
      eyebrow: makeUp
          ? 'Owed from ${formatWeekdayShort(session.at)} ${session.at.day}'
          : readOnly
          ? '${formatWeekdayShort(session.at)} ${session.at.day}'
          : whenWords(
              session.at,
              today,
              h24: MediaQuery.alwaysUse24HourFormatOf(context),
            ),
      title: plan.title,
      pinned: readOnly
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TrainButton(
                  label: startLabel,
                  large: true,
                  hue: train.accent,
                  icon: const TrainIcon(TrainGlyph.play),
                  onPressed: () =>
                      Navigator.of(context).pop(SessionPreviewChoice.start),
                ),
                if (live) ...<Widget>[
                  const SizedBox(height: DialSpace.xs),
                  const WatchLine(),
                ],
                Wrap(
                  alignment: WrapAlignment.center,
                  children: <Widget>[
                    TrainButton(
                      label: logLabel,
                      kind: TrainButtonKind.quiet,
                      expand: false,
                      onPressed: () =>
                          Navigator.of(context).pop(SessionPreviewChoice.log),
                    ),
                    if (canSend)
                      TrainButton(
                        label: watchLabel,
                        kind: TrainButtonKind.quiet,
                        expand: false,
                        onPressed: () => Navigator.of(
                          context,
                        ).pop(SessionPreviewChoice.watch),
                      ),
                  ],
                ),
              ],
            ),
      children: <Widget>[
        TrainCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  TrainNumeral('${plan.minutes}', unit: 'min'),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: Text(
                        <String>[lines.first, ?lines.second].join('\n'),
                        style: trainSmall(context),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: DialSpace.s),
              SessionStrip(plan),
              if (session.swappedFrom case final SessionPlan from) ...<Widget>[
                const SizedBox(height: DialSpace.s),
                Text(
                  'Eased from ${from.title} for today.',
                  style: DialTypeScale.body.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ],
              if (plan.why case final String why) ...<Widget>[
                const SizedBox(height: DialSpace.s),
                Text(
                  why,
                  style: DialTypeScale.body.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: DialSpace.l),
        ...section('Warm-up', plan.warmup, phase: TrainPhase.warmUp),
        for (final (int i, BlockGroup g) in plan.groups.indexed)
          ...section(
            plan.groups.length == 1 ? 'The work' : 'Part ${i + 1}',
            g.blocks,
            phase: TrainPhase.work,
            group: g,
            rounds: g.iterations,
          ),
        ...section('Cool-down', plan.cooldown, phase: TrainPhase.coolDown),
        if (plan.hrStop case final int stop)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'Above $stop bpm the session pauses and your coach checks in.',
              style: DialTypeScale.bodyS.copyWith(color: dial.muted),
            ),
          ),
      ],
    );
  }
}

/// "Starts the workout on your Watch too", with the Watch's mark.
class WatchLine extends StatelessWidget {
  const WatchLine({super.key});

  @override
  Widget build(BuildContext context) {
    final DialColors dial = DialColors.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        TrainIcon(TrainGlyph.watch, size: 16, color: dial.muted),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            SessionPreviewPage.watchLine,
            style: trainSmall(context),
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

// One step: its figure, its name, how much of it and at what load, how hard,
// and the moves of a step that is several.
class _StepRow extends StatelessWidget {
  const _StepRow({
    required this.block,
    required this.phase,
    required this.hrMax,
    required this.load,
  });

  final Block block;
  final TrainPhase phase;
  final int? hrMax;
  final String? load;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final ({String before, String figure, String after}) target = targetWords(
      block.target,
      hrMax: hrMax,
    );
    final String how = '${target.before}${target.figure}${target.after}';
    final String? amount = stepAmount(block);
    final int? rest = block.sets == null ? null : block.restSeconds;
    final TextStyle small = trainSmall(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 56,
            child: Stack(
              children: <Widget>[
                FigureTile(block.figure),
                Positioned(
                  left: 6,
                  top: 6,
                  child: SizedBox(
                    width: 8,
                    height: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: train.phase(phase).fill,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  stepName(block),
                  style: DialTypeScale.label.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                if (amount != null || load != null)
                  Text(
                    <String>[?amount, ?load].join(' · '),
                    style: DialTypeScale.body.copyWith(
                      color: theme.colorScheme.onSurface,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                if (how.isNotEmpty) Text(how, style: small),
                if (rest != null && rest > 0)
                  Text(
                    'Rest ${durationWords(Duration(seconds: rest))} between sets',
                    style: small,
                  ),
                for (final (int i, BlockMove m) in block.moves.indexed)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SizedBox(
                          width: 18,
                          child: Text(
                            '${i + 1}',
                            style: small.copyWith(color: dial.muted),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            '${m.name} · ${durationWords(m.duration)}',
                            style: small.copyWith(
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (block.cue case final String cue)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(cue, style: small),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
