// The gym exercises the coach may program for someone whose kit includes
// Equipment.gym (docs/fitness/coach-contract.md, "Variant ids and the menu").
// The table programme never serves them: evidence.md names home exercises
// only, so their rep ranges and choice are judgement, inside the contract's
// bounds. Cardio machines need nothing here: the cardio ids cover them.

import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';

class GymVariant {
  const GymVariant({
    required this.id,
    required this.name,
    required this.reps,
    required this.cue,
    required this.figure,
    required this.howTo,
    required this.load,
    this.perSide = false,
    this.restSec = 90,
  });

  /// Stable forever once shipped (`variantIdPattern`).
  final String id;
  final String name;

  /// The default range when the coach gives none.
  final String reps;
  final String cue;

  /// One of `figureIds`.
  final String figure;
  final List<String> howTo;
  final bool perSide;

  /// What it is loaded with: the bar and its plates, a dumbbell in each
  /// hand, or a machine's or cable's stack.
  final LoadKind load;

  /// The rest between sets when the coach gives none: three minutes for the
  /// heavy barbell lifts, a minute and a half otherwise.
  final int restSec;

  Set<Equipment> get needs => const <Equipment>{Equipment.gym};

  MenuItem get menuItem => MenuItem(
    id: id,
    name: name,
    variantClass: VariantClass.strength,
    needs: needs,
    perSide: perSide,
    load: load,
  );
}

/// The gym variants [kit] allows: all of them with a gym, else none.
List<GymVariant> gymVariantsFor(Set<Equipment> kit) =>
    kit.contains(Equipment.gym) ? gymVariants : const <GymVariant>[];

GymVariant? gymVariant(String id) {
  for (final GymVariant v in gymVariants) {
    if (v.id == id) return v;
  }
  return null;
}

const List<GymVariant> gymVariants = <GymVariant>[
  GymVariant(
    id: 'back-squat-bb',
    load: LoadKind.bar,
    restSec: 180,
    name: 'Back squat',
    reps: '5–10',
    cue: 'Bar on your upper back in the rack; sit down between your heels.',
    figure: 'backSquat',
    howTo: <String>[
      'Set the bar in the rack at shoulder height, step under it and rest it across your upper back, hands just outside your shoulders.',
      'Stand it up, take two steps back, feet a little wider than your hips, toes slightly out.',
      'Brace your stomach, then sit down between your heels until your thighs are at least level with the floor.',
      'Drive up through your whole foot, chest up; set the safety bars just below your lowest point.',
    ],
  ),
  GymVariant(
    id: 'front-squat-bb',
    load: LoadKind.bar,
    restSec: 180,
    name: 'Front squat',
    reps: '5–10',
    cue: 'Bar across the front of your shoulders, elbows high.',
    figure: 'frontSquat',
    howTo: <String>[
      'Rest the bar across the front of your shoulders, fingertips under it outside your shoulders, elbows pointing forward and high.',
      'Feet a little wider than your hips, toes slightly out.',
      'Sit straight down, body upright, until your thighs are at least level with the floor.',
      'Keep your elbows up as you drive back up; set the safety bars just below your lowest point.',
    ],
  ),
  GymVariant(
    id: 'deadlift-bb',
    load: LoadKind.bar,
    restSec: 180,
    name: 'Deadlift',
    reps: '3–8',
    cue: 'Bar over the middle of your feet; push the floor away, back flat.',
    figure: 'deadlift',
    howTo: <String>[
      'Stand with the bar over the middle of your feet, hip-width apart; grip it just outside your legs.',
      'Bend your knees until your shins touch the bar, chest up, back flat, arms straight.',
      'Brace, then push the floor away, keeping the bar against your legs until you stand tall.',
      'Lower it the same way, hips back first, and reset before each rep.',
    ],
  ),
  GymVariant(
    id: 'romanian-deadlift-bb',
    load: LoadKind.bar,
    name: 'Romanian deadlift',
    reps: '6–12',
    cue: 'Bar against your thighs; hips back, back flat, knees soft.',
    figure: 'romanianDeadliftBar',
    howTo: <String>[
      'Stand tall holding the bar at your thighs, hands just outside your legs, knees soft.',
      'Push your hips back and slide the bar down your thighs, back flat.',
      'Stop at a strong stretch in the backs of your thighs, usually just below the knee.',
      'Drive your hips forward to stand tall; breathe out at the top.',
    ],
  ),
  GymVariant(
    id: 'bench-press-bb',
    load: LoadKind.bar,
    restSec: 180,
    name: 'Bench press',
    reps: '5–10',
    cue: 'Shoulder blades squeezed; lower the bar to your lower chest.',
    figure: 'benchPress',
    howTo: <String>[
      'Lie on the bench with your eyes under the bar, feet flat on the floor, shoulder blades squeezed together.',
      'Grip a little wider than your shoulders and lift the bar out over your chest, arms straight.',
      'Lower it to your lower chest, elbows about 45° from your sides, then press back up.',
      'Set the safety bars, or have someone spot you, when you go heavy.',
    ],
  ),
  GymVariant(
    id: 'incline-press-db',
    load: LoadKind.db2,
    name: 'Incline dumbbell press',
    reps: '8–12',
    cue: 'Bench at about 30°; press up over your upper chest.',
    figure: 'inclinePress',
    howTo: <String>[
      'Set the bench back to about 30° and sit with a dumbbell on each thigh.',
      'Lie back, bringing the dumbbells to the sides of your upper chest, feet flat.',
      'Press them up until your arms are straight over your upper chest, then lower slowly.',
      'Breathe out as you press; elbows about 45° from your sides.',
    ],
  ),
  GymVariant(
    id: 'overhead-press-bb',
    load: LoadKind.bar,
    restSec: 180,
    name: 'Overhead press',
    reps: '5–10',
    cue: 'Bar from your shoulders to straight overhead; ribs down.',
    figure: 'overheadPressBar',
    howTo: <String>[
      'Take the bar from the rack at your collarbones, hands just wider than your shoulders, elbows a little forward.',
      'Squeeze your glutes and brace so your ribs stay down.',
      'Press straight up, moving your head back out of the way, then through once the bar passes your forehead.',
      'Finish with your arms straight and the bar over your midfoot; lower under control.',
    ],
  ),
  GymVariant(
    id: 'row-bb',
    load: LoadKind.bar,
    name: 'Barbell row',
    reps: '6–12',
    cue: 'Hinged forward, back flat; pull the bar to your stomach.',
    figure: 'rowBar',
    howTo: <String>[
      'Hold the bar with hands just wider than your shoulders, knees soft.',
      'Hinge forward until your body is well inclined, back flat, the bar hanging below your shoulders.',
      'Pull it to your stomach, squeezing your shoulder blades, then lower to straight arms.',
      'Keep your body still: if you have to swing, go lighter.',
    ],
  ),
  GymVariant(
    id: 'lat-pulldown',
    load: LoadKind.machine,
    name: 'Lat pulldown',
    reps: '8–15',
    cue: 'Lean back a little; pull the bar to your upper chest.',
    figure: 'latPulldown',
    howTo: <String>[
      'Set the knee pad so your thighs are held down, and grip the bar a little wider than your shoulders.',
      'Sit with your arms straight overhead and lean back a little.',
      'Draw your shoulder blades down and pull the bar to your upper chest, elbows down to your sides.',
      'Let it rise slowly until your arms are straight again.',
    ],
  ),
  GymVariant(
    id: 'cable-row',
    load: LoadKind.machine,
    name: 'Seated cable row',
    reps: '8–15',
    cue: 'Sit tall; pull the handle to your stomach, elbows close.',
    figure: 'cableRow',
    howTo: <String>[
      'Sit with your feet on the platform, knees soft, holding the handle with straight arms.',
      'Sit tall, then pull the handle to your stomach, elbows close to your sides.',
      'Squeeze your shoulder blades together for a moment.',
      'Let your arms straighten slowly without rounding your back.',
    ],
  ),
  GymVariant(
    id: 'leg-press',
    load: LoadKind.machine,
    name: 'Leg press',
    reps: '8–15',
    cue: 'Feet hip-width on the plate; lower until your knees are well bent.',
    figure: 'legPress',
    howTo: <String>[
      'Sit with your back and hips flat on the pad, feet hip-width in the middle of the plate.',
      'Push the plate up and release the safety handles.',
      'Lower until your knees are well bent, without your lower back lifting off the pad.',
      'Press back up through your whole foot, stopping just short of locking your knees.',
    ],
  ),
  GymVariant(
    id: 'leg-curl-machine',
    load: LoadKind.machine,
    name: 'Machine leg curl',
    reps: '10–15',
    cue: 'Pad just above your heels; curl it down and back.',
    figure: 'legCurlMachine',
    howTo: <String>[
      'Set the seat so your knees line up with the machine’s pivot, the pad just above your heels.',
      'Lower the thigh pad onto your legs and hold the handles.',
      'Curl the pad down and back as far as it goes, then return slowly.',
    ],
  ),
  GymVariant(
    id: 'leg-extension',
    load: LoadKind.machine,
    name: 'Leg extension',
    reps: '10–15',
    cue: 'Pad on your lower shins; straighten your legs, lower slowly.',
    figure: 'legExtension',
    howTo: <String>[
      'Set the seat so your knees line up with the machine’s pivot, the pad on your lower shins.',
      'Hold the handles and straighten your legs until they are level.',
      'Squeeze for a second at the top, then lower slowly.',
    ],
  ),
  GymVariant(
    id: 'face-pull',
    load: LoadKind.machine,
    name: 'Face pull',
    reps: '12–20',
    cue: 'Rope at head height; pull it to your face, elbows high.',
    figure: 'facePull',
    howTo: <String>[
      'Set a rope on the cable at head height and hold an end in each hand, thumbs towards you.',
      'Step back until the cable is taut, arms straight in front of you.',
      'Pull the rope towards your face, hands apart and elbows high, until your hands are beside your ears.',
      'Return slowly.',
    ],
  ),
  GymVariant(
    id: 'hip-thrust-bb',
    load: LoadKind.bar,
    name: 'Hip thrust',
    reps: '8–12',
    cue: 'Upper back on the bench, bar on your hips; drive them up.',
    figure: 'hipThrustBar',
    howTo: <String>[
      'Sit with your upper back against the side of a bench, a padded bar across your hips.',
      'Feet flat and hip-width, so your shins are upright at the top.',
      'Drive through your heels to lift your hips until you are straight from shoulders to knees.',
      'Squeeze your glutes for a second, chin tucked, then lower under control.',
    ],
  ),
  GymVariant(
    id: 'bulgarian-split-squat-db',
    load: LoadKind.db2,
    name: 'Bulgarian split squat',
    reps: '8–12',
    perSide: true,
    cue: 'Back foot on the bench, a dumbbell in each hand.',
    figure: 'splitSquat',
    howTo: <String>[
      'Stand a long stride in front of a bench and rest the top of your back foot on it, a dumbbell in each hand.',
      'Lower straight down until your back knee nearly touches the floor.',
      'Front knee over the middle of your foot, most of your weight on the front leg.',
      'Drive up through the front heel; finish one side, then switch.',
    ],
  ),
  GymVariant(
    id: 'pull-up-assisted',
    load: LoadKind.machine,
    name: 'Assisted pull-up',
    reps: '5–12',
    cue: 'On the assisted machine; less help as you get stronger.',
    figure: 'assistedPullUp',
    howTo: <String>[
      'Set the assistance weight, kneel on the pad and grip the bar just wider than your shoulders.',
      'Hang with your arms straight, then draw your shoulder blades down.',
      'Pull until your chin clears the bar, then lower all the way under control.',
      'Take less assistance as the top of the range gets easy.',
    ],
  ),
];
