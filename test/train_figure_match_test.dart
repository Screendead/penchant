import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/figures/exercise_figure.dart';
import 'package:tracker/train/figures/figure_match.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';

Block _block(MenuItem item, CoachMenu menu) => blockForStep(
  item.variantClass == VariantClass.strength
      ? StepSpec(variant: item.id, sets: 3, reps: '8–12')
      : StepSpec(variant: item.id, seconds: 60),
  menu,
);

void main() {
  test('every exercise the coach can put in a plan has its own animation', () {
    final Map<String, (MenuItem, CoachMenu)> everything =
        <String, (MenuItem, CoachMenu)>{
          for (final CardioActivity cardio in CardioActivity.values)
            for (final MenuItem item in coachMenu(
              Equipment.values.toSet(),
              cardio: cardio,
            ).items.values)
              item.id: (
                item,
                coachMenu(Equipment.values.toSet(), cardio: cardio),
              ),
        };
    // Nothing catalogued is left off the menus checked here.
    expect(everything.keys.toSet(), allVariantIds().toSet());
    for (final (MenuItem item, CoachMenu menu) in everything.values) {
      final String? figure = _block(item, menu).figure;
      expect(figureIds, contains(figure), reason: item.id);
      expect(figure, isNot('generic'), reason: item.id);
    }
  });

  test('every drawing the name rules give exists', () {
    for (final String f in figureMatchTargets) {
      expect(figureIds, contains(f), reason: f);
      expect(f, isNot('generic'));
    }
  });

  test('read by id and name alone, each catalogued exercise gets its own '
      'drawing', () {
    // Ids whose words cannot tell them from a kin with another drawing.
    const Map<String, String> kin = <String, String>{
      'step-up': 'stepUp', // drawn on the stairs; read as a step-up on a box
    };
    for (final CardioActivity cardio in CardioActivity.values) {
      final CoachMenu menu = coachMenu(
        Equipment.values.toSet(),
        cardio: cardio,
      );
      for (final MenuItem item in menu.items.values) {
        expect(
          figureForExercise('${item.id} ${item.name}'),
          kin[item.id] ?? _block(item, menu).figure,
          reason: item.id,
        );
      }
    }
  });

  test('an exercise off the catalogue is drawn as the nearest movement', () {
    const Map<String, String?> cases = <String, String?>{
      'Walking lunge': 'reverseLunge',
      'Dumbbell walking lunge': 'reverseLungeDb',
      'Cossack squat': 'squat',
      'Kettlebell front squat': 'frontSquat',
      'Box jump': 'squat',
      'Sumo deadlift': 'deadlift',
      'Trap bar deadlift': 'deadlift',
      'Single-leg RDL': 'oneLegDeadlift',
      'Good morning': 'romanianDeadlift',
      'Kettlebell clean': 'swing',
      'Hammer curl': 'bicepsCurl',
      'Lying hamstring curl': 'legCurlMachine',
      'Nordic curl': 'legCurl',
      'Tricep dips': 'pushUp',
      'Skull crusher': 'tricepsExtension',
      'Dips': 'pushUp',
      'Diamond push-up': 'pushUp',
      'Dumbbell bench press': 'floorPress',
      'Chest fly': 'benchPress',
      'Arnold press': 'overheadPress',
      'Seated shoulder press': 'overheadPress',
      'Pallof press': 'bandPress',
      'Single-arm dumbbell row': 'oneArmRow',
      'Bent-over row': 'row',
      'Inverted row': 'towelRow',
      'Rowing machine': 'rowErg',
      'Dead hang': 'pullUp',
      'Hanging leg raise': 'hollowHold',
      'Sit-ups': 'bicycleCrunch',
      'Cable woodchop': 'russianTwist',
      'Hip abduction machine': 'sideLegRaise',
      'Fire hydrant': 'sideLegRaise',
      'Rear delt fly': 'bandPullApart',
      "Farmer's carry": 'walk',
      'Incline walk': 'briskWalk',
      'Hike': 'briskWalk',
      'Jog': 'run',
      'Treadmill intervals': 'run',
      'Spin class': 'cycle',
      'Front crawl': 'swim',
      'Double unders': 'skipRope',
      'Star jumps': 'jumpingJack',
      'Couch stretch': 'hipFlexorStretch',
      'Thread the needle': 'openBook',
      'Pigeon pose': 'stretch',
      'Yoga flow': 'stretch',
      'Leg swings': 'legSwings',
      'Box breathing': 'breathe',
      'Juggling': null,
    };
    cases.forEach((String words, String? figure) {
      expect(figureForExercise(words), figure, reason: words);
    });
  });

  test('a stored step this build has no entry for is drawn from its words, '
      'and keeps its id', () {
    final CoachMenu menu = coachMenu(Equipment.values.toSet());
    final Block lift = blockForStep(
      const StepSpec(
        variant: 'sumo-deadlift-bb',
        name: 'Sumo deadlift',
        sets: 3,
        reps: '5',
      ),
      menu,
    );
    expect(lift.figure, 'deadlift');
    expect(lift.variant, 'sumo-deadlift-bb');
    final Block timed = blockForStep(
      const StepSpec(variant: 'rucking', name: 'Ruck', seconds: 600),
      menu,
    );
    expect(timed.figure, 'briskWalk');
    expect(
      blockForStep(
        const StepSpec(variant: 'x1', name: 'Juggling', seconds: 60),
        menu,
      ).figure,
      isNull,
    );
  });
}
