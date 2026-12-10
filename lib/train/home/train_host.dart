import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/providers/insights_provider.dart'
    show askHealthAgainOnce;
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/messages.dart' show CoachTrigger;
import 'package:tracker/train/coach/proactive.dart';
import 'package:tracker/train/debrief/debrief_ask.dart'
    show debriefLeftForProvider;
import 'package:tracker/train/home/home_actions.dart';
import 'package:tracker/train/home/train_place.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/award_moment.dart';
import 'package:tracker/train/train_notices.dart';
import 'package:tracker/train/train_watch.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// What training asks of the app's shell whichever place shows: a notice's
/// tap answered, a medal's moment shown, the place a debrief was left for,
/// and the coach's open.
class TrainHost extends ConsumerStatefulWidget {
  const TrainHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<TrainHost> createState() => _TrainHostState();
}

class _TrainHostState extends ConsumerState<TrainHost> {
  ModalRoute<Object?>? _route;
  bool _awarding = false;

  // The coach's open may start a turn, which sends what the coach is sent,
  // and Health's sheet interrupts: both wait for a place of training (Plan,
  // Progress or Coach) to be in front, never the app's launch into Today.
  // Each visit from Today is one open.
  bool _coachOpened = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    _openCoachWhenInFront();
  }

  @override
  void initState() {
    super.initState();
    ref.listenManual<String?>(
      pendingTrainCheckProvider,
      (_, _) => _answerPendingCheck(),
      fireImmediately: true,
    );
    // The answer waits for the logs and the journal key, which may load
    // after the tap.
    ref.listenManual(sessionLogsProvider, (_, _) => _answerPendingCheck());
    ref.listenManual(sealerProvider, (_, _) => _answerPendingCheck());
    ref.listenManual<TrainPlace>(
      trainPlaceProvider,
      (_, _) => _openCoachWhenInFront(),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(trainWatchProvider.notifier).refreshCompleted());
      }
    });
    ref.listenManual<TrainPlace?>(debriefLeftForProvider, (_, TrainPlace? to) {
      if (to == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(debriefLeftForProvider.notifier).clear();
        ref.read(trainPlaceProvider.notifier).go(to);
      });
    }, fireImmediately: true);
    ref.listenManual<CoachTrigger?>(
      pendingCoachOpenProvider,
      (_, _) => _openPendingCoach(),
      fireImmediately: true,
    );
    ref.listenManual(
      awardQueueProvider,
      (_, _) => WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(_showAwards()),
      ),
      fireImmediately: true,
    );
  }

  void _openCoachWhenInFront() {
    if (ref.read(trainPlaceProvider) == TrainPlace.today) {
      _coachOpened = false;
      return;
    }
    if (_coachOpened || !(_route?.isCurrent ?? true)) return;
    _coachOpened = true;
    unawaited(ref.read(proactiveCoachProvider.notifier).open());
  }

  // A tap on a coach notice: the Coach place, and the turn it asks for.
  void _openPendingCoach() {
    if (ref.read(pendingCoachOpenProvider) == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final CoachTrigger? trigger = ref.read(pendingCoachOpenProvider);
      if (!mounted || trigger == null) return;
      ref.read(pendingCoachOpenProvider.notifier).clear();
      // The tapped turn is this visit's open.
      _coachOpened = true;
      showPlace(Navigator.of(context), ref, TrainPlace.coach);
      unawaited(
        ref.read(proactiveCoachProvider.notifier).open(tapped: trigger),
      );
    });
  }

  // One at a time, over whichever page is on top.
  Future<void> _showAwards() async {
    if (_awarding) return;
    _awarding = true;
    try {
      while (mounted) {
        final AwardMomentData? next = ref
            .read(awardQueueProvider.notifier)
            .take();
        if (next == null) break;
        await showAwardMoment(context, next);
      }
    } finally {
      _awarding = false;
    }
  }

  // A tap on the next-morning notification. After the frame, as it may fire
  // while the page builds.
  void _answerPendingCheck() {
    if (ref.read(pendingTrainCheckProvider) == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final String? id = ref.read(pendingTrainCheckProvider);
      final List<SessionLog>? logs = ref.read(sessionLogsProvider).value;
      if (!mounted ||
          id == null ||
          logs == null ||
          !ref.read(trackerWritesProvider).canCreate) {
        return;
      }
      final PendingTrainCheck pending = ref.read(
        pendingTrainCheckProvider.notifier,
      );
      pending.clear();
      if (pending.answered(id)) return;
      for (final SessionLog log in logs) {
        if (log.id == id && log.feltNextDay == null) {
          ref.read(trainPlaceProvider.notifier).go(TrainPlace.today);
          unawaited(TrainActions(ref, context).askNextDay(log));
          return;
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(trainPlaceProvider) != TrainPlace.today) {
      askHealthAgainOnce(ref, context);
    }
    return widget.child;
  }
}
