import 'package:flutter_test/flutter_test.dart';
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
            ...weekSessions(
              week,
              Track.normal,
              equipment: kit,
              cardio: cardio,
            ),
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
}
