// Replays a debug bundle on this Mac:
//   flutter test tools/debug-bundle/replay_test.dart \
//     --dart-define=BUNDLE="$HOME/development/tracker-tools/debug-bundles/<file>.json"
// Skips when BUNDLE is unset, so a plain `flutter test` passes it by.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'bundle_loader.dart';
import 'replay.dart';

const String _bundle = String.fromEnvironment('BUNDLE');

void main() {
  test(
    'replays the bundle',
    () async {
      final LoadedBundle b = LoadedBundle.decode(
        await File(_bundle).readAsString(),
      );
      // ignore: avoid_print
      print(await describeReplay(b));
    },
    skip: _bundle.isEmpty ? 'set --dart-define=BUNDLE=<path>' : false,
    timeout: const Timeout(Duration(minutes: 10)),
  );
}
