import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';

// Train's line icons, drawn as the app's DialGlyphs are: 24-unit paths, a
// 2-unit round stroke, the ambient icon colour.
enum TrainGlyph {
  today(<String>['M12 4a8 8 0 110 16 8 8 0 010-16z', 'M12 8.5v3.5l2.5 2']),
  plan(<String>[
    'M6 5h12a2 2 0 012 2v11a2 2 0 01-2 2H6a2 2 0 01-2-2V7a2 2 0 012-2z',
    'M4 10h16M8.5 3v4M15.5 3v4',
  ]),
  progress(<String>['M4 19h16', 'M5 15l4-4 3 3 7-7', 'M15 7h4v4']),
  coach(<String>[
    'M6.5 5h11A2.5 2.5 0 0120 7.5v6a2.5 2.5 0 01-2.5 2.5H12l-4.5 3.5V16h-1A2.5 '
        '2.5 0 014 13.5v-6A2.5 2.5 0 016.5 5z',
  ]),
  play(<String>['M8.5 5.5v13l10-6.5z']),
  heart(<String>[
    'M12 19.5C5.5 15 4 11.5 4 9a4 4 0 018-1 4 4 0 018 1c0 2.5-1.5 6-8 10.5z',
  ]),
  watch(<String>[
    'M9 6.5h6a2.5 2.5 0 012.5 2.5v6a2.5 2.5 0 01-2.5 2.5H9A2.5 2.5 0 016.5 '
        '15V9A2.5 2.5 0 019 6.5z',
    'M9.5 6.5l.6-3.5h3.8l.6 3.5M9.5 17.5l.6 3.5h3.8l.6-3.5',
  ]),
  dumbbell(<String>['M7 7v10M17 7v10M3.5 9.5v5M20.5 9.5v5M7 12h10']),
  medal(<String>[
    'M12 9.5a5 5 0 110 10 5 5 0 010-10z',
    'M9 10.5L6.5 3.5h3.5l2 4 2-4h3.5L15 10.5',
  ]),
  moon(<String>['M19.5 14.5A8 8 0 019.5 4.5a8 8 0 1010 10z']),
  bolt(<String>['M13 3L5.5 13.5H12L11 21l7.5-10.5H12z']),
  flag(<String>['M6 21V4', 'M6 4.5h11.5l-2.5 4 2.5 4H6']),
  swap(<String>[
    'M4 8h14M14.5 4.5L18 8l-3.5 3.5',
    'M20 16H6M9.5 12.5L6 16l3.5 3.5',
  ]),
  stop(<String>[
    'M7.5 6h9A1.5 1.5 0 0118 7.5v9a1.5 1.5 0 01-1.5 1.5h-9A1.5 1.5 0 '
        '016 16.5v-9A1.5 1.5 0 017.5 6z',
  ]),
  skip(<String>['M6 6l8 6-8 6z', 'M18 6v12']),
  up(<String>['M6 15l6-6 6 6']),
  camera(<String>[
    'M8.5 7.5L10 5h4l1.5 2.5H18A2.5 2.5 0 0120.5 10v6.5A2.5 2.5 0 0118 19H6a2.5 '
        '2.5 0 01-2.5-2.5V10A2.5 2.5 0 016 7.5z',
    'M12 10a3 3 0 110 6 3 3 0 010-6z',
  ]),
  photo(<String>[
    'M6.5 5h11A2.5 2.5 0 0120 7.5v9a2.5 2.5 0 01-2.5 2.5h-11A2.5 2.5 0 014 '
        '16.5v-9A2.5 2.5 0 016.5 5z',
    'M9 8.6a1.4 1.4 0 110 2.8 1.4 1.4 0 010-2.8z',
    'M4.5 17l4.5-4 3 2.5 3.5-3.5 4.5 4',
  ]),
  food(<String>[
    'M4 12h16a8 8 0 01-5 7.4H9A8 8 0 014 12z',
    'M9.5 8.5c-1-1.6 1-2.4 0-4M14.5 8.5c-1-1.6 1-2.4 0-4',
  ]),
  scale(<String>[
    'M7 4h10a3 3 0 013 3v10a3 3 0 01-3 3H7a3 3 0 01-3-3V7a3 3 0 013-3z',
    'M8.5 10.5a3.5 3.5 0 017 0',
    'M12 10.5l1.6-2',
  ]),
  fridge(<String>[
    'M7.5 3h9A1.5 1.5 0 0118 4.5v15a1.5 1.5 0 01-1.5 1.5h-9A1.5 1.5 0 016 '
        '19.5v-15A1.5 1.5 0 017.5 3z',
    'M6 10h12',
    'M9 6v2M9 13v3',
  ]),
  basket(<String>[
    'M4 9.5h16l-1.7 8.7a2 2 0 01-2 1.8H7.7a2 2 0 01-2-1.8z',
    'M8.5 9.5L12 4l3.5 5.5',
    'M10 13.5v3M14 13.5v3',
  ]),
  book(<String>[
    'M12 6.5C10 5 7 4.6 4 5v13c3-.4 6 0 8 1.5 2-1.5 5-1.9 8-1.5V5c-3-.4-6 0-8 '
        '1.5z',
    'M12 6.5v13',
  ]),
  // The mood wheel: a ring cut into wedges about a hub.
  mood(<String>[
    'M12 3.5a8.5 8.5 0 110 17 8.5 8.5 0 010-17z',
    'M12 9a3 3 0 110 6 3 3 0 010-6z',
    'M12 3.5V9M18.6 6.7l-4.3 3.4M20.3 14l-5.4-1.2M15.7 19.6L13.3 14.7'
        'M8.3 19.6l2.4-4.9M3.7 14l5.4-1.2M5.4 6.7l4.3 3.4',
  ]);

  const TrainGlyph(this.paths);

  final List<String> paths;
}

class TrainIcon extends StatelessWidget {
  const TrainIcon(this.glyph, {super.key, this.size, this.color});

  final TrainGlyph glyph;
  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final IconThemeData theme = IconTheme.of(context);
    final double side = size ?? theme.size ?? 24;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: side,
        child: CustomPaint(
          painter: _GlyphPainter(
            glyph,
            color ?? theme.color ?? Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.glyph, this.color);

  final TrainGlyph glyph;
  final Color color;

  static final Map<TrainGlyph, Path> _cache = <TrainGlyph, Path>{};

  @override
  void paint(Canvas canvas, Size size) {
    final Path path = _cache[glyph] ??= glyph.paths.fold<Path>(
      Path(),
      (Path all, String d) => all..addPath(parseSvgPath(d), Offset.zero),
    );
    canvas
      ..save()
      ..scale(size.width / 24, size.height / 24)
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = color,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.glyph != glyph || old.color != color;
}
