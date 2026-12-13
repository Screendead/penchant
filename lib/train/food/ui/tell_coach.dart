import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/train/coach/chat_page.dart'
    show coachDraftProvider, coachPhotoAskProvider;
import 'package:tracker/train/home/train_place.dart';
import 'package:tracker/train/train_page.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// The Coach place, ready to type ([draft] in the composer), or with
/// [photo] asking for one: Train's home under this page goes there; with
/// none under it, one opens there.
void tellCoach(
  NavigatorState navigator, {
  bool photo = false,
  String draft = '',
}) {
  final ProviderContainer container = ProviderScope.containerOf(
    navigator.context,
    listen: false,
  );
  if (photo) {
    container.read(coachPhotoAskProvider.notifier).request();
  } else {
    container.read(coachDraftProvider.notifier).request(draft);
  }
  container.read(trainPlaceProvider.notifier).go(TrainPlace.coach);
  bool home = false;
  navigator.popUntil((Route<Object?> r) {
    home = TrainPage.isHome(r.settings.name);
    return home || r.isFirst;
  });
  if (!home) {
    unawaited(navigator.pushNamed(TrainPage.routeOf(TrainPlace.coach)));
  }
}
