import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// Train's settings, behind the gear: kit and loads, schedule, the coach,
/// units and the Watch.
class TrainSettingsPage extends ConsumerWidget {
  const TrainSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      const TrainRoute(title: 'Settings', children: <Widget>[]);
}
