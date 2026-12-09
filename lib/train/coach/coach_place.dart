import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/train/home/train_shell.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// Train's Coach place: the conversation with the coach.
class CoachPlace extends ConsumerWidget {
  const CoachPlace({super.key, required this.shell});

  final TrainShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) => TrainScaffold(
    place: TrainPlace.coach,
    onPlace: shell.onPlace,
    onSettings: shell.onSettings,
    waiting: shell.waiting,
    onBack: shell.onBack,
    children: const <Widget>[],
  );
}
