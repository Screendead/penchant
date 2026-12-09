import 'package:flutter/foundation.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// What a place needs from Train's home to draw the shared scaffold: each
/// place builds its own [TrainScaffold] with these, so the bar and the gear
/// behave the same in all four.
@immutable
class TrainShell {
  const TrainShell({
    required this.onPlace,
    required this.onSettings,
    this.waiting = const <TrainPlace, int>{},
    this.onBack,
  });

  final ValueChanged<TrainPlace> onPlace;
  final VoidCallback onSettings;

  /// How many things wait on the person in each place (the bar's badges).
  final Map<TrainPlace, int> waiting;

  /// Leaves Train for the rest of Penchant; no back button when null.
  final VoidCallback? onBack;
}
