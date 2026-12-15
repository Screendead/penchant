import 'dart:io';

import 'package:flutter/services.dart';
import 'package:tracker/design/private_fonts.dart';
import 'package:tracker/design/tokens.dart';

// The bundled Red Hat faces and Material's icon font, which flutter_test
// replaces with a box font unless loaded, and any private face this
// checkout holds (none in CI), as the app loads it at startup.
Future<void> loadRenderFonts() async {
  await PrivateFonts.load();
  for (final (String family, String file) in <(String, String)>[
    (DialFonts.display, 'RedHatDisplay'),
    (DialFonts.text, 'RedHatText'),
    (DialFonts.mono, 'RedHatMono'),
  ]) {
    await (FontLoader(
      family,
    )..addFont(rootBundle.load('assets/fonts/$file-Variable.ttf'))).load();
  }
  final String? flutterRoot = Platform.environment['FLUTTER_ROOT'];
  final File icons = File(
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final Uint8List bytes = icons.readAsBytesSync();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)))).load();
  }
}
