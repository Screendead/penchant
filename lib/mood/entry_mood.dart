import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/trigger_tree.dart';
import 'package:tracker/data/trigger_usage.dart' show triggerDisplay;
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/mood_palette.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/mood/mood_display.dart';
import 'package:tracker/mood/mood_marks.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/mood/mood_log_sheet.dart';
import 'package:tracker/mood/mood_sheet.dart';
import 'package:tracker/mood/mood_vocabulary.dart';
import 'package:tracker/mood/mood_wheel_seam.dart';
import 'package:tracker/providers/mood_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

// While Mood is on, the habit entry sheet takes feelings on the wheel, linked
// to the entry (`MoodOpening.forEntry`), instead of its Feeling tags. The tags stay in the tree, since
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
/// looked for from the day before [at], the entry's time, to the day after:
/// the wheel writes it at the entry's time. Nothing is read while Mood is off.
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

/// Takes [mood] out of the journal with no bar: the entry sheet's own Undo
/// and Close stand for it.
void deleteEntryMood(TrackerWrites writes, RejectedWrites rejected, String id) {
  unawaited(
    rejected
        .settle(writes.deleteMood(id), 'Not deleted: feelings with an entry')
        .then<void>((_) {}, onError: (Object _) {}),
  );
}

/// The entry sheet's feelings while Mood is on: an old entry's Feeling tags
/// as the words they map to, which stay as stored; the log the wheel made from
/// this entry, whose feelings can be taken off or changed; and the way to the
/// wheel. [onWritten] and [onRemoved] hear each id the wheel wrote at and each
/// taken out here, so a sheet whose entry is never saved can take its logs
/// back out.
class EntryMoodField extends ConsumerWidget {
  const EntryMoodField({
    super.key,
    required this.oldFeelings,
    required this.activityID,
    required this.viceID,
    required this.since,
    required this.at,
    this.onWritten,
    this.onRemoved,
    this.enabled = true,
  });

  static const String label = 'How you felt';
  static const String addLabel = 'How did you feel? (optional)';
  static const String changeLabel = 'Change feelings';
  static const String oldNote = 'From the entry’s tags';

  final List<String> oldFeelings;

  /// The entry's id, drawn when first needed.
  final String Function() activityID;

  /// Null until a habit is chosen; the wheel's log is about it.
  final String? viceID;

  /// The entry's time as stored, or when a new entry's sheet opened: where
  /// its log is looked for.
  final DateTime since;

  /// The entry's time as the sheet shows it now: where the wheel's log lands.
  final DateTime Function() at;
  final ValueChanged<String>? onWritten;
  final ValueChanged<String>? onRemoved;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final MoodColors palette = MoodColors.of(context);
    final DialColors colors = DialColors.of(context);
    final ThemeData theme = Theme.of(context);
    final Mood? mood = ref
        .watch(entryMoodProvider((activityID: activityID(), at: since)))
        .value;
    final MoodLog? log = mood?.log;
    final bool has = log != null && log.answered;
    final List<({String family, String? word})> old =
        <({String family, String? word})>[
          for (final String path in oldFeelings) ?moodOfFeelingTag(path),
        ];
    // A tag the vocabulary has no word for (the bare Feeling area) still
    // shows, as its own label.
    final List<String> unmapped = <String>[
      for (final String path in oldFeelings)
        if (moodOfFeelingTag(path) == null) triggerDisplay(path),
    ];

    Future<void> openWheel() async {
      final String? vice = viceID;
      if (vice == null) return;
      final MoodSheetResult result = await ref.read(moodSheetOpenerProvider)(
        context,
        MoodOpening.forEntry(activityID: activityID(), viceID: vice, at: at()),
      );
      if (result.log != null) onWritten?.call(result.id);
    }

    // A feeling taken off leaves the other; the last one takes the log.
    void remove(int i) {
      final Mood m = mood!;
      final TrackerWrites writes = ref.read(trackerWritesProvider);
      final RejectedWrites rejected = ref.read(rejectedWritesProvider.notifier);
      final List<MoodFeeling> left = log!.cantSay
          ? const <MoodFeeling>[]
          : (<MoodFeeling>[...log.feelings]..removeAt(i));
      if (left.isEmpty) {
        deleteEntryMood(writes, rejected, m.id);
        onRemoved?.call(m.id);
        return;
      }
      try {
        unawaited(
          rejected
              .settle(
                writes.updateMood(m.id, log.copyWith(feelings: left)),
                'Not saved: feelings with an entry',
              )
              .then<void>((_) {}, onError: (Object _) {}),
        );
      } on StateError {
        return;
      }
    }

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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (old.isNotEmpty || unmapped.isNotEmpty || has) ...<Widget>[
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
                    onDeleted: enabled ? () => remove(0) : null,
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
              for (final String label in unmapped)
                Semantics(hint: oldNote, child: chip(null, label)),
            ],
          ),
          if (old.isNotEmpty || unmapped.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 4, top: DialSpace.xxs),
              child: Text(
                oldNote,
                style: theme.textTheme.bodySmall?.copyWith(color: colors.muted),
              ),
            ),
          const SizedBox(height: DialSpace.xxs),
        ],
        // A log already made from the entry is changed in place; the wheel
        // makes a new one.
        TextButton.icon(
          onPressed: !enabled || viceID == null
              ? null
              : has
              // Its Delete would show Undo under this sheet; a feeling is
              // taken off here instead.
              ? () => MoodLogSheet.show(context, mood!, canDelete: false)
              : () => unawaited(openWheel()),
          icon: const Icon(Icons.add),
          label: Text(has ? changeLabel : addLabel),
          style: TextButton.styleFrom(textStyle: theme.textTheme.labelLarge),
        ),
      ],
    );
  }
}
