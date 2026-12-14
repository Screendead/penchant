import 'dart:ui' show PathMetric;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';

// How the empty-state drawings are coloured: quiet ink alone, or ink over one
// soft wash of the place's hue.
enum InkArtStyle { quiet, wash }

const InkArtStyle inkArtStyle = InkArtStyle.quiet;

// One line of a drawing, in ink or in the muted ink of a detail.
class InkStroke {
  const InkStroke(this.d, {this.muted = false});

  final String d;
  final bool muted;
}

// The empty places' drawings: SVG paths on a 96-unit grid in the glyphs'
// language (round caps and joins, corners of 8 to 12 units), drawn in order.
// [wash] is the closed shape the wash style fills under the lines.
enum InkArt {
  // Food: a day with nothing logged.
  plate(<InkStroke>[
    InkStroke('M48 20a30 30 0 110 60 30 30 0 010-60z'),
    InkStroke('M48 32a18 18 0 110 36 18 18 0 010-36z', muted: true),
    InkStroke('M7 20v11a5 5 0 0010 0V20'),
    InkStroke('M12 20v60'),
    InkStroke('M88 80V20c-5 4-8 12-8 21 0 4 3 6 8 6'),
  ], wash: 'M48 20a30 30 0 110 60 30 30 0 010-60z'),
  // Meals: a week with no plan, seven empty bowls.
  week(
    <InkStroke>[
      InkStroke(
        'M22 18h52a10 10 0 0110 10v44a10 10 0 01-10 10H22a10 10 0 '
        '01-10-10V28a10 10 0 0110-10z',
      ),
      InkStroke('M12 34h72'),
      InkStroke('M32 11v13M64 11v13'),
      InkStroke('M18 47h12a6 6 0 01-12 0z', muted: true),
      InkStroke('M34 47h12a6 6 0 01-12 0z', muted: true),
      InkStroke('M50 47h12a6 6 0 01-12 0z', muted: true),
      InkStroke('M66 47h12a6 6 0 01-12 0z', muted: true),
      InkStroke('M26 63h12a6 6 0 01-12 0z', muted: true),
      InkStroke('M42 63h12a6 6 0 01-12 0z', muted: true),
      InkStroke('M58 63h12a6 6 0 01-12 0z', muted: true),
    ],
    wash:
        'M22 18h52a10 10 0 0110 10v44a10 10 0 01-10 10H22a10 10 0 '
        '01-10-10V28a10 10 0 0110-10z',
  ),
  // Kitchen: a cupboard's shelves, a few jars and nothing noted yet.
  shelf(
    <InkStroke>[
      InkStroke('M8 46h80'),
      InkStroke('M8 80h80'),
      InkStroke(
        'M20 27h14a3 3 0 013 3v13a3 3 0 01-3 3H20a3 3 0 01-3-3V30a3 '
        '3 0 013-3z',
      ),
      InkStroke('M21 20h12a2 2 0 012 2v5H19v-5a2 2 0 012-2z', muted: true),
      InkStroke(
        'M45 34h10a3 3 0 013 3v6a3 3 0 01-3 3H45a3 3 0 01-3-3v-6a3 '
        '3 0 013-3z',
      ),
      InkStroke('M43 29h14', muted: true),
      InkStroke(
        'M68 46h8a2 2 0 002-2V33c0-4-4-5-4-9v-6h-4v6c0 4-4 5-4 9v11a2 '
        '2 0 002 2z',
      ),
      InkStroke('M18 68h24a12 12 0 01-24 0z'),
      InkStroke('M58 57h10a2 2 0 012 2v21H56V59a2 2 0 012-2z'),
      InkStroke('M59 64h8M59 73h8', muted: true),
    ],
    wash:
        'M18 68h24a12 12 0 01-24 0zM20 27h14a3 3 0 013 3v13a3 3 0 01-3 3H20a3 3 '
        '0 01-3-3V30a3 3 0 013-3z',
  ),
  // Spend: a till receipt with nothing on it yet but the lines.
  receipt(
    <InkStroke>[
      InkStroke(
        'M34 10h32a4 4 0 014 4v70l-5-4-5 4-5-4-5 4-5-4-5 4-5-4-5 4V14a4 '
        '4 0 014-4z',
      ),
      InkStroke('M36 24h14', muted: true),
      InkStroke('M36 34h24M36 42h18M36 50h21', muted: true),
      InkStroke('M36 62h24'),
      InkStroke('M36 70h10M54 70h6'),
    ],
    wash:
        'M34 10h32a4 4 0 014 4v70l-5-4-5 4-5-4-5 4-5-4-5 4-5-4-5 4V14a4 4 0 '
        '014-4z',
  ),
  // The coach: a speech bubble holding the dial's ticks, a voice waiting.
  talk(
    <InkStroke>[
      InkStroke(
        'M24 14h48a12 12 0 0112 12v28a12 12 0 01-12 12H42L28 79V66h-4a12 '
        '12 0 01-12-12V26a12 12 0 0112-12z',
      ),
      InkStroke(
        'M28 38v4M34 36v8M40 32v16M46 35v10M52 29v22M58 34v12M64 37v6M70 '
        '38v4',
        muted: true,
      ),
    ],
    wash:
        'M24 14h48a12 12 0 0112 12v28a12 12 0 01-12 12H42L28 79V66h-4a12 12 '
        '0 01-12-12V26a12 12 0 0112-12z',
  );

  const InkArt(this.strokes, {required this.wash});

  final List<InkStroke> strokes;
  final String wash;
}

// One drawing, its lines drawn on in order over DialMotion.daySweep the first
// time this run that it is on screen; complete from the start after that and
// under reduce motion. Decorative: the words beside it carry the meaning.
class InkArtView extends StatefulWidget {
  const InkArtView(
    this.art, {
    super.key,
    this.size = 112,
    this.wash,
    this.style = inkArtStyle,
  });

  final InkArt art;
  final double size;
  // The place's wash, for [InkArtStyle.wash].
  final Color? wash;
  final InkArtStyle style;

  // Drawings already drawn on this run, so a page reopened or a day revisited
  // shows them still.
  static final Set<InkArt> _drawn = <InkArt>{};

  @visibleForTesting
  static void forgetDrawn() => _drawn.clear();

  @override
  State<InkArtView> createState() => _InkArtViewState();
}

class _InkArtViewState extends State<InkArtView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _draw = AnimationController(
    vsync: this,
    duration: DialMotion.daySweep,
    value: InkArtView._drawn.contains(widget.art) ? 1 : 0,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_draw.value == 1 || _draw.isAnimating) {
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _draw.value = 1;
      InkArtView._drawn.add(widget.art);
    } else if (TickerMode.valuesOf(context).enabled) {
      // A place mounted hidden waits until it is shown.
      InkArtView._drawn.add(widget.art);
      _draw.forward();
    }
  }

  @override
  void dispose() {
    _draw.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color ink = Theme.of(context).colorScheme.onSurface;
    final Color muted = DialColors.of(context).muted;
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox.square(
          dimension: widget.size,
          child: CustomPaint(
            painter: _InkArtPainter(
              art: widget.art,
              ink: ink,
              muted: muted,
              wash: widget.style == InkArtStyle.wash ? widget.wash : null,
              progress: _draw,
            ),
          ),
        ),
      ),
    );
  }
}

// A drawing's paths, parsed once, with where along the whole line each
// stroke starts.
class _Parsed {
  _Parsed(InkArt art) : wash = parseSvgPath(art.wash) {
    for (final InkStroke s in art.strokes) {
      final Path path = parseSvgPath(s.d);
      final List<PathMetric> metrics = path.computeMetrics().toList();
      lines.add((path, metrics, s.muted));
      starts.add(total);
      for (final PathMetric m in metrics) {
        total += m.length;
      }
    }
  }

  final List<(Path, List<PathMetric>, bool)> lines =
      <(Path, List<PathMetric>, bool)>[];
  final Path wash;
  final List<double> starts = <double>[];
  double total = 0;

  static final Map<InkArt, _Parsed> _cache = <InkArt, _Parsed>{};

  static _Parsed of(InkArt art) => _cache[art] ??= _Parsed(art);
}

class _InkArtPainter extends CustomPainter {
  _InkArtPainter({
    required this.art,
    required this.ink,
    required this.muted,
    required this.wash,
    required this.progress,
  }) : super(repaint: progress);

  final InkArt art;
  final Color ink;
  final Color muted;
  final Color? wash;
  final Animation<double> progress;

  // The glyphs' 2-unit stroke on 24 units, kept near 2.5 pt at this size.
  static const double strokeUnits = 2.25;
  // A wash sits a little down and right of its lines, like a second pass of a
  // print, and comes in over the drawing's last part.
  static const Offset washOffset = Offset(3, 3);
  static const double washFrom = 0.45;

  @override
  void paint(Canvas canvas, Size size) {
    final _Parsed parsed = _Parsed.of(art);
    final double t = Curves.easeInOut.transform(progress.value);
    canvas
      ..save()
      ..scale(size.width / 96, size.height / 96);
    final Color? wash = this.wash;
    if (wash != null && t > washFrom) {
      final double w = ((t - washFrom) / (1 - washFrom)).clamp(0, 1);
      canvas.drawPath(
        parsed.wash.shift(washOffset),
        Paint()..color = wash.withValues(alpha: wash.a * w),
      );
    }
    final Paint line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeUnits
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final double drawn = t * parsed.total;
    for (int i = 0; i < parsed.lines.length; i++) {
      final (Path path, List<PathMetric> metrics, bool isMuted) =
          parsed.lines[i];
      line.color = isMuted ? muted : ink;
      final double left = drawn - parsed.starts[i];
      if (left <= 0) {
        break;
      }
      if (t >= 1) {
        canvas.drawPath(path, line);
        continue;
      }
      double budget = left;
      for (final PathMetric m in metrics) {
        if (budget <= 0) {
          break;
        }
        canvas.drawPath(m.extractPath(0, budget.clamp(0, m.length)), line);
        budget -= m.length;
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_InkArtPainter old) =>
      old.art != art ||
      old.ink != ink ||
      old.muted != muted ||
      old.wash != wash ||
      old.progress != progress;
}
