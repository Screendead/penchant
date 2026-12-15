import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/mood/mood_prompts.dart';
import 'package:tracker/mood/mood_sheet.dart';

/// Opens the wheel as [showMoodSheet] does, which writes as the finger lifts
/// and returns the id it wrote at and the log left there.
typedef MoodSheetOpener =
    Future<MoodSheetResult> Function(BuildContext context, MoodOpening opening);

/// How the habit entry sheet opens the wheel: [showMoodSheet], or a test's
/// stand-in that writes through the fake writes without driving a wheel.
final moodSheetOpenerProvider = Provider<MoodSheetOpener>(
  (Ref ref) =>
      (BuildContext context, MoodOpening opening) =>
          showMoodSheet(context, opening: opening),
);

/// The wheel for a prompt: its log lands at the prompt's id, marked with the
/// prompt's kind, time and odds. A silence needs nothing here: the sweep
/// writes it once the prompt can no longer be answered.
Future<void> openPromptedMoodWheel(
  BuildContext context,
  MoodPromptRequest request,
) async {
  final String? viceID = request.viceID;
  await showMoodSheet(
    context,
    opening: MoodOpening.prompted(
      moodID: request.id,
      prompt: MoodPrompt(
        kind: request.kind,
        at: request.promptedAt,
        odds: request.odds,
      ),
      via: request.via,
      activityID: request.activityID,
      about: viceID == null ? const <String>[] : <String>[moodHabitTag(viceID)],
    ),
  );
}
