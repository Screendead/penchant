import 'package:flutter/foundation.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// What Plan, Progress and Coach need from the app's shell: the way to
/// another place, and to Train's settings.
@immutable
class TrainShell {
  const TrainShell({required this.onPlace, required this.onSettings});

  final ValueChanged<TrainPlace> onPlace;
  final VoidCallback onSettings;
}
