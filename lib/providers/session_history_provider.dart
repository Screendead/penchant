import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/rewards_source.dart';

/// One logged session by its document id, however old: Train's recent
/// window ([sessionLogsProvider]) ends after 120 days and a session's detail
/// opens from any week of the history. Null, once loaded, when no log has
/// the id (deleted here or on another device).
final sessionLogByIdProvider = Provider.autoDispose
    .family<AsyncValue<SessionLog?>, String>(
      (ref, String id) => ref
          .watch(everySessionLogProvider)
          .whenData(
            (List<SessionLog> logs) =>
                logs.where((SessionLog l) => l.id == id).firstOrNull,
          ),
    );
