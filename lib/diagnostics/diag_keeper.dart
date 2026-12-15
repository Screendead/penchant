import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/providers/device_files_provider.dart';
import 'package:tracker/providers/package_info_provider.dart';

/// The event log in the signed-in user's sealed device files, under
/// Application Support, so iOS emptying Caches cannot cut its two weeks
/// short. Sign-out and deletion remove it with the other sealed files.
class SealedDiagStore implements DiagStore {
  SealedDiagStore(this._files);

  final SealedFiles _files;

  static const String name = 'diag-events';

  @override
  Future<List<int>?> read() => _files.read(name);

  @override
  Future<void> write(List<int> bytes) => _files.write(name, bytes);
}

final diagLogProvider = Provider<DiagLog>((ref) => diag);

/// Listened in main.dart, never by the headless flush: attaches the log to
/// the signed-in user's file once a key is loaded, and writes it as the app
/// leaves the foreground.
final diagKeeperProvider = Provider<void>((ref) {
  final DiagLog log = ref.watch(diagLogProvider);
  ref.onDispose(log.detach);
  ref.listen<AsyncValue<PackageInfo>>(packageInfoProvider, (
    _,
    AsyncValue<PackageInfo> info,
  ) {
    if (info.value case final PackageInfo p) {
      log.build = '${p.version}+${p.buildNumber}';
    }
  }, fireImmediately: true);
  final SealedFiles? files = ref.watch(keptSealedFilesProvider);
  if (files == null) {
    log.detach();
    return;
  }
  unawaited(log.attach(files.uid, SealedDiagStore(files)));
  final AppLifecycleListener lifecycle = AppLifecycleListener(
    onInactive: () => unawaited(log.flush()),
    onHide: () => unawaited(log.flush()),
  );
  ref.onDispose(lifecycle.dispose);
});
