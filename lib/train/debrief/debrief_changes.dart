// "What changed": the plan changes one coach turn applied, each as what it
// was and what it is now. Read off the coach message's outcomes, so the
// debrief, Today's card of it and a session's page can all draw the same
// rows.

import 'package:material_ui/material_ui.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// The action types that change the plan.
const Set<String> planChangeTypes = <String>{
  'set_week',
  'move_session',
  'skip_session',
  'swap_exercise',
  'adjust_dose',
};

/// One change to the plan, as shown.
class DebriefChange {
  const DebriefChange({
    required this.what,
    this.was,
    this.now,
    this.undo,
    this.undone = false,
  });

  final String what;
  final String? was;
  final String? now;

  /// The undo record's id, when the outcome left one.
  final String? undo;

  /// The person took it back.
  final bool undone;
}

/// The plan changes [message]'s turn applied, in the order made. A change
/// from before outcomes carried values shows its one-line summary alone.
/// [messages] are the chat's, to see which the person has since undone.
List<DebriefChange> debriefChanges(
  CoachMessage message, {
  Iterable<CoachMessage> messages = const <CoachMessage>[],
}) {
  final Set<String> undone = <String>{
    for (final CoachMessage m in messages) ?m.undid,
  };
  return <DebriefChange>[
    for (final ActionOutcome o in message.outcomes)
      if (o.applied && planChangeTypes.contains(o.type))
        if (o.what ?? o.summary case final String what)
          DebriefChange(
            what: what,
            was: o.what == null ? null : o.was,
            now: o.what == null ? null : o.now,
            undo: o.undo,
            undone: o.undo != null && undone.contains(o.undo),
          ),
  ];
}

/// How many plan changes [message]'s turn asked for that were not made.
int debriefRefused(CoachMessage message) => message.outcomes
    .where((ActionOutcome o) => !o.applied && planChangeTypes.contains(o.type))
    .length;

/// One change of [debriefChanges] as the kit draws it.
class DebriefChangeRow extends StatelessWidget {
  const DebriefChangeRow(this.change, {super.key});

  final DebriefChange change;

  @override
  Widget build(BuildContext context) => TrainChangeRow(
    what: change.what,
    was: change.was,
    now: change.now,
    undone: change.undone,
  );
}
