import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/providers/insights_provider.dart'
    show askHealthAgainOnce;
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/coach_place.dart';
import 'package:tracker/train/coach/messages.dart' show CoachTrigger;
import 'package:tracker/train/coach/proactive.dart';
import 'package:tracker/train/debrief/debrief_ask.dart'
    show debriefLeftForProvider;
import 'package:tracker/train/home/home_actions.dart';
import 'package:tracker/train/home/home_providers.dart';
import 'package:tracker/train/home/plan_place.dart';
import 'package:tracker/train/home/today_place.dart';
import 'package:tracker/train/home/train_place.dart';
import 'package:tracker/train/home/train_shell.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/progress/progress_place.dart';
import 'package:tracker/train/rewards/award_moment.dart';
import 'package:tracker/train/settings/train_settings_page.dart';
import 'package:tracker/train/train_notices.dart';
import 'package:tracker/train/train_watch.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// Train's home: one page that holds the place being shown (Today, Plan,
/// Progress, Coach), remembered while the app runs. Each place draws itself
/// inside the shell it is handed; settings are behind the gear.
///
/// There is one home on the navigator at a time. A route that asks for a
/// place while a home is already open moves that home to the place and
/// takes itself off the stack.
class TrainPage extends ConsumerStatefulWidget {
  const TrainPage({super.key, this.place});

  /// The place to open at; null keeps the one last shown.
  final TrainPlace? place;

  static const String route = '/train';
  static const String settingsRoute = '/train/settings';
  static const String title = 'Train';

  /// The route that opens the home at [place].
  static String routeOf(TrainPlace place) => switch (place) {
    TrainPlace.today => route,
    TrainPlace.plan => '/train/plan',
    TrainPlace.progress => '/train/progress',
    TrainPlace.coach => '/train/coach',
  };

  /// Whether a route of this name shows the home.
  static bool isHome(String? name) =>
      TrainPlace.values.any((TrainPlace p) => routeOf(p) == name);

  @override
  ConsumerState<TrainPage> createState() => _TrainPageState();
}

class _TrainPageState extends ConsumerState<TrainPage> {
  // The home whose route is on the navigator, for a second one to defer to.
  static _TrainPageState? _open;

  ModalRoute<Object?>? _route;
  NavigatorState? _navigator;
  bool _started = false;
  bool _second = false;

  // The place asked for, until the provider holds it (a provider cannot be
  // set while the tree builds).
  TrainPlace? _asked;
  bool _awarding = false;

  // The coach's open waits until this home is the page in front, so that it
  // never starts a turn under a debrief or a session.
  bool _coachOpened = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
    _navigator = Navigator.maybeOf(context);
    if (_started) {
      if (!_second) _openCoachWhenInFront();
      return;
    }
    _started = true;
    final _TrainPageState? open = _open;
    // A home that was popped, or whose navigator was replaced, may not be
    // disposed yet; it is no longer the one to defer to.
    _second =
        open != null &&
        open != this &&
        open.mounted &&
        identical(open._navigator, _navigator) &&
        (open._route?.isActive ?? true);
    _asked = widget.place;
    if (_second) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _deferToOpen());
      return;
    }
    _open = this;
    _listen();
  }

  void _deferToOpen() {
    if (!mounted) return;
    if (_asked case final TrainPlace place) {
      ref.read(trainPlaceProvider.notifier).go(place);
    }
    final ModalRoute<Object?>? route = _route;
    if (route != null && route.isActive) {
      Navigator.of(context).removeRoute(route);
    }
  }

  void _listen() {
    ref.listenManual<String?>(
      pendingTrainCheckProvider,
      (_, _) => _answerPendingCheck(),
      fireImmediately: true,
    );
    // The answer waits for the logs and the journal key, which may load
    // after the tap.
    ref.listenManual(sessionLogsProvider, (_, _) => _answerPendingCheck());
    ref.listenManual(sealerProvider, (_, _) => _answerPendingCheck());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_asked case final TrainPlace place) {
        ref.read(trainPlaceProvider.notifier).go(place);
        setState(() => _asked = null);
      }
      unawaited(ref.read(trainWatchProvider.notifier).refreshCompleted());
      _openCoachWhenInFront();
    });
    // A debrief closed over the home: the place it was left for.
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
    if (_coachOpened || !(_route?.isCurrent ?? true)) return;
    _coachOpened = true;
    unawaited(ref.read(proactiveCoachProvider.notifier).open());
  }

  @override
  void didUpdateWidget(TrainPage old) {
    super.didUpdateWidget(old);
    final TrainPlace? place = widget.place;
    if (place != null && place != old.place && !_second) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(trainPlaceProvider.notifier).go(place);
      });
    }
  }

  @override
  void dispose() {
    if (_open == this) _open = null;
    super.dispose();
  }

  // A tap on a coach notice: the Coach place, and the turn it asks for.
  void _openPendingCoach() {
    if (ref.read(pendingCoachOpenProvider) == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final CoachTrigger? trigger = ref.read(pendingCoachOpenProvider);
      if (!mounted || trigger == null) return;
      ref.read(pendingCoachOpenProvider.notifier).clear();
      Navigator.of(
        context,
      ).popUntil((Route<dynamic> r) => r == _route || r.isFirst);
      TrainActions(ref, context).openCoach(tapped: trigger);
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

  void _settings() => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: TrainPage.settingsRoute),
        builder: (BuildContext context) => const TrainSettingsPage(),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_second) return const SizedBox.shrink();
    askHealthAgainOnce(ref, context);
    final TrainPlace place = _asked ?? ref.watch(trainPlaceProvider);
    final int waiting = ref.watch(
      trainHomeProvider.select(
        (AsyncValue<TrainHome?> home) => home.value?.waiting.length ?? 0,
      ),
    );
    final TrainShell shell = TrainShell(
      onPlace: (TrainPlace p) => ref.read(trainPlaceProvider.notifier).go(p),
      onSettings: _settings,
      waiting: <TrainPlace, int>{if (waiting > 0) TrainPlace.today: waiting},
      onBack: (_route?.canPop ?? false)
          ? () => unawaited(Navigator.of(context).maybePop())
          : null,
    );
    return switch (place) {
      TrainPlace.today => TodayPlace(shell: shell),
      TrainPlace.plan => PlanPlace(shell: shell),
      TrainPlace.progress => ProgressPlace(shell: shell),
      TrainPlace.coach => CoachPlace(shell: shell),
    };
  }
}
