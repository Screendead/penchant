// Each change Train's settings make to the profile, as a pure function, so
// a test can check that every one changes its own field and nothing else.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/intake/intake_edits.dart';
import 'package:tracker/train/intake/intake_page.dart' show IntakePage;
import 'package:tracker/train/intake/intake_store.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/loads_draft.dart';
import 'package:tracker/train/train_setup.dart'
    show TrainSettings, saveTrainingProfile;

/// One change to a profile.
typedef ProfileEdit = TrainingProfile Function(TrainingProfile profile);

ProfileEdit withWeekdays(Set<int> days) =>
    (TrainingProfile p) => p.copyWith(weekdays: <int>{...days});

ProfileEdit withTrainAt(int minute) =>
    (TrainingProfile p) => p.copyWith(trainAtMinute: minute);

ProfileEdit withNotify(bool on) =>
    (TrainingProfile p) => p.copyWith(notify: on);

ProfileEdit withCardio(CardioActivity cardio) =>
    (TrainingProfile p) => p.copyWith(cardio: cardio);

ProfileEdit withPounds(bool on) =>
    (TrainingProfile p) => p.copyWith(liftsInPounds: on);

/// [kit] added to what the person has, or taken away; a rack stays stored,
/// so the loads editor reopens as it was left.
ProfileEdit withKit(Equipment kit, bool have) =>
    (TrainingProfile p) => p.copyWith(
      equipment: have
          ? <Equipment>{...p.equipment, kit}
          : (<Equipment>{...p.equipment}..remove(kit)),
    );

/// [which]'s rack set, or cleared to any load when [rack] is null; saving a
/// rack also puts the kit in what the person has.
ProfileEdit withLoads(Equipment which, Rack? rack) =>
    (TrainingProfile p) => p.copyWith(
      kit: withRack(p.kit, which, rack),
      equipment: rack == null ? null : <Equipment>{...p.equipment, which},
    );

/// Year of birth and weight; a weight of null clears it, which copyWith
/// cannot.
ProfileEdit withAbout(int birthYear, double? bodyKg) =>
    (TrainingProfile p) => TrainSettings(
      birthYear: birthYear,
      bodyKg: bodyKg,
      trainAtMinute: p.trainAtMinute,
      weekdays: p.weekdays,
      equipment: p.equipment,
      cardio: p.cardio,
      notify: p.notify,
    ).applyTo(p);

/// Sharing Health with the coach, on under the current words.
ProfileEdit withHealth(bool on) =>
    (TrainingProfile p) => on
    ? p.copyWith(coachSeesHealth: true, coachHealthSeen: coachHealthWords)
    : p.copyWith(coachSeesHealth: false);

/// Saves [edit] of the profile as it is now, not as it was when the page
/// opened; false when there is none or it could not be sent.
Future<bool> saveProfileEdit(
  WidgetRef ref,
  ScaffoldMessengerState messenger,
  ProfileEdit edit,
) async {
  final TrainingProfile? now = ref.read(trainingProfileProvider).value;
  if (now == null) return false;
  return saveTrainingProfile(ref, messenger, edit(now));
}

/// Writes [edit] to the coach's state, saying why when it did not land.
Future<bool> saveCoachEdit(
  WidgetRef ref,
  ScaffoldMessengerState messenger,
  CoachEdit edit,
) => saveCoachEditTo(ref.read(intakeStoreProvider), messenger, edit);

/// As [saveCoachEdit], to a store read beforehand: for a page that may be
/// gone by the time the edit is sent.
Future<bool> saveCoachEditTo(
  IntakeStore store,
  ScaffoldMessengerState messenger,
  CoachEdit edit,
) async {
  final IntakeSave result = await store.update(edit);
  final String? words = switch (result) {
    IntakeSave.saved => null,
    IntakeSave.offline => IntakePage.offline,
    IntakeSave.readOnly => IntakePage.readOnly,
    IntakeSave.failed => IntakePage.failed,
  };
  if (words != null) messenger.showSnackBar(SnackBar(content: Text(words)));
  return result == IntakeSave.saved || result == IntakeSave.offline;
}

/// The intake's answer to [id] in [state], when one was given.
num? intakeNumber(CoachState? state, String id) {
  final answer = state?.intake.answers[id];
  return answer == null || answer.skipped ? null : answer.number;
}

String? intakeChoice(CoachState? state, String id) {
  final answer = state?.intake.answers[id];
  if (answer == null || answer.skipped) return null;
  return answer.choices?.firstOrNull;
}
