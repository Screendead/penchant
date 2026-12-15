import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/mood/mood_prompts.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/reminder/check_ins.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/reminder_settings.dart';
import 'package:tracker/widgets/settings_card.dart';

abstract final class MoodPromptCopy {
  static const String atEntries = 'At habit logs';
  static String entryOption(MoodAtEntries a) => switch (a) {
    MoodAtEntries.everyTime => 'Every time',
    // Not "Sometimes": at 320 pt and the largest text it breaks mid-word.
    MoodAtEntries.sometimes => 'About 1 in 3',
    MoodAtEntries.never => 'Never',
  };
  static const String sometimesDetail = 'Logs chosen at random';
  static const String atEntriesFoot =
      'After you log a habit here, the wheel asks how you feel.';

  static const String checkIns = 'Check-ins';
  static const String off = 'Off';
  static String checkInOption(CheckInFrequency f) => switch (f) {
    CheckInFrequency.once => 'Once a day',
    CheckInFrequency.few => 'A few a day',
    CheckInFrequency.hourly => 'Every waking hour',
  };
  static const String fewDetail = '3, at random times';
  static String checkInsFoot(String from, String until) =>
      'At random times between $from and $until (change them under '
      'Reminder), a quiet notification asks “${NudgeCopy.checkInBody}” '
      'Answer it, and the wheel asks how you feel. It never names a habit.';

  static String estimate(MoodFindingsEstimate e) {
    final int? weeks = e.weeks;
    if (weeks == null) {
      return 'Nothing will ask how you feel, so findings rest on the moods '
          'you log yourself.';
    }
    final String when = weeks > 52 ? 'over a year' : 'about $weeks weeks';
    return 'About ${e.perWeek.round()} prompts a week. If you answer most '
        'of them, findings could start to show in $when. An estimate.';
  }

  static const String offerTitle = 'Turn on check-ins?';
  static const String offerBody =
      'Moods asked at random moments are the baseline that shows what '
      'changes how you feel.';
  static const String offerNo = 'Not now';
  static const String offerYes = 'Turn on';
}

/// Answered prompts before findings could appear, set so a few check-ins a
/// day with entry prompts gives round 32's "two to three months".
const int moodFindingsLogs = 150;

/// The share of prompts assumed answered.
const double moodAnswerRate = 0.6;

/// Never sooner: weekly patterns need several weeks to show.
const int moodFindingsMinWeeks = 6;

typedef MoodFindingsEstimate = ({double perWeek, int? weeks});

/// How soon findings could appear at these settings: prompts a week from
/// [entriesPerWeek] habit logs at [atEntries]' odds and the check-ins' pace,
/// [moodAnswerRate] of them answered, against [moodFindingsLogs].
MoodFindingsEstimate moodFindingsEstimate({
  required MoodAtEntries atEntries,
  required int entriesPerWeek,
  required CheckInSettings checkIns,
}) {
  final double perWeek =
      entriesPerWeek * atEntries.odds +
      (checkIns.enabled ? checkIns.perDay * 7 : 0);
  final double answered = perWeek * moodAnswerRate;
  return (
    perWeek: perWeek,
    weeks: answered <= 0
        ? null
        : max(moodFindingsMinWeeks, (moodFindingsLogs / answered).ceil()),
  );
}

/// Habit logs in the last 7 days, for the estimate.
final moodEntriesPerWeekProvider = Provider.autoDispose<int>(
  (Ref ref) =>
      ref
          .watch(viceActivityWeekProvider(startOfDay(clock.now())))
          .value
          ?.length ??
      0,
);

/// When Mood is turned on with check-ins off: one question offering them.
Future<void> offerCheckIns(BuildContext context, WidgetRef ref) async {
  if (ref.read(checkInsProvider).enabled) return;
  final bool? yes = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      scrollable: true,
      title: const Text(MoodPromptCopy.offerTitle),
      content: const Text(MoodPromptCopy.offerBody),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text(MoodPromptCopy.offerNo),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text(MoodPromptCopy.offerYes),
        ),
      ],
    ),
  );
  if (yes ?? false) await ref.read(checkInsProvider.notifier).turnOn();
}

/// Under Preview's Mood switch while it is on: how often to ask.
List<Widget> moodPromptSettingsRows(BuildContext context, WidgetRef ref) {
  final MoodAtEntries atEntries = ref.watch(moodAtEntriesProvider);
  final CheckInSettings checkIns = ref.watch(checkInsProvider);
  final MoodFindingsEstimate estimate = moodFindingsEstimate(
    atEntries: atEntries,
    entriesPerWeek: ref.watch(moodEntriesPerWeekProvider),
    checkIns: checkIns,
  );
  final CheckIns notifier = ref.read(checkInsProvider.notifier);

  Widget choice(
    String label,
    bool picked,
    VoidCallback onTap, {
    String? detail,
  }) => Semantics(
    selected: picked,
    inMutuallyExclusiveGroup: true,
    child: CardRow(
      label: label,
      subtitle: detail,
      glyph: picked ? DialGlyph.check : null,
      onTap: onTap,
    ),
  );

  Future<void> pace(CheckInFrequency f) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    await notifier.setFrequency(f);
    if (ref.read(checkInsProvider).enabled || await notifier.turnOn()) return;
    messenger.showSnackBar(
      const SnackBar(content: Text(NudgeCopy.permissionDenied)),
    );
  }

  return <Widget>[
    const CardSectionLabel(MoodPromptCopy.atEntries),
    DialCard(
      top: 0,
      children: <Widget>[
        for (final MoodAtEntries a in MoodAtEntries.values)
          choice(
            MoodPromptCopy.entryOption(a),
            a == atEntries,
            () => ref.read(moodAtEntriesProvider.notifier).set(a),
            detail: a == MoodAtEntries.sometimes
                ? MoodPromptCopy.sometimesDetail
                : null,
          ),
      ],
    ),
    const CardFoot(MoodPromptCopy.atEntriesFoot),
    const CardSectionLabel(MoodPromptCopy.checkIns),
    DialCard(
      top: 0,
      children: <Widget>[
        choice(MoodPromptCopy.off, !checkIns.enabled, notifier.turnOff),
        for (final CheckInFrequency f in CheckInFrequency.values)
          choice(
            MoodPromptCopy.checkInOption(f),
            checkIns.enabled && checkIns.frequency == f,
            () => pace(f),
            detail: f == CheckInFrequency.few ? MoodPromptCopy.fewDetail : null,
          ),
      ],
    ),
    CardFoot(
      MoodPromptCopy.checkInsFoot(
        nudgeTimeLabel(context, checkIns.window.start),
        nudgeTimeLabel(context, checkIns.window.end),
      ),
    ),
    CardFoot(MoodPromptCopy.estimate(estimate)),
  ];
}
