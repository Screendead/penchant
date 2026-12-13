import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/player/session_player.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// The place the app shows, remembered while it runs and reset when one
/// person's session gives way to another's.
class TrainPlaceNotifier extends Notifier<TrainPlace> {
  @override
  TrainPlace build() {
    ref.listen<String?>(userProvider.select((u) => u.value?.uid), (
      String? was,
      String? now,
    ) {
      if (was != null && was != now) state = TrainPlace.today;
    });
    return TrainPlace.today;
  }

  void go(TrainPlace place) => state = place;
}

final NotifierProvider<TrainPlaceNotifier, TrainPlace> trainPlaceProvider =
    NotifierProvider<TrainPlaceNotifier, TrainPlace>(TrainPlaceNotifier.new);

/// Shows [place], with every page over it closed. A session under way stays
/// in front, with the place behind it: popping the player loses the session.
void showPlace(NavigatorState navigator, WidgetRef ref, TrainPlace place) {
  ref.read(trainPlaceProvider.notifier).go(place);
  if (!SessionPlayerPage.anyOpen) {
    navigator.popUntil((Route<dynamic> r) => r.isFirst);
  }
}

/// The Training place's two views: the plan, and the progress against it.
enum TrainingView {
  plan('Plan'),
  progress('Progress');

  const TrainingView(this.label);
  final String label;
}

/// The view the Training place shows, kept as the place is and reset with
/// the person.
class TrainingViewNotifier extends Notifier<TrainingView> {
  @override
  TrainingView build() {
    ref.listen<String?>(userProvider.select((u) => u.value?.uid), (
      String? was,
      String? now,
    ) {
      if (was != null && was != now) state = TrainingView.plan;
    });
    return TrainingView.plan;
  }

  void show(TrainingView view) => state = view;
}

final NotifierProvider<TrainingViewNotifier, TrainingView>
trainingViewProvider = NotifierProvider<TrainingViewNotifier, TrainingView>(
  TrainingViewNotifier.new,
);

/// Plan and Progress, under the Training place's name.
class TrainingTabs extends ConsumerWidget {
  const TrainingTabs({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      TrainChoiceChips<TrainingView>(
        even: true,
        options: <(TrainingView, String)>[
          for (final TrainingView v in TrainingView.values) (v, v.label),
        ],
        selected: <TrainingView>{ref.watch(trainingViewProvider)},
        onTap: ref.read(trainingViewProvider.notifier).show,
      );
}
