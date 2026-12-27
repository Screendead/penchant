import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/figures/exercise_figure.dart';
import 'package:tracker/train/home/home_actions.dart';
import 'package:tracker/train/home/home_model.dart';
import 'package:tracker/train/home/home_providers.dart';
import 'package:tracker/train/home/session_bits.dart';
import 'package:tracker/train/home/today_session.dart';
import 'package:tracker/train/home/train_place.dart';
import 'package:tracker/train/home/train_shell.dart';
import 'package:tracker/train/home/welcome.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/widgets/placement.dart' show placementQuestion;
import 'package:tracker/train/widgets/train_words.dart';

/// Training's plan: this week as rows, what comes next week, the programme or block the
/// person is in and how far through it, moving a session, the changes to
/// the plan that can still be taken back, and asking the coach for more.
class PlanPlace extends ConsumerWidget {
  const PlanPlace({super.key, required this.shell});

  final TrainShell shell;

  static const String moveLabel = 'Move a session';
  static const String askLabel = 'Ask for changes';
  static const String moveUpLabel = 'Too easy? Move up a week';
  static const String undoLabel = 'Undo';

  static String snacksLine(int n) =>
      '$n two-minute ${pluralWord(n, one: 'walk', other: 'walks')} through '
      'the day, at any easy pace.';
  static String stairsLine(int perDay, int days) =>
      'And $perDay brisk stair '
      '${pluralWord(perDay, one: 'climb', other: 'climbs')} a day, on $days '
      'days this week: three flights each.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<TrainHome?> value = ref.watch(trainHomeProvider);
    final TrainHome? home = value.value;
    final ProgrammePlace? at = home?.programme;

    Widget page(List<Widget> children) => TrainScaffold(
      place: TrainPlace.training,
      onSettings: shell.onSettings,
      tabs: const TrainingTabs(),
      subtitle: at == null
          ? null
          : 'Week ${at.week} of ${at.weeks}'
                '${home!.coachWroteWeek ? ' · your coach wrote this week' : ''}',
      children: children,
    );

    if (value is AsyncError<TrainHome?>) {
      return page(<Widget>[
        TrainNotice(
          danger: true,
          title: TodaySession.loadFailed,
          body: firestoreErrorMessage(value.error),
        ),
      ]);
    }
    if (home == null) {
      // An unopened profile reads as none, so without the journal key there
      // is nothing to say yet.
      return page(<Widget>[
        if (!value.hasValue || ref.watch(sealerProvider) == null)
          const Padding(
            padding: EdgeInsets.only(top: 120),
            child: Center(child: CircularProgressIndicator()),
          )
        else
          const TrainWelcome(),
      ]);
    }

    final TrainActions act = TrainActions(ref, context);
    if (home.profile.startWeek == null) {
      return page(<Widget>[
        TrainColumns(
          main: <Widget>[
            TrainNotice(
              icon: const TrainIcon(TrainGlyph.plan),
              title: placementQuestion,
              body:
                  'Your plan starts where you are, not at the beginning. '
                  'Nothing is planned until you say.',
              action: 'Answer',
              onAction: () => unawaited(act.askPlacement()),
            ),
          ],
          side: const <Widget>[],
        ),
      ]);
    }

    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final TextStyle small = trainSmall(context);

    // What an earlier week left owed, which this week's rows cannot show.
    final List<PlanEntry> owedBefore = <PlanEntry>[
      for (final OwedSession o in home.owed)
        if (o.ref.day.isBefore(home.week.first.day))
          PlanEntry(
            day: o.ref.day,
            state: TrainSessionState.owed,
            title: o.title ?? 'Session',
            minutes: o.minutes,
            plan: o.entry.snapshot == null
                ? null
                : planFromSnapshot(o.entry.snapshot!, home.menu),
            owed: o,
          ),
    ];

    return page(<Widget>[
      TrainColumns(
        main: <Widget>[
          _TodaysFigure(home: home, open: (PlanEntry e) => _open(act, e)),
          const TrainSectionLabel('This week'),
          TrainCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TrainRows(
              inset: 16,
              children: <Widget>[
                for (final PlanDay d in home.week)
                  if (d.entries.isEmpty)
                    _DayRow.rest(day: d.day, today: home.today)
                  else
                    for (final (int i, PlanEntry e) in d.entries.indexed)
                      _DayRow(
                        entry: e,
                        today: home.today,
                        first: i == 0,
                        onTap: _open(act, e),
                      ),
              ],
            ),
          ),
          if (home.canMove || home.coachUsable) ...<Widget>[
            const SizedBox(height: DialSpace.s),
            Row(
              children: <Widget>[
                if (home.canMove)
                  Expanded(
                    child: TrainButton(
                      label: moveLabel,
                      kind: TrainButtonKind.outline,
                      onPressed: () => unawaited(act.moveSession()),
                    ),
                  ),
                if (home.canMove && home.coachUsable) const SizedBox(width: 8),
                if (home.coachUsable)
                  Expanded(
                    child: TrainButton(
                      label: askLabel,
                      kind: TrainButtonKind.outline,
                      onPressed: () => act.openCoach(compose: true),
                    ),
                  ),
              ],
            ),
          ],
          if (owedBefore.isNotEmpty) ...<Widget>[
            const SizedBox(height: DialSpace.xl),
            const TrainSectionLabel('Still owed'),
            TrainCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: TrainRows(
                inset: 16,
                children: <Widget>[
                  for (final PlanEntry e in owedBefore)
                    _DayRow(
                      entry: e,
                      today: home.today,
                      first: true,
                      onTap: _open(act, e),
                    ),
                ],
              ),
            ),
          ],
          if (home.changes.isNotEmpty) ...<Widget>[
            const SizedBox(height: DialSpace.xl),
            const TrainSectionLabel('Changed today'),
            TrainCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: TrainRows(
                inset: 16,
                children: <Widget>[
                  for (final PlanChange c in home.changes)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                      child: Row(
                        children: <Widget>[
                          TrainIcon(
                            TrainGlyph.swap,
                            size: 18,
                            color: dial.muted,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              c.summary,
                              style: DialTypeScale.body.copyWith(
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ),
                          TrainButton(
                            label: undoLabel,
                            kind: TrainButtonKind.quiet,
                            expand: false,
                            onPressed: () => unawaited(act.undo(c.id)),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
              child: Text(
                'A change can be taken back until midnight.',
                style: small,
              ),
            ),
          ],
          const SizedBox(height: DialSpace.xl),
        ],
        side: <Widget>[
          if (at != null) ...<Widget>[
            TrainSectionLabel(at.phase == null ? 'The programme' : 'The block'),
            _ProgrammeCard(at: at, today: home.today, onMoveUp: act.moveUp),
            const SizedBox(height: DialSpace.xl),
          ],
          const TrainSectionLabel('Next week'),
          TrainCard(
            child: home.nextWeek == null
                ? Text(
                    'Your coach writes next week from Sunday evening, from '
                    'how this one went.',
                    style: DialTypeScale.body.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (final PlanDay d in home.nextWeek!)
                        for (final PlanEntry e in d.entries)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                SizedBox(
                                  width: MediaQuery.textScalerOf(
                                    context,
                                  ).scale(44),
                                  child: Text(
                                    formatWeekdayShort(d.day),
                                    style: small,
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    e.minutes == null
                                        ? e.title
                                        : '${e.title} · ${e.minutes} min',
                                    style: DialTypeScale.body.copyWith(
                                      color: theme.colorScheme.onSurface,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      if (home.nextWeek!.every(
                        (PlanDay d) => d.entries.isEmpty,
                      ))
                        Text('Nothing set yet.', style: small)
                      else if (!home.coachWroteNext)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            'At this week’s level. It steps on when your '
                            'check-ins say you are ready.',
                            style: small,
                          ),
                        ),
                    ],
                  ),
          ),
          if (home.commitments.isNotEmpty) ...<Widget>[
            const SizedBox(height: DialSpace.xl),
            const TrainSectionLabel('You said'),
            TrainCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: TrainRows(
                inset: 16,
                children: <Widget>[
                  for (final CommitmentView c in home.commitments)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            c.commitment.what,
                            style: DialTypeScale.label.copyWith(
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          Text(
                            '${commitmentProgressWords(c.commitment, c.have)}'
                            ' · ${commitmentByWords(c.commitment.by, home.today)}',
                            style: small,
                          ),
                          const SizedBox(height: 6),
                          TrainMeter(
                            value: c.commitment.target <= 0
                                ? 0
                                : (c.have / c.commitment.target).clamp(0, 1),
                            hue: train.leaf,
                            height: 6,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (home.snacks > 0) ...<Widget>[
            const SizedBox(height: DialSpace.xl),
            TrainNotice(
              icon: const TrainIcon(TrainGlyph.bolt),
              title: 'Movement snacks, every day',
              body: <String>[
                snacksLine(home.snacks),
                if (home.stairs case final ({int perDay, int daysPerWeek}) s)
                  stairsLine(s.perDay, s.daysPerWeek),
              ].join(' '),
            ),
          ],
          const SizedBox(height: DialSpace.xl),
        ],
      ),
    ]);
  }

  // A session still to do opens its preview with Start; one that is logged
  // and happened opens its detail; one that was left opens to make it up
  // when it is owed, else to look at.
  static VoidCallback? _open(TrainActions act, PlanEntry e) {
    if (e.session case final ScheduledSession s) {
      return () => unawaited(act.preview(s));
    }
    if (e.log case final SessionLog log
        when log.outcome != SessionOutcome.skipped) {
      return () => act.openSession(log.id);
    }
    if (e.owed case final OwedSession owed when owed.entry.snapshot != null) {
      return () => unawaited(act.makeUp(owed));
    }
    if (e.plan case final SessionPlan plan) {
      return () => act.look(plan, e.day);
    }
    return null;
  }
}

/// Today's session doing its main exercise, which opens it; someone in a hammock once nothing is left to do today.
class _TodaysFigure extends StatelessWidget {
  const _TodaysFigure({required this.home, required this.open});

  final TrainHome home;
  final VoidCallback? Function(PlanEntry entry) open;

  static const double height = 190;

  @override
  Widget build(BuildContext context) {
    final PlanEntry? next = home.week
        .where((PlanDay d) => d.day == home.today)
        .expand((PlanDay d) => d.entries)
        .where((PlanEntry e) => e.session != null && e.plan != null)
        .firstOrNull;
    return Semantics(
      button: next != null,
      label: next == null ? 'Rest day' : 'Open ${next.title}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: next == null ? null : open(next),
        child: Padding(
          padding: const EdgeInsets.only(bottom: DialSpace.l),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints box) =>
                ExerciseFigure(
                  figure: next == null ? 'hammock' : mainFigure(next.plan!),
                  size: height,
                  width: box.maxWidth,
                  rests: true,
                  accent: TrainColors.of(context).phase(TrainPhase.work).fill,
                ),
          ),
        ),
      ),
    );
  }
}

class _DayRow extends StatelessWidget {
  const _DayRow({
    required PlanEntry this.entry,
    required this.today,
    required this.first,
    required this.onTap,
  }) : day = null;

  const _DayRow.rest({required DateTime this.day, required this.today})
    : entry = null,
      first = true,
      onTap = null;

  final PlanEntry? entry;
  final DateTime? day;
  final DateTime today;

  /// The first of its day's rows, which names the day.
  final bool first;
  final VoidCallback? onTap;

  static String _detail(PlanEntry e, BuildContext context) {
    final String? minutes = e.minutes == null ? null : '${e.minutes} min';
    final String? state = switch (e.state) {
      TrainSessionState.done => 'Done',
      TrainSessionState.partial => 'Partly done',
      TrainSessionState.skipped => e.log == null ? 'Not logged' : 'Skipped',
      TrainSessionState.owed => 'Owed',
      TrainSessionState.today ||
      TrainSessionState.planned => switch (e.session) {
        final ScheduledSession s => formatTime(
          s.at,
          alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
        ),
        null => null,
      },
      TrainSessionState.rest => null,
    };
    return <String>[?state, ?minutes].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final PlanEntry? e = entry;
    final DateTime d = e?.day ?? day!;
    final bool isToday = d == today;
    final TextStyle small = trainSmall(context);
    final Text? dayText = first
        ? Text(
            '${formatWeekdayShort(d)} ${d.day}',
            style: small.copyWith(
              color: isToday ? theme.colorScheme.onSurface : null,
              fontWeight: isToday ? FontWeight.w700 : null,
            ),
          )
        : null;
    // Past 1.3 times the text size a column for the day leaves the title too
    // narrow for a word, so the day goes over the row.
    final bool stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final Widget dayLabel = stacked
        ? const SizedBox.shrink()
        : SizedBox(
            width: MediaQuery.textScalerOf(context).scale(44),
            child: dayText,
          );
    Widget withDay(Widget row) => stacked && dayText != null
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[dayText, const SizedBox(height: 4), row],
          )
        : row;
    if (e == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: withDay(
          Row(
            children: <Widget>[
              dayLabel,
              const TrainSessionMark(TrainSessionState.rest),
              const SizedBox(width: 12),
              Text('Rest', style: small),
            ],
          ),
        ),
      );
    }
    final SessionPlan? plan = e.plan;
    return SkinChrome(
      part: SkinPart.row,
      radius: 0,
      onTap: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: withDay(
            Row(
              children: <Widget>[
                dayLabel,
                TrainSessionMark(e.state),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        e.title,
                        style: DialTypeScale.label.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      Text(_detail(e, context), style: small),
                      if (plan != null) ...<Widget>[
                        const SizedBox(height: 6),
                        SessionStrip(plan, height: 6, showKey: false),
                      ],
                    ],
                  ),
                ),
                if (onTap != null) ...<Widget>[
                  const SizedBox(width: 8),
                  StrokeIcon(DialGlyph.right, size: 18, color: dial.muted),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgrammeCard extends StatelessWidget {
  const _ProgrammeCard({
    required this.at,
    required this.today,
    required this.onMoveUp,
  });

  final ProgrammePlace at;
  final DateTime today;
  final VoidCallback onMoveUp;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    final String? phase = at.phase;
    final String body =
        at.goal ??
        (at.lighterWeek
            ? 'A lighter week: the load drops so the weeks after it can land.'
            : 'Each week builds a little on the last. A hard check-in '
                  'holds the week, or eases it back.');
    return TrainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              TrainNumeral('${at.week}'),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: Text(
                    <String>[
                      'of ${at.weeks} weeks',
                      if (phase != null)
                        at.phases != null && at.phases! > 1
                            ? 'Phase ${at.phaseIndex} of ${at.phases}: $phase'
                            : phase,
                    ].join('\n'),
                    style: trainSmall(context),
                  ),
                ),
              ),
              if (at.lighterWeek)
                Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: TrainTag('Lighter week', hue: train.tide),
                ),
            ],
          ),
          const SizedBox(height: DialSpace.s),
          TrainMeter(
            value: ((at.week - 1 + today.weekday / 7) / at.weeks).clamp(0, 1),
            divisions: at.weeks,
            hue: train.accent,
            semanticsLabel: 'Week ${at.week} of ${at.weeks}',
          ),
          const SizedBox(height: DialSpace.s),
          Text(
            body,
            style: DialTypeScale.body.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (at.canMoveUp)
            Align(
              alignment: Alignment.centerLeft,
              child: TrainButton(
                label: PlanPlace.moveUpLabel,
                kind: TrainButtonKind.quiet,
                hue: train.accent,
                expand: false,
                flush: true,
                onPressed: onMoveUp,
              ),
            ),
        ],
      ),
    );
  }
}
