import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_activity_history_provider.dart';
import 'package:tracker/train/home/train_place.dart';
import 'package:tracker/train/ui/train_ui.dart';

import 'fakes.dart';

class _At extends TrainPlaceNotifier {
  _At(this.first);

  final TrainPlace first;

  @override
  TrainPlace build() {
    super.build();
    return first;
  }
}

/// What the app's shell (Homepage) reads besides training: the habits and
/// their entries, none by default, and the place it opens at.
List<Override> shellOverrides({
  TrainPlace place = TrainPlace.today,
  List<Vice>? habits,
  List<ViceActivity> Function(DateTime day)? days,
  List<ViceActivity> Function(ViceActivityGraphQuery query)? graph,
}) => <Override>[
  trainPlaceProvider.overrideWith(() => _At(place)),
  ...habitOverrides(habits ?? <Vice>[fakeVice('coffee', name: 'Coffee')]),
  viceActivityDayProvider.overrideWith(
    (Ref ref, DateTime day) => AsyncData<List<ViceActivity>>(
      days?.call(day) ?? const <ViceActivity>[],
    ),
  ),
  viceActivityGraphProvider.overrideWith(
    (Ref ref, ViceActivityGraphQuery query) => AsyncData<List<ViceActivity>>(
      graph?.call(query) ?? const <ViceActivity>[],
    ),
  ),
];
