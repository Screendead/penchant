import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/trigger_tree.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/mood_palette.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/mood/mood_display.dart';
import 'package:tracker/mood/mood_marks.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/mood/mood_vocabulary.dart';
import 'package:tracker/mood/mood_wheel_seam.dart';
import 'package:tracker/providers/mood_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

// While Mood is on, the habit entry sheet takes feelings on the wheel, linked
// to the entry, instead of its Feeling tags. The tags stay in the tree, since
// stored entries, Trends' trigger bars, Insights, the note reader and the
// export all read them; an old entry's tags show as the words they map to and
// are written back untouched.

const String _feelingArea = 'feeling';

/// Whether [path] is one of the trigger tree's Feeling tags.
bool isFeelingTrigger(String path) =>
    path == _feelingArea ||
    path.startsWith('$_feelingArea$triggerPathSeparator');

/// The tree the pickers offer while Mood is on: every area but Feeling.
final List<TriggerNode> triggerTreeWithoutFeelings = <TriggerNode>[
  for (final TriggerNode n in triggerTree)
    if (n.id != _feelingArea) n,
];

/// [paths] without the Feeling tags, for chips offered while Mood is on.
List<String> withoutFeelingTriggers(List<String> paths) => <String>[
  for (final String p in paths)
    if (!isFeelingTrigger(p)) p,
];

/// The log made from habit entry [activityID], newest first if several,
/// looked for from the day before [at] to the day after, so an entry moved
/// across midnight still finds it. Nothing is read while Mood is off.
final entryMoodProvider = Provider.autoDispose
    .family<AsyncValue<Mood?>, ({String activityID, DateTime at})>((
      Ref ref,
      ({String activityID, DateTime at}) key,
    ) {
      if (!ref.watch(moodPreviewProvider)) {
        return const AsyncData<Mood?>(null);
      }
      final DateTime day = startOfDay(key.at);
      return ref
          .watch(
            moodRecordsProvider((
              start: addDays(day, -1),
              end: addDays(day, 2),
            )),
          )
          .whenData(
            (List<Mood> all) => all
                .where((Mood m) => m.log?.activityID == key.activityID)
                .firstOrNull,
          );
    });

/// A log made on the entry sheet, as the sheet writes it: the feelings the
/// wheel gave, about this entry.
MoodLog entryMoodLog(MoodLog picked, String activityID) => MoodLog(
  feelings: picked.feelings,
  cantSay: picked.cantSay,
  about: picked.about,
  via: MoodVia.entrySheet,
  activityID: activityID,
);

/// Writes the entry sheet's feelings for [activityID] made at [at] once the
/// entry itself is written: [log] is what the wheel gave (null or unanswered
/// to clear), [stored] the log already linked to the entry, if any. Returns the id written or deleted, or null when nothing was. A write
/// the server refuses later shows in the banner; nothing else is said, since
/// the entry's own bar is showing.
String? writeEntryMood(
  WidgetRef ref, {
  required String activityID,
  required DateTime at,
  required String ownerID,
  required MoodLog? log,
  Mood? stored,
  String? newID,
}) {
  final TrackerWrites writes = ref.read(trackerWritesProvider);
  final RejectedWrites rejected = ref.read(rejectedWritesProvider.notifier);
  final MoodLog? was = stored?.log;
  final String what = log == null
      ? 'Not deleted: feelings with an entry'
      : 'Not saved: ${describeMoodLog(log)} with an entry';
  SentWrite write;
  try {
    if (stored != null && was != null) {
      write = log == null || !log.answered
          ? writes.deleteMood(stored.id)
          : writes.updateMood(
              stored.id,
              was.copyWith(
                feelings: log.feelings,
                cantSay: log.cantSay,
                about: log.about,
              ),
            );
    } else if (log != null && log.answered) {
      write = writes.recordMood(
        newID ?? writes.newMoodID(),
        ownerID: ownerID,
        createdAt: at,
        log: entryMoodLog(log, activityID),
      );
    } else {
      return null;
    }
  } on StateError {
    return null;
  } on ArgumentError {
    return null;
  }
  unawaited(
    rejected.settle(write, what).then<void>((_) {}, onError: (Object _) {}),
  );
  return write.id;
}

/// The entry sheet's feelings while Mood is on: an old entry's Feeling tags
/// as the words they map to, which stay as stored; the feelings picked on
/// the wheel for this entry; and the way to the wheel, once it has landed.
class EntryMoodField extends ConsumerWidget {
  const EntryMoodField({
    super.key,
    required this.oldFeelings,
    required this.log,
    required this.onChanged,
    required this.activityID,
    required this.habitName,
    required this.at,
    this.enabled = true,
  });

  static const String label = 'How you felt';
  static const String addLabel = 'How did you feel? (optional)';
  static const String changeLabel = 'Change feelings';
  static const String oldNote = 'Tagged before the wheel';

  final List<String> oldFeelings;

  /// What the wheel gave, or the stored log until it is changed.
  final MoodLog? log;
  final ValueChanged<MoodLog?> onChanged;
  final String? activityID;
  final String habitName;
  final DateTime Function() at;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final MoodWheelOpener? wheel = ref.watch(moodWheelOpenerProvider);
    final MoodColors palette = MoodColors.of(context);
    final DialColors colors = DialColors.of(context);
    final ThemeData theme = Theme.of(context);
    final MoodLog? log = this.log;
    final bool has = log != null && log.answered;
    if (oldFeelings.isEmpty && !has && wheel == null) {
      return const SizedBox.shrink();
    }
    final List<({String family, String? word})> old =
        <({String family, String? word})>[
          for (final String path in oldFeelings) ?moodOfFeelingTag(path),
        ];

    // A feeling as a tag that wraps at large text, as a chip's label cannot;
    // an old tag has no remove, and never looks disabled.
    Widget chip(Color? fill, String text, {VoidCallback? onDeleted}) =>
        DecoratedBox(
          decoration: ShapeDecoration(
            shape: Skin.of(context).pill(),
            color: colors.surface2,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: DialSize.minTapTarget),
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                start: 12,
                end: onDeleted == null ? 14 : 0,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  MoodPetalMark(
                    fill: fill,
                    size: MediaQuery.textScalerOf(
                      context,
                    ).scale(12).clamp(12, 20),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(text, style: theme.textTheme.labelLarge),
                    ),
                  ),
                  if (onDeleted != null)
                    IconButton(
                      tooltip: 'Remove $text',
                      onPressed: onDeleted,
                      icon: const Icon(Icons.close, size: 18),
                    ),
                ],
              ),
            ),
          ),
        );

    // Taking one of two feelings away keeps the other.
    void remove(int i) {
      final List<MoodFeeling> left = <MoodFeeling>[...log!.feelings]
        ..removeAt(i);
      onChanged(left.isEmpty ? null : log.copyWith(feelings: left));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (old.isNotEmpty || has) ...<Widget>[
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: DialSpace.xxs),
            child: Text(label, style: moodMuted(context)),
          ),
          Wrap(
            spacing: DialSpace.xs,
            runSpacing: DialSpace.xxs,
            children: <Widget>[
              if (has)
                if (log.cantSay || log.feelings.isEmpty)
                  chip(
                    null,
                    moodCantSayLabel,
                    onDeleted: enabled ? () => onChanged(null) : null,
                  )
                else
                  for (final (int i, MoodFeelingDisplay f) in moodLogDisplay(
                    context,
                    log,
                  ).indexed)
                    chip(
                      f.hue.fill,
                      f.text,
                      onDeleted: enabled ? () => remove(i) : null,
                    ),
              for (final ({String family, String? word}) t in old)
                Semantics(
                  hint: oldNote,
                  child: chip(
                    palette.family(t.family).fill,
                    moodFeelingDisplay(
                      MoodFeeling(family: t.family, word: t.word),
                      palette,
                    ).label,
                  ),
                ),
            ],
          ),
          if (old.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 4, top: DialSpace.xxs),
              child: Text(
                oldNote,
                style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
            ),
          const SizedBox(height: DialSpace.xxs),
        ],
        if (wheel != null)
          TextButton.icon(
            onPressed: enabled
                ? () async {
                    final MoodLog? picked = await wheel(context, (
                      initial: log,
                      activityID: activityID,
                      habitName: habitName,
                      at: at(),
                    ));
                    if (picked != null) {
                      onChanged(picked.answered ? picked : null);
                    }
                  }
                : null,
            icon: const Icon(Icons.add),
            label: Text(has ? changeLabel : addLabel),
            style: TextButton.styleFrom(textStyle: theme.textTheme.labelLarge),
          ),
      ],
    );
  }
}
