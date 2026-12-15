import 'dart:ui' show PathMetric;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';

// One line of a drawing, in ink or in the muted ink of a detail.
class InkStroke {
  const InkStroke(this.d, {this.muted = false});

  final String d;
  final bool muted;
}

// The empty places' drawings: SVG paths on a 96-unit grid in the glyphs'
// language (round caps and joins, corners of 8 to 12 units), drawn in order.
// [wash] is the closed shape filled with the place's hue under the lines.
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
  ),
  // Shopping: a basket with nothing in it.
  basket(<InkStroke>[
    InkStroke('M28 40C28 26 37 16 48 16C59 16 68 26 68 40'),
    InkStroke('M10 40h76'),
    InkStroke('M14 40h68l-7 35a7 7 0 01-7 5H28a7 7 0 01-7-5z'),
    InkStroke('M36 50v20M48 50v20M60 50v20', muted: true),
  ], wash: 'M14 40h68l-7 35a7 7 0 01-7 5H28a7 7 0 01-7-5z'),
  // Saved foods: a recipe card kept with a ribbon, its lines still blank.
  card(
    <InkStroke>[
      InkStroke(
        'M18 22h60a8 8 0 018 8v42a8 8 0 01-8 8H18a8 8 0 01-8-8V30a8 8 0 '
        '018-8z',
      ),
      InkStroke('M62 22v22l7-5 7 5V22'),
      InkStroke('M20 38h30M20 48h24M20 58h34M20 68h20', muted: true),
    ],
    wash:
        'M18 22h60a8 8 0 018 8v42a8 8 0 01-8 8H18a8 8 0 01-8-8V30a8 8 0 '
        '018-8z',
  ),
  // Children: a small bowl and spoon beside a lidded cup.
  child(<InkStroke>[
    InkStroke('M10 60h36a18 18 0 01-36 0z'),
    InkStroke('M23.3 18.5a5 8 -20 105.5 15 5 8 -20 10-5.5-15z'),
    InkStroke('M28.8 33.5L38 58', muted: true),
    InkStroke('M58 42h24l-3 36a4 4 0 01-4 4H65a4 4 0 01-4-4z'),
    InkStroke('M57 42c0-7 5-11 13-11c8 0 13 4 13 11'),
    InkStroke('M70 31v-8'),
    InkStroke('M58 54h-3a4 4 0 00-4 4v6a4 4 0 004 4h4', muted: true),
    InkStroke('M82 54h3a4 4 0 014 4v6a4 4 0 01-4 4h-4', muted: true),
  ], wash: 'M10 60h36a18 18 0 01-36 0z'),
  // Progress: a path from the first step up to a flag.
  flag(<InkStroke>[
    InkStroke('M8 82h80'),
    InkStroke('M20 82C30 72 54 76 58 64C62 52 50 48 64 42', muted: true),
    InkStroke('M66 44V12'),
    InkStroke('M66 12h20l-6 7 6 7H66z'),
  ], wash: 'M66 12h20l-6 7 6 7H66z'),
  // Weight: a bathroom scale with nobody on it.
  scale(
    <InkStroke>[
      InkStroke(
        'M22 18h52a10 10 0 0110 10v46a10 10 0 01-10 10H22a10 10 0 '
        '01-10-10V28a10 10 0 0110-10z',
      ),
      InkStroke('M32 44a16 16 0 0132 0z'),
      InkStroke('M48 32v3M38 35l2 2.5M58 35l-2 2.5', muted: true),
      InkStroke('M48 44l5-7'),
      InkStroke(
        'M34 56a6 8 0 110 16 6 8 0 010-16zM62 56a6 8 0 110 16 6 8 0 010-16z',
        muted: true,
      ),
    ],
    wash:
        'M22 18h52a10 10 0 0110 10v46a10 10 0 01-10 10H22a10 10 0 '
        '01-10-10V28a10 10 0 0110-10z',
  ),
  // Body photos: a print with the outline of someone, still to be taken.
  photo(
    <InkStroke>[
      InkStroke(
        'M24 12h48a6 6 0 016 6v62a6 6 0 01-6 6H24a6 6 0 01-6-6V18a6 6 0 '
        '016-6z',
      ),
      InkStroke(
        'M28 22h40a2 2 0 012 2v42a2 2 0 01-2 2H28a2 2 0 01-2-2V24a2 2 0 '
        '012-2z',
        muted: true,
      ),
      InkStroke('M48 30a8 8 0 110 16 8 8 0 010-16z'),
      InkStroke('M33 68c0-9 7-15 15-15c8 0 15 6 15 15'),
    ],
    wash:
        'M28 22h40a2 2 0 012 2v42a2 2 0 01-2 2H28a2 2 0 01-2-2V24a2 2 0 '
        '012-2z',
  ),
  // Rewards: a medal on its ribbon, not yet won.
  medal(<InkStroke>[
    InkStroke('M34 12l12 30M62 12L50 42'),
    InkStroke('M30 12h36'),
    InkStroke('M48 40a21 21 0 110 42 21 21 0 010-42z'),
    InkStroke('M48 48a13 13 0 110 26 13 13 0 010-26z', muted: true),
  ], wash: 'M48 40a21 21 0 110 42 21 21 0 010-42z'),
  // A household: one house with a door and a window for each of two.
  house(<InkStroke>[
    InkStroke('M12 44L48 14l36 30'),
    InkStroke('M22 38v38a6 6 0 006 6h40a6 6 0 006-6V38'),
    InkStroke('M42 82V66a6 6 0 0112 0v16', muted: true),
    InkStroke('M28 50h8v8h-8zM60 50h8v8h-8z', muted: true),
  ], wash: 'M48 18L22 40v36a6 6 0 006 6h40a6 6 0 006-6V40z'),
  // Habits: the day's dial with its ticks and nothing on it yet.
  dial(<InkStroke>[
    InkStroke('M48 16a32 32 0 110 64 32 32 0 010-64z'),
    InkStroke(
      'M48 28L48 21M59 28.9L61.5 24.6M67.1 37L71.4 34.5M68 48L75 48M67.1 '
      '59L71.4 61.5M59 67.1L61.5 71.4M48 68L48 75M37 67.1L34.5 71.4M28.9 '
      '59L24.6 61.5M28 48L21 48M28.9 37L24.6 34.5M37 28.9L34.5 24.6',
      muted: true,
    ),
    InkStroke('M48 41v14M41 48h14'),
  ], wash: 'M48 16a32 32 0 110 64 32 32 0 010-64z'),
  // A habit's history: a clipboard of days with nothing on them.
  clipboard(
    <InkStroke>[
      InkStroke(
        'M24 18h48a8 8 0 018 8v52a8 8 0 01-8 8H24a8 8 0 01-8-8V26a8 8 0 '
        '018-8z',
      ),
      InkStroke('M38 11h20a4 4 0 014 4v8H34v-8a4 4 0 014-4z'),
      InkStroke(
        'M28 40h3M38 40h28M28 54h3M38 54h22M28 68h3M38 68h26',
        muted: true,
      ),
    ],
    wash:
        'M24 18h48a8 8 0 018 8v52a8 8 0 01-8 8H24a8 8 0 01-8-8V26a8 8 0 '
        '018-8z',
  ),
  // Notes: a notebook and a lens to look through it.
  notebook(
    <InkStroke>[
      InkStroke(
        'M24 10h40a6 6 0 016 6v60a6 6 0 01-6 6H24a6 6 0 01-6-6V16a6 6 0 '
        '016-6z',
      ),
      InkStroke('M30 10v72', muted: true),
      InkStroke('M38 28h22M38 38h22M38 48h14', muted: true),
      InkStroke('M70 54a13 13 0 110 26 13 13 0 010-26z'),
      InkStroke('M79.5 76.5L88 85'),
    ],
    wash:
        'M24 10h40a6 6 0 016 6v60a6 6 0 01-6 6H24a6 6 0 01-6-6V16a6 6 0 '
        '016-6z',
  ),
  // Tidy my tags: one tag on its string, waiting for a second.
  tag(<InkStroke>[
    InkStroke('M32 30h44a8 8 0 018 8v20a8 8 0 01-8 8H32L14 48z'),
    InkStroke('M28 44a4 4 0 110 8 4 4 0 010-8z'),
    InkStroke('M24 48C14 48 8 40 12 32 16 24 28 24 30 14', muted: true),
    InkStroke('M42 43h30M42 53h20', muted: true),
  ], wash: 'M32 30h44a8 8 0 018 8v20a8 8 0 01-8 8H32L14 48z'),
  // Insights: two measures side by side, not yet enough of either.
  chart(
    <InkStroke>[
      InkStroke('M12 14v62a4 4 0 004 4h70'),
      InkStroke(
        'M20 50C28 50 32 64 42 64C52 64 54 44 64 44C74 44 76 54 82 54',
        muted: true,
      ),
      InkStroke('M20 62C28 62 30 40 40 40C50 40 52 56 62 56C72 56 72 32 82 32'),
    ],
    wash: 'M20 62C28 62 30 40 40 40C50 40 52 56 62 56C72 56 72 32 82 32V76H20z',
  ),
  // Mood: no feelings logged yet, a bloom of petals round an empty middle.
  bloom(<InkStroke>[
    InkStroke('M48 33C57.5 31.6 57.5 16.8 48 6C38.5 16.8 38.5 31.6 48 33z'),
    InkStroke(
      'M61 40.5C66.9 48.1 79.8 40.6 84.4 27C70.3 24.2 57.4 31.6 61 40.5z',
      muted: true,
    ),
    InkStroke(
      'M61 55.5C57.4 64.4 70.3 71.8 84.4 69C79.8 55.4 66.9 47.9 61 55.5z',
    ),
    InkStroke(
      'M48 63C38.5 64.3 38.5 79.2 48 90C57.5 79.2 57.5 64.3 48 63z',
      muted: true,
    ),
    InkStroke(
      'M35 55.5C29.1 47.9 16.2 55.4 11.6 69C25.7 71.8 38.6 64.4 35 55.5z',
    ),
    InkStroke(
      'M35 40.5C38.6 31.6 25.7 24.2 11.6 27C16.2 40.6 29.1 48.1 35 40.5z',
      muted: true,
    ),
    InkStroke('M48 42a6 6 0 110 12 6 6 0 010-12z'),
  ], wash: 'M48 16a32 32 0 110 64 32 32 0 010-64z');

  const InkArt(this.strokes, {required this.wash});

  final List<InkStroke> strokes;
  final String wash;
}

// One drawing, its lines drawn on in order over DialMotion.daySweep the first
// time this run that it is on screen; complete from the start after that and
// under reduce motion. Decorative: the words beside it carry the meaning.
class InkArtView extends StatefulWidget {
  const InkArtView(this.art, {super.key, this.size = 112, required this.wash});

  final InkArt art;
  final double size;
  // The place's hue wash, filled under the drawing's lines. Never a habit's
  // colour: those mean habits.
  final Color wash;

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
              wash: widget.wash,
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
  final Color wash;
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
    if (t > washFrom) {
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

// A place with nothing in it yet: its drawing, what is missing, how it fills,
// and the action that fills it, centred on the page ground. Never a card or a
// notice, so it reads as the page and not as a message on it.
class InkEmpty extends StatelessWidget {
  const InkEmpty({
    super.key,
    required this.art,
    required this.wash,
    this.title,
    this.body,
    this.action,
  });

  final InkArt art;
  final Color wash;
  final String? title;
  final String? body;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors dial = DialColors.of(context);
    // At large text the drawing gives the words the room.
    final bool large = MediaQuery.textScalerOf(context).scale(16) > 24;
    final String? title = this.title;
    final String? body = this.body;
    final Widget? action = this.action;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        DialSpace.xs,
        DialSpace.xl,
        DialSpace.xs,
        DialSpace.l,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            children: <Widget>[
              InkArtView(art, size: large ? 84 : 112, wash: wash),
              if (title != null) ...<Widget>[
                const SizedBox(height: DialSpace.l),
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: DialTypeScale.displayM.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ],
              if (body != null) ...<Widget>[
                SizedBox(height: title == null ? DialSpace.l : 6),
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: DialTypeScale.body.copyWith(color: dial.muted),
                ),
              ],
              if (action != null) ...<Widget>[
                const SizedBox(height: DialSpace.l),
                action,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
