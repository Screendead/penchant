import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/coach/messages.dart' show CoachTrigger;
import 'package:tracker/train/home/home_actions.dart';
import 'package:tracker/train/home/home_model.dart';
import 'package:tracker/train/home/home_providers.dart';
import 'package:tracker/train/home/inbox_card.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// "Waiting on you" at the top of Coach: the most pressing rows, the rest
/// behind one tap, so that the conversation keeps most of the place. It
/// makes way for the keyboard.
class CoachInbox extends ConsumerStatefulWidget {
  const CoachInbox({super.key, required this.room});

  /// The height the place has for it and the conversation.
  final double room;

  static int shownAt(TextScaler text) => text.scale(1) > 1.3 ? 1 : 2;
  static String more(int n) => 'Show $n more';
  static const String less = 'Show fewer';

  @override
  ConsumerState<CoachInbox> createState() => _CoachInboxState();
}

class _CoachInboxState extends ConsumerState<CoachInbox> {
  bool _all = false;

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

  @override
  Widget build(BuildContext context) {
    final List<InboxItem> items =
        ref.watch(trainHomeProvider).value?.waiting ?? const <InboxItem>[];
    final int shown = CoachInbox.shownAt(MediaQuery.textScalerOf(context));
    final int rest = items.length - shown;
    // The shell's Scaffold takes the keyboard off the MediaQuery; the room
    // changes with it, which builds this again.
    final bool typing = View.of(context).viewInsets.bottom > 0;
    final TrainActions act = TrainActions(ref, context);
    return AnimatedSize(
      duration: trainDuration(context, TrainMotion.inboxResolve),
      curve: DialMotion.travel,
      alignment: Alignment.topCenter,
      child: items.isEmpty || typing
          ? const SizedBox(width: double.infinity)
          : ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: max(0, widget.room * (_all ? 0.6 : 0.5)),
              ),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  DialSpace.gutter,
                  0,
                  DialSpace.gutter,
                  DialSpace.s,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    InboxCard(
                      items: _all ? items : items.take(shown).toList(),
                      waiting: items.length,
                      onTap: (InboxItem item) => _answer(act, item),
                    ),
                    if (rest > 0)
                      Center(
                        child: TrainButton(
                          label: _all ? CoachInbox.less : CoachInbox.more(rest),
                          kind: TrainButtonKind.quiet,
                          expand: false,
                          onPressed: () => setState(() => _all = !_all),
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}
