// The pieces a session is drawn from wherever Train's home shows one: an
// exercise's figure on a tile, the row of them, the step strip with its key.

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/figures/exercise_figure.dart';
import 'package:tracker/train/home/home_model.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_shape.dart';

TextStyle trainSmall(BuildContext context) =>
    DialTypeScale.bodyS.copyWith(color: DialColors.of(context).muted);

/// An exercise's figure, still, on a square tile, its working limbs in the
/// work hue. Fills the width it is given.
class FigureTile extends StatelessWidget {
  const FigureTile(this.figure, {super.key, this.label});

  final String? figure;

  /// Drawn in place of a figure: "+2".
  final String? label;

  @override
  Widget build(BuildContext context) {
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    return AspectRatio(
      aspectRatio: 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: dial.surface2,
          borderRadius: skinRadius(context, 14),
        ),
        child: label != null
            ? Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label!,
                    style: DialTypeScale.label.copyWith(color: dial.muted),
                  ),
                ),
              )
            : LayoutBuilder(
                builder: (BuildContext context, BoxConstraints box) => Center(
                  child: ExerciseFigureFrame(
                    figure: figure ?? 'generic',
                    size: box.maxWidth * 0.86,
                    accent: train.phase(TrainPhase.work).fill,
                  ),
                ),
              ),
      ),
    );
  }
}

/// A session's exercises as a row of figure tiles: [most] of them, the last
/// tile counting the rest. Nothing for a session of one effort, whose
/// figure says no more than its name.
class ExerciseTiles extends StatelessWidget {
  const ExerciseTiles(this.plan, {super.key, this.most = 6});

  final SessionPlan plan;
  final int most;

  @override
  Widget build(BuildContext context) {
    final List<Block> all = sessionExercises(plan);
    if (all.length < 2) return const SizedBox.shrink();
    final int shown = all.length > most ? most - 1 : all.length;
    final int more = all.length - shown;
    return Semantics(
      label: <String>[for (final Block b in all) stepName(b)].join(', '),
      child: ExcludeSemantics(
        child: Row(
          children: <Widget>[
            for (int i = 0; i < most; i++) ...<Widget>[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: i < shown
                    ? FigureTile(all[i].figure)
                    : i == shown && more > 0
                    ? FigureTile(null, label: '+$more')
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// A session's step strip with the key to its colours under it. The key
/// names only the phases the session has, and none for a session of one.
class SessionStrip extends StatelessWidget {
  const SessionStrip(
    this.plan, {
    super.key,
    this.height = 10,
    this.showKey = true,
  });

  final SessionPlan plan;
  final double height;
  final bool showKey;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final List<TrainStepSegment> segments = sessionSegments(plan);
    final List<TrainPhase> phases = <TrainPhase>[
      for (final TrainPhase p in TrainPhase.values)
        if (segments.any((TrainStepSegment s) => s.phase == p)) p,
    ];
    // The ends of a session say how long they are; the work is the rest.
    String keyWord(TrainPhase p) {
      if (p != TrainPhase.warmUp && p != TrainPhase.coolDown) {
        return phaseWord(p);
      }
      final double seconds = segments
          .where((TrainStepSegment s) => s.phase == p)
          .fold(0, (double n, TrainStepSegment s) => n + s.seconds);
      final int minutes = (seconds / 60).round();
      return minutes < 1 ? phaseWord(p) : '${phaseWord(p)} $minutes';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TrainStepStrip(
          segments: segments,
          height: height,
          semanticsLabel: segmentsLabel(segments),
        ),
        if (showKey && phases.length > 1) ...<Widget>[
          const SizedBox(height: DialSpace.xs),
          ExcludeSemantics(
            child: Wrap(
              spacing: 14,
              runSpacing: 2,
              children: <Widget>[
                for (final TrainPhase p in phases)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      SizedBox(
                        width: 8,
                        height: 8,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: train.phase(p).fill,
                            shape: Skin.of(context).disc,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(keyWord(p), style: trainSmall(context)),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// The tag naming a session's kind, with its mark.
class KindTag extends StatelessWidget {
  const KindTag(this.kind, {super.key});

  final SessionKind kind;

  @override
  Widget build(BuildContext context) => TrainTag(
    switch (kind) {
      SessionKind.walk => 'Walk',
      SessionKind.easy => 'Easy',
      SessionKind.intervals => 'Intervals',
      SessionKind.strength => 'Strength',
      SessionKind.snack => 'Snack',
    },
    icon: TrainIcon(switch (kind) {
      SessionKind.strength => TrainGlyph.dumbbell,
      SessionKind.intervals => TrainGlyph.bolt,
      SessionKind.snack => TrainGlyph.bolt,
      SessionKind.walk || SessionKind.easy => TrainGlyph.heart,
    }),
  );
}

/// A session's length, big, beside the two lines that say what it is made
/// of and how hard. Past 1.3 times the text size the lines go under it.
class SessionSummary extends StatelessWidget {
  const SessionSummary(this.plan, {super.key, this.hrMax});

  final SessionPlan plan;
  final int? hrMax;

  @override
  Widget build(BuildContext context) {
    final ({String first, String? second}) lines = sessionLines(
      plan,
      hrMax: hrMax,
    );
    final Widget numeral = TrainNumeral('${plan.minutes}', unit: 'min');
    final Widget words = Text(
      <String>[lines.first, ?lines.second].join('\n'),
      style: trainSmall(context),
    );
    if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[numeral, words],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        numeral,
        const SizedBox(width: 16),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: words,
          ),
        ),
      ],
    );
  }
}
