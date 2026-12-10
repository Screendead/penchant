import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// The place Train's home shows, remembered while the app runs and reset
/// when one person's session gives way to another's.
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
