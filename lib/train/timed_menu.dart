// The menu's timed steps (docs/fitness/coach-contract.md, "Variant ids"):
// each cardio activity, the conditioning moves, and the breathing, warm-up,
// mobility and stretching moves a step or a step's moves are made of. The
// how-to lines are standard coaching (judgement, not a sourced rule).

import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/model.dart';

class TimedMove {
  const TimedMove({
    required this.id,
    required this.name,
    required this.cls,
    required this.figure,
    required this.cue,
    required this.howTo,
    this.activity,
  });

  /// Stable forever once shipped (`variantIdPattern`).
  final String id;
  final String name;

  /// Cardio or mobility.
  final VariantClass cls;

  /// One of `figureIds`.
  final String figure;

  /// The line it shows, alone or as one of a step's several moves.
  final String cue;
  final List<String> howTo;

  /// The activity it needs set up (a bike, a rower, an elliptical); null for
  /// a move anyone can do anywhere.
  final CardioActivity? activity;

  MenuItem get menuItem => MenuItem(id: id, name: name, variantClass: cls);
}

TimedMove? timedMove(String id) {
  for (final TimedMove m in timedMoves) {
    if (m.id == id) return m;
  }
  return null;
}

/// The timed moves on a person's menu: every one but the machines of
/// activities other than their own.
List<TimedMove> timedMovesFor(CardioActivity cardio) => <TimedMove>[
  for (final TimedMove m in timedMoves)
    if (m.activity == null || m.activity == cardio) m,
];

const List<TimedMove> timedMoves = <TimedMove>[
  // Cardio activities.
  TimedMove(
    id: 'walk',
    name: 'Walk',
    cls: VariantClass.cardio,
    figure: 'walk',
    cue: 'Easy walking, or march on the spot.',
    howTo: <String>[
      'Walk at an easy pace: round the room, the house or the block.',
      'Stand tall and let your arms swing from the shoulder.',
      'Easy enough to talk in full sentences the whole way.',
    ],
  ),
  TimedMove(
    id: 'brisk-walk',
    name: 'Brisk walk',
    cls: VariantClass.cardio,
    figure: 'briskWalk',
    cue: 'Quick short steps, arms swinging.',
    howTo: <String>[
      'Walk as if you are late: quick, short steps rather than long ones.',
      'Bend your arms and swing them from the shoulder, standing tall.',
      'Breathing harder, but still able to talk in sentences.',
    ],
  ),
  TimedMove(
    id: 'run',
    name: 'Run',
    cls: VariantClass.cardio,
    figure: 'run',
    cue: 'Relaxed shoulders, short quiet strides.',
    howTo: <String>[
      'Run tall with relaxed shoulders and hands.',
      'Take short, quick, quiet strides that land under your hips, not out in front.',
      'Start slower than feels necessary; it is easy to go out too fast.',
    ],
  ),
  TimedMove(
    id: 'cycle',
    name: 'Cycle',
    cls: VariantClass.cardio,
    figure: 'cycle',
    cue: 'Spin smoothly in an easy gear.',
    activity: CardioActivity.cycling,
    howTo: <String>[
      'Set the saddle so your knee stays slightly bent at the bottom of the stroke.',
      'Choose a gear that lets you spin smoothly, around 80 to 90 turns a minute.',
      'Change gear to change the effort rather than grinding a heavy one.',
    ],
  ),
  TimedMove(
    id: 'row-erg',
    name: 'Rowing machine',
    cls: VariantClass.cardio,
    figure: 'rowErg',
    cue: 'Legs, then body, then arms.',
    activity: CardioActivity.rowing,
    howTo: <String>[
      'Push with your legs first, then lean back a little, then pull the handle to your lower ribs.',
      'On the way back reverse it: arms, body, then bend your knees.',
      'Most of the power is your legs; don’t yank with your arms.',
    ],
  ),
  TimedMove(
    id: 'elliptical',
    name: 'Elliptical',
    cls: VariantClass.cardio,
    figure: 'elliptical',
    cue: 'Stand tall, heels down.',
    activity: CardioActivity.elliptical,
    howTo: <String>[
      'Stand tall with your whole foot on the pedals, heels down.',
      'Push and pull through the handles in time with your legs.',
      'Raise the resistance rather than leaning on the handles.',
    ],
  ),
  TimedMove(
    id: 'stairs',
    name: 'Stairs',
    cls: VariantClass.cardio,
    figure: 'stairs',
    cue: 'Whole foot on each step.',
    howTo: <String>[
      'Climb at a steady pace, your whole foot on each step.',
      'Stand tall, a light hand on the rail.',
      'Walk back down easily.',
    ],
  ),
  TimedMove(
    id: 'swim',
    name: 'Swim',
    cls: VariantClass.cardio,
    figure: 'swim',
    cue: 'Long strokes; breathe every two or three.',
    howTo: <String>[
      'Swim front crawl, or any stroke you know, at an easy, steady pace.',
      'Reach long and pull under your body; keep the kick light.',
      'Breathe out under water so you only breathe in when you turn your head.',
      'Rest at the wall whenever you need to.',
    ],
  ),
  TimedMove(
    id: 'skipping',
    name: 'Skipping',
    cls: VariantClass.cardio,
    figure: 'skipRope',
    cue: 'Small hops; turn the rope from your wrists.',
    howTo: <String>[
      'Hold the handles at hip height, elbows close to your sides.',
      'Turn the rope with your wrists, not big arm circles.',
      'Hop just high enough to clear it and land softly on the balls of your feet.',
      'Step out and walk for a few breaths whenever you trip or tire.',
    ],
  ),
  // Conditioning moves, timed so they fit an interval.
  TimedMove(
    id: 'jumping-jacks',
    name: 'Jumping jacks',
    cls: VariantClass.cardio,
    figure: 'jumpingJack',
    cue: 'Light feet, arms all the way up.',
    howTo: <String>[
      'Jump your feet out wide as your arms sweep overhead.',
      'Jump back together as your arms come down.',
      'Land softly on the balls of your feet with your knees soft.',
      'Step the feet out instead of jumping to make it gentler.',
    ],
  ),
  TimedMove(
    id: 'high-knees',
    name: 'High knees',
    cls: VariantClass.cardio,
    figure: 'highKnees',
    cue: 'Quick feet, knees to hip height.',
    howTo: <String>[
      'Run on the spot on the balls of your feet.',
      'Drive each knee up to hip height and pump your arms.',
      'Stay tall: don’t lean back to get the knees up.',
    ],
  ),
  TimedMove(
    id: 'mountain-climbers',
    name: 'Mountain climbers',
    cls: VariantClass.cardio,
    figure: 'mountainClimber',
    cue: 'Hips level, drive the knees.',
    howTo: <String>[
      'Start in a high plank, hands under your shoulders.',
      'Drive one knee towards your chest, then switch legs quickly.',
      'Keep your hips level with your shoulders, not up in the air.',
      'Hands on a step or a sofa makes it easier.',
    ],
  ),
  TimedMove(
    id: 'burpees',
    name: 'Burpees',
    cls: VariantClass.cardio,
    figure: 'burpee',
    cue: 'Land soft, keep moving.',
    howTo: <String>[
      'Squat and put your hands on the floor in front of your feet.',
      'Jump or step your feet back to a plank, then bring them back in.',
      'Stand and jump, reaching up; land softly and go again.',
      'Keep a steady rhythm you can hold rather than racing and stopping.',
    ],
  ),
  // Breathing, warm-up, mobility and stretching.
  TimedMove(
    id: 'breathe',
    name: 'Breathe',
    cls: VariantClass.mobility,
    figure: 'breathe',
    cue: 'In through your nose for four, out slowly for six.',
    howTo: <String>[
      'Sit or stand tall with your shoulders loose.',
      'Breathe in through your nose for four counts, letting your belly rise.',
      'Breathe out slowly for six counts.',
      'Keep it gentle: a calm breath, not a big forced one.',
    ],
  ),
  TimedMove(
    id: 'mobility',
    name: 'Mobility',
    cls: VariantClass.mobility,
    figure: 'stretch',
    cue: 'Roll your shoulders and neck, circle your arms, reach overhead.',
    howTo: <String>[
      'Roll your shoulders and gently turn your head side to side.',
      'Circle your arms, small then big, both ways.',
      'Reach overhead and lean to each side.',
      'Move slowly and stay within what feels easy.',
    ],
  ),
  TimedMove(
    id: 'stretch',
    name: 'Stretch',
    cls: VariantClass.mobility,
    figure: 'stretch',
    cue: 'Hold each stretch 20–30 seconds, without bouncing.',
    howTo: <String>[
      'Hold a calf, thigh and hip stretch for 20 to 30 seconds each side.',
      'Ease into each one until you feel a mild pull, never a sharp one.',
      'Breathe slowly and keep still: bouncing makes the muscle tighten.',
    ],
  ),
  TimedMove(
    id: 'warm-up',
    name: 'Warm-up',
    cls: VariantClass.mobility,
    figure: 'march',
    cue: 'March, circle your arms and hips, then a few light reps.',
    howTo: <String>[
      'March on the spot or step side to side to get warm.',
      'Circle your arms and your hips, and swing each leg.',
      'Finish with a few light reps of the first exercise.',
    ],
  ),
  TimedMove(
    id: 'march',
    name: 'March on the spot',
    cls: VariantClass.mobility,
    figure: 'march',
    cue: 'Knees up, arms swinging.',
    howTo: <String>[
      'Stand tall and lift one knee towards hip height.',
      'Swing the opposite arm forward, elbow bent.',
      'Switch legs in a steady rhythm, a little quicker as you warm up.',
    ],
  ),
  TimedMove(
    id: 'arm-circles',
    name: 'Arm circles',
    cls: VariantClass.mobility,
    figure: 'armCircles',
    cue: 'Big, slow circles; reverse halfway.',
    howTo: <String>[
      'Stand tall with your arms long and loose.',
      'Circle both arms forward, up, back and down.',
      'Start small and grow the circles; keep your ribs down rather than arching.',
      'Reverse the direction halfway.',
    ],
  ),
  TimedMove(
    id: 'shoulder-rolls',
    name: 'Shoulder rolls',
    cls: VariantClass.mobility,
    figure: 'shoulderRolls',
    cue: 'Up, back and down; reverse halfway.',
    howTo: <String>[
      'Stand tall with your arms loose by your sides.',
      'Lift your shoulders towards your ears, roll them back, then down.',
      'Make the circle slow and full; don’t let your head poke forward.',
      'Reverse the direction halfway.',
    ],
  ),
  TimedMove(
    id: 'leg-swings',
    name: 'Leg swings',
    cls: VariantClass.mobility,
    figure: 'legSwings',
    cue: 'Swing from the hip; switch legs halfway.',
    howTo: <String>[
      'Stand side-on to a wall or chair and rest a hand on it.',
      'Swing the outside leg forward and back like a pendulum, knee soft.',
      'Let the swing grow, but keep your body tall rather than rocking with it.',
      'Switch legs halfway.',
    ],
  ),
  TimedMove(
    id: 'hip-circles',
    name: 'Hip circles',
    cls: VariantClass.mobility,
    figure: 'hipCircles',
    cue: 'Draw a circle with your hips; reverse halfway.',
    howTo: <String>[
      'Stand with your feet wide and your hands on your hips.',
      'Circle your hips slowly, keeping your shoulders over your feet.',
      'Make the circle as big as is comfortable; switch direction halfway.',
    ],
  ),
  TimedMove(
    id: 'torso-twist',
    name: 'Torso twist',
    cls: VariantClass.mobility,
    figure: 'torsoTwist',
    cue: 'Turn from the middle; hips face forward.',
    howTo: <String>[
      'Stand with your feet wide and your arms out in front.',
      'Turn your chest to one side, then the other, in a smooth rhythm.',
      'Keep your hips facing forward: the turn comes from your middle back.',
    ],
  ),
  TimedMove(
    id: 'side-bend',
    name: 'Side bend',
    cls: VariantClass.mobility,
    figure: 'sideBend',
    cue: 'Reach up and over; switch sides.',
    howTo: <String>[
      'Stand tall with your feet wide.',
      'Reach one arm overhead and lean the other way, sliding the other hand down your leg.',
      'Lean straight to the side, not forward; hold a breath, then switch.',
    ],
  ),
  TimedMove(
    id: 'ankle-bounces',
    name: 'Ankle bounces',
    cls: VariantClass.mobility,
    figure: 'ankleBounce',
    cue: 'Small, springy hops.',
    howTo: <String>[
      'Stand on the balls of your feet with your knees soft.',
      'Bounce lightly off the floor, using your ankles more than your knees.',
      'Stay quiet and rhythmic; heel raises in place are a gentler option.',
    ],
  ),
  TimedMove(
    id: 'inchworm',
    name: 'Inchworm',
    cls: VariantClass.mobility,
    figure: 'inchworm',
    cue: 'Walk the hands out to a plank, and back.',
    howTo: <String>[
      'From standing, fold forward and put your hands on the floor, bending your knees as much as you need.',
      'Walk your hands out to a plank, body straight.',
      'Walk them back to your feet and roll up to standing.',
    ],
  ),
  TimedMove(
    id: 'worlds-greatest-stretch',
    name: 'World’s greatest stretch',
    cls: VariantClass.mobility,
    figure: 'worldsGreatest',
    cue: 'Lunge low, reach to the sky; switch sides.',
    howTo: <String>[
      'Step into a long lunge and put both hands on the floor inside your front foot.',
      'Turn your chest and reach the inside arm to the ceiling, eyes following it.',
      'Keep the back leg long and the front heel down.',
      'Return, then switch sides.',
    ],
  ),
  TimedMove(
    id: 'cat-cow',
    name: 'Cat-cow',
    cls: VariantClass.mobility,
    figure: 'catCow',
    cue: 'Round up, then let the back dip, with your breath.',
    howTo: <String>[
      'On hands and knees, hands under your shoulders and knees under your hips.',
      'Breathing out, round your back up and tuck your head.',
      'Breathing in, let your belly drop, lift your chest and look forward.',
      'Move slowly through your whole back, not just your neck.',
    ],
  ),
  TimedMove(
    id: 'childs-pose',
    name: 'Child’s pose',
    cls: VariantClass.mobility,
    figure: 'childsPose',
    cue: 'Sit back, arms long, breathe.',
    howTo: <String>[
      'Kneel, knees a little apart, and sit back towards your heels.',
      'Fold forward with your arms stretched out on the floor, forehead down.',
      'Breathe slowly into your back; a cushion under your hips helps if they don’t reach.',
    ],
  ),
  TimedMove(
    id: 'down-dog',
    name: 'Downward dog',
    cls: VariantClass.mobility,
    figure: 'downDog',
    cue: 'Hips high, heels towards the floor.',
    howTo: <String>[
      'From hands and knees, lift your hips up and back into an upside-down V.',
      'Press the floor away and let your heels sink.',
      'Bend one knee, then the other, to loosen your calves.',
      'Bend both knees rather than rounding your back.',
    ],
  ),
  TimedMove(
    id: 'hip-flexor-stretch',
    name: 'Kneeling hip-flexor stretch',
    cls: VariantClass.mobility,
    figure: 'hipFlexorStretch',
    cue: 'Squeeze the back glute, hips forward; switch sides.',
    howTo: <String>[
      'Kneel on one knee, the other foot forward, a cushion under the knee.',
      'Tuck your hips under and ease them forward until the front of the back hip stretches.',
      'Reach the arm on that side overhead; don’t arch your lower back.',
      'Switch sides halfway.',
    ],
  ),
  TimedMove(
    id: 'hamstring-stretch',
    name: 'Hamstring stretch',
    cls: VariantClass.mobility,
    figure: 'hamstringStretch',
    cue: 'Flat back, hinge at the hips; switch sides.',
    howTo: <String>[
      'Put one heel forward with the toes up and the leg straight; bend the back knee.',
      'Hinge forward from the hips, back flat, until the back of the front leg stretches.',
      'Reaching for your toes by rounding your back stretches the wrong thing.',
      'Switch sides halfway.',
    ],
  ),
  TimedMove(
    id: 'open-book',
    name: 'Open book',
    cls: VariantClass.mobility,
    figure: 'openBook',
    cue: 'Lying on your side, open the top arm over; switch sides.',
    howTo: <String>[
      'Lie on your side, knees bent in front of you, arms straight out together.',
      'Sweep the top arm up and over to the floor behind you, eyes following it.',
      'Keep your knees together and down: the turn is in your upper back.',
      'Return, then switch sides halfway.',
    ],
  ),
];
