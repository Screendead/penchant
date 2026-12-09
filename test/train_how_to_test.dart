import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/figures/exercise_figure.dart';
import 'package:tracker/train/loads.dart';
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

  test('with a gym the coach’s menu holds its lifts, each served with its '
      'drawing, steps and load', () {
    // Every kit but the gym: no table id is also a gym one.
    final CoachMenu home = coachMenu(<Equipment>{
      for (final Equipment e in Equipment.values)
        if (e != Equipment.gym) e,
    });
    final CoachMenu gym = coachMenu(<Equipment>{Equipment.gym});
    for (final GymVariant v in gymVariants) {
      expect(home[v.id], isNull, reason: v.id);
      expect(gym[v.id]!.load, v.load, reason: v.id);
      final Block b = blockForStep(
        StepSpec(variant: v.id, sets: 3, reps: v.reps, kg: 40),
        gym,
      );
      expect(b.figure, v.figure, reason: v.id);
      expect(b.howTo, v.howTo, reason: v.id);
      expect(b.cue, v.cue, reason: v.id);
      expect(b.needs, <Equipment>{Equipment.gym}, reason: v.id);
      expect(b.load, v.load, reason: v.id);
      expect(b.kg, 40, reason: v.id);
    }
  });

  test('every weighted exercise says how it is loaded; bodyweight, bands '
      'and timed steps take no load', () {
    final CoachMenu menu = coachMenu(Equipment.values.toSet());
    // functions/coach_talk.js takes a menu of at most 120.
    expect(menu.items.length, lessThanOrEqualTo(120));
    for (final MenuItem item in menu.items.values) {
      final bool weighted = item.needs.any(
        (Equipment e) =>
            e == Equipment.dumbbells ||
            e == Equipment.kettlebell ||
            e == Equipment.gym,
      );
      expect(item.load != null, weighted, reason: item.id);
      if (item.needs.contains(Equipment.kettlebell)) {
        expect(item.load, LoadKind.kb, reason: item.id);
      }
      if (item.needs.contains(Equipment.dumbbells)) {
        expect(item.load, anyOf(LoadKind.db, LoadKind.db2), reason: item.id);
      }
    }
  });

  test('the table’s warm-up and stretch are sequences of moves that add up '
      'to their step, each drawn and on every menu', () {
    final CoachMenu bare = coachMenu(const <Equipment>{});
    int sequences = 0;
    for (int week = 1; week <= 12; week++) {
      for (final SessionPlan plan in weekSessions(
        week,
        equipment: const <Equipment>{},
        cardio: CardioActivity.walking,
      )) {
        for (final Block b in <Block>[
          ...plan.warmup,
          for (final BlockGroup g in plan.groups) ...g.blocks,
          ...plan.cooldown,
        ]) {
          if (b.moves.isEmpty) continue;
          sequences++;
          expect(b.moves.length, inInclusiveRange(2, 8), reason: plan.key);
          expect(
            b.moves.fold(
              Duration.zero,
              (Duration d, BlockMove m) => d + m.duration,
            ),
            b.duration,
            reason: plan.key,
          );
          for (final BlockMove m in b.moves) {
            expect(bare[m.variant], isNotNull, reason: m.variant);
            expect(figureIds, contains(m.figure), reason: m.variant);
            expect(m.cue, isNotNull, reason: m.variant);
            expect(m.duration.inSeconds, inInclusiveRange(10, 600));
          }
        }
        // And they survive the snapshot a log and the coach are given.
        final SessionSnapshot? snap = snapshotOf(plan);
        if (snap == null) continue;
        expect(checkSession(snap.spec, bare), isNull, reason: plan.key);
        final SessionPlan back = planFromSnapshot(snap, bare);
        final List<Block> was = <Block>[
          ...plan.warmup,
          for (final BlockGroup g in plan.groups) ...g.blocks,
          ...plan.cooldown,
        ];
        final List<Block> now = <Block>[
          ...back.warmup,
          for (final BlockGroup g in back.groups) ...g.blocks,
          ...back.cooldown,
        ];
        for (int i = 0; i < was.length; i++) {
          expect(
            now[i].moves.map((BlockMove m) => (m.variant, m.duration)),
            was[i].moves.map((BlockMove m) => (m.variant, m.duration)),
            reason: plan.key,
          );
        }
      }
    }
    expect(sequences, greaterThan(12));
  });
}
