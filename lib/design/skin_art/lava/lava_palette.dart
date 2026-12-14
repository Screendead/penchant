import 'dart:ui';

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:tracker/design/tokens.dart';

// Lava is dark only: obsidian ground, basalt surfaces, and the gold-white of
// the hottest magma as the one accent, so the habit hues (amber, coral, red,
// violet, blue) stay the only saturated oranges and reds that mean anything.
// The reds of the magma live in decoration (cracks, glow, embers), never in a
// role a habit could be confused with.
abstract final class LavaPalette {
  static const DialPalette dark = DialPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF0A0706),
    surface: Color(0xFF171211),
    surface2: Color(0xFF221A17),
    text: Color(0xFFF7ECE2),
    muted: Color(0xFFB9A79B),
    line: Color(0x1FF7ECE2),
    outline: Color(0x73F7ECE2),
    accent: Color(0xFFFFDB94),
    onAccent: Color(0xFF1A0B05),
    danger: Color(0xFFFF95A0),
    dangerContainer: Color(0xFF3D1A1C),
    data: <Color>[
      Color(0xFFFFB347),
      Color(0xFFFF7A59),
      Color(0xFFE95963),
      Color(0xFFA973E9),
      Color(0xFF4D96FF),
    ],
    dataInk: <Color>[
      Color(0xFFFFB347),
      Color(0xFFFF7A59),
      Color(0xFFF0737C),
      Color(0xFFB48AF0),
      Color(0xFF5C9FFF),
    ],
    dataRim: <Color>[
      Color(0x00FFB347),
      Color(0x00FF7A59),
      Color(0x00E95963),
      Color(0x00A973E9),
      Color(0x004D96FF),
    ],
    dataGlow: <Color>[
      Color(0x59FFB347),
      Color(0x59FF7A59),
      Color(0x59E95963),
      Color(0x59A973E9),
      Color(0x594D96FF),
    ],
    spoke: Color(0x80F7ECE2),
    clear: Color(0xFF0F2220),
    clearInk: Color(0xFFA3DDCB),
    scrim: Color(0xB3050302),
    wedgeInk: Color(0xFF120F0C),
  );

  // Asked for light, Lava still answers dark.
  static const DialPalette light = dark;

  /// Every press lands like a slab of rock.
  static const Future<void> Function() pressHaptic = HapticFeedback.heavyImpact;
}

/// Basalt and magma, beyond the palette's roles.
abstract final class LavaInk {
  static const Color obsidian = Color(0xFF0A0706);
  static const Color basaltDeep = Color(0xFF0E0A09);
  static const Color basalt = Color(0xFF1B1513);
  static const Color basaltLight = Color(0xFF3A2E2A);
  static const Color ash = Color(0xFF4A403C);
  static const Color soot = Color(0xFF050302);
  static const Color goldWhite = Color(0xFFFFF3D6);
}

/// The black-body ramp of cooling rock: 0 is cold basalt, 1 is white-hot.
/// Colours are baked once into a table of heat by opacity, so a paint path can
/// pick one per frame without allocating.
abstract final class LavaHeat {
  static const int _steps = 96;
  static const int _alphas = 17;

  static const List<(double, int)> _stops = <(double, int)>[
    (0.00, 0xFF0D0605),
    (0.15, 0xFF2A0B06),
    (0.30, 0xFF5E1205),
    (0.45, 0xFFA3240A),
    (0.60, 0xFFE2500F),
    (0.72, 0xFFFF7A1A),
    (0.84, 0xFFFFB23D),
    (0.93, 0xFFFFE08A),
    (1.00, 0xFFFFF8E6),
  ];

  static final List<Color> _table = _build();

  static List<Color> _build() {
    final List<Color> out = List<Color>.filled(
      _steps * _alphas,
      const Color(0x00000000),
    );
    for (int i = 0; i < _steps; i++) {
      final Color c = _ramp(i / (_steps - 1));
      for (int a = 0; a < _alphas; a++) {
        out[i * _alphas + a] = c.withValues(alpha: a / (_alphas - 1));
      }
    }
    return out;
  }

  static Color _ramp(double t) {
    for (int i = 1; i < _stops.length; i++) {
      final (double t1, int c1) = _stops[i];
      if (t <= t1) {
        final (double t0, int c0) = _stops[i - 1];
        return Color.lerp(Color(c0), Color(c1), (t - t0) / (t1 - t0))!;
      }
    }
    return Color(_stops.last.$2);
  }

  /// The ramp at [t] (0..1), at opacity [alpha] (0..1), from the table.
  static Color color(double t, [double alpha = 1]) {
    final int i = ((t < 0 ? 0 : (t > 1 ? 1 : t)) * (_steps - 1)).round();
    final int a = ((alpha < 0 ? 0 : (alpha > 1 ? 1 : alpha)) * (_alphas - 1))
        .round();
    return _table[i * _alphas + a];
  }

  /// The ramp as an exact colour, for one-off work such as baking a texture.
  static Color exact(double t) => _ramp(t < 0 ? 0 : (t > 1 ? 1 : t));

  /// A colour matrix that turns a picture's luminance into the ramp, roughly:
  /// dark becomes deep red, mid tones orange, light gold-white. Used to show a
  /// screen still glowing as it cools. Offsets are on the 0..255 scale.
  static const List<double> glowMatrix = <double>[
    0.62, 1.30, 0.22, 0, 76, //
    0.26, 0.92, 0.12, 0, -5, //
    0.06, 0.40, 0.06, 0, -25, //
    0, 0, 0, 1, 0,
  ];
}
