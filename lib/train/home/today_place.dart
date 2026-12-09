import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/home/home_actions.dart';
import 'package:tracker/train/home/home_model.dart';
import 'package:tracker/train/home/home_providers.dart';
import 'package:tracker/train/home/inbox_card.dart';
import 'package:tracker/train/home/session_bits.dart';
import 'package:tracker/train/home/session_preview_page.dart';
import 'package:tracker/train/home/train_shell.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/train_setup.dart'
    show TrainSettings, TrainSetupForm, askToNotify, saveTrainingProfile;
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/widgets/placement.dart' show placementQuestion;

/// Today: the session, the coach's line, and the one inbox of what waits on
/// an answer. Every day has a state of its own here: a session to do, one
/// done, one skipped, a rest day, nothing planned, and the first day.
class TodayPlace extends ConsumerWidget {
  const TodayPlace({super.key, required this.shell});

  final TrainShell shell;

  static const String loadFailed = 'Train could not load';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<TrainHome?> home = ref.watch(trainHomeProvider);
    final DateTime today = startOfDay(clock.now());
    final String date = DateFormat.MMMMEEEEd(formatLocale).format(today);
    final TrainHome? data = home.value;
    final ProgrammePlace? at = data?.programme;

    Widget page(List<Widget> children) => TrainScaffold(
      place: TrainPlace.today,
      onPlace: shell.onPlace,
      onSettings: shell.onSettings,
      waiting: shell.waiting,
      onBack: shell.onBack,
      subtitle: at == null ? date : '$date · week ${at.week} of ${at.weeks}',
      children: children,
    );

    if (home is AsyncError<TrainHome?>) {
      return page(<Widget>[
        TrainNotice(
          danger: true,
          title: loadFailed,
          body: firestoreErrorMessage(home.error),
        ),
      ]);
    }
    if (!home.hasValue) return page(const <Widget>[_Loading()]);
    if (data == null) {
      // An unopened profile reads as none, so without the journal key there
      // is nothing to say yet.
      return page(<Widget>[
        if (ref.watch(sealerProvider) == null)
          const _Loading()
        else
          const _Welcome(),
      ]);
    }

    final TrainActions act = TrainActions(ref, context);
    final List<ScheduledSession> todays = data.todays;
    final List<SessionLog> logged = data.loggedToday;
    final SessionLog? done = data.doneToday;
    final SessionLog? skipped = logged
        .where((SessionLog l) => l.outcome == SessionOutcome.skipped)
        .firstOrNull;
    final ScheduledSession? next = data.next;
    final bool afterSession = done != null;

    final Widget hero = todays.isNotEmpty
        ? _SessionHero(
            key: ValueKey<String>(todays.first.id),
            session: todays.first,
            hrMax: data.hrMaxNow,
            act: act,
          )
        : done != null
        ? _DoneCard(
            key: ValueKey<String>(done.id),
            log: done,
            home: data,
            act: act,
          )
        : skipped != null
        ? _StateCard(
            key: const ValueKey<String>('skipped'),
            mark: TrainSessionState.skipped,
            eyebrow: 'Today',
            title: 'Skipped: ${logTitle(skipped, data.profile)}',
            body:
                'It stays owed until you make it up or tell your coach '
                'why. Nothing else changes today.',
            action: data.coachUsable ? 'Tell your coach' : null,
            onAction: () => act.openCoach(compose: true),
          )
        : data.profile.startWeek == null
        ? _StateCard(
            key: const ValueKey<String>('placement'),
            eyebrow: 'One question first',
            title: placementQuestion,
            body:
                'Your plan starts where you are, not at the beginning. '
                'Nothing is planned until you say.',
            action: 'Answer',
            onAction: act.askPlacement,
            filled: true,
          )
        : data.ahead.isEmpty
        ? _StateCard(
            key: const ValueKey<String>('nothing'),
            glyph: TrainGlyph.plan,
            eyebrow: 'Today',
            title: 'Nothing planned yet',
            body: data.coachRuns
                ? 'Your coach writes each week with you. Ask for this '
                      'one when you are ready.'
                : 'No session falls in the next seven days. Your training '
                      'days are in settings.',
            action: data.coachRuns && data.coachUsable
                ? 'Ask your coach'
                : 'Open settings',
            onAction: data.coachRuns && data.coachUsable
                ? () => act.openCoach(tapped: CoachTrigger.weekStart)
                : shell.onSettings,
          )
        : _StateCard(
            key: const ValueKey<String>('rest'),
            glyph: TrainGlyph.moon,
            eyebrow: 'Today',
            title: 'Rest day',
            body: <String>[
              'Nothing planned. Recovery is where the training lands.',
              if (data.snacks > 0)
                '${data.snacks} two-minute '
                    '${pluralWord(data.snacks, one: 'walk', other: 'walks')} '
                    'through the day still '
                    '${data.snacks == 1 ? 'counts' : 'count'}.',
            ].join(' '),
          );

    final CoachMessage? line = data.coachLine;
    final List<InboxItem> inbox = data.waiting;
    final List<Widget> nextUp = <Widget>[
      if (next != null) ...<Widget>[
        TrainSectionLabel(
          daysBetween(data.today, startOfDay(next.at)) == 1
              ? 'Tomorrow'
              : 'Next',
        ),
        _NextCard(session: next, today: data.today, act: act),
        const SizedBox(height: DialSpace.xl),
      ],
    ];

    return page(<Widget>[
      TrainColumns(
        main: <Widget>[
          AnimatedSwitcher(
            duration: trainDuration(context, TrainMotion.stepChange),
            switchInCurve: DialMotion.enter,
            layoutBuilder: (Widget? current, List<Widget> previous) => Stack(
              alignment: Alignment.topCenter,
              children: <Widget>[...previous, ?current],
            ),
            child: hero,
          ),
          if (afterSession) ...<Widget>[
            const SizedBox(height: DialSpace.s),
            _DebriefCard(log: done, home: data, act: act),
          ] else if (line != null || data.coachUsable) ...<Widget>[
            const SizedBox(height: DialSpace.s),
            _CoachLine(
              words:
                  line?.text ?? 'Here when you want to talk the plan through.',
              onTap: act.openCoach,
            ),
          ],
          const SizedBox(height: DialSpace.xl),
          if (todays.length > 1) ...<Widget>[
            const TrainSectionLabel('Also today'),
            for (final ScheduledSession s in todays.skip(1)) ...<Widget>[
              _NextCard(
                session: s,
                today: data.today,
                act: act,
                state: TrainSessionState.today,
              ),
              const SizedBox(height: DialSpace.s),
            ],
            const SizedBox(height: DialSpace.s),
          ],
        ],
        side: <Widget>[
          if (afterSession) ...nextUp,
          InboxCard(
            items: inbox,
            onTap: (InboxItem item) => _answer(act, item),
          ),
          if (inbox.isNotEmpty) const SizedBox(height: DialSpace.xl),
          if (!afterSession) ...nextUp,
          if (data.profile.startWeek != null)
            _WeekGlance(home: data, onTap: () => act.go(TrainPlace.plan)),
        ],
      ),
    ]);
  }

  static void _answer(TrainActions act, InboxItem item) {
    switch (item.kind) {
      case InboxKind.placement:
        unawaited(act.askPlacement());
      case InboxKind.healthAgain:
        unawaited(act.askHealthAgain());
      case InboxKind.nextDay:
        unawaited(act.askNextDay(item.log!));
      case InboxKind.watchFinished:
        unawaited(act.logFromWatch(item.session!));
      case InboxKind.debrief:
        unawaited(act.openDebrief(item.log!.id));
      case InboxKind.owed:
        unawaited(act.makeUp(item.owed!));
      case InboxKind.commitment:
        act.openCoach(compose: true);
      case InboxKind.intake:
        act.openIntake(item.intake!);
      case InboxKind.weekToStart:
        act.openCoach(tapped: CoachTrigger.weekStart);
      case InboxKind.watchAsk:
        unawaited(act.askWatch());
    }
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(top: 120),
    child: Center(child: CircularProgressIndicator()),
  );
}

TextStyle _eyebrow(Color color) =>
    TrainTypeScale.eyebrow.copyWith(color: color);

// ---------------------------------------------------------------------------
// The first day.

class _Welcome extends ConsumerWidget {
  const _Welcome();

  static const List<String> _figures = <String>[
    'squat',
    'walk',
    'row',
    'plank',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    return TrainColumns(
      main: <Widget>[
        TrainCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text('START HERE', style: _eyebrow(train.accent.ink)),
              const SizedBox(height: 4),
              const TrainTitle('Training that fits you'),
              const SizedBox(height: DialSpace.xs),
              Text(
                'Sessions sized to where you are now, shown step by step, '
                'with a coach that adjusts them as you go.',
                style: DialTypeScale.bodyL.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: DialSpace.l),
              Row(
                children: <Widget>[
                  for (final (int i, String f) in _figures.indexed) ...<Widget>[
                    if (i > 0) const SizedBox(width: 6),
                    Expanded(child: FigureTile(f)),
                  ],
                ],
              ),
              const SizedBox(height: DialSpace.l),
              TrainButton(
                label: 'Set up Train',
                large: true,
                hue: train.accent,
                onPressed: () => unawaited(
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (BuildContext context) =>
                          const TrainSetupRoute(),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: DialSpace.xs),
              Text(
                'A few details, and your plan starts today.',
                style: trainSmall(context),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ],
      side: const <Widget>[],
    );
  }
}

/// First-run setup on its own page: the details the plan is built from.
/// Saving them starts the plan and returns to Today.
class TrainSetupRoute extends ConsumerStatefulWidget {
  const TrainSetupRoute({super.key});

  @override
  ConsumerState<TrainSetupRoute> createState() => _TrainSetupRouteState();
}

class _TrainSetupRouteState extends ConsumerState<TrainSetupRoute> {
  bool _saving = false;

  Future<void> _save(TrainSettings settings) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    setState(() => _saving = true);
    await askToNotify(ref, settings);
    final bool saved = await saveTrainingProfile(
      ref,
      messenger,
      settings.first(clock.now()),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) navigator.pop();
  }

  @override
  Widget build(BuildContext context) => TrainRoute(
    title: 'Set up Train',
    close: true,
    children: <Widget>[
      TrainSetupForm(
        saveLabel: 'Start',
        saving: _saving,
        askStart: true,
        onSave: _save,
      ),
    ],
  );
}

// ---------------------------------------------------------------------------
// The session to do.

class _SessionHero extends ConsumerWidget {
  const _SessionHero({
    super.key,
    required this.session,
    required this.hrMax,
    required this.act,
  });

  final ScheduledSession session;
  final int hrMax;
  final TrainActions act;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    final SessionPlan plan = session.plan;
    final bool live = ref.watch(liveWatchReadyProvider);
    final String time = formatTime(
      session.at,
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final Readiness readiness = ref.watch(readinessProvider);
    return TrainCard(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            button: true,
            hint: 'Shows the steps',
            child: InkWell(
              onTap: () => act.preview(session),
              borderRadius: BorderRadius.circular(DialRadius.tile),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          'TODAY · ${time.toUpperCase()}',
                          style: _eyebrow(train.accent.ink),
                        ),
                      ),
                      KindTag(plan.kind),
                    ],
                  ),
                  const SizedBox(height: 4),
                  TrainTitle(plan.title),
                  const SizedBox(height: 2),
                  SessionSummary(plan, hrMax: hrMax),
                  if (session.swappedFrom case final SessionPlan from)
                    Padding(
                      padding: const EdgeInsets.only(top: DialSpace.xs),
                      child: Text(
                        <String>[
                          'Eased from ${from.title} for today.',
                          ...readiness.reasons,
                        ].join(' '),
                        style: DialTypeScale.body.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  ExerciseTiles(plan),
                  if (sessionExercises(plan).length >= 2)
                    const SizedBox(height: 14),
                  SessionStrip(plan),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          TrainButton(
            label: SessionPreviewPage.startLabel,
            large: true,
            hue: train.accent,
            icon: const TrainIcon(TrainGlyph.play),
            onPressed: () => act.start(session),
          ),
          if (live) ...<Widget>[
            const SizedBox(height: DialSpace.xs),
            const WatchLine(),
          ],
          Center(
            child: TrainButton(
              label: SessionPreviewPage.logLabel,
              kind: TrainButtonKind.quiet,
              expand: false,
              onPressed: () => act.logWithoutPlayer(session),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// A day with no session to do: a mark, what the day is, and at most one
// thing to do about it.

class _StateCard extends StatelessWidget {
  const _StateCard({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.body,
    this.mark,
    this.glyph,
    this.action,
    this.onAction,
    this.filled = false,
  });

  final TrainSessionState? mark;
  final TrainGlyph? glyph;
  final String eyebrow;
  final String title;
  final String body;
  final String? action;
  final VoidCallback? onAction;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    return TrainCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (mark != null) ...<Widget>[
                TrainSessionMark(mark!, size: 36),
                const SizedBox(width: 12),
              ],
              if (glyph != null) ...<Widget>[
                SizedBox.square(
                  dimension: 44,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: train.dusk.wash,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: TrainIcon(glyph!, size: 22, color: train.dusk.ink),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      eyebrow.toUpperCase(),
                      style: _eyebrow(filled ? train.accent.ink : dial.muted),
                    ),
                    const SizedBox(height: 2),
                    TrainTitle(title),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: DialSpace.s),
          Text(
            body,
            style: DialTypeScale.bodyL.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (action != null) ...<Widget>[
            const SizedBox(height: DialSpace.l),
            TrainButton(
              label: action!,
              kind: filled ? TrainButtonKind.filled : TrainButtonKind.outline,
              hue: filled ? train.accent : null,
              onPressed: onAction,
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// After the session.

/// The logs whose figures have counted up, so each does it once while the
/// app runs.
class _Counted extends Notifier<Set<String>> {
  @override
  Set<String> build() => const <String>{};

  void add(String id) {
    if (!state.contains(id)) state = <String>{...state, id};
  }
}

final NotifierProvider<_Counted, Set<String>> _countedProvider =
    NotifierProvider<_Counted, Set<String>>(_Counted.new);

class _DoneCard extends ConsumerStatefulWidget {
  const _DoneCard({
    super.key,
    required this.log,
    required this.home,
    required this.act,
  });

  final SessionLog log;
  final TrainHome home;
  final TrainActions act;

  @override
  ConsumerState<_DoneCard> createState() => _DoneCardState();
}

class _DoneCardState extends ConsumerState<_DoneCard> {
  // Read once: the figures count up the first time this session's card is
  // shown, and stand still from then on.
  late final bool _count = !ref.read(_countedProvider).contains(widget.log.id);

  @override
  void initState() {
    super.initState();
    if (_count) {
      final String id = widget.log.id;
      final _Counted counted = ref.read(_countedProvider.notifier);
      WidgetsBinding.instance.addPostFrameCallback((_) => counted.add(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final DialColors dial = DialColors.of(context);
    final SessionLog log = widget.log;
    final TrainHome home = widget.home;
    final SessionPlan? plan = logPlan(log, home.profile, home.menu);
    final DateTime at = log.loggedAt ?? log.plannedFor;
    final String time = formatTime(
      at,
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final int? minutes = log.startedAt == null
        ? log.served?.minutes ?? plan?.minutes
        : at.difference(log.startedAt!).inMinutes.clamp(1, 600);
    final int sets = log.results.length;
    final int? points = home.stats?.points;
    final int change = home.stats?.changeThisWeek ?? 0;
    final double? from = _count ? 0 : null;
    final bool partial = log.outcome == SessionOutcome.partial;
    return TrainCard(
      padding: const EdgeInsets.all(20),
      onTap: () => widget.act.openSession(log.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              TrainSessionMark(
                partial ? TrainSessionState.partial : TrainSessionState.done,
                size: 36,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      '${partial ? 'PARTLY DONE' : 'DONE'}'
                      ' · ${time.toUpperCase()}',
                      style: _eyebrow(train.done.ink),
                    ),
                    Text(
                      logTitle(log, home.profile),
                      style: DialTypeScale.displayL.copyWith(
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              StrokeIcon(DialGlyph.right, size: 18, color: dial.muted),
            ],
          ),
          const SizedBox(height: 14),
          TrainStatRow(
            children: <Widget>[
              if (minutes != null)
                TrainStat(
                  label: 'Time',
                  value: minutes.toDouble(),
                  unit: 'min',
                  countFrom: from,
                ),
              if (sets > 0)
                TrainStat(
                  label: sets == 1 ? 'Set' : 'Sets',
                  value: sets.toDouble(),
                  countFrom: from,
                ),
              if (points != null)
                TrainStat(
                  label: 'Standing',
                  value: points.toDouble(),
                  hue: train.done,
                  note: change > 0
                      ? 'up $change this week'
                      : change < 0
                      ? 'down ${-change} this week'
                      : null,
                  countFrom: _count ? (points - change).toDouble() : null,
                ),
            ],
          ),
          if (plan != null) ...<Widget>[
            const SizedBox(height: 14),
            SessionStrip(plan, showKey: false),
          ],
        ],
      ),
    );
  }
}

// The coach's words after the session, what it changed, and the way on.
class _DebriefCard extends StatelessWidget {
  const _DebriefCard({
    required this.log,
    required this.home,
    required this.act,
  });

  final SessionLog log;
  final TrainHome home;
  final TrainActions act;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final CoachMessage? debrief = home.debriefOf(log);
    final List<String> changes = <String>[
      for (final ActionOutcome o
          in debrief?.outcomes ?? const <ActionOutcome>[])
        if (o.applied && o.summary != null) o.summary!,
    ];
    final bool waiting = home.inbox.any(
      (InboxItem i) => i.kind == InboxKind.debrief && i.log?.id == log.id,
    );
    return TrainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (home.coachUsable || debrief != null) ...<Widget>[
            Row(
              children: <Widget>[
                TrainIcon(TrainGlyph.coach, size: 18, color: train.accent.ink),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'YOUR COACH’S DEBRIEF',
                    style: _eyebrow(train.accent.ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: DialSpace.xs),
            Text(
              debrief?.text ??
                  (waiting
                      ? 'Say how it went and your coach reads the session '
                            'with you.'
                      : 'Your coach has not written about this one yet.'),
              maxLines: 8,
              overflow: TextOverflow.ellipsis,
              style: DialTypeScale.body.copyWith(
                color: debrief == null
                    ? theme.colorScheme.onSurfaceVariant
                    : theme.colorScheme.onSurface,
              ),
            ),
            for (final String change in changes) ...<Widget>[
              const SizedBox(height: DialSpace.xs),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: dial.surface2,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: <Widget>[
                      TrainIcon(TrainGlyph.swap, size: 16, color: dial.muted),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          change,
                          style: DialTypeScale.label.copyWith(
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: DialSpace.l),
          ],
          Row(
            children: <Widget>[
              if (waiting) ...<Widget>[
                TrainButton(
                  label: 'How it went',
                  kind: TrainButtonKind.outline,
                  expand: false,
                  onPressed: () => act.openDebrief(log.id),
                ),
                const SizedBox(width: 8),
              ] else if (debrief != null) ...<Widget>[
                TrainButton(
                  label: 'Reply',
                  kind: TrainButtonKind.outline,
                  expand: false,
                  onPressed: () => act.openCoach(compose: true),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: TrainButton(
                  label: 'See the session',
                  onPressed: () => act.openSession(log.id),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// The coach's one line, the next session, the week at a glance.

class _CoachLine extends StatelessWidget {
  const _CoachLine({required this.words, required this.onTap});

  final String words;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    return TrainCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          DecoratedBox(
            decoration: BoxDecoration(
              color: train.accent.wash,
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(
              dimension: 40,
              child: Center(
                child: TrainIcon(
                  TrainGlyph.coach,
                  size: 20,
                  color: train.accent.ink,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('YOUR COACH', style: _eyebrow(train.accent.ink)),
                const SizedBox(height: 2),
                Text(
                  words,
                  maxLines: MediaQuery.textScalerOf(context).scale(1) > 1.3
                      ? 10
                      : 4,
                  overflow: TextOverflow.ellipsis,
                  style: DialTypeScale.bodyL.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: StrokeIcon(
              DialGlyph.right,
              size: 18,
              color: DialColors.of(context).muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _NextCard extends StatelessWidget {
  const _NextCard({
    required this.session,
    required this.today,
    required this.act,
    this.state = TrainSessionState.planned,
  });

  final ScheduledSession session;
  final DateTime today;
  final TrainActions act;
  final TrainSessionState state;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final String when = SessionPreviewPage.whenWords(
      session.at,
      today,
      h24: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return TrainCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      onTap: () => act.preview(session),
      child: Row(
        children: <Widget>[
          TrainSessionMark(state),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  session.plan.title,
                  style: DialTypeScale.label.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                Text(
                  '$when · ${session.plan.minutes} min',
                  style: trainSmall(context),
                ),
                const SizedBox(height: 6),
                SessionStrip(session.plan, height: 6, showKey: false),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StrokeIcon(DialGlyph.right, size: 18, color: dial.muted),
        ],
      ),
    );
  }
}

/// A day's mark for the week at a glance: what is still to do first, then
/// what was left, then what was done.
TrainSessionState dayState(PlanDay day) {
  if (day.entries.isEmpty) return TrainSessionState.rest;
  for (final TrainSessionState s in const <TrainSessionState>[
    TrainSessionState.today,
    TrainSessionState.planned,
    TrainSessionState.owed,
    TrainSessionState.skipped,
    TrainSessionState.partial,
  ]) {
    if (day.entries.any((PlanEntry e) => e.state == s)) return s;
  }
  return TrainSessionState.done;
}

class _WeekGlance extends StatelessWidget {
  const _WeekGlance({required this.home, required this.onTap});

  final TrainHome home;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final List<PlanEntry> all = <PlanEntry>[
      for (final PlanDay d in home.week) ...d.entries,
    ];
    final int done = all
        .where(
          (PlanEntry e) =>
              e.state == TrainSessionState.done ||
              e.state == TrainSessionState.partial,
        )
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TrainSectionLabel(
          'This week',
          trailing: all.isEmpty
              ? null
              : Text('$done of ${all.length} done', style: trainSmall(context)),
        ),
        Semantics(
          button: true,
          label: 'This week, $done of ${all.length} done. Opens the plan',
          child: TrainCard(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
            onTap: onTap,
            child: ExcludeSemantics(
              child: Row(
                children: <Widget>[
                  for (final PlanDay d in home.week)
                    Expanded(
                      child: Column(
                        children: <Widget>[
                          Text(
                            DateFormat.E(formatLocale).format(d.day)[0],
                            style: DialTypeScale.bodyS.copyWith(
                              color: d.day == home.today
                                  ? theme.colorScheme.onSurface
                                  : dial.muted,
                              fontWeight: d.day == home.today
                                  ? FontWeight.w700
                                  : null,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TrainSessionMark(dayState(d), size: 26),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
