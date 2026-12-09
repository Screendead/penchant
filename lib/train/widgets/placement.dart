import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/widgets/choices.dart';
import 'package:tracker/widgets/settings_card.dart';

/// Where the plan starts, by how active the person already is. Weeks 1 to 4
/// of programme.dart rebuild from very little; 5 is its base; 7 adds
/// intervals.
const List<Choice<int>> placementChoices = <Choice<int>>[
  Choice<int>(
    1,
    'Starting from little',
    detail: 'New to exercise, or back after a long break',
  ),
  Choice<int>(
    3,
    'I walk, but don’t exercise',
    detail: 'Or used to train, and stopped a while ago',
  ),
  Choice<int>(
    5,
    'I’m active',
    detail: 'Brisk walks, sport, swimming or the gym now and then',
  ),
  Choice<int>(
    7,
    'I train most weeks',
    detail: 'Running, cycling, swimming, a sport or the gym',
  ),
];

const String placementQuestion = 'Where are you starting from?';
const String placementFoot =
    'Your plan starts at your level. You can move it up or down a week at '
    'any time.';

/// The placement question on its own card, for a plan saved before it was
/// asked: nothing is scheduled until it is answered.
class PlacementCard extends StatefulWidget {
  const PlacementCard({super.key, required this.onChosen, this.saving = false});

  final ValueChanged<int> onChosen;
  final bool saving;

  static const String title = 'Set your starting point';
  static const String body =
      'Train now starts where you are, not at the beginning. Pick the line '
      'closest to you.';
  static const String action = 'Start here';

  @override
  State<PlacementCard> createState() => _PlacementCardState();
}

class _PlacementCardState extends State<PlacementCard> {
  int? _week;

  @override
  Widget build(BuildContext context) => DialCard(
    top: 0,
    children: <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Semantics(
              header: true,
              child: Text(
                PlacementCard.title,
                style: DialType.of(
                  context,
                ).displayM.copyWith(fontSize: 20, height: 1.2),
              ),
            ),
            const SizedBox(height: DialSpace.xs),
            Text(
              PlacementCard.body,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: DialSpace.m),
            ChoiceRows<int>(
              choices: placementChoices,
              selected: _week,
              onChanged: (int w) => setState(() => _week = w),
            ),
            const SizedBox(height: DialSpace.m),
            FilledButton(
              onPressed: _week == null || widget.saving
                  ? null
                  : () => widget.onChosen(_week!),
              child: const Text(PlacementCard.action),
            ),
          ],
        ),
      ),
    ],
  );
}
