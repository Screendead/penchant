// "What changed": the plan changes one coach turn applied, each as what it
// was and what it is now. Read off the coach message's outcomes, so the
// debrief, Today's card of it and a session's page can all draw the same
// rows.

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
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

/// One change: what, was (struck through), now. Past 1.3 times the text
/// size the values go under the name.
class DebriefChangeRow extends StatelessWidget {
  const DebriefChangeRow(this.change, {super.key});

  final DebriefChange change;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final bool stacked = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final TextStyle strong = DialTypeScale.label.copyWith(
      fontSize: 14,
      color: theme.colorScheme.onSurface,
    );
    final TextStyle struck = DialTypeScale.bodyS.copyWith(
      color: dial.muted,
      decoration: TextDecoration.lineThrough,
    );
    final Widget name = Text(change.what, style: strong);
    // Undone, the change reads the other way: the new value is struck and
    // the old one stands again.
    final String? gone = change.undone ? change.now : change.was;
    final String? stands = change.undone ? change.was : change.now;
    final List<Widget> values = <Widget>[
      if (gone != null) Text(gone, style: struck),
      if (stands != null)
        Text(stands, style: strong.copyWith(fontWeight: FontWeight.w700)),
      if (change.undone)
        Text(
          'Undone',
          style: DialTypeScale.bodyS.copyWith(color: dial.muted),
        ),
    ];
    return Semantics(
      container: true,
      label: <String>[
        change.what,
        if (change.was != null) 'was ${change.was}',
        if (change.now != null) 'now ${change.now}',
        if (change.undone) 'undone',
      ].join(', '),
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: dial.surface2,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints box) => Row(
              children: <Widget>[
                TrainIcon(TrainGlyph.swap, size: 16, color: dial.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: stacked || values.isEmpty
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            name,
                            if (values.isNotEmpty)
                              Wrap(spacing: 8, children: values),
                          ],
                        )
                      : name,
                ),
                // The values keep their own width, up to most of the row;
                // the name wraps in what is left.
                if (!stacked && values.isNotEmpty) ...<Widget>[
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth * 0.6),
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      children: values,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
