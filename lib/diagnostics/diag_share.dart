import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// Where a debug bundle waits for the share sheet: a folder of its own under
/// the temporary directory, since the share sheet's own copy of a file made
/// from bytes is never removed, and a Full bundle is the journal unsealed.
class DiagBundleFiles {
  DiagBundleFiles({Future<Directory> Function()? temp})
    : _temp = temp ?? getTemporaryDirectory;

  final Future<Directory> Function() _temp;

  static const String folder = 'penchant-debug';

  /// How long a bundle shared on the Mac stays: there the share sheet
  /// answers when a service is picked, before it has read the file.
  static const Duration macKeep = Duration(minutes: 10);

  Future<Directory> _folder() async =>
      Directory('${(await _temp()).path}/$folder');

  /// Writes [contents] as [name], after removing any bundle left from
  /// before; its path.
  Future<String> stage(String name, String contents) async {
    await sweep();
    final Directory dir = await _folder();
    await dir.create(recursive: true);
    final File file = File('${dir.path}/$name');
    await file.writeAsString(contents, flush: true);
    return file.path;
  }

  /// Removes every staged bundle. Never throws.
  Future<void> sweep() async {
    try {
      final Directory dir = await _folder();
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {
      // The next send or sign-out tries again.
    }
  }

  /// Once the share sheet has answered: at once on iOS, whose answer comes
  /// after the transfer, else after [macKeep].
  void shared() {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      unawaited(sweep());
    } else {
      Timer(macKeep, () => unawaited(sweep()));
    }
  }
}

final diagBundleFilesProvider = Provider<DiagBundleFiles>(
  (ref) => DiagBundleFiles(),
);
