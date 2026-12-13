import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/train/food/ui/food_page.dart';
import 'package:tracker/train/home/train_place.dart';
import 'package:tracker/train/settings/train_settings_page.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// The routes of the app's four places. The places live in the shell under
/// every page (`Homepage`), so a route that names one hands it over and
/// takes itself off the stack.
class TrainPage extends ConsumerStatefulWidget {
  const TrainPage({super.key, this.place = TrainPlace.today, this.view});

  final TrainPlace place;

  /// The Training place's view to show; as it was without one.
  final TrainingView? view;

  static const String route = '/train';
  static const String settingsRoute = '/train/settings';

  static String routeOf(TrainPlace place) => switch (place) {
    TrainPlace.today => route,
    TrainPlace.training => '/train/plan',
    TrainPlace.food => FoodPage.route,
    TrainPlace.coach => '/train/coach',
  };

  /// Whether a route of this name holds the places: the shell's own.
  static bool isHome(String? name) => name == Navigator.defaultRouteName;

  /// Draws nothing over the shell for the frame it is there.
  static Route<void> handOver(RouteSettings settings, TrainPage page) =>
      PageRouteBuilder<void>(
        settings: settings,
        opaque: false,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => page,
      );

  static void openSettings(BuildContext context) => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: settingsRoute),
        builder: (BuildContext context) => const TrainSettingsPage(),
      ),
    ),
  );

  @override
  ConsumerState<TrainPage> createState() => _TrainPageState();
}

class _TrainPageState extends ConsumerState<TrainPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final NavigatorState navigator = Navigator.of(context);
      final ModalRoute<Object?>? route = ModalRoute.of(context);
      if (widget.view case final TrainingView view) {
        ref.read(trainingViewProvider.notifier).show(view);
      }
      showPlace(navigator, ref, widget.place);
      if (route != null && route.isActive && !route.isFirst) {
        navigator.removeRoute(route);
      }
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
