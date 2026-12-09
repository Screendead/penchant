// Strength moves the coach may program beyond the table programme's
// (docs/fitness/coach-contract.md, "Variant ids and the menu"): bodyweight,
// band and dumbbell accessories, for people whose goals and kit differ from
// the table's. The table never serves them, so its exercise list (and
// functions/coach.js's EXERCISES) stays as it is; their rep ranges and
// choice are judgement, inside the contract's bounds.

import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';

class HomeVariant {
  const HomeVariant({
    required this.id,
    required this.name,
    required this.reps,
    required this.cue,
    required this.figure,
    required this.howTo,
    this.needs = const <Equipment>{},
    this.load,
    this.perSide = false,
    this.restSec = 60,
  });

  /// Stable forever once shipped (`variantIdPattern`).
  final String id;
  final String name;

  /// The default range when the coach gives none; "20–45 s" for a hold.
  final String reps;
  final String cue;

  /// One of `figureIds`.
  final String figure;
  final List<String> howTo;
  final Set<Equipment> needs;
  final LoadKind? load;

  /// Done a side at a time, or alternating, so a set counts each side.
  final bool perSide;

  /// The rest between sets when the coach gives none.
  final int restSec;

  MenuItem get menuItem => MenuItem(
    id: id,
    name: name,
    variantClass: VariantClass.strength,
    needs: needs,
    perSide: perSide,
    load: load,
  );
}

/// The home variants [kit] allows.
List<HomeVariant> homeVariantsFor(Set<Equipment> kit) => <HomeVariant>[
  for (final HomeVariant v in homeVariants)
    if (kit.containsAll(v.needs)) v,
];

HomeVariant? homeVariant(String id) {
  for (final HomeVariant v in homeVariants) {
    if (v.id == id) return v;
  }
  return null;
}

const List<HomeVariant> homeVariants = <HomeVariant>[
  HomeVariant(
    id: 'glute-bridge',
    name: 'Glute bridge',
    reps: '10–20',
    cue: 'Drive through your heels; squeeze at the top.',
    figure: 'gluteBridge',
    howTo: <String>[
      'Lie on your back, knees bent, feet flat and hip-width apart.',
      'Drive through your heels to lift your hips until shoulders, hips and knees line up.',
      'Squeeze your glutes for a second at the top, without arching your lower back.',
      'Lower slowly.',
    ],
  ),
  HomeVariant(
    id: 'wall-sit',
    name: 'Wall sit',
    reps: '20–60 s',
    cue: 'Thighs level, back flat on the wall.',
    figure: 'wallSit',
    howTo: <String>[
      'Lean your back on a wall and walk your feet forward.',
      'Slide down until your knees are bent to about a right angle, knees over ankles.',
      'Hold, breathing steadily; hands off your thighs.',
      'Stay higher up the wall to make it easier.',
    ],
  ),
  HomeVariant(
    id: 'clamshell',
    name: 'Clamshell',
    reps: '12–20',
    perSide: true,
    cue: 'Feet together, hips stacked; lift the top knee.',
    figure: 'clamshell',
    howTo: <String>[
      'Lie on your side, knees bent, heels in line with your hips, head on your arm.',
      'Keeping your feet touching, lift your top knee as far as you can.',
      'Don’t let your top hip roll back to get the knee higher.',
      'Lower slowly; finish one side, then switch.',
    ],
  ),
  HomeVariant(
    id: 'side-leg-raise',
    name: 'Side-lying leg raise',
    reps: '12–20',
    perSide: true,
    cue: 'Lead with your heel, toes forward.',
    figure: 'sideLegRaise',
    howTo: <String>[
      'Lie on your side with your legs straight and stacked.',
      'Raise your top leg to about 45°, heel leading and toes pointing forward.',
      'Don’t roll back or swing it higher than you can control.',
      'Lower slowly; finish one side, then switch.',
    ],
  ),
  HomeVariant(
    id: 'band-walk',
    name: 'Band walk',
    reps: '10–20',
    perSide: true,
    needs: <Equipment>{Equipment.band},
    cue: 'Band above your knees; stay low, steps each way.',
    figure: 'bandWalk',
    howTo: <String>[
      'Loop a small band just above your knees and sink into a quarter squat.',
      'Step sideways, then bring the other foot in without letting the band go slack.',
      'Keep your knees pushed out and your body level, not rocking side to side.',
      'Take the steps one way, then come back the other.',
    ],
  ),
  HomeVariant(
    id: 'knee-push-up',
    name: 'Knee push-up',
    reps: '6–15',
    restSec: 90,
    cue: 'Straight line from knees to head.',
    figure: 'kneePushUp',
    howTo: <String>[
      'Kneel with your hands just wider than your shoulders.',
      'Lower your chest towards the floor, elbows about 45° from your sides.',
      'Keep your hips in line: don’t let them pike up or sag.',
      'Push back up.',
    ],
  ),
  HomeVariant(
    id: 'incline-push-up',
    name: 'Incline push-up',
    reps: '8–15',
    restSec: 90,
    cue: 'Hands on a worktop or bench; chest to the edge.',
    figure: 'inclinePushUp',
    howTo: <String>[
      'Hands on the edge of a sturdy worktop, table or bench, feet back so your body is straight.',
      'Lower your chest to the edge, elbows about 45° from your sides.',
      'Keep your body in one straight line from head to heels.',
      'Push back up; a lower surface makes it harder.',
    ],
  ),
  HomeVariant(
    id: 'band-pull-apart',
    name: 'Band pull-apart',
    reps: '12–20',
    needs: <Equipment>{Equipment.band},
    cue: 'Squeeze your shoulder blades together.',
    figure: 'bandPullApart',
    howTo: <String>[
      'Hold a band in front of your chest, arms straight, hands shoulder-width apart.',
      'Pull it apart until it touches your chest, squeezing your shoulder blades.',
      'Keep your shoulders down, away from your ears.',
      'Return slowly.',
    ],
  ),
  HomeVariant(
    id: 'lateral-raise-db',
    name: 'Lateral raise',
    reps: '10–15',
    load: LoadKind.db2,
    needs: <Equipment>{Equipment.dumbbells},
    cue: 'Lift to shoulder height, no swinging.',
    figure: 'lateralRaise',
    howTo: <String>[
      'Stand holding a dumbbell at each side, elbows soft.',
      'Raise your arms out to the sides to shoulder height.',
      'Go lighter rather than swinging your body to lift them.',
      'Lower slowly.',
    ],
  ),
  HomeVariant(
    id: 'biceps-curl-db',
    name: 'Biceps curl',
    reps: '8–15',
    load: LoadKind.db2,
    needs: <Equipment>{Equipment.dumbbells},
    cue: 'Elbows pinned to your sides.',
    figure: 'bicepsCurl',
    howTo: <String>[
      'Stand with a dumbbell at each side, palms forward.',
      'Curl them to your shoulders without your elbows moving forward.',
      'No leaning back to heave them up.',
      'Lower all the way.',
    ],
  ),
  HomeVariant(
    id: 'triceps-extension-db',
    name: 'Overhead triceps extension',
    reps: '8–15',
    load: LoadKind.db,
    needs: <Equipment>{Equipment.dumbbells},
    cue: 'One dumbbell, both hands; elbows point up.',
    figure: 'tricepsExtension',
    howTo: <String>[
      'Hold one dumbbell overhead in both hands, arms straight.',
      'Bend your elbows to lower it behind your head.',
      'Keep your elbows pointing up and close to your head, not flaring out.',
      'Straighten your arms to press it back up.',
    ],
  ),
  HomeVariant(
    id: 'plank',
    name: 'Plank',
    reps: '20–60 s',
    cue: 'Forearms down, body straight, squeeze your glutes.',
    figure: 'plank',
    howTo: <String>[
      'Forearms on the floor, elbows under your shoulders, legs straight behind you.',
      'Squeeze your stomach and glutes so you are straight from head to heels.',
      'Don’t let your hips sag or pike up; knees down makes it easier.',
      'Breathe steadily; don’t hold your breath.',
    ],
  ),
  HomeVariant(
    id: 'dead-bug',
    name: 'Dead bug',
    reps: '6–12',
    perSide: true,
    cue: 'Lower back pressed to the floor; alternate sides.',
    figure: 'deadBug',
    howTo: <String>[
      'Lie on your back, arms up, knees bent at a right angle over your hips.',
      'Lower one arm overhead and the opposite leg towards the floor.',
      'Only go as low as your lower back stays pressed down.',
      'Return and switch sides.',
    ],
  ),
  HomeVariant(
    id: 'bird-dog',
    name: 'Bird dog',
    reps: '6–12',
    perSide: true,
    cue: 'Reach long, hips level; alternate sides.',
    figure: 'birdDog',
    howTo: <String>[
      'On hands and knees, hands under your shoulders and knees under your hips.',
      'Reach one arm forward and the opposite leg back until both are level.',
      'Keep your hips square to the floor rather than lifting the leg high.',
      'Hold for a breath, return and switch.',
    ],
  ),
  HomeVariant(
    id: 'superman',
    name: 'Superman',
    reps: '8–12',
    cue: 'Lift long, not high; eyes on the floor.',
    figure: 'superman',
    howTo: <String>[
      'Lie face down, arms overhead.',
      'Lift your arms, chest and legs a few centimetres off the floor.',
      'Reach long and keep looking at the floor; cranking your head up strains your neck.',
      'Hold for two or three seconds, then lower.',
    ],
  ),
  HomeVariant(
    id: 'russian-twist',
    name: 'Russian twist',
    reps: '10–20',
    perSide: true,
    cue: 'Turn from your ribs, not just your arms.',
    figure: 'russianTwist',
    howTo: <String>[
      'Sit leaning back with your knees bent, feet up, or down to make it easier.',
      'Hold your hands together in front of your chest.',
      'Turn your chest to bring your hands beside one hip, then the other.',
      'Keep your back long rather than slumping to reach further.',
    ],
  ),
  HomeVariant(
    id: 'bicycle-crunch',
    name: 'Bicycle crunch',
    reps: '10–20',
    perSide: true,
    cue: 'Slow and controlled, elbow to opposite knee.',
    figure: 'bicycleCrunch',
    howTo: <String>[
      'Lie on your back, hands lightly behind your head, shoulders lifted.',
      'Bring one knee in as you turn the opposite elbow towards it, the other leg extending.',
      'Turn your shoulder, not just your elbow, and don’t pull on your neck.',
      'Switch sides in a slow rhythm.',
    ],
  ),
];
