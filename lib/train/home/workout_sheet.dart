import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/home/home_actions.dart';
import 'package:tracker/train/home/home_providers.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/amount_sheet_frame.dart';

/// One thing the Log button's Workout wedge offers.
typedef WorkoutChoice = ({
  TrainGlyph glyph,
  String title,
  String? detail,
  void Function(TrainActions act) run,
});

/// What can be logged of training now: today's sessions still to do (start,
/// or mark done), an owed one to make up, the movement snack, and, with none
/// planned today, a workout done told to the coach. Each is an action Train's
/// home already has.
List<WorkoutChoice> workoutChoices(TrainHome home, {required bool h24}) {
  final List<ScheduledSession> todays = home.todays;
  final OwedSession? owed = home.owed
      .where((OwedSession o) => o.entry.snapshot != null)
      .firstOrNull;
  return <WorkoutChoice>[
    for (final ScheduledSession s in todays) ...<WorkoutChoice>[
      (
        glyph: TrainGlyph.play,
        title: 'Start ${s.plan.title}',
        detail: <String>[
          formatTime(s.at, alwaysUse24HourFormat: h24),
          '${s.plan.minutes} min',
        ].join(' · '),
        run: (TrainActions act) => unawaited(act.start(s)),
      ),
      (
        glyph: TrainGlyph.flag,
        title: WorkoutSheet.markDone(s.plan.title),
        detail: WorkoutSheet.markDoneDetail,
        run: (TrainActions act) => unawaited(act.logWithoutPlayer(s)),
      ),
    ],
    if (owed != null)
      (
        glyph: TrainGlyph.moon,
        title: 'Make up ${owed.title ?? 'a session'}',
        detail: 'Owed from ${formatWeekdayShort(owed.ref.day)}',
        run: (TrainActions act) => unawaited(act.makeUp(owed)),
      ),
    if (home.snacks > 0)
      (
        glyph: TrainGlyph.bolt,
        title: WorkoutSheet.snack,
        detail: snackSession().title,
        run: (TrainActions act) => unawaited(
          act.start(ScheduledSession(plan: snackSession(), at: clock.now())),
        ),
      ),
    if (todays.isEmpty && home.coachUsable)
      (
        glyph: TrainGlyph.coach,
        title: WorkoutSheet.doneOne,
        detail: WorkoutSheet.doneOneDetail,
        run: (TrainActions act) => act.openCoach(compose: true),
      ),
  ];
}

/// The Workout wedge's sheet: [workoutChoices], or the way to the plan when
/// there is nothing to log.
class WorkoutSheet extends ConsumerWidget {
  const WorkoutSheet({super.key});

  static const String title = 'Workout';
  static String markDone(String session) => 'Mark $session done';
  static const String markDoneDetail = 'Done without the player';
  static const String snack = 'Movement snack';
  static const String doneOne = 'Log a workout done';
  static const String doneOneDetail = 'Tell your coach what you did';
  static const String nothing = 'Nothing to log';
  static const String nothingDetail = 'See your plan';

  /// Opens the sheet; the choice runs with [act], whose page stays.
  static Future<void> show(BuildContext context, TrainActions act) async {
    final WorkoutChoice? chosen = await showModalBottomSheet<WorkoutChoice>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const WorkoutSheet(),
    );
    if (chosen == null || !act.context.mounted) return;
    chosen.run(act);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TrainHome? home = ref.watch(trainHomeProvider).value;
    final List<WorkoutChoice> choices = home == null
        ? const <WorkoutChoice>[]
        : workoutChoices(
            home,
            h24: MediaQuery.alwaysUse24HourFormatOf(context),
          );
    void pick(WorkoutChoice c) => Navigator.of(context).pop(c);
    return AmountSheetFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: DialTypeScale.displayM.copyWith(
                      fontSize: 20,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ),
              SheetCloseButton(
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TrainCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TrainRows(
              children: <Widget>[
                for (final WorkoutChoice c in choices)
                  TrainInboxRow(
                    icon: TrainIcon(c.glyph),
                    title: c.title,
                    detail: c.detail,
                    onTap: () => pick(c),
                  ),
                if (choices.isEmpty)
                  TrainInboxRow(
                    icon: const TrainIcon(TrainGlyph.plan),
                    title: nothing,
                    detail: nothingDetail,
                    onTap: () => pick((
                      glyph: TrainGlyph.plan,
                      title: nothing,
                      detail: null,
                      run: (TrainActions act) => act.go(TrainPlace.training),
                    )),
                  ),
              ],
            ),
          ),
          const SizedBox(height: DialSpace.xs),
        ],
      ),
    );
  }
}
