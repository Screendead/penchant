import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// After a session: what was done, the person's feedback, and the coach's
/// debrief.
class DebriefPage extends ConsumerWidget {
  const DebriefPage({super.key, required this.logId, this.celebrate = false});

  /// The session log's document id.
  final String logId;

  /// True when arriving straight from the session, which is celebrated once.
  final bool celebrate;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      const TrainRoute(title: '', children: <Widget>[]);
}
