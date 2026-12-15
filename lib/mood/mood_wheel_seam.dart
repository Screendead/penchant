import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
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
