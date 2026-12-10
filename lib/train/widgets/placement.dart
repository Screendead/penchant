import 'package:tracker/train/widgets/choices.dart';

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
