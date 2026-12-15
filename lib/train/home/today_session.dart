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
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/debrief/debrief_ask.dart';
import 'package:tracker/train/debrief/debrief_facts.dart';
import 'package:tracker/train/home/day_sessions.dart';
import 'package:tracker/train/home/home_actions.dart';
import 'package:tracker/train/home/home_providers.dart';
import 'package:tracker/train/home/session_preview_page.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/settings/schedule_page.dart';
import 'package:tracker/train/settings/settings_widgets.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/widgets/placement.dart' show placementQuestion;
import 'package:tracker/train/widgets/train_words.dart'
    show sameDay, sessionWhenWords;
import 'package:tracker/widgets/day_dial.dart' show RimMark;
import 'package:tracker/widgets/rim_key.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// What a tap on a session does, from its arc or its row: one to do opens
/// its preview, one done today its debrief, an older one its detail, one
/// that was left its making up or its steps.
VoidCallback? openDaySession(TrainActions act, DaySession s, DateTime today) {
  if (s.session case final ScheduledSession session) {
    return () => unawaited(act.preview(session));
  }
  if (s.log case final SessionLog log when s.done) {
    return sameDay(log.loggedAt ?? log.plannedFor, today)
        ? () => unawaited(act.openDebrief(log.id))
        : () => act.openSession(log.id);
  }
  if (s.owed case final OwedSession owed when owed.entry.snapshot != null) {
    return () => unawaited(act.makeUp(owed));
  }
  if (s.plan case final SessionPlan plan) {
    return () => act.look(plan, s.log?.plannedFor ?? today);
  }
  return null;
}

/// The day's sessions as the dial's arcs.
List<RimMark> sessionMarks(
  List<DaySession> sessions, {
  required bool alwaysUse24HourFormat,
  required VoidCallback? Function(DaySession session) onTap,
}) => <RimMark>[
  for (final DaySession s in sessions)
    if (s.start case final DateTime start)
      RimMark.session(
        id: 'session-${s.id}',
        minute: start.hour * 60.0 + start.minute,
        minutes: (s.minutes ?? 30).toDouble(),
        done: s.done,
        label:
            '${s.title} at '
            '${formatTime(start, alwaysUse24HourFormat: alwaysUse24HourFormat)}, '
            '${s.minutes} minutes, ${switch (s.state) {
              TrainSessionState.partial => 'partly done',
              TrainSessionState.done => 'done',
              _ => 'to do',
            }}',
        onTap: onTap(s),
      ),
];

/// The shown day's training on Today, in one card: each session, then the
/// coach's latest line. Before Train is set up it is one quiet line.
class TodaySession extends ConsumerWidget {
  const TodaySession({super.key, required this.day, required this.today});

  final DateTime day;
  final DateTime today;

  static const String loadFailed = 'Your training could not load';
  static const String setUpLabel = 'Add a training plan';
  static const String restTitle = 'Rest day';
  static const String nothingTitle = 'Nothing planned yet';
  static const String coachHere =
      'Here when you want to talk the plan through.';
  static const String debriefReading = 'Your coach is reading your session.';
  static const String debriefAsk = 'How did it go?';
  static const String debriefWaits = 'Your debrief is waiting.';
  static const String tellWhy = 'Tell your coach why.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<TrainHome?> value = ref.watch(trainHomeProvider);
    if (value is AsyncError<TrainHome?>) {
      return TrainNotice(
        danger: true,
        title: loadFailed,
        body: firestoreErrorMessage(value.error),
      );
    }
    final TrainHome? home = value.value;
    final TrainActions act = TrainActions(ref, context);
    if (home == null) {
      // An unopened profile reads as none, so without the journal key there
      // is nothing to say yet.
      return day != today ||
              !value.hasValue ||
              ref.watch(sealerProvider) == null
          ? const SizedBox.shrink()
          : _SetUp(onTap: () => act.go(TrainPlace.training));
    }
    final bool h24 = MediaQuery.alwaysUse24HourFormatOf(context);
    final List<DaySession> sessions = sessionsOn(home, day);
    final List<Widget> rows = <Widget>[
      for (final DaySession s in sessions)
        _sessionRow(context, ref, act, home, s, h24: h24),
      if (sessions.isEmpty && day == today) _emptyRow(act, home, h24: h24),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    final Widget? coach = _coachRow(ref, act, home, sessions);

    return SkinChrome(
      part: SkinPart.card,
      radius: DialRadius.tile,
      onTap: true,
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: skinRadius(context, DialRadius.tile),
          side: BorderSide(color: DialColors.of(context).line),
        ),
        clipBehavior: Clip.antiAlias,
        child: TrainRows(
          inset: _Row.inset,
          children: <Widget>[...rows, ?coach],
        ),
      ),
    );
  }

  Widget _sessionRow(
    BuildContext context,
    WidgetRef ref,
    TrainActions act,
    TrainHome home,
    DaySession s, {
    required bool h24,
  }) {
    final String? at = s.start == null
        ? null
        : formatTime(s.start!, alwaysUse24HourFormat: h24);
    final String? minutes = s.minutes == null ? null : '${s.minutes} min';
    final int sets = s.log?.results.length ?? 0;
    final ScheduledSession? toDo = s.session;
    final SessionPlan? easedFrom = toDo?.swappedFrom;
    return _Row(
      leading: RimKey.session(done: s.done),
      title: s.title,
      detail: switch (s.state) {
        TrainSessionState.done || TrainSessionState.partial => <String>[
          '${s.state == TrainSessionState.partial ? 'Partly done' : 'Done'} '
              '$at',
          ?minutes,
          if (sets > 0) '$sets ${pluralWord(sets, one: 'set', other: 'sets')}',
        ].join(' · '),
        TrainSessionState.skipped =>
          s.log == null
              ? <String>['Not logged', ?minutes].join(' · ')
              : 'Skipped. It stays owed until you make it up.',
        TrainSessionState.owed => <String>['Owed', ?minutes].join(' · '),
        _ => <String>[?at, ?minutes].join(' · '),
      },
      note: easedFrom == null
          ? null
          : <String>[
              'Eased from ${easedFrom.title} for today.',
              ...ref.watch(readinessProvider).reasons,
            ].join(' '),
      onTap: openDaySession(act, s, today),
      trailing: toDo == null
          ? null
          : TrainRoundButton(
              icon: const TrainIcon(TrainGlyph.play),
              tooltip: SessionPreviewPage.startLabel,
              hue: TrainColors.of(context).accent,
              size: 38,
              onPressed: () => unawaited(act.start(toDo)),
            ),
    );
  }

  // Today with no session on it.
  Widget _emptyRow(TrainActions act, TrainHome home, {required bool h24}) {
    if (home.profile.startWeek == null) {
      return _Row(
        leading: const TrainIcon(TrainGlyph.flag, size: 20),
        title: placementQuestion,
        detail: 'Your plan starts where you are.',
        action: 'Answer',
        onTap: () => unawaited(act.askPlacement()),
      );
    }
    final ScheduledSession? next = home.next;
    final OwedSession? owed = home.owed
        .where((OwedSession o) => o.entry.snapshot != null)
        .firstOrNull;
    if (home.ahead.isEmpty && owed == null) {
      final bool ask = home.coachRuns && home.coachUsable;
      return _Row(
        leading: const TrainIcon(TrainGlyph.plan, size: 20),
        title: nothingTitle,
        detail: ask
            ? 'Your week is not written.'
            : 'None in the next seven days.',
        action: ask ? 'Ask your coach' : 'Your days',
        onTap: ask
            ? () => act.openCoach(tapped: CoachTrigger.weekStart)
            : () => pushSettings<void>(act.context, const TrainSchedulePage()),
      );
    }
    if (owed != null) {
      return _Row(
        leading: const TrainIcon(TrainGlyph.moon, size: 20),
        title: restTitle,
        detail:
            '${owed.title ?? 'A session'} is owed from '
            '${formatWeekdayShort(owed.ref.day)}.',
        action: 'Make it up',
        onTap: () => unawaited(act.makeUp(owed)),
      );
    }
    return _Row(
      leading: const TrainIcon(TrainGlyph.moon, size: 20),
      title: restTitle,
      detail: next == null
          ? 'Nothing planned.'
          : 'Next: ${next.plan.title}, '
                '${_mid(sessionWhenWords(next.at, today, h24: h24))}',
      onTap: () => act.go(TrainPlace.training),
    );
  }

  static String _mid(String when) => when.startsWith('Tomorrow')
      ? when.replaceFirst('T', 't').replaceFirst(' · ', ' ')
      : when.replaceFirst(' · ', ' ');

  // Today, the coach's newest words; after a session, its debrief of it, or
  // what the debrief waits on. An older day has only its debrief.
  Widget? _coachRow(
    WidgetRef ref,
    TrainActions act,
    TrainHome home,
    List<DaySession> sessions,
  ) {
    final bool left = sessions.any((DaySession s) => s.session != null);
    final SessionLog? done = left
        ? null
        : sessions.where((DaySession s) => s.done).lastOrNull?.log;
    if (done != null) {
      final DebriefAsk? ask = ref.watch(debriefAsksProvider)[done.id];
      final CoachMessage? debrief =
          debriefOf(done, home.messages, logs: home.logs) ?? ask?.reply;
      void open() => unawaited(act.openDebrief(done.id));
      if (debrief?.text case final String words when words.isNotEmpty) {
        return _CoachRow(words: words, onTap: open);
      }
      if (ask?.running ?? false) {
        return _CoachRow(words: debriefReading, quiet: true, onTap: open);
      }
      switch (debriefWant(
        done,
        messages: home.messages,
        now: home.now,
        coachOn: home.coachUsable,
      )) {
        case DebriefWant.feedback:
          return _CoachRow(words: debriefAsk, onTap: open);
        case DebriefWant.debrief:
          return _CoachRow(words: debriefWaits, onTap: open);
        case DebriefWant.nothing:
      }
    }
    if (day != today) return null;
    if (home.coachUsable &&
        sessions.isNotEmpty &&
        sessions.every(
          (DaySession s) => s.state == TrainSessionState.skipped,
        )) {
      return _CoachRow(
        words: tellWhy,
        onTap: () => act.openCoach(compose: true),
      );
    }
    final String? line = home.coachLine?.text;
    if (line == null && !home.coachUsable) return null;
    return _CoachRow(
      words: line ?? coachHere,
      quiet: line == null,
      onTap: act.openCoach,
    );
  }
}

bool _large(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.3;

class _SetUp extends StatelessWidget {
  const _SetUp({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color muted = DialColors.of(context).muted;
    return Center(
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          minimumSize: const Size(0, DialSize.minTapTarget),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          foregroundColor: muted,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Flexible(
              child: Text(
                TodaySession.setUpLabel,
                style: DialTypeScale.bodyS.copyWith(
                  color: muted,
                  fontSize: 13.5,
                ),
              ),
            ),
            const SizedBox(width: 4),
            StrokeIcon(DialGlyph.right, size: 14, color: muted),
          ],
        ),
      ),
    );
  }
}

// One session, or what today is without one: its key, its name, when and how
// long. The row opens it.
class _Row extends StatelessWidget {
  const _Row({
    required this.leading,
    required this.title,
    required this.detail,
    required this.onTap,
    this.note,
    this.action,
    this.trailing,
  });

  final Widget leading;
  final String title;
  final String detail;
  final String? note;
  // The word of what a tap does, where it is not just to open the session.
  final String? action;
  final Widget? trailing;
  final VoidCallback? onTap;

  static const double inset = 42;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final TextStyle small = DialTypeScale.bodyS.copyWith(color: colors.muted);
    final Widget? word = action == null
        ? null
        : Text(
            action!,
            style: DialTypeScale.label.copyWith(
              color: scheme.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          );
    final bool stacked = _large(context);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, 4, trailing == null ? 14 : 7, 4),
          child: Row(
            children: <Widget>[
              SizedBox(width: 20, child: Center(child: leading)),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  button: onTap != null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        style: DialTypeScale.label.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                      Text(detail, style: small),
                      if (note != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2, bottom: 4),
                          child: Text(
                            note!,
                            style: small.copyWith(color: scheme.onSurface),
                          ),
                        ),
                      if (stacked && word != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: word,
                        ),
                    ],
                  ),
                ),
              ),
              if (!stacked && word != null) ...<Widget>[
                const SizedBox(width: 10),
                word,
              ],
              if (trailing case final Widget t)
                t
              else if (onTap != null) ...<Widget>[
                const SizedBox(width: 6),
                StrokeIcon(DialGlyph.right, size: 16, color: colors.muted),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CoachRow extends StatelessWidget {
  const _CoachRow({
    required this.words,
    required this.onTap,
    this.quiet = false,
  });

  final String words;
  final VoidCallback onTap;
  // Not the coach's own words.
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final String line = words.replaceAll(RegExp(r'\s+'), ' ').trim();
    return Semantics(
      button: true,
      label: 'Coach: $line',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: DialSize.minTapTarget),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 7, 14, 8),
            child: Row(
              children: <Widget>[
                SizedBox(
                  width: 20,
                  child: TrainIcon(
                    TrainGlyph.coach,
                    size: 18,
                    color: TrainColors.of(context).accent.ink,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    line,
                    maxLines: _large(context) ? 4 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: DialTypeScale.body.copyWith(
                      fontSize: 14,
                      color: quiet
                          ? colors.muted
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                StrokeIcon(DialGlyph.right, size: 16, color: colors.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
