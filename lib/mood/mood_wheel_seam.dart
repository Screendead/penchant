import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/mood.dart';

/// What a surface outside the wheel asks it for: the habit entry sheet (with
/// the entry's id and time) and the history's Change (with the log as read).
typedef MoodWheelRequest = ({
  /// The log being changed, as read; null for a new one.
  MoodLog? initial,

  /// The habit entry the feelings are about, when there is one.
  String? activityID,

  /// The habit's name, for the sheet's title ("How did you feel?" over it).
  String? habitName,

  /// When the feelings were, for the sheet's subtitle.
  DateTime at,
});

/// Opens the wheel over [context] and returns what was picked, written
/// nowhere: the caller writes it, so a log made from an entry sheet that is
/// then cancelled leaves nothing behind. Null when the wheel is dismissed with
/// nothing changed; a log with no feelings and no "can't say" clears it.
typedef MoodWheelOpener =
    Future<MoodLog?> Function(BuildContext context, MoodWheelRequest request);

/// The seam between stage 1's wheel (its own part, built beside this one) and
/// the places that open it from elsewhere: the entry sheet's "How did you
/// feel?" and the mood history's Change. Null until the wheel lands, and
/// those offers are absent while it is; the wheel's part replaces this body
/// with its opener.
final moodWheelOpenerProvider = Provider<MoodWheelOpener?>((Ref ref) => null);
