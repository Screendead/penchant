import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// The place Train's home shows, remembered while the app runs and reset
/// when the person signed in changes.
class TrainPlaceNotifier extends Notifier<TrainPlace> {
  @override
  TrainPlace build() {
    ref.watch(userProvider.select((u) => u.value?.uid));
    return TrainPlace.today;
  }

  void go(TrainPlace place) => state = place;
}

final NotifierProvider<TrainPlaceNotifier, TrainPlace> trainPlaceProvider =
    NotifierProvider<TrainPlaceNotifier, TrainPlace>(TrainPlaceNotifier.new);

/// True while the Coach place is asked to open ready to type ("Ask for
/// changes", "Reply"). The Coach place takes it once it has focused its
/// field.
class CoachComposeRequest extends Notifier<bool> {
  @override
  bool build() => false;

  void request() => state = true;

  /// Whether a request was waiting; it is cleared.
  bool take() {
    final bool was = state;
    if (was) state = false;
    return was;
  }
}

final NotifierProvider<CoachComposeRequest, bool> coachComposeProvider =
    NotifierProvider<CoachComposeRequest, bool>(CoachComposeRequest.new);
