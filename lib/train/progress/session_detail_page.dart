import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// One logged session: its heart rate shaded by step, what was done (each
/// set correctable), what the person said and the coach's debrief.
class SessionDetailPage extends ConsumerWidget {
  const SessionDetailPage({super.key, required this.logId});

  /// The session log's document id.
  final String logId;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      const TrainRoute(title: '', children: <Widget>[]);
}
