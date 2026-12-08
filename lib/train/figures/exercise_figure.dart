import 'package:material_ui/material_ui.dart';

/// Ids every figure has a drawing for.
const List<String> figureIds = <String>[
  'squat',
  'splitSquat',
  'reverseLunge',
  'stepUp',
  'romanianDeadlift',
  'oneLegDeadlift',
  'hipThrust',
  'calfRaise',
  'legCurl',
  'pushUp',
  'pikePushUp',
  'floorPress',
  'overheadPress',
  'row',
  'pullUp',
  'hollowHold',
  'sidePlank',
  'plank',
  'swing',
  'walk',
  'briskWalk',
  'run',
  'cycle',
  'rowErg',
  'elliptical',
  'stairs',
  'breathe',
  'stretch',
  'generic',
];

/// An exercise drawn as a figure. A placeholder until the drawn figures land:
/// a ring with the id in it.
class ExerciseFigure extends StatefulWidget {
  const ExerciseFigure({
    super.key,
    required this.figure,
    this.size = 220,
    this.animate = true,
  });

  /// One of [figureIds]; unknown ids draw 'generic'.
  final String figure;

  /// Width and height of the square it paints in.
  final double size;

  /// False (or MediaQuery.disableAnimations) shows the key pose still.
  final bool animate;

  @override
  State<ExerciseFigure> createState() => _ExerciseFigureState();
}

class _ExerciseFigureState extends State<ExerciseFigure> {
  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final String id = figureIds.contains(widget.figure)
        ? widget.figure
        : 'generic';
    return SizedBox.square(
      dimension: widget.size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: theme.colorScheme.outlineVariant, width: 2),
        ),
        child: Center(
          child: Text(
            id,
            style: theme.textTheme.labelMedium!.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
