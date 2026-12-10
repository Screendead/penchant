import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/train/coach/chat_page.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/home/coach_inbox.dart';
import 'package:tracker/train/home/train_shell.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// The Coach place: what waits on the person, then the conversation. To open it with
/// the keyboard up and words waiting, call
/// `ref.read(coachDraftProvider.notifier).request(draft)` and then
/// `shell.onPlace(TrainPlace.coach)`; from a page with no shell,
/// `CoachChatPage.open(context, draft: ..., keyboard: true)`.
class CoachPlace extends ConsumerWidget {
  const CoachPlace({super.key, required this.shell});

  final TrainShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool callable = ref.watch(coachCallProvider) != null;
    final CoachState? state = ref.watch(coachStateProvider).value;
    return TrainScaffold(
      place: TrainPlace.coach,
      onSettings: shell.onSettings,
      subtitle: !callable
          ? 'Off'
          : (state?.runsPlan ?? false)
          ? 'Runs your plan'
          : 'Changes your plan when you ask',
      body: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints box) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            CoachInbox(room: box.maxHeight),
            const Expanded(child: CoachConversation()),
          ],
        ),
      ),
    );
  }
}
