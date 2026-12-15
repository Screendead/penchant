import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

// Faces the repository may not carry: a licensed face dropped into
// assets/private_fonts/ on a machine that holds it (tools/private-fonts.sh),
// git-ignored, so the public repository and CI never see it. A build made
// where the folder holds only its README has none, and every theme that
// would use one keeps its bundled face.
abstract final class PrivateFonts {
  static const String folder = 'assets/private_fonts/';

  /// Terminal's face where present: every cut found in [folder], under one
  /// family, each cut's weight and slant read from the file itself.
  static const String terminalFamily = 'Comic Code Ligatures';

  static bool _terminal = false;

  /// Whether [terminalFamily] was found and loaded.
  static bool get terminal => _terminal;

  /// Loads every .otf and .ttf in [folder]; true if any was. Never throws: a
  /// missing or unreadable face leaves the bundled one in use.
  static Future<bool> load([AssetBundle? bundle]) async {
    final AssetBundle from = bundle ?? rootBundle;
    try {
      final AssetManifest manifest = await AssetManifest.loadFromAssetBundle(
        from,
      );
      final List<String> cuts = <String>[
        for (final String asset in manifest.listAssets())
          if (asset.startsWith(folder) &&
              (asset.endsWith('.otf') || asset.endsWith('.ttf')))
            asset,
      ];
      if (cuts.isEmpty) return false;
      final FontLoader loader = FontLoader(terminalFamily);
      for (final String cut in cuts) {
        loader.addFont(from.load(cut));
      }
      await loader.load();
      _terminal = true;
    } on Object catch (error) {
      debugPrint('Private fonts not loaded: ${error.runtimeType}');
    }
    return _terminal;
  }
}
