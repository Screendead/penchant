import 'dart:async';

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/activity_content.dart';
import 'package:tracker/data/free_text_triggers.dart';
import 'package:tracker/data/habit_strength.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/widgets/amount_fields.dart';
import 'package:tracker/widgets/amount_sheet_frame.dart';
import 'package:tracker/one_event/one_event.dart';
import 'package:tracker/train/food/ui/event_flow.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/mood/entry_mood.dart';
import 'package:tracker/mood/mood_prompts.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/unarchived_vice_list_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/widgets/info_box.dart';
import 'package:tracker/widgets/strength_field.dart';
import 'package:tracker/widgets/time_dial.dart';
import 'package:tracker/widgets/undo_bar.dart' as undo_bar;
import 'package:tracker/widgets/urge_note_fields.dart';
import 'package:tracker/writes/log_one.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/settle_write.dart';
import 'package:tracker/writes/tracker_writes.dart';
import 'package:tracker/writes/what_was_going_on.dart';

class RecordNewActivityDialog extends ConsumerStatefulWidget {
  const RecordNewActivityDialog({super.key, this.initialViceID});

  // The habit chosen when the dialog opens, as from a held Log-fan wedge.
  final String? initialViceID;

  static const Duration undoDuration = undo_bar.undoDuration;
  static const Key submitKey = ValueKey<String>('amount-sheet-submit');
  // What the primary button is called to a screen reader; its visible text
  // names the amount and time.
  static const String submitLabel = 'Record';

  // Opens the sheet over [context]'s route.
  static Future<void> show(BuildContext context, {String? initialViceID}) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => RecordNewActivityDialog(initialViceID: initialViceID),
      );
  static const String recordedMessage = 'Activity recorded';

  static void showRecorded(
    ScaffoldMessengerState messenger, {
    required bool synced,
    required VoidCallback onUndo,
    EventBar? event,
  }) => undo_bar.showUndoBar(
    messenger,
    synced && event?.message != null
        ? event!.message!
        : TextSpan(text: synced ? recordedMessage : queuedMessage),
    detail: event?.detail,
    steps: event?.steps ?? const <undo_bar.BarStep>[],
    onUndo: onUndo,
  );

  @override
  ConsumerState<RecordNewActivityDialog> createState() =>
      _RecordNewActivityDialogState();
}

class _RecordNewActivityDialogState
    extends ConsumerState<RecordNewActivityDialog> {
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();
  Vice? selectedVice;
  final EntryTimeController timeController = EntryTimeController();
  final TextEditingController quantityController = TextEditingController(
    text: formatAmount(defaultQuantity),
  );
  List<String> triggers = const <String>[];
  int? urge;
  // The logs the wheel wrote from this sheet, linked to its entry; taken back
  // out if the entry is never recorded, or with Undo log.
  final List<String> moodIDs = <String>[];
  bool recorded = false;
  late final DateTime openedAt = clock.now();
  late final TrackerWrites _writes = ref.read(trackerWritesProvider);
  late final RejectedWrites _rejected = ref.read(
    rejectedWritesProvider.notifier,
  );
  final TextEditingController noteController = TextEditingController();
  final TextEditingController strengthController = TextEditingController();
  bool loading = false;
  bool _initialApplied = false;

  // One id per dialog, so a second press writes the same document rather
  // than a duplicate. Lazy, so building the dialog needs no Firebase.
  late final String activityID = ref
      .read(trackerWritesProvider)
      .newActivityID();
  String? error;

  Future<void> _record() async {
    if (!formKey.currentState!.validate()) {
      return;
    }

    final User? user = ref.read(userProvider).value;

    if (user == null) {
      setState(() {
        error = 'You are signed out';
      });

      return;
    }

    final String? note = storedNote(noteController.text);
    if (answersTooLong(triggers: triggers, urge: urge, note: note)
        case final String tooLong) {
      setState(() => error = tooLong);
      return;
    }

    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final TrackerWrites writes = ref.read(trackerWritesProvider);
    final RejectedWrites rejected = ref.read(rejectedWritesProvider.notifier);
    // The sheet stays open with what was typed, to save once the key loads.
    if (!writes.canCreate) {
      setState(() {
        error = 'Not recorded. $noJournalKeyMessage';
      });
      return;
    }

    setState(() {
      loading = true;
      error = null;
    });

    final DateTime date = timeController.value;
    final Vice vice = selectedVice!;
    final HabitStrength? strength = vice.strength;
    final double? own = strength == null
        ? null
        : StrengthField.typed(strengthController.text);
    final num typed = parseAmount(quantityController.text)!;
    final String entry = describeActivity(
      vice.name,
      vice.unit,
      typed,
      date,
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );

    final FreeTextTriggers freeText = ref.read(freeTextTriggersProvider);
    final LoggedEvent event = ref
        .read(oneEventProvider)
        .tap(
          id: activityID,
          vice: vice,
          amount: typed,
          at: date,
          via: LoggedVia.sheet,
          triggers: triggers,
          urge: urge,
          note: note,
          abv: strength?.unit.alcohol == true ? own : null,
          caffeineMg: strength?.unit.alcohol == false ? own : null,
        );
    SkinHost.mark(context, SkinOccasion.entrySaved);
    final bool synced;

    try {
      synced = await rejected.settle(event.sent!, 'Not saved: $entry');
      recorded = true;
      countFreeTextUses(freeText, user.uid, triggers);
    } on FirebaseException catch (e, stack) {
      reportError(e, stack, context: 'while recording an activity');
      if (mounted) {
        setState(() {
          // The rules deny a vice that was deleted after this list loaded.
          error = e.code == 'permission-denied'
              ? 'That habit no longer exists'
              : 'Not recorded. ${firestoreErrorMessage(e)}';
        });
      }

      return;
    } finally {
      if (mounted) {
        setState(() {
          loading = false;
        });
      }
    }

    if (!mounted) {
      return;
    }

    final String written = activityID;
    final List<String> moods = <String>[...moodIDs];
    // Feelings given on the sheet already answer for this entry; a prompt
    // after it would ask twice.
    if (moods.isEmpty) {
      askMoodAfterLog(ref, activityID: written, viceID: vice.id);
    }
    final NavigatorState navigator = Navigator.of(context)..pop();
    // Read on this device, so it is there at once or not worth waiting for.
    final CoachHas? coachHas = await event.coachHas.timeout(
      const Duration(milliseconds: 400),
      onTimeout: () => null,
    );
    if (!messenger.mounted || !navigator.mounted) return;
    RecordNewActivityDialog.showRecorded(
      messenger,
      synced: synced,
      onUndo: () {
        unawaited(undoLog(messenger, writes, rejected, written, entry));
        // The feelings were logged with this entry, and go with it.
        for (final String id in moods) {
          deleteEntryMood(writes, rejected, id);
        }
      },
      event: tapBar(
        navigator.context,
        event,
        vice: vice,
        amount: typed,
        coachHas: coachHas,
      ),
    );
  }

  // The button's label in runs; the numbers in a run marked true set in Mono.
  List<(String, bool)> _submitLabel(Vice? vice) {
    final num typed = parseAmount(quantityController.text) ?? 0;
    final DateTime at = timeController.value;
    final List<(String, bool)> runs = vice == null
        ? <(String, bool)>[('Record', false)]
        : <(String, bool)>[
            ('Log ', false),
            (formatCount(typed), true),
            (' ${vice.units.nameFor(typed)}', false),
          ];
    return <(String, bool)>[
      ...runs,
      (' at ', false),
      (
        formatTime(
          at,
          alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
        ),
        true,
      ),
    ];
  }

  Widget _header(BuildContext context, List<Vice> vices, Vice? chosen) {
    final VoidCallback? close = loading
        ? null
        : () => Navigator.of(context).pop();
    if (widget.initialViceID != null && chosen != null) {
      return SheetHabitHeader(vice: chosen, onClose: close);
    }
    return Row(
      children: [
        Expanded(
          child: DropdownButtonFormField<String>(
            key: ValueKey<String?>(chosen?.id),
            initialValue: chosen?.id,
            isExpanded: true,
            hint: const Text('Select Habit'),
            onChanged: (String? id) {
              setState(() {
                selectedVice = vices.firstWhere((Vice v) => v.id == id);
                // A strength typed for one habit means nothing for another.
                strengthController.clear();
              });
            },
            items: vices
                .map(
                  (Vice vice) => DropdownMenuItem<String>(
                    value: vice.id,
                    child: Text(vice.name),
                  ),
                )
                .toList(),
            decoration: const InputDecoration(labelText: 'Habit'),
            validator: (String? value) =>
                value == null ? 'Please select a habit' : null,
          ),
        ),
        const SizedBox(width: 10),
        SheetCloseButton(onPressed: close),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Vice>> vicesValue = ref.watch(
      unarchivedViceListProvider,
    );
    final List<Vice>? vices = vicesValue.value;

    if (vicesValue.error case final Object loadError when vices == null) {
      return AmountSheetFrame(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InfoBox(
              message: loadErrorMessage('your habits', loadError),
              isError: true,
              onRetry: () =>
                  ref.invalidate(viceListForUserProvider, asReload: true),
            ),
            const SizedBox(height: 14),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
          ],
        ),
      );
    }

    if (vices == null) {
      return const AmountSheetFrame(
        child: SizedBox(
          height: 200,
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    }
    // Each emission brings new Vice instances, so the dropdown keys on the id;
    // a vice archived meanwhile drops out of the selection.
    if (!_initialApplied) {
      _initialApplied = true;
      selectedVice = vices
          .where((Vice v) => v.id == widget.initialViceID)
          .firstOrNull;
    }
    selectedVice = vices
        .where((Vice v) => v.id == selectedVice?.id)
        .firstOrNull;
    final Vice? chosen = selectedVice;

    return PopScope(
      canPop: !loading,
      // A drag on the sheet would close it mid-save; this one wins the drag.
      child: GestureDetector(
        onVerticalDragUpdate: loading ? (_) {} : null,
        child: Stack(
          children: [
            // The scrim below stops pointers but not a screen reader.
            ExcludeSemantics(
              excluding: loading,
              child: AmountSheetFrame(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _header(context, vices, chosen),
                      const SizedBox(height: 18),
                      AmountFields(
                        quantityController: quantityController,
                        unit: chosen?.units ?? const UnitWords(Unit.item),
                        timeController: timeController,
                        triggers: triggers,
                        onTriggersChanged: (List<String> picked) =>
                            setState(() => triggers = picked),
                        viceID: chosen?.id,
                        viceName: chosen?.name ?? '',
                        urge: urge,
                        onUrgeChanged: (int? value) =>
                            setState(() => urge = value),
                        noteController: noteController,
                        enabled: !loading,
                        error: error,
                        strength: chosen?.strength,
                        strengthController: strengthController,
                        feelings: (List<String> old) => EntryMoodField(
                          oldFeelings: old,
                          activityID: () => activityID,
                          viceID: chosen?.id,
                          since: openedAt,
                          at: () => timeController.value,
                          enabled: !loading,
                          onWritten: (String id) {
                            // Held now: the sheet may be gone when they are
                            // needed.
                            _writes;
                            _rejected;
                            moodIDs.add(id);
                          },
                          onRemoved: moodIDs.remove,
                        ),
                      ),
                      const SizedBox(height: 14),
                      ListenableBuilder(
                        listenable: Listenable.merge(<Listenable>[
                          quantityController,
                          timeController,
                        ]),
                        builder: (BuildContext context, _) {
                          final List<(String, bool)> runs = _submitLabel(
                            chosen,
                          );
                          return Semantics(
                            label: RecordNewActivityDialog.submitLabel,
                            hint: runs.map(((String, bool) r) => r.$1).join(),
                            excludeSemantics: true,
                            button: true,
                            enabled: !loading,
                            onTap: loading ? null : _record,
                            child: FilledButton(
                              key: RecordNewActivityDialog.submitKey,
                              onPressed: loading ? null : _record,
                              child: Text.rich(
                                TextSpan(
                                  children: <InlineSpan>[
                                    for (final (String text, bool mono) in runs)
                                      TextSpan(
                                        text: text,
                                        style: mono
                                            ? DialTypeScale.monoM.copyWith(
                                                fontSize: 17,
                                                height: 1,
                                              )
                                            : null,
                                      ),
                                  ],
                                ),
                                style: DialTypeScale.label.copyWith(
                                  fontSize: 16,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (loading) ...[
              Positioned.fill(
                child: ColoredBox(color: DialColors.of(context).scrim),
              ),
              const Positioned.fill(
                child: Center(child: CircularProgressIndicator()),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    if (!recorded) {
      for (final String id in moodIDs) {
        deleteEntryMood(_writes, _rejected, id);
      }
    }
    timeController.dispose();
    quantityController.dispose();
    noteController.dispose();
    strengthController.dispose();
    super.dispose();
  }
}
