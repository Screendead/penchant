import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/train_theme.dart';
import 'package:tracker/train/ui/train_ring.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_shape.dart';

// One move of a timed step that holds several.
@immutable
class TrainMove {
  const TrainMove(this.name, this.seconds);

  final String name;
  final int seconds;
}

String _clock(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

// The arcs of a ring for a step of several moves: an arc a move, as long as
// its share of the step; the moves done are full, the current one is
// [progress] full.
List<TrainRingArc> trainMoveArcs(
  List<TrainMove> moves, {
  required int current,
  required double progress,
  required TrainHue hue,
}) => <TrainRingArc>[
  for (int i = 0; i < moves.length; i++)
    TrainRingArc(
      hue: hue,
      weight: moves[i].seconds.toDouble(),
      filled: i < current
          ? 1
          : i == current
          ? progress
          : 0,
      active: i == current,
    ),
];

// The moves of one step, in order: those done ticked in leaf, the current
// one on the hue's wash with its time left, those ahead in muted with their
// length. The step's ring carries the same sequence as arcs (trainMoveArcs).
class TrainMoveSequence extends StatelessWidget {
  const TrainMoveSequence({
    super.key,
    required this.moves,
    required this.current,
    required this.secondsLeft,
    required this.hue,
  });

  final List<TrainMove> moves;
  final int current;
  // Of the current move.
  final int secondsLeft;
  final TrainHue hue;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (int i = 0; i < moves.length; i++)
          Semantics(
            container: true,
            label:
                '${moves[i].name}, ${i < current
                    ? 'done'
                    : i == current
                    ? 'now'
                    : 'next'}',
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: i == current ? hue.wash : null,
                borderRadius: skinRadius(context, 14),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Row(
                  children: <Widget>[
                    SizedBox.square(
                      dimension: 24,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: Skin.of(context).disc,
                          color: i < current
                              ? train.done.fill
                              : i == current
                              ? hue.fill
                              : null,
                          border: i > current
                              ? Border.all(
                                  color: theme.colorScheme.outline,
                                  width: 1.5,
                                )
                              : null,
                        ),
                        child: Center(
                          child: i < current
                              ? StrokeIcon(
                                  DialGlyph.check,
                                  size: 15,
                                  color: train.onFill,
                                )
                              : MediaQuery.withNoTextScaling(
                                  child: Text(
                                    '${i + 1}',
                                    style: DialTypeScale.monoS.copyWith(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: i == current
                                          ? train.onFill
                                          : dial.muted,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ExcludeSemantics(
                        child: Text(
                          moves[i].name,
                          style: DialTypeScale.bodyL.copyWith(
                            fontWeight: i == current
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: i > current
                                ? dial.muted
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ExcludeSemantics(
                      child: Text(
                        i < current
                            ? ''
                            : _clock(
                                i == current ? secondsLeft : moves[i].seconds,
                              ),
                        style: DialTypeScale.monoM.copyWith(
                          fontWeight: i == current
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: i == current ? hue.ink : dial.muted,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
