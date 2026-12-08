import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/figures/exercise_figure.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';

// Every block the programme can serve has a drawing and steps for the
// session player: each week up to where the cycle repeats, every kit, every
// cardio activity, and the snacks.
void main() {
  test('every block has a figure and how-to steps', () {
    final List<Set<Equipment>> kits = <Set<Equipment>>[
      for (int mask = 0; mask < 1 << Equipment.values.length; mask++)
        <Equipment>{
          for (int i = 0; i < Equipment.values.length; i++)
            if (mask & (1 << i) != 0) Equipment.values[i],
        },
    ];
    final List<SessionPlan> plans = <SessionPlan>[
      snackSession(),
      stairSnackSession(),
      for (int week = 1; week <= 20; week++)
        for (final Set<Equipment> kit in kits)
          for (final CardioActivity cardio in CardioActivity.values)
            ...weekSessions(week, equipment: kit, cardio: cardio),
    ];
    int blocks = 0;
    for (final SessionPlan plan in plans) {
      for (final Block b in <Block>[
        ...plan.warmup,
        for (final BlockGroup g in plan.groups) ...g.blocks,
        ...plan.cooldown,
      ]) {
        blocks++;
        expect(figureIds, contains(b.figure), reason: '${plan.key} ${b.name}');
        expect(b.howTo, isNotEmpty, reason: '${plan.key} ${b.name}');
        expect(b.howTo.length, lessThanOrEqualTo(4), reason: b.name);
        for (final String line in b.howTo) {
          expect(line.trim(), isNotEmpty, reason: b.name);
        }
      }
    }
    expect(blocks, greaterThan(1000));
  });

  test('every gym variant has a lasting id, a figure and how-to steps', () {
    expect(gymVariants.map((GymVariant v) => v.id).toSet(), hasLength(17));
    for (final GymVariant v in gymVariants) {
      expect(variantIdPattern.hasMatch(v.id), isTrue, reason: v.id);
      expect(v.id.length, lessThanOrEqualTo(variantIdMax), reason: v.id);
      expect(figureIds, contains(v.figure), reason: v.id);
      expect(repsInBounds(v.reps), isTrue, reason: v.id);
      expect(v.howTo.length, inInclusiveRange(2, 4), reason: v.id);
      for (final String line in v.howTo) {
        expect(line.trim(), isNotEmpty, reason: v.id);
      }
      expect(v.cue.trim(), isNotEmpty, reason: v.id);
      expect(v.menuItem.needs, <Equipment>{Equipment.gym}, reason: v.id);
      expect(gymVariant(v.id), same(v));
    }
    expect(gymVariantsFor(<Equipment>{Equipment.dumbbells}), isEmpty);
    expect(gymVariantsFor(<Equipment>{Equipment.gym}), gymVariants);
  });

  test('the gym ids never change once shipped', () {
    expect(gymVariants.map((GymVariant v) => v.id), <String>[
      'back-squat-bb',
      'front-squat-bb',
      'deadlift-bb',
      'romanian-deadlift-bb',
      'bench-press-bb',
      'incline-press-db',
      'overhead-press-bb',
      'row-bb',
      'lat-pulldown',
      'cable-row',
      'leg-press',
      'leg-curl-machine',
      'leg-extension',
      'face-pull',
      'hip-thrust-bb',
      'bulgarian-split-squat-db',
      'pull-up-assisted',
    ]);
  });
}
