import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/coach/block.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/rewards/medal_glyph.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/rewards/rewards_widgets.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/widgets/train_words.dart';
import 'package:tracker/design/skins/skin_shape.dart';

TextStyle _quiet(BuildContext context) =>
    DialTypeScale.bodyS.copyWith(color: DialColors.of(context).muted);

TextStyle _strong(BuildContext context) => DialTypeScale.label.copyWith(
  color: Theme.of(context).colorScheme.onSurface,
);

/// The whole record, pushed from Progress: standing and its history, the
/// streak, the coach's block and its re-tests, the medal cabinet, the
/// coach's commendations, every week's verdict and what was promised.
class RewardsPage extends ConsumerWidget {
  const RewardsPage({super.key, required this.today});

  final DateTime today;

  static const String route = '/train/record';
  static const String title = 'Your record';
  static const String none =
      'Your record starts with your coach: talk to it, or let it run your '
      'plan, and every session from then on counts here.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<RewardsView?> view = ref.watch(rewardsViewProvider);
    return TrainRoute(
      title: title,
      children: <Widget>[
        switch (view) {
          AsyncData<RewardsView?>(value: final RewardsView v) => RewardsBody(
            view: v,
            today: today,
          ),
          AsyncData<RewardsView?>() => TrainEmpty(
            art: InkArt.medal,
            hue: TrainColors.of(context).dusk,
            title: 'Nothing here yet',
            body: none,
          ),
          AsyncError<RewardsView?>() => const TrainNotice(
            title: 'Your record didn’t load',
            body: 'Check your connection and open it again.',
            icon: StrokeIcon(DialGlyph.cloudOff),
          ),
          _ => Semantics(
            label: 'Loading your record',
            child: SizedBox(
              height: 220,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: DialColors.of(context).surface2,
                  borderRadius: skinRadius(context, DialRadius.card),
                ),
              ),
            ),
          ),
        },
      ],
    );
  }
}

/// How sessions move standing, in the engine's own figures, for what a
/// miss costs.
String standingRuleWords(MissCost miss) {
  final String kept =
      'A kept session adds $standingKept and a kept week $standingFullWeek '
      'more.';
  final int? takes = switch (miss) {
    MissCost.full => -standingMissed,
    MissCost.light => -standingMissedLight,
    MissCost.none => null,
  };
  return takes == null
      ? '$kept A missed session costs nothing and is not owed; making one up '
            'still adds $standingMadeUp.'
      : '$kept A missed session takes $takes and stays owed; making it up '
            'wins back $standingMadeUp.';
}

class RewardsBody extends StatelessWidget {
  const RewardsBody({super.key, required this.view, required this.today});

  final RewardsView view;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final CoachStats s = view.stats;
    final List<({String id, String title, MedalAward? award, MedalRule rule})>
    tiles = cabinet(view.medals);
    final int earned = tiles.where((t) => t.award != null).length;

    final List<VerdictRecord> verdicts = <VerdictRecord>[...view.verdicts]
      ..sort((VerdictRecord a, VerdictRecord b) => b.week.compareTo(a.week));
    final List<CommendationRecord> commendations =
        <CommendationRecord>[...view.commendations]..sort(
          (CommendationRecord a, CommendationRecord b) => b.at.compareTo(a.at),
        );
    final List<CommitmentView> settled = <CommitmentView>[
      for (final CommitmentView c in view.report.commitments.reversed)
        if (c.status != CommitStatus.open) c,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TrainCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'STANDING',
                      style: TrainTypeScale.eyebrow.copyWith(color: dial.muted),
                    ),
                  ),
                  if (s.changeThisWeek != 0)
                    TrainTag(
                      changeWords(s.changeThisWeek),
                      hue: s.changeThisWeek > 0 ? train.done : train.flare,
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                s.levelName,
                style: DialTypeScale.displayL.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
              Text(
                '${formatCount(s.points)} '
                '${pluralWord(s.points, one: 'point', other: 'points')} · '
                '${nextLevelWords(s)}',
                style: _quiet(context),
              ),
              const SizedBox(height: DialSpace.s),
              TrainMeter(
                value: s.levelProgress,
                hue: train.done,
                semanticsLabel: s.nextLevelFrom == null
                    ? 'The top level'
                    : 'Toward ${standingLevels[s.level + 1].name}',
              ),
              if (view.report.history.length > 1) ...<Widget>[
                const SizedBox(height: DialSpace.l),
                StandingChart(view.report.history),
              ],
              const SizedBox(height: DialSpace.m),
              Text(
                '${standingRuleWords(view.missCost)} Your best so far: '
                '${standingLevels[s.bestLevel].name}.',
                style: _quiet(context),
              ),
            ],
          ),
        ),
        const SizedBox(height: DialSpace.s),
        TrainStatRow(
          children: <Widget>[
            TrainStat(
              label: 'Weeks kept in a row',
              value: s.streak.toDouble(),
              hue: s.streak > 0 ? train.done : null,
              countFrom: 0,
            ),
            TrainStat(
              label: 'Longest run of weeks',
              value: s.longestStreak.toDouble(),
              countFrom: 0,
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, DialSpace.xs, 4, 0),
          child: Text(
            'A week counts when every session in it is kept, or made up '
            'that same week.',
            style: _quiet(context),
          ),
        ),
        if (view.block != null || view.retestResults.isNotEmpty) ...<Widget>[
          const SizedBox(height: DialSpace.xl),
          BlockCard(
            block: view.block,
            results: view.retestResults,
            today: today,
          ),
        ],
        const SizedBox(height: DialSpace.xl),
        TrainSectionLabel(
          'Medals',
          trailing: Text('$earned of ${tiles.length}', style: _quiet(context)),
        ),
        TrainCard(
          padding: const EdgeInsets.all(DialSpace.xs),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints c) {
              final double scale = MediaQuery.textScalerOf(context).scale(1);
              final int columns = (c.maxWidth / (100 * scale.clamp(1, 1.6)))
                  .floor()
                  .clamp(2, 6);
              final double width = c.maxWidth / columns;
              return Wrap(
                children: <Widget>[
                  for (final t in tiles)
                    SizedBox(
                      width: width,
                      child: MedalTile(
                        id: t.id,
                        title: t.title,
                        award: t.award,
                        onTap: () => showMedalSheet(
                          context,
                          id: t.id,
                          rule: t.rule,
                          award: t.award,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
        const SizedBox(height: DialSpace.xl),
        const TrainSectionLabel('From your coach'),
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: commendations.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(DialSpace.m),
                  child: Text(
                    'Your coach gives at most one commendation a week, and '
                    'only when it is earned.',
                    style: _quiet(context),
                  ),
                )
              : TrainRows(
                  inset: 72,
                  children: <Widget>[
                    for (final CommendationRecord c in commendations)
                      _Expandable(
                        leading: MedalGlyph(
                          look: (emblem: MedalEmblem.commendation, tier: 3),
                          size: 44,
                        ),
                        title: c.title,
                        subtitle: weekWords(c.week),
                        messageId: c.messageId,
                      ),
                  ],
                ),
        ),
        const SizedBox(height: DialSpace.xl),
        const TrainSectionLabel('Verdicts'),
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: verdicts.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(DialSpace.m),
                  child: Text(
                    'No verdicts yet. Your coach grades each week from A to '
                    'F once it ends, and every grade stays here.',
                    style: _quiet(context),
                  ),
                )
              : TrainRows(
                  inset: 72,
                  children: <Widget>[
                    for (final VerdictRecord v in verdicts)
                      _Expandable(
                        leading: SizedBox(
                          width: 44,
                          child: Center(child: GradeBadge(v.grade)),
                        ),
                        title: weekWords(v.week),
                        subtitle: daysBetween(v.week, weekOf(today)) == 7
                            ? 'Last week'
                            : formatDate(addDays(v.week, 6)),
                        messageId: v.messageId,
                      ),
                  ],
                ),
        ),
        if (settled.isNotEmpty) ...<Widget>[
          const SizedBox(height: DialSpace.xl),
          const TrainSectionLabel('What you said you would do'),
          TrainCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TrainRows(
              inset: 52,
              children: <Widget>[
                for (final CommitmentView c in settled)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        TrainSessionMark(
                          c.status == CommitStatus.kept
                              ? TrainSessionState.done
                              : TrainSessionState.skipped,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(c.commitment.what, style: _strong(context)),
                              Text(
                                '${c.status == CommitStatus.kept ? 'Kept' : 'Not kept'}'
                                ' · ${commitmentProgressWords(c.commitment, c.have)}'
                                ' · by ${formatShortDay(c.commitment.by)}',
                                style: _quiet(context),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// A row that opens to the coach's words, read by message id.
class _Expandable extends StatefulWidget {
  const _Expandable({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.messageId,
  });

  final Widget leading;
  final String title;
  final String subtitle;
  final String? messageId;

  @override
  State<_Expandable> createState() => _ExpandableState();
}

class _ExpandableState extends State<_Expandable> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final DialColors dial = DialColors.of(context);
    final Duration fold = trainDuration(context, TrainMotion.inboxResolve);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          button: true,
          expanded: _open,
          child: InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
              child: Row(
                children: <Widget>[
                  widget.leading,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(widget.title, style: _strong(context)),
                        Text(widget.subtitle, style: _quiet(context)),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: fold,
                    curve: DialMotion.travel,
                    child: StrokeIcon(
                      DialGlyph.down,
                      size: 18,
                      color: dial.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedSize(
          duration: fold,
          curve: DialMotion.travel,
          alignment: Alignment.topCenter,
          child: _open
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  child: _Words(widget.messageId),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class _Words extends ConsumerWidget {
  const _Words(this.messageId);

  final String? messageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TextStyle quiet = DialTypeScale.body.copyWith(
      color: DialColors.of(context).muted,
    );
    final String? id = messageId;
    if (id == null) return Text('Still being saved.', style: quiet);
    return switch (ref.watch(coachMessageTextProvider(id))) {
      AsyncData<String?>(value: final String text) => Text(
        text,
        style: DialTypeScale.body.copyWith(
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
      AsyncData<String?>() => Text(
        'These words are on another device or were deleted.',
        style: quiet,
      ),
      AsyncError<String?>() => Text('These words didn’t load.', style: quiet),
      _ => Text('Fetching the words.', style: quiet),
    };
  }
}

/// The coach's current block and every re-test result: what each re-test
/// measured against the last time the same test was done.
class BlockCard extends StatelessWidget {
  const BlockCard({
    super.key,
    required this.block,
    required this.results,
    required this.today,
  });

  final TrainingBlock? block;
  final List<RetestResult> results;
  final DateTime today;

  static String weekWords(TrainingBlock b, int week) => week < 1
      ? 'Starts ${formatDate(b.start)}'
      : week > b.weeks
      ? 'Ended ${formatDate(addDays(b.end, -1))}'
      : 'Week $week of ${b.weeks}';

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final TrainingBlock? b = block;
    final int week = b?.weekOf(today) ?? 0;
    final BlockPhase? phase = b?.phaseOf(week);
    final Set<String> current = <String>{
      for (final Retest t in b?.retests ?? const <Retest>[]) t.id,
    };
    final List<RetestResult> earlier = <RetestResult>[
      for (final RetestResult r in results.reversed)
        if (!current.contains(r.retest)) r,
    ];
    RetestResult? resultOf(String id) =>
        results.where((RetestResult r) => r.retest == id).firstOrNull;

    Widget row(String label, String when, String value, {bool done = true}) =>
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(label, style: _strong(context)),
                    Text(when, style: _quiet(context)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                value,
                style: done
                    ? _strong(context).copyWith(fontWeight: FontWeight.w700)
                    : _quiet(context),
              ),
            ],
          ),
        );

    final List<Widget> rows = <Widget>[
      for (final Retest t in b?.retests ?? const <Retest>[])
        switch (resultOf(t.id)) {
          final RetestResult r => row(
            t.title,
            formatDate(t.day),
            retestValueWords(r.value, r.measure),
          ),
          null => row(t.title, formatDate(t.day), switch (daysBetween(
            t.day,
            today,
          )) {
            > 0 => 'Not done',
            0 => 'Due today',
            _ => 'To come',
          }, done: false),
        },
      for (final RetestResult r in earlier)
        row(r.title, formatDate(r.day), retestValueWords(r.value, r.measure)),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TrainSectionLabel(
          b == null ? 'Re-tests' : 'Block',
          trailing: b == null
              ? null
              : Text(weekWords(b, week), style: _quiet(context)),
        ),
        if (b != null)
          TrainCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  b.goal,
                  style: DialTypeScale.body.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: DialSpace.s),
                TrainMeter(
                  value: b.weeks == 0 ? 0 : (week / b.weeks).clamp(0, 1),
                  hue: train.accent,
                  divisions: b.weeks,
                  semanticsLabel: weekWords(b, week),
                ),
                if (phase != null) ...<Widget>[
                  const SizedBox(height: DialSpace.s),
                  Text(
                    '${phase.name}: ${phase.focus}',
                    style: _strong(context),
                  ),
                ],
                const SizedBox(height: DialSpace.xxs),
                Text(
                  <String>[
                    for (final BlockPhase p in b.phases)
                      '${p.name} ${p.weeks} wk',
                  ].join(' · '),
                  style: _quiet(context),
                ),
              ],
            ),
          ),
        if (rows.isNotEmpty) ...<Widget>[
          if (b != null) const SizedBox(height: DialSpace.s),
          TrainCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TrainRows(inset: 16, children: rows),
          ),
        ],
      ],
    );
  }
}
