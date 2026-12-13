import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/train/home/plan_place.dart';
import 'package:tracker/train/home/train_place.dart';
import 'package:tracker/train/home/train_shell.dart';
import 'package:tracker/train/progress/progress_place.dart';

/// The Training place: the plan, or the progress against it. As the shell's
/// places do, a view is built when first shown and then stays mounted
/// offstage with its scroll, its tickers off and its focus excluded.
class TrainingPlace extends ConsumerStatefulWidget {
  const TrainingPlace({super.key, required this.shell});

  final TrainShell shell;

  @override
  ConsumerState<TrainingPlace> createState() => _TrainingPlaceState();
}

class _TrainingPlaceState extends ConsumerState<TrainingPlace> {
  final Set<TrainingView> _built = <TrainingView>{};

  @override
  Widget build(BuildContext context) {
    final TrainingView shown = ref.watch(trainingViewProvider);
    _built.add(shown);
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        for (final TrainingView v in TrainingView.values)
          if (_built.contains(v))
            Offstage(
              key: ValueKey<TrainingView>(v),
              offstage: v != shown,
              child: TickerMode(
                enabled: v == shown,
                child: ExcludeFocus(
                  excluding: v != shown,
                  child: switch (v) {
                    TrainingView.plan => PlanPlace(shell: widget.shell),
                    TrainingView.progress => ProgressPlace(shell: widget.shell),
                  },
                ),
              ),
            ),
      ],
    );
  }
}
