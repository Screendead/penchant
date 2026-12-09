// The words of the questions asked after a session, and of each answer, in
// one place: the form asks with them and anything that shows stored
// feedback (the debrief's summary, a session's page) reads them back.

import 'package:tracker/train/feedback.dart';

const String askWholeSession = 'The whole session';
const String askEnjoyed = 'Did you enjoy it?';
const String enjoyLow = 'Not at all';
const String enjoyHigh = 'Loved it';
const String askEachExercise = 'Each exercise';
const String eachExerciseHint = 'Tap how any of them felt. Skip the rest.';

/// The same question of a session with one exercise (a walk).
const String askOneExercise = 'The exercise';
const String oneExerciseHint = 'Tap how it felt, or skip it.';
const String askHurt = 'Did anything hurt?';
const String hurtHint = 'Pain, not effort. Tap every place, or leave it blank.';
const String askInTheWay = 'Did anything get in the way?';
const String inTheWayHint = 'Tap all that apply, or leave it blank.';
const String askNextTime = 'Next time?';
const String askAnythingElse = 'Anything else for your coach?';
const String askAnythingElseAlone = 'Anything else to note?';

String loadFeelWord(LoadFeel v) => switch (v) {
  LoadFeel.easy => 'Too easy',
  LoadFeel.right => 'About right',
  LoadFeel.hard => 'Too hard',
};

String stepFeelWord(StepFeel v) => switch (v) {
  StepFeel.easy => 'Easy',
  StepFeel.right => 'Right',
  StepFeel.hard => 'Hard',
  StepFeel.pain => 'Painful',
};

String painAreaWord(PainArea v) => switch (v) {
  PainArea.neck => 'Neck',
  PainArea.shoulder => 'Shoulder',
  PainArea.elbow => 'Elbow',
  PainArea.wrist => 'Wrist',
  PainArea.upperBack => 'Upper back',
  PainArea.lowerBack => 'Lower back',
  PainArea.hip => 'Hip',
  PainArea.knee => 'Knee',
  PainArea.ankle => 'Ankle',
  PainArea.foot => 'Foot',
};

String blockerWord(Blocker v) => switch (v) {
  Blocker.time => 'Short on time',
  Blocker.energy => 'Low energy',
  Blocker.sleep => 'Poor sleep',
  Blocker.stress => 'Stress',
  Blocker.kit => 'Kit',
  Blocker.space => 'Space',
  Blocker.motivation => 'Not in the mood',
  Blocker.soreness => 'Still sore',
  Blocker.illness => 'Unwell',
  Blocker.weather => 'Weather',
};

String nextWishWord(NextWish v) => switch (v) {
  NextWish.less => 'Less',
  NextWish.same => 'The same',
  NextWish.more => 'More',
};

/// The order the three are offered in: less on the left, more on the right.
const List<NextWish> nextWishOrder = <NextWish>[
  NextWish.less,
  NextWish.same,
  NextWish.more,
];

/// Stored feedback as short phrases, in the order it was asked: "About
/// right", "Enjoyed it 4 of 5", "Push-up: hard", "Hurt: knee", "Short on
/// time", "Next time: the same". [stepName] names a step by its index.
List<String> feedbackPhrases(
  SessionFeedback f, {
  required String? Function(int step) stepName,
}) => <String>[
  if (f.load case final LoadFeel v) loadFeelWord(v),
  if (f.enjoy case final int e) 'Enjoyed it $e of 5',
  for (final StepFeedback s in f.steps)
    if (stepName(s.step) case final String name)
      '$name: ${stepFeelWord(s.feel).toLowerCase()}',
  if (f.pain.isNotEmpty)
    'Hurt: ${f.pain.map((PainArea p) => painAreaWord(p).toLowerCase()).join(', ')}',
  for (final Blocker b in f.blockers) blockerWord(b),
  if (f.next case final NextWish n)
    'Next time: ${nextWishWord(n).toLowerCase()}',
];
