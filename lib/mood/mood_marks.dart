import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/mood_palette.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/mood/mood_display.dart';

/// A feeling's petal as the dial draws it, small and upright, beside its
/// words; hollow, in ink, for "can't say".
class MoodPetalMark extends StatelessWidget {
  const MoodPetalMark({super.key, this.fill, this.size = 12});

  final Color? fill;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size * 0.66,
    height: size,
    child: CustomPaint(
      painter: _PetalMarkPainter(
        fill: fill,
        ink: Theme.of(context).colorScheme.onSurface,
      ),
    ),
  );
}

class _PetalMarkPainter extends CustomPainter {
  const _PetalMarkPainter({required this.fill, required this.ink});

  final Color? fill;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width / 2;
    final double h = size.height;
    final Path petal = Path()
      ..moveTo(w, h)
      ..cubicTo(w + w * 1.35, h * 0.95, w + w * 1.35, h * 0.4, w, 0)
      ..cubicTo(w - w * 1.35, h * 0.4, w - w * 1.35, h * 0.95, w, h)
      ..close();
    if (fill case final Color f) {
      canvas.drawPath(petal, Paint()..color = f);
    } else {
      canvas.drawPath(
        petal,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.2, size.width / 7)
          ..color = ink,
      );
    }
  }

  @override
  bool shouldRepaint(_PetalMarkPainter old) =>
      old.fill != fill || old.ink != ink;
}

/// A log's feelings in a row of words: a petal in the family's colour, then
/// "Anxious, quite"; or "Can't say".
class MoodLogWords extends StatelessWidget {
  const MoodLogWords({super.key, required this.log, this.style});

  final MoodLog log;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final TextStyle base =
        style ??
        DialTypeScale.body.copyWith(
          color: Theme.of(context).colorScheme.onSurface,
        );
    final List<MoodFeelingDisplay> shown = moodLogDisplay(context, log);
    // In the text's own run, so a long line wraps between words.
    final double petal = MediaQuery.textScalerOf(
      context,
    ).scale((base.fontSize ?? 15) * 0.8);
    List<InlineSpan> item(Color? fill, String text) => <InlineSpan>[
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Padding(
          padding: const EdgeInsets.only(right: 6),
          child: MoodPetalMark(fill: fill, size: petal),
        ),
      ),
      TextSpan(text: text),
    ];
    return Text.rich(
      TextSpan(
        style: base,
        children: <InlineSpan>[
          if (shown.isEmpty) ...item(null, moodCantSayLabel),
          for (final (int i, MoodFeelingDisplay f)
              in shown.indexed) ...<InlineSpan>[
            if (i > 0) const TextSpan(text: '    '),
            ...item(f.hue.fill, f.text),
          ],
        ],
      ),
    );
  }
}

/// What the about tags read as: the fixed ones by name, a habit by its name.
/// A habit since deleted, or a tag a later build added, is left out.
String? moodAboutLabel(String tag, List<Vice> habits) {
  if (moodTagHabit(tag) case final String id) {
    return habits.where((Vice v) => v.id == id).firstOrNull?.name;
  }
  return switch (tag) {
    'work' => 'Work',
    'people' => 'People',
    'body' => 'Body',
    'food' => 'Food',
    'sleep' => 'Sleep',
    'training' => 'Training',
    _ => null,
  };
}

/// [log]'s about tags in words, joined: "Work, Wine".
String moodAboutWords(MoodLog log, List<Vice> habits) => <String>[
  for (final String tag in log.about) ?moodAboutLabel(tag, habits),
].join(', ');

/// The muted line under a log: what it was about, and how it was asked.
String moodLogDetail(MoodLog log, List<Vice> habits) => <String>[
  if (moodAboutWords(log, habits) case final String about when about.isNotEmpty)
    'About $about',
  if (log.activityID != null) 'With a habit entry',
  if (log.prompted)
    switch (log.promptKind) {
      MoodPromptKind.checkIn => 'At a check-in',
      MoodPromptKind.coach => 'The coach asked',
      _ => 'Asked',
    },
].join(' · ');

/// The fill a petal takes for [feeling], from [colors].
Color moodPetalFill(MoodColors colors, MoodFeeling feeling) =>
    colors.family(feeling.family).fill;

/// The page's muted text style at [size].
TextStyle moodMuted(BuildContext context, {double size = 13}) => DialTypeScale
    .bodyS
    .copyWith(color: DialColors.of(context).muted, fontSize: size);
