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
import 'package:tracker/train/widgets/commitments_card.dart';
import 'package:tracker/widgets/dial_page.dart' show DialPage;
import 'package:tracker/widgets/settings_card.dart';

/// The whole record: standing and its history, the streak, what is owed, the
/// medal cabinet, the coach's commendations and every week's verdict.
class RewardsPage extends ConsumerWidget {
  const RewardsPage({super.key, required this.today, this.onMakeUp});

  final DateTime today;

  /// Opens an owed session in the player; PR 1 wires it.
  final ValueChanged<OwedSession>? onMakeUp;

  static const String route = '/train/record';
  static const String title = 'Your record';
  static const String none =
      'Nothing yet. Your record starts with your coach: talk to it, or let it '
      'run your plan, and every session from then on counts here.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<RewardsView?> view = ref.watch(rewardsViewProvider);
    final ThemeData theme = Theme.of(context);
    return DialPage(
      title: title,
      children: <Widget>[
        switch (view) {
          AsyncData<RewardsView?>(value: final RewardsView v) => RewardsBody(
            view: v,
            today: today,
            onMakeUp: onMakeUp,
          ),
          AsyncData<RewardsView?>() => Padding(
            padding: const EdgeInsets.fromLTRB(4, DialSpace.l, 4, 0),
            child: Text(none, style: theme.textTheme.bodyLarge),
          ),
          AsyncError<RewardsView?>() => Padding(
            padding: const EdgeInsets.fromLTRB(4, DialSpace.l, 4, 0),
            child: Text(
              "Your record didn't load. Check your connection and open it "
              'again.',
              style: theme.textTheme.bodyLarge,
            ),
          ),
          _ => const Padding(
            padding: EdgeInsets.only(top: DialSpace.xxxl),
            child: Center(child: CircularProgressIndicator()),
          ),
        },
      ],
    );
  }
}

class RewardsBody extends StatelessWidget {
  const RewardsBody({
    super.key,
    required this.view,
    required this.today,
    this.onMakeUp,
  });

  final RewardsView view;
  final DateTime today;
  final ValueChanged<OwedSession>? onMakeUp;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final CoachStats s = view.stats;
    final TextStyle quiet = theme.textTheme.bodySmall!.copyWith(
      color: colors.muted,
    );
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

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            DialCard(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        RewardsStrip.label,
                        style: quiet.copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: DialSpace.xxs),
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.end,
                        spacing: DialSpace.s,
                        children: <Widget>[
                          Text(
                            s.levelName,
                            style: type.displayL.copyWith(height: 1.1),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '${s.points} points',
                              style: type.monoM,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: DialSpace.s),
                      StandingBar(s.levelProgress, height: 8),
                      const SizedBox(height: DialSpace.xs),
                      Wrap(
                        spacing: DialSpace.s,
                        runSpacing: DialSpace.xxs,
                        children: <Widget>[
                          Text(
                            changeWords(s.changeThisWeek),
                            style: quiet.copyWith(
                              color: s.changeThisWeek < 0
                                  ? theme.colorScheme.onSurface
                                  : null,
                              fontWeight: s.changeThisWeek < 0
                                  ? FontWeight.w600
                                  : null,
                            ),
                          ),
                          Text(nextLevelWords(s), style: quiet),
                          Text(
                            'Best: ${standingLevels[s.bestLevel].name}',
                            style: quiet,
                          ),
                        ],
                      ),
                      if (view.report.history.length > 1) ...<Widget>[
                        const SizedBox(height: DialSpace.l),
                        StandingChart(view.report.history),
                      ],
                      const SizedBox(height: DialSpace.m),
                      Text(
                        'A kept session adds 20 and a kept week 20 more. A '
                        'miss takes 40; making it up wins back 10.',
                        style: quiet,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            DialCard(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Wrap(
                    spacing: DialSpace.xxxl,
                    runSpacing: DialSpace.m,
                    children: <Widget>[
                      _Figure(
                        value: weeksWords(s.streak),
                        word: 'Current streak',
                      ),
                      _Figure(
                        value: weeksWords(s.longestStreak),
                        word: 'Longest',
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                  child: Text(
                    'A week counts when every session in it is kept, or made '
                    'up that same week.',
                    style: quiet,
                  ),
                ),
              ],
            ),
            if (view.owed.isNotEmpty)
              OwedCard(owed: view.owed, today: today, onMakeUp: onMakeUp),
            if (view.block != null || view.retestResults.isNotEmpty)
              BlockCard(
                block: view.block,
                results: view.retestResults,
                today: today,
              ),
            CardSectionLabel('Medals · $earned of ${tiles.length}'),
            DialCard(
              top: 0,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.all(DialSpace.xs),
                  child: LayoutBuilder(
                    builder: (BuildContext context, BoxConstraints c) {
                      final double scale = MediaQuery.textScalerOf(
                        context,
                      ).scale(1);
                      final int columns =
                          (c.maxWidth / (100 * scale.clamp(1, 1.6)))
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
              ],
            ),
            const CardSectionLabel('From your coach'),
            DialCard(
              top: 0,
              children: <Widget>[
                if (commendations.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: Text(
                      'Your coach gives at most one commendation a week, and '
                      'only when it is earned.',
                      style: quiet,
                    ),
                  ),
                for (final (int i, CommendationRecord c)
                    in commendations.indexed) ...<Widget>[
                  if (i > 0) Divider(height: 1, indent: 18, color: colors.line),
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
              ],
            ),
            const CardSectionLabel('Verdicts'),
            DialCard(
              top: 0,
              children: <Widget>[
                if (verdicts.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: Text(
                      'No verdicts yet. Your coach grades each week from A to '
                      'F once it ends, and every grade stays here.',
                      style: quiet,
                    ),
                  ),
                for (final (int i, VerdictRecord v)
                    in verdicts.indexed) ...<Widget>[
                  if (i > 0) Divider(height: 1, indent: 18, color: colors.line),
                  _Expandable(
                    leading: GradeBadge(v.grade),
                    title: weekWords(v.week),
                    subtitle: daysBetween(v.week, weekOf(today)) == 7
                        ? 'Last week'
                        : formatDate(addDays(v.week, 6)),
                    messageId: v.messageId,
                  ),
                ],
              ],
            ),
            if (settled.isNotEmpty) ...<Widget>[
              const CardSectionLabel('What you said you would do'),
              DialCard(
                top: 0,
                children: <Widget>[
                  for (final (int i, CommitmentView c)
                      in settled.indexed) ...<Widget>[
                    if (i > 0)
                      Divider(height: 1, indent: 18, color: colors.line),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            c.commitment.what,
                            style: theme.textTheme.bodyLarge!.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '${c.status == CommitStatus.kept ? 'Kept' : 'Broken'}'
                            ' · ${commitmentProgressWords(c.commitment, c.have)}'
                            ' · by ${formatShortDay(c.commitment.by)}',
                            style: c.status == CommitStatus.kept
                                ? quiet
                                : quiet.copyWith(
                                    color: theme.colorScheme.error,
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.word});

  final String value;
  final String word;

  @override
  Widget build(BuildContext context) {
    final DialType type = DialType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(value, style: type.displayM.copyWith(fontSize: 22)),
        Text(
          word,
          style: Theme.of(
            context,
          ).textTheme.bodySmall!.copyWith(color: DialColors.of(context).muted),
        ),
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
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final bool still = MediaQuery.disableAnimationsOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        InkWell(
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 14, 12),
            child: Row(
              children: <Widget>[
                widget.leading,
                const SizedBox(width: DialSpace.s),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        widget.title,
                        style: theme.textTheme.bodyLarge!.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        widget.subtitle,
                        style: theme.textTheme.bodySmall!.copyWith(
                          color: colors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedRotation(
                  turns: _open ? 0.5 : 0,
                  duration: still ? Duration.zero : DialMotion.dayContract,
                  child: StrokeIcon(
                    DialGlyph.down,
                    size: 18,
                    color: colors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: still ? Duration.zero : DialMotion.fadeThrough,
          curve: DialMotion.enter,
          alignment: Alignment.topCenter,
          child: _open
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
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
    final ThemeData theme = Theme.of(context);
    final TextStyle quiet = theme.textTheme.bodyMedium!.copyWith(
      color: DialColors.of(context).muted,
    );
    final String? id = messageId;
    if (id == null) return Text('Still being saved.', style: quiet);
    return switch (ref.watch(coachMessageTextProvider(id))) {
      AsyncData<String?>(value: final String text) => Text(
        text,
        style: theme.textTheme.bodyMedium!.copyWith(height: 1.5),
      ),
      AsyncData<String?>() => Text(
        'These words are on another device or were deleted.',
        style: quiet,
      ),
      AsyncError<String?>() => Text("These words didn't load.", style: quiet),
      _ => const Padding(
        padding: EdgeInsets.all(DialSpace.xs),
        child: Center(
          child: SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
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
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final TextStyle quiet = theme.textTheme.bodySmall!.copyWith(
      color: colors.muted,
    );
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        CardSectionLabel(b == null ? 'Block' : 'Block · ${weekWords(b, week)}'),
        DialCard(
          top: 0,
          children: <Widget>[
            if (b != null)
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(b.goal, style: theme.textTheme.bodyLarge),
                    if (phase != null) ...<Widget>[
                      const SizedBox(height: DialSpace.xs),
                      Text(
                        '${phase.name}: ${phase.focus}',
                        style: quiet.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ],
                    const SizedBox(height: DialSpace.xs),
                    Text(
                      <String>[
                        for (final BlockPhase p in b.phases)
                          '${p.name} ${p.weeks} wk',
                      ].join(' · '),
                      style: quiet,
                    ),
                  ],
                ),
              ),
            for (final (int i, Retest t)
                in (b?.retests ?? const <Retest>[]).indexed) ...<Widget>[
              if (i > 0 || b != null)
                Divider(height: 1, indent: 18, color: colors.line),
              CardRow(
                label: t.title,
                subtitle: formatDate(t.day),
                value: Text(switch (resultOf(t.id)) {
                  final RetestResult r => retestValueWords(r.value, r.measure),
                  null when daysBetween(t.day, today) > 0 => 'Not done',
                  null => 'Due',
                }),
              ),
            ],
            for (final (int i, RetestResult r) in earlier.indexed) ...<Widget>[
              if (i > 0 || b != null)
                Divider(height: 1, indent: 18, color: colors.line),
              CardRow(
                label: r.title,
                subtitle: formatDate(r.day),
                value: Text(retestValueWords(r.value, r.measure)),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
