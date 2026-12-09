// Invented sessions, answers and coach messages for the debrief's tests.

import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';

final DateTime debriefNow = DateTime(2026, 12, 9, 18, 50);
final DateTime debriefLogged = DateTime(2026, 12, 9, 18, 46);

final debriefMenu = coachMenu(Equipment.values.toSet());

const SessionSpec strengthSpec = SessionSpec(
  kind: SessionKind.strength,
  title: 'Strength B',
  warmup: <StepSpec>[StepSpec(variant: 'warm-up', seconds: 300)],
  groups: <GroupSpec>[
    GroupSpec(
      steps: <StepSpec>[
        StepSpec(
          variant: 'goblet-squat-db',
          sets: 3,
          reps: '10',
          kg: 12.5,
          restSec: 90,
        ),
        StepSpec(variant: 'push-up', sets: 3, reps: '8-12', restSec: 90),
        StepSpec(
          variant: 'one-arm-row',
          sets: 3,
          reps: '12',
          kg: 10,
          restSec: 90,
        ),
        StepSpec(
          variant: 'romanian-deadlift-db',
          sets: 3,
          reps: '12',
          kg: 12.5,
          restSec: 90,
        ),
      ],
    ),
  ],
  cooldown: <StepSpec>[StepSpec(variant: 'stretch', seconds: 180)],
);

const List<SetLog> strengthSets = <SetLog>[
  SetLog(step: 1, reps: 10, kg: 12.5),
  SetLog(step: 1, reps: 10, kg: 12.5),
  SetLog(step: 1, reps: 10, kg: 12.5),
  SetLog(step: 2, reps: 10),
  SetLog(step: 2, reps: 8),
  SetLog(step: 2, reps: 6),
  SetLog(step: 3, reps: 12, kg: 10),
  SetLog(step: 3, reps: 12, kg: 10),
  SetLog(step: 3, reps: 11, kg: 10),
  SetLog(step: 4, reps: 12, kg: 12.5),
  SetLog(step: 4, reps: 12, kg: 12.5),
  SetLog(step: 4, reps: 12, kg: 12.5),
];

/// A finished strength session, saved four minutes before [debriefNow].
SessionLog strengthLog({
  String id = 'log-1',
  SessionOutcome outcome = SessionOutcome.done,
  List<SetLog> results = strengthSets,
  SessionHeart? heart,
  SessionFeedback? feedback,
  String? note,
  DateTime? loggedAt,
  List<BreachRecord> breaches = const <BreachRecord>[],
}) {
  final DateTime at = loggedAt ?? debriefLogged;
  return SessionLog(
    id: id,
    sessionKey: 'c-20261209-1',
    plannedFor: DateTime(at.year, at.month, at.day),
    outcome: outcome,
    loggedAt: at,
    startedAt: at.subtract(
      Duration(minutes: outcome == SessionOutcome.done ? 45 : 18),
    ),
    served: const SessionSnapshot(
      key: 'c-20261209-1',
      spec: strengthSpec,
      minutes: 45,
    ),
    ref: '2026-12-09/1',
    results: results,
    heart: heart,
    feedback: feedback,
    note: note,
    breaches: breaches,
  );
}

/// The same session a week before, lighter: what the bests compare with.
SessionLog earlierStrengthLog() => SessionLog(
  id: 'log-0',
  sessionKey: 'c-20261202-1',
  plannedFor: DateTime(2026, 12, 2),
  outcome: SessionOutcome.done,
  loggedAt: DateTime(2026, 12, 2, 18, 40),
  startedAt: DateTime(2026, 12, 2, 18),
  served: const SessionSnapshot(
    key: 'c-20261202-1',
    spec: strengthSpec,
    minutes: 45,
  ),
  ref: '2026-12-02/1',
  results: const <SetLog>[
    SetLog(step: 1, reps: 10, kg: 10),
    SetLog(step: 1, reps: 10, kg: 10),
    SetLog(step: 2, reps: 8),
    SetLog(step: 2, reps: 7),
    SetLog(step: 3, reps: 12, kg: 10),
    SetLog(step: 4, reps: 12, kg: 12.5),
  ],
);

const SessionSpec walkSpec = SessionSpec(
  kind: SessionKind.easy,
  title: 'Easy 30',
  groups: <GroupSpec>[
    GroupSpec(
      steps: <StepSpec>[StepSpec(variant: 'brisk-walk', seconds: 1800)],
    ),
  ],
);

SessionLog walkLog({String id = 'log-w'}) => SessionLog(
  id: id,
  sessionKey: 'c-20261209-2',
  plannedFor: DateTime(2026, 12, 9),
  outcome: SessionOutcome.done,
  loggedAt: debriefLogged,
  startedAt: debriefLogged.subtract(const Duration(minutes: 31)),
  served: const SessionSnapshot(
    key: 'c-20261209-2',
    spec: walkSpec,
    minutes: 30,
  ),
  ref: '2026-12-09/2',
);

const SessionFeedback someFeedback = SessionFeedback(
  load: LoadFeel.right,
  enjoy: 4,
  steps: <StepFeedback>[
    (step: 1, feel: StepFeel.right),
    (step: 2, feel: StepFeel.hard),
  ],
  blockers: <Blocker>[Blocker.time],
  next: NextWish.same,
);

const String coachWords =
    'Every squat set hit ten at 12.5 kg and you called it about right, so '
    'Saturday goes to 15.\n'
    'Push-ups were the hard part: ten, eight, six. I’ve taken them to two '
    'sets of eight until they stop being a grind. You were short on time, '
    'so I’ve cut the rests on Saturday’s rows to 60 seconds.';

/// The coach's debrief of the session, two minutes after it was saved.
CoachMessage debriefMessage({
  List<ActionOutcome>? outcomes,
  String text = coachWords,
}) => CoachMessage(
  role: MessageRole.coach,
  at: debriefLogged.add(const Duration(minutes: 2)),
  text: text,
  trigger: CoachTrigger.afterSession,
  outcomes:
      outcomes ??
      const <ActionOutcome>[
        ActionOutcome(
          type: 'adjust_dose',
          applied: true,
          summary: 'Goblet squat to 15 kg',
          undo: 'u1',
          what: 'Goblet squat',
          was: '12.5 kg',
          now: '15 kg',
        ),
        ActionOutcome(
          type: 'adjust_dose',
          applied: true,
          summary: 'Push-up to 2 × 8',
          undo: 'u2',
          what: 'Push-up',
          was: '3 × 8–12',
          now: '2 × 8',
        ),
        ActionOutcome(
          type: 'adjust_dose',
          applied: true,
          summary: 'One-arm row rests to 60 s',
          undo: 'u3',
          what: 'One-arm row, rest',
          was: '90 s',
          now: '60 s',
        ),
      ],
);

List<UndoRecord> liveUndos(Iterable<String> ids) => <UndoRecord>[
  for (final String id in ids)
    UndoRecord(
      id: id,
      at: debriefLogged,
      until: DateTime(2026, 12, 10),
      summary: id,
      changes: const <String, Object?>{},
    ),
];

/// As the chat's stream gives them: newest first.
List<StoredMessage> stored(List<CoachMessage> oldestFirst) => <StoredMessage>[
  for (final (int i, CoachMessage m) in oldestFirst.reversed.indexed)
    StoredMessage('m$i', m),
];

TrainingProfile debriefProfile({bool liftsInPounds = false}) => TrainingProfile(
  weekSetAt: DateTime(2026, 11, 30),
  startedOn: DateTime(2026, 11, 30),
  birthYear: 1990,
  startWeek: 1,
  equipment: const <Equipment>{Equipment.dumbbells},
  liftsInPounds: liftsInPounds,
);
