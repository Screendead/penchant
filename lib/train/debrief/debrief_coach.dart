// The debrief's third part: what the coach made of the session and what it
// changed, or the wait for that, or why there is none; under it, what the
// person said.

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/coach/talk.dart' show TalkFailure;
import 'package:tracker/train/debrief/debrief_changes.dart';
import 'package:tracker/train/debrief/debrief_facts.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// Where the session's debrief stands.
enum DebriefStage {
  /// The coach cannot be called here, or the session is too old to ask
  /// about: the summary alone.
  none,

  /// A debrief can be asked for.
  ask,

  /// Asked; the coach has not answered yet.
  waiting,

  /// The turn wrote nothing.
  failed,

  /// The coach's debrief.
  reply,
}

/// The next session, for its card under the debrief.
class DebriefNext {
  const DebriefNext({
    required this.title,
    required this.when,
    this.segments = const <TrainStepSegment>[],
  });

  final String title;

  /// "Fri 11 · 18:00 · 43 min".
  final String when;
  final List<TrainStepSegment> segments;
}

/// What a failed turn says under its title, and whether asking again can
/// help today.
({String body, bool retry}) debriefFailureWords(TalkFailure failure) =>
    switch (failure) {
      TalkFailure.enough => (
        body:
            'Your coach has had its turns for today. Your answers are '
            'saved, and you can ask for the debrief tomorrow.',
        retry: false,
      ),
      TalkFailure.offline => (
        body:
            'Your answers are saved on this device. Ask again once you are '
            'back online.',
        retry: true,
      ),
      TalkFailure.noKey => (
        body:
            'Without it your coach’s record cannot be opened here. Go '
            'online so the key can load, then ask again.',
        retry: true,
      ),
      TalkFailure.busy => (
        body:
            'Nothing was changed from here. Ask again and your coach reads '
            'the plan as it stands now.',
        retry: true,
      ),
      TalkFailure.timeout => (
        body:
            'Your answers are saved, and nothing in your plan was changed. '
            'Ask again in a moment.',
        retry: true,
      ),
      TalkFailure.full => (
        body:
            'There was no room to keep this debrief. Your answers are '
            'saved; Coach has more on what it holds.',
        retry: false,
      ),
      TalkFailure.other => (
        body:
            'Your coach did not answer, and nothing in your plan was '
            'changed. Your answers are saved.',
        retry: true,
      ),
    };

/// Why "Undo these changes" did nothing, from the reason the undo gave.
String debriefUndoWords(String reason) => switch (reason) {
  'gone' => 'These can no longer be undone.',
  'changed' => 'Something since has changed the plan, so this can’t be undone.',
  'offline' => 'You’re offline. Try again once you are back online.',
  _ => 'That could not be undone.',
};

const List<String> _numbers = <String>[
  'No',
  'One',
  'Two',
  'Three',
  'Four',
  'Five',
  'Six',
  'Seven',
  'Eight',
  'Nine',
  'Ten',
];

/// The title over a debrief with [changes]: "Two changes.", "One change.",
/// "Changes undone.", or "Your debrief." with none.
String debriefReplyTitle(List<DebriefChange> changes) {
  if (changes.isEmpty) return 'Your debrief.';
  final int standing = changes.where((DebriefChange c) => !c.undone).length;
  if (standing == 0) {
    return changes.length == 1 ? 'Change undone.' : 'Changes undone.';
  }
  final String count = standing < _numbers.length
      ? _numbers[standing]
      : '$standing';
  return '$count ${standing == 1 ? 'change' : 'changes'}.';
}

class DebriefCoach extends StatelessWidget {
  const DebriefCoach({
    super.key,
    required this.stage,
    required this.facts,
    required this.day,
    required this.onDone,
    required this.onClose,
    this.message,
    this.changes = const <DebriefChange>[],
    this.refused = 0,
    this.failure,
    this.answers = const <String>[],
    this.note,
    this.justSaved = false,
    this.inPounds = false,
    this.next,
    this.canUndo = false,
    this.undoing = false,
    this.undoError,
    this.onAsk,
    this.onUndo,
    this.onReply,
    this.onChangeAnswers,
  });

  final DebriefStage stage;
  final SessionFacts facts;

  /// "Wed 9 Dec".
  final String day;

  /// The coach's words, for [DebriefStage.reply].
  final String? message;
  final List<DebriefChange> changes;

  /// Plan changes the coach asked for that were not made.
  final int refused;
  final TalkFailure? failure;

  /// What the person said, as phrases; empty when nothing.
  final List<String> answers;
  final String? note;

  /// The answers were saved a moment ago, in this visit.
  final bool justSaved;
  final bool inPounds;
  final DebriefNext? next;
  final bool canUndo;
  final bool undoing;
  final String? undoError;

  /// "Ask for your debrief" and "Try again".
  final VoidCallback? onAsk;
  final VoidCallback? onUndo;
  final VoidCallback? onReply;

  /// Opens the questions again; null hides the way in.
  final VoidCallback? onChangeAnswers;
  final VoidCallback onDone;
  final VoidCallback onClose;

  bool get _said => answers.isNotEmpty || note != null;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final bool coach =
        stage == DebriefStage.reply || stage == DebriefStage.waiting;
    final ({String body, bool retry})? failed = failure == null
        ? null
        : debriefFailureWords(failure!);
    return TrainRoute(
      close: true,
      eyebrow: coach ? 'Your coach on ${facts.title}' : '$day · ${facts.title}',
      title: switch (stage) {
        DebriefStage.reply => debriefReplyTitle(changes),
        DebriefStage.waiting => 'Reading your session.',
        _ => justSaved ? 'Saved.' : facts.headline,
      },
      onBack: onClose,
      pinned: switch (stage) {
        DebriefStage.reply => Row(
          children: <Widget>[
            if (onReply != null) ...<Widget>[
              TrainButton(
                label: 'Reply',
                kind: TrainButtonKind.outline,
                expand: false,
                icon: const TrainIcon(TrainGlyph.coach),
                onPressed: onReply,
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: TrainButton(label: 'Done', large: true, onPressed: onDone),
            ),
          ],
        ),
        DebriefStage.ask => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TrainButton(
              label: 'Ask for your debrief',
              large: true,
              hue: train.accent,
              onPressed: onAsk,
            ),
            Center(
              child: TrainButton(
                label: 'Done',
                kind: TrainButtonKind.quiet,
                expand: false,
                onPressed: onDone,
              ),
            ),
          ],
        ),
        _ => TrainButton(label: 'Done', large: true, onPressed: onDone),
      },
      children: <Widget>[
        ...switch (stage) {
          DebriefStage.reply => _reply(context),
          DebriefStage.waiting => <Widget>[const _Waiting()],
          DebriefStage.ask => <Widget>[
            TrainCard(
              hue: train.accent,
              child: Text(
                _said
                    ? 'Your coach can go through this session and what you '
                          'said about it, and change what comes next if it '
                          'should.'
                    : 'Your coach can go through this session and change '
                          'what comes next if it should.',
                style: DialTypeScale.bodyL.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          ],
          DebriefStage.failed => <Widget>[
            TrainNotice(
              title: failure!.words,
              body: failed!.body,
              icon: const StrokeIcon(DialGlyph.alert),
              action: failed.retry ? 'Try again' : null,
              onAction: failed.retry ? onAsk : null,
            ),
          ],
          DebriefStage.none => const <Widget>[],
        },
        if (stage != DebriefStage.reply) ...<Widget>[
          if (stage != DebriefStage.none) const SizedBox(height: DialSpace.xl),
          const TrainSectionLabel('This session'),
          _Summary(facts: facts, inPounds: inPounds),
        ],
        const SizedBox(height: DialSpace.xl),
        _Answers(
          answers: answers,
          note: note,
          // Not while the coach is reading them.
          onChange: stage == DebriefStage.waiting ? null : onChangeAnswers,
        ),
        if (stage == DebriefStage.reply && next != null) ...<Widget>[
          const SizedBox(height: DialSpace.xl),
          const TrainSectionLabel('Next'),
          _NextCard(next!),
        ],
      ],
    );
  }

  List<Widget> _reply(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    final DialColors dial = DialColors.of(context);
    final List<String> paragraphs = <String>[
      for (final String p in (message ?? '').split('\n'))
        if (p.trim().isNotEmpty) p.trim(),
    ];
    final TextStyle small = DialTypeScale.bodyS.copyWith(color: dial.muted);
    return <Widget>[
      if (paragraphs.isNotEmpty)
        TrainCard(
          hue: train.accent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (int i = 0; i < paragraphs.length; i++) ...<Widget>[
                if (i > 0) const SizedBox(height: 10),
                Text(
                  paragraphs[i],
                  style: (i == 0 ? DialTypeScale.bodyL : DialTypeScale.body)
                      .copyWith(color: theme.colorScheme.onSurface),
                ),
              ],
            ],
          ),
        ),
      if (changes.isNotEmpty) ...<Widget>[
        const SizedBox(height: DialSpace.xl),
        const TrainSectionLabel('What changed'),
        for (int i = 0; i < changes.length; i++) ...<Widget>[
          if (i > 0) const SizedBox(height: 6),
          DebriefChangeRow(changes[i]),
        ],
        if (canUndo || undoing)
          Align(
            alignment: Alignment.centerLeft,
            child: TrainButton(
              label: undoing
                  ? 'Undoing…'
                  : changes.where((DebriefChange c) => !c.undone).length == 1
                  ? 'Undo this change'
                  : 'Undo these changes',
              kind: TrainButtonKind.quiet,
              expand: false,
              flush: true,
              onPressed: undoing ? null : onUndo,
            ),
          ),
        if (undoError case final String error)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
            child: Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: DialTypeScale.bodyS.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          ),
      ],
      if (refused > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
          child: Text(
            refused == 1
                ? 'One more change your coach asked for could not be made. '
                      'Reply to see why.'
                : '$refused more changes your coach asked for could not be '
                      'made. Reply to see why.',
            style: small,
          ),
        ),
    ];
  }
}

// The wait for the coach: a live dot, what is happening, three lines where
// the words will be, and what leaving does.
class _Waiting extends StatelessWidget {
  const _Waiting();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: TrainCard(
        hue: train.accent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                TrainLiveDot(hue: train.accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Your coach is going through it',
                    style: DialTypeScale.label.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ExcludeSemantics(
              child: TrainLoop(
                period: TrainMotion.liveDot,
                rest: 0.5,
                builder: (BuildContext context, double t, Widget? _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (final (int i, double width) in const <double>[
                      1,
                      0.92,
                      0.6,
                    ].indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: FractionallySizedBox(
                          widthFactor: width,
                          child: Opacity(
                            // Each line breathes a little after the one
                            // above it.
                            opacity:
                                0.16 +
                                0.14 *
                                    (1 -
                                        (((t + 1 - i * 0.18) % 1) - 0.5).abs() *
                                            2),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: train.accent.ink,
                                borderRadius: skinRadius(context, 5),
                              ),
                              child: const SizedBox(height: 10),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'This can take a minute. You don’t have to wait here: the '
              'debrief will be on Today and in Coach when it’s ready.',
              style: DialTypeScale.body.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _thousands(double v) {
  final String digits = v.round().toString();
  final StringBuffer out = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

class _Summary extends StatelessWidget {
  const _Summary({required this.facts, required this.inPounds});

  final SessionFacts facts;
  final bool inPounds;

  @override
  Widget build(BuildContext context) => TrainStatRow(
    children: <Widget>[
      TrainStat(
        label: 'Minutes',
        value: (facts.minutes ?? facts.plannedMinutes).toDouble(),
      ),
      if (facts.sets > 0)
        TrainStat(
          label: facts.sets == 1 ? 'Set' : 'Sets',
          value: facts.sets.toDouble(),
        ),
      if (facts.moved case final double moved)
        TrainStat(
          label: inPounds ? 'Lb lifted' : 'Kg lifted',
          value: moved,
          format: _thousands,
        ),
    ],
  );
}

class _Answers extends StatelessWidget {
  const _Answers({required this.answers, required this.note, this.onChange});

  final List<String> answers;
  final String? note;
  final VoidCallback? onChange;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final bool said = answers.isNotEmpty || note != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const TrainSectionLabel('What you said'),
        TrainCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (!said)
                Text(
                  'Nothing yet. A few quick questions, every one a tap.',
                  style: DialTypeScale.body.copyWith(color: dial.muted),
                ),
              if (answers.isNotEmpty)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: <Widget>[
                    for (final String a in answers) TrainTag(a),
                  ],
                ),
              if (note != null)
                Padding(
                  padding: EdgeInsets.only(top: answers.isEmpty ? 0 : 10),
                  child: Text(
                    '“$note”',
                    style: DialTypeScale.body.copyWith(
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              if (onChange != null)
                TrainButton(
                  label: said ? 'Change your answers' : 'Say how it went',
                  kind: TrainButtonKind.quiet,
                  expand: false,
                  flush: true,
                  onPressed: onChange,
                )
              else
                const SizedBox(height: 8),
            ],
          ),
        ),
      ],
    );
  }
}

class _NextCard extends StatelessWidget {
  const _NextCard(this.next);

  final DebriefNext next;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return TrainCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              const TrainSessionMark(TrainSessionState.planned),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      next.title,
                      style: DialTypeScale.label.copyWith(
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      next.when,
                      style: DialTypeScale.bodyS.copyWith(
                        color: DialColors.of(context).muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (next.segments.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            ExcludeSemantics(child: TrainStepStrip(segments: next.segments)),
          ],
        ],
      ),
    );
  }
}
