import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/midwinter/midwinter_skin.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';

// Midwinter: pine, cranberry and gold under snow. Its skin is in
// lib/design/skins/midwinter/.
final PenchantTheme midwinterTheme = PenchantTheme(
  id: 'midwinter',
  name: 'Midwinter',
  blurb: 'Pine, cranberry and gold, under snow.',
  light: midwinterLight,
  dark: midwinterDark,
  skin: const MidwinterSkin(),
);

const DialPalette midwinterLight = DialPalette(
  brightness: Brightness.light,
  bg: Color(0xFFF1F5F3),
  surface: Color(0xFFFFFFFF),
  surface2: Color(0xFFE7EEEA),
  text: Color(0xFF0F2A21),
  muted: Color(0xFF4C5F56),
  line: Color(0x1A0F2A21),
  outline: Color(0x8C0F2A21),
  accent: Color(0xFF16402F),
  onAccent: Color(0xFFF1F5F3),
  danger: Color(0xFFB42A37),
  dangerContainer: Color(0xFFF8E4E2),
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
    Color(0x00E95963),
    Color(0x00A973E9),
    Color(0x004D96FF),
  ],
  spoke: Color(0x800F2A21),
  clear: Color(0xFFE0EDF2),
  clearInk: Color(0xFF1D5871),
  scrim: Color(0x330F2A21),
  wedgeInk: Color(0xFF120F0C),
);

const DialPalette midwinterDark = DialPalette(
  brightness: Brightness.dark,
  bg: Color(0xFF0A1612),
  surface: Color(0xFF0D1B16),
  surface2: Color(0xFF182B25),
  text: Color(0xFFEEF3EF),
  muted: Color(0xFFA3B5AC),
  line: Color(0x1FEEF3EF),
  outline: Color(0x70EEF3EF),
  accent: Color(0xFFE9D49C),
  onAccent: Color(0xFF0A1612),
  danger: Color(0xFFFF8A8F),
  dangerContainer: Color(0xFF3A1D22),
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
    Color(0xFF4D96FF),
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
  spoke: Color(0x80EEF3EF),
  clear: Color(0xFF11272D),
  clearInk: Color(0xFFA8D8E5),
  scrim: Color(0xA6050C0A),
  wedgeInk: Color(0xFF120F0C),
);
