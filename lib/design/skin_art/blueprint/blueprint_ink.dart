import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:tracker/design/tokens.dart';

// Blueprint's palettes. Dark is a cyanotype: Prussian-blue paper and white
// line work. Light is drafting paper: off-white, a blue-grey grid, graphite and
// blue pencil. Both pass docs/design-system/day-dial/project/contrast-pairs.json
// (checked with tools/contrast-check.py); the habit colours keep their hue, and
// dark's are lifted only where blue paper needed it (data3 to data5) with a
// light rim so a filled mark holds 3:1 on the paper.

const DialPalette blueprintLight = DialPalette(
  brightness: Brightness.light,
  bg: Color(0xFFF3F1EA),
  surface: Color(0xFFFFFEFB),
  surface2: Color(0xFFE9E7DE),
  text: Color(0xFF22262B),
  muted: Color(0xFF565C64),
  line: Color(0x1F2B4A6E),
  outline: Color(0xBF2B4A6E),
  accent: Color(0xFF1E4E8C),
  onAccent: Color(0xFFFFFEFB),
  danger: Color(0xFFB42A37),
  dangerContainer: Color(0xFFF6E3E0),
  data: <Color>[
    Color(0xFFFFB347),
    Color(0xFFFF7A59),
    Color(0xFFE8505B),
    Color(0xFF9B5DE5),
    Color(0xFF4D96FF),
  ],
  dataInk: <Color>[
    Color(0xFF8F5600),
    Color(0xFFB03E1C),
    Color(0xFFB42A37),
    Color(0xFF6A31B5),
    Color(0xFF1D5FC2),
  ],
  dataRim: <Color>[
    Color(0xD98F5600),
    Color(0xD9B03E1C),
    Color(0xD9B42A37),
    Color(0xD96A31B5),
    Color(0xD91D5FC2),
  ],
  dataGlow: <Color>[
    Color(0x00FFB347),
    Color(0x00FF7A59),
    Color(0x00E8505B),
    Color(0x009B5DE5),
    Color(0x004D96FF),
  ],
  spoke: Color(0x9922262B),
  clear: Color(0xFFE2ECF3),
  clearInk: Color(0xFF1D5871),
  scrim: Color(0x3322262B),
  wedgeInk: Color(0xFF120F0C),
);

const DialPalette blueprintDark = DialPalette(
  brightness: Brightness.dark,
  bg: Color(0xFF0E2A52),
  surface: Color(0xFF10305C),
  surface2: Color(0xFF173A69),
  text: Color(0xFFF2F6FB),
  muted: Color(0xFFAFC3DE),
  line: Color(0x2EF2F6FB),
  outline: Color(0x8CF2F6FB),
  accent: Color(0xFFF2F6FB),
  onAccent: Color(0xFF0E2A52),
  danger: Color(0xFFFFA19C),
  dangerContainer: Color(0xFF3E2347),
  data: <Color>[
    Color(0xFFFFB347),
    Color(0xFFFF7A59),
    Color(0xFFF77B83),
    Color(0xFFB58AF0),
    Color(0xFF6AA8FF),
  ],
  dataInk: <Color>[
    Color(0xFFFFC778),
    Color(0xFFFFA28A),
    Color(0xFFFFA3A9),
    Color(0xFFD2B8F6),
    Color(0xFFA3C8FF),
  ],
  dataRim: <Color>[
    Color(0xCCFFE2B8),
    Color(0xCCFFC9BA),
    Color(0xCCFFC6CA),
    Color(0xCCE6D8FA),
    Color(0xCCCFE2FF),
  ],
  dataGlow: <Color>[
    Color(0x59FFB347),
    Color(0x59FF7A59),
    Color(0x59F77B83),
    Color(0x59B58AF0),
    Color(0x596AA8FF),
  ],
  spoke: Color(0x80F2F6FB),
  clear: Color(0xFF123A63),
  clearInk: Color(0xFFA8DAF2),
  scrim: Color(0xA6050F1F),
  wedgeInk: Color(0xFF120F0C),
);

/// The drafting colours the art draws with, beside the [DialPalette].
@immutable
class BlueprintInk {
  const BlueprintInk._({
    required this.palette,
    required this.paper,
    required this.paperMottle,
    required this.gridMinor,
    required this.gridMajor,
    required this.line,
    required this.lineSoft,
    required this.construction,
    required this.hatch,
    required this.fill,
    required this.onFill,
    required this.hidden,
    required this.stamp,
    required this.nib,
  });

  final DialPalette palette;
  // The paper, and the lighter patches a cyanotype wash leaves on it.
  final Color paper;
  final Color paperMottle;
  final Color gridMinor;
  final Color gridMajor;
  // Visible outlines and lettering.
  final Color line;
  // Dimension lines, captions, thin work.
  final Color lineSoft;
  // Dashed guides a press throws across the sheet.
  final Color construction;
  final Color hatch;
  // A filled control's face, and what sits on it.
  final Color fill;
  final Color onFill;
  // Hidden lines: a disabled control is drawn in them.
  final Color hidden;
  final Color stamp;
  // The plotter's pen tip.
  final Color nib;

  Brightness get brightness => palette.brightness;
  Color get surface => palette.surface;
  Color get surface2 => palette.surface2;

  static const BlueprintInk light = BlueprintInk._(
    palette: blueprintLight,
    paper: Color(0xFFF3F1EA),
    paperMottle: Color(0xFFFBFAF5),
    gridMinor: Color(0x1A2B6CB0),
    gridMajor: Color(0x382B6CB0),
    line: Color(0xFF22262B),
    lineSoft: Color(0xFF4F5761),
    construction: Color(0xC02F6FD0),
    hatch: Color(0x9922262B),
    fill: Color(0xFF1E4E8C),
    onFill: Color(0xFFFFFEFB),
    hidden: Color(0xFF6B727B),
    stamp: Color(0xFFC21F30),
    nib: Color(0xFF1E4E8C),
  );

  static const BlueprintInk dark = BlueprintInk._(
    palette: blueprintDark,
    paper: Color(0xFF0E2A52),
    paperMottle: Color(0xFF1B467E),
    gridMinor: Color(0x14F2F6FB),
    gridMajor: Color(0x2BF2F6FB),
    line: Color(0xFFF2F6FB),
    lineSoft: Color(0xFFB9CCE6),
    construction: Color(0xCC9ED8FF),
    hatch: Color(0x99F2F6FB),
    fill: Color(0xFFF2F6FB),
    onFill: Color(0xFF0E2A52),
    hidden: Color(0xFF8FA6C6),
    stamp: Color(0xFFFF7468),
    nib: Color(0xFFFFFFFF),
  );

  static BlueprintInk of(Brightness b) => b == Brightness.dark ? dark : light;
}
