import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/train/home/train_shell.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// Train's Progress place: standing, medals, trends and the history.
class ProgressPlace extends ConsumerWidget {
  const ProgressPlace({super.key, required this.shell});

  final TrainShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) => TrainScaffold(
    place: TrainPlace.progress,
    onPlace: shell.onPlace,
    onSettings: shell.onSettings,
    waiting: shell.waiting,
    onBack: shell.onBack,
    children: const <Widget>[],
  );
}
