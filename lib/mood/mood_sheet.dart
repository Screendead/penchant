import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/mood_wheel_layout.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/mood_palette.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/insights/daily_series.dart' show lateDayOf;
import 'package:tracker/mood/mood_capture.dart';
import 'package:tracker/mood/mood_display.dart';
import 'package:tracker/mood/mood_note_field.dart';
import 'package:tracker/mood/mood_vocabulary.dart';
import 'package:tracker/mood/mood_wheel.dart';
import 'package:tracker/mood/mood_words.dart';
import 'package:tracker/providers/log_zone_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/unarchived_vice_list_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/ui/train_glyphs.dart';
import 'package:tracker/widgets/pill_toggle.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/settle_write.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// Words the sheet shows.
abstract final class MoodSheetCopy {
  static const String title = 'How do you feel?';
  static const String promptedTitle = 'And how do you feel?';
  static const String done = 'Done';
  static const String undo = 'Undo';
  static const String rightNow = 'Right now';
  static const String todayOverall = 'Today overall';
  static const String startHint = 'Touch where you are. Lifting saves.';
  static const String cantSayHint =
      'Saved as “can’t say”. Touch the wheel to place it after all.';
  static const String mixed = '+ Mixed';
  static const String mixedArmed = 'Touch a second…';
  static const String words = 'Words';
  static const String wordFor = 'A word for it? Optional';
  static const String wordsGuide =
      'Each wedge is a family. Further from the centre is stronger. A word is '
      'optional.';
  static const String nothingToName = 'Nothing to name. That is an answer too.';
  static const String about = 'What’s it about? Optional';
  static const String aHabit = 'A habit';
  static const String note = 'A note? Optional';
  static const String noteWaits = 'Saved once you touch the wheel.';
  static const String close = 'Close';
  static const String letGoHub = 'Let go in the centre: nothing changed';
  static const String letGoOff = 'Let go off the wheel: nothing changed';
  static const String signedOut = 'You are signed out';
  static const String notSaved = 'Not saved: mood';

  static String allWords(String family) =>
      'All ${moodFamilyLabel(family)} '
      'words';
  static String wordSheetTitle(String family) =>
      '${moodFamilyLabel(family)} words';
}

const Map<String, String> moodAboutLabels = <String, String>{
  'work': 'Work',
  'people': 'People',
  'body': 'Body',
  'food': 'Food',
  'sleep': 'Sleep',
  'training': 'Training',
};

/// A prompt the sheet answers: what asked, when, and the chance it was shown
/// then.
@immutable
class MoodPrompt {
  const MoodPrompt({required this.kind, required this.at, this.odds});

  final MoodPromptKind kind;
  final DateTime at;
  final double? odds;
}

/// How the sheet was opened. A prompt's [moodID] was drawn when it was
/// scheduled, so its log lands at that id; otherwise the sheet draws one.
@immutable
class MoodOpening {
  const MoodOpening({
    this.via = MoodVia.wheel,
    this.moodID,
    this.prompt,
    this.activityID,
    this.about = const <String>[],
    this.span = MoodSpan.now,
    this.at,
  });

  /// Asked by a prompt, at the prompt's own id.
  const MoodOpening.prompted({
    required String this.moodID,
    required MoodPrompt this.prompt,
    this.via = MoodVia.checkIn,
    this.activityID,
    this.about = const <String>[],
    this.span = MoodSpan.now,
    this.at,
  });

  /// Made from a habit entry: linked to it, about its habit.
  MoodOpening.forEntry({
    required String this.activityID,
    required String viceID,
    this.prompt,
    this.moodID,
    this.at,
  }) : via = MoodVia.entrySheet,
       about = <String>[moodHabitTag(viceID)],
       span = MoodSpan.now;

  final MoodVia via;
  final String? moodID;
  final MoodPrompt? prompt;
  final String? activityID;

  /// Tags already picked when it opens.
  final List<String> about;
  final MoodSpan span;

  /// When the log is about, if not when it is first saved: a habit entry's
  /// own time, so its feelings sit beside it on the dial.
  final DateTime? at;
}

/// What the sheet left behind: the id it wrote at, and the log there now,
/// or null when nothing was saved (or what was saved was undone). A prompt's
/// caller writes the miss at [id] when [log] is null.
typedef MoodSheetResult = ({String id, MoodLog? log});

/// Opens the wheel. Lifting a finger on it saves the log at once; each
/// change after that updates it and Undo takes it back. Done only closes.
Future<MoodSheetResult> showMoodSheet(
  BuildContext context, {
  MoodOpening opening = const MoodOpening(),
}) async {
  final ProviderContainer container = ProviderScope.containerOf(context);
  final String id =
      opening.moodID ?? container.read(trackerWritesProvider).newMoodID();
  final MoodSheetResult? result = await showModalBottomSheet<MoodSheetResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // A drag on the wheel is a feeling, never a close, and the sheet stays
    // until Done: Escape or a back gesture is Done too.
    enableDrag: false,
    isDismissible: false,
    builder: (_) => MoodSheet(opening: opening, moodID: id),
  );
  return result ?? (id: id, log: null);
}

/// The combined wheel: the "when" switch and "Can't say", the feelings so
/// far with "+ Mixed", the wheel, the person's words for the family and what
/// it is about.
class MoodSheet extends ConsumerStatefulWidget {
  const MoodSheet({super.key, required this.opening, required this.moodID});

  final MoodOpening opening;
  final String moodID;

  static const Key doneKey = ValueKey<String>('mood-done');
  static const Key undoKey = ValueKey<String>('mood-undo');
  static const Key cantSayKey = ValueKey<String>('mood-cant-say');
  static const Key mixedKey = ValueKey<String>('mood-mixed');
  static const Key allWordsKey = ValueKey<String>('mood-all-words');
  static const Key habitKey = ValueKey<String>('mood-about-habit');
  static Key wordKey(String word) => ValueKey<String>('mood-word-$word');
  static Key aboutKey(String tag) => ValueKey<String>('mood-about-$tag');
  static Key feelingKey(int i) => ValueKey<String>('mood-feeling-$i');
  static Key removeKey(int i) => ValueKey<String>('mood-remove-$i');

  @override
  ConsumerState<MoodSheet> createState() => _MoodSheetState();
}

class _MoodSheetState extends ConsumerState<MoodSheet> {
  final MoodCapture _capture = MoodCapture();
  late MoodSpan _span = widget.opening.span;
  late final List<String> _about = <String>[...widget.opening.about];
  bool _habitsOpen = false;
  // A message in place of the status: a cancelled touch, or a write that
  // could not be made.
  String? _flash;
  // What is in the journal now, and when it was first written.
  MoodLog? _saved;
  DateTime? _createdAt;
  // The device's zone when the log was first written, kept through every
  // reseal after.
  String? _zone;
  final TextEditingController _note = TextEditingController();
  final FocusNode _noteFocus = FocusNode();
  // A note is written when typing pauses or the field is left, never on
  // each keystroke: every write reseals the whole log.
  Timer? _noteTimer;
  String? _noteError;

  @override
  void initState() {
    super.initState();
    _noteFocus.addListener(() {
      if (!_noteFocus.hasFocus) _flushNote();
    });
  }

  @override
  void dispose() {
    _noteTimer?.cancel();
    _note.dispose();
    _noteFocus.dispose();
    super.dispose();
  }

  void _noteChanged(String _) {
    _noteTimer?.cancel();
    setState(() {
      _noteError = _capture.draft.answered ? moodNoteError(_log()) : null;
    });
    if (_saved != null) {
      _noteTimer = Timer(const Duration(milliseconds: 800), _flushNote);
    }
  }

  void _flushNote() {
    _noteTimer?.cancel();
    final MoodLog? saved = _saved;
    if (!mounted || saved == null || saved.note == moodNoteOf(_note.text)) {
      return;
    }
    setState(_sync);
  }

  MoodOpening get _opening => widget.opening;

  MoodLog _log() {
    final MoodDraft d = _capture.draft;
    final DateTime at = _createdAt ?? clock.now();
    final MoodPrompt? prompt = _opening.prompt;
    return MoodLog(
      feelings: d.cantSay ? const <MoodFeeling>[] : d.feelings,
      cantSay: d.cantSay,
      span: _span,
      // An evening's "today overall" written after midnight is about the
      // day before, as a late use is.
      day: _span == MoodSpan.today ? dayKey(lateDayOf(at)) : null,
      about: List<String>.unmodifiable(_about),
      via: _opening.via,
      prompted: prompt != null,
      promptKind: prompt?.kind,
      promptedAt: prompt?.at,
      odds: prompt?.odds,
      activityID: _opening.activityID,
      note: moodNoteOf(_note.text),
      zone: _zone,
    );
  }

  // [log], or with the note last saved when this one does not fit.
  MoodLog _fitted(MoodLog log) {
    _noteError = moodNoteError(log);
    return _noteError == null ? log : log.copyWith(note: () => _saved?.note);
  }

  // Writes what the sheet holds: the first answer creates the log, later
  // changes reseal it, and undoing back to nothing deletes it.
  void _sync() {
    final bool answered = _capture.draft.answered;
    if (!answered && _saved == null) return;
    final TrackerWrites writes = ref.read(trackerWritesProvider);
    final User? user = ref.read(userProvider).value;
    final RejectedWrites rejected = ref.read(rejectedWritesProvider.notifier);
    if (user == null) {
      _flash = MoodSheetCopy.signedOut;
      return;
    }
    try {
      final SentWrite write;
      if (!answered) {
        write = writes.deleteMood(widget.moodID);
        _saved = null;
        _createdAt = null;
      } else if (_saved == null) {
        if (!writes.canCreate) {
          _flash = 'Not saved. $noJournalKeyMessage';
          return;
        }
        _createdAt = _opening.at ?? clock.now();
        _zone = ref.read(logZoneProvider);
        final MoodLog log = _fitted(_log());
        write = writes.recordMood(
          widget.moodID,
          ownerID: user.uid,
          createdAt: _createdAt!,
          log: log,
        );
        _saved = log;
      } else {
        final MoodLog log = _fitted(_log());
        write = writes.updateMood(widget.moodID, log);
        _saved = log;
      }
      unawaited(_settle(rejected, write));
    } on StateError {
      _flash = 'Not saved. $noJournalKeyMessage';
    } on ArgumentError catch (e, stack) {
      reportError(e, stack, context: 'while saving a mood log');
      _flash = MoodSheetCopy.notSaved;
    }
  }

  Future<void> _settle(RejectedWrites rejected, SentWrite write) async {
    try {
      await rejected.settle(write, MoodSheetCopy.notSaved);
    } on FirebaseException catch (e, stack) {
      reportError(e, stack, context: 'while saving a mood log');
      if (mounted) {
        setState(() => _flash = 'Not saved. ${firestoreErrorMessage(e)}');
      }
    }
  }

  void _change(void Function() change) {
    setState(() {
      _flash = null;
      change();
      _sync();
    });
  }

  void _done() {
    _flushNote();
    Navigator.of(context).pop((id: widget.moodID, log: _saved));
  }

  @override
  Widget build(BuildContext context) {
    final MediaQueryData media = MediaQuery.of(context);
    // Held while the sheet is open, so a write knows its owner and zone at
    // once.
    ref
      ..watch(userProvider)
      ..watch(logZoneProvider);
    return MediaQuery(
      data: media.copyWith(
        textScaler: media.textScaler.clamp(maxScaleFactor: 2),
      ),
      child: PopScope<MoodSheetResult>(
        canPop: false,
        onPopInvokedWithResult: (bool didPop, MoodSheetResult? _) {
          if (!didPop) _done();
        },
        child: Column(
          mainAxisSize: MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _header(context),
            Expanded(
              // The keyboard's height goes outside the scroll view, so a
              // focused note scrolls clear of it (AmountSheetFrame).
              child: Padding(
                padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
                child: SingleChildScrollView(
                  // The wheel claims its own touches, so only a drag
                  // elsewhere drops the keyboard.
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.only(
                    bottom: DialSpace.m + media.padding.bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _controls(context),
                      _feelings(context),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                        child: MoodWheel(
                          feelings: _capture.draft.feelings,
                          active: _capture.draft.active,
                          armed: _capture.armed,
                          cantSay: _capture.draft.cantSay,
                          onPick:
                              (String family, int? strength, MoodTouch? t) =>
                                  _change(
                                    () => _capture.pick(
                                      family,
                                      strength: strength,
                                      touch: t,
                                    ),
                                  ),
                          onCancel: (MoodWheelZone zone) => setState(
                            () => _flash = zone == MoodWheelZone.hub
                                ? MoodSheetCopy.letGoHub
                                : MoodSheetCopy.letGoOff,
                          ),
                        ),
                      ),
                      _words(context),
                      _aboutSection(context),
                      _noteSection(context),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final String? status = _flash ?? _capture.status;
    final bool undoable = _flash == null && _capture.canUndo;
    final MediaQueryData media = MediaQuery.of(context);
    final TextScaler scaler = media.textScaler.clamp(maxScaleFactor: 1.5);
    // One height for the title and the status that replaces it, so the
    // wheel under them never moves.
    final double height = math.max(48, scaler.scale(13) * 1.25 * 2 + 8);
    // Held to one and a half times the text size: past that the status and
    // its Undo have no room beside Done at 320 pt.
    return MediaQuery(
      data: media.copyWith(textScaler: scaler),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(DialSpace.m, 10, DialSpace.s, 4),
        child: SizedBox(
          height: height,
          child: Row(
            children: <Widget>[
              Expanded(
                child: status == null
                    ? Semantics(
                        header: true,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            _opening.prompt == null
                                ? MoodSheetCopy.title
                                : MoodSheetCopy.promptedTitle,
                            maxLines: 1,
                            style: DialTypeScale.displayM.copyWith(
                              fontSize: 22,
                            ),
                          ),
                        ),
                      )
                    // The last change and its Undo take the title's place, never
                    // an overlay: one covers the chips under the wheel at 320 pt.
                    : Container(
                        height: height,
                        padding: const EdgeInsets.only(left: DialSpace.s),
                        decoration: ShapeDecoration(
                          color: undoable ? scheme.primary : colors.surface2,
                          shape: RoundedRectangleBorder(
                            borderRadius: skinRadius(context, 12),
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            Expanded(
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  status,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: DialTypeScale.bodyS.copyWith(
                                    fontWeight: undoable
                                        ? FontWeight.w600
                                        : null,
                                    color: undoable
                                        ? scheme.onPrimary
                                        : colors.muted,
                                  ),
                                ),
                              ),
                            ),
                            if (undoable)
                              TextButton(
                                key: MoodSheet.undoKey,
                                style: TextButton.styleFrom(
                                  foregroundColor: scheme.onPrimary,
                                  minimumSize: const Size(44, 44),
                                  textStyle: DialTypeScale.label.copyWith(
                                    fontWeight: FontWeight.w700,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                                onPressed: () => _change(_capture.undo),
                                child: const Text(MoodSheetCopy.undo),
                              )
                            else
                              const SizedBox(width: DialSpace.s),
                          ],
                        ),
                      ),
              ),
              const SizedBox(width: DialSpace.xs),
              FilledButton(
                key: MoodSheet.doneKey,
                style: FilledButton.styleFrom(minimumSize: const Size(64, 44)),
                onPressed: _done,
                child: const Text(MoodSheetCopy.done),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _controls(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final Widget when = PillSegments<MoodSpan>(
      segments: const <({MoodSpan value, String label, String spoken})>[
        (
          value: MoodSpan.now,
          label: MoodSheetCopy.rightNow,
          spoken: MoodSheetCopy.rightNow,
        ),
        (
          value: MoodSpan.today,
          label: MoodSheetCopy.todayOverall,
          spoken: MoodSheetCopy.todayOverall,
        ),
      ],
      selected: _span,
      onChanged: (MoodSpan span) => setState(() {
        _span = span;
        if (_saved != null) _sync();
      }),
    );
    final Widget cantSay = PillToggle(
      key: MoodSheet.cantSayKey,
      selected: _capture.draft.cantSay,
      exclusive: false,
      color: Colors.transparent,
      selectedColor: scheme.primary,
      selectedSide: BorderSide(color: scheme.primary),
      restForeground: scheme.onSurface,
      minHeight: 40,
      padding: const EdgeInsets.symmetric(horizontal: DialSpace.s),
      onPressed: () => _change(_capture.toggleCantSay),
      child: Text(
        moodCantSayLabel,
        style: TextStyle(
          color: _capture.draft.cantSay ? scheme.onPrimary : scheme.onSurface,
          decorationColor: colors.line,
        ),
      ),
    );
    // Neither changes height as a log fills in, so the wheel under them
    // stays put either way: one row, the switch scrolling sideways, until
    // large text, then Can't say under the switch.
    final bool large = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Padding(
      padding: const EdgeInsets.fromLTRB(DialSpace.s, 4, DialSpace.s, 4),
      child: large
          ? Wrap(
              spacing: DialSpace.xs,
              runSpacing: DialSpace.xs,
              children: <Widget>[when, cantSay],
            )
          : Row(
              children: <Widget>[
                Flexible(child: when),
                const SizedBox(width: DialSpace.xs),
                cantSay,
              ],
            ),
    );
  }

  Widget _feelings(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final MoodDraft d = _capture.draft;
    final TextStyle hint = DialTypeScale.bodyS.copyWith(color: colors.muted);
    final Widget row;
    if (d.cantSay) {
      row = Text(MoodSheetCopy.cantSayHint, style: hint);
    } else if (d.feelings.isEmpty) {
      row = Text(MoodSheetCopy.startHint, style: hint);
    } else {
      row = Row(
        children: <Widget>[
          for (int i = 0; i < d.feelings.length; i++)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: _FeelingChip(
                key: MoodSheet.feelingKey(i),
                index: i,
                feeling: d.feelings[i],
                active: i == d.active,
                onSelect: () => setState(() => _capture.select(i)),
                onRemove: () => _change(() => _capture.remove(i)),
              ),
            ),
          if (d.feelings.length < maxMoodFeelings)
            MoodChip(
              key: MoodSheet.mixedKey,
              label: _capture.armed
                  ? MoodSheetCopy.mixedArmed
                  : MoodSheetCopy.mixed,
              on: _capture.armed,
              outlined: true,
              dense: true,
              onTap: () => setState(() => _capture.arm(!_capture.armed)),
            ),
        ],
      );
    }
    // One height whatever it holds, a line of chips scrolling sideways or
    // either hint in full: the wheel under it never moves.
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    const EdgeInsets inset = EdgeInsets.symmetric(horizontal: DialSpace.s);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        double tallest = math.max(44, scaler.scale(14) * 1.2 + 14);
        for (final String text in <String>[
          MoodSheetCopy.startHint,
          MoodSheetCopy.cantSayHint,
        ]) {
          final TextPainter p = TextPainter(
            text: TextSpan(text: text, style: hint),
            textScaler: scaler,
            textDirection: Directionality.of(context),
          )..layout(maxWidth: constraints.maxWidth - inset.horizontal);
          tallest = math.max(tallest, p.height + 8);
          p.dispose();
        }
        return SizedBox(
          height: tallest,
          child: d.feelings.isEmpty
              ? Padding(
                  padding: inset,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: row,
                  ),
                )
              : SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: inset,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: row,
                  ),
                ),
        );
      },
    );
  }

  Widget _section(BuildContext context, String label, List<Widget> children) =>
      Padding(
        padding: const EdgeInsets.fromLTRB(DialSpace.s, 6, DialSpace.s, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
              child: Text(
                label,
                style: DialTypeScale.bodyS.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: DialColors.of(context).muted,
                ),
              ),
            ),
            ...children,
          ],
        ),
      );

  Widget _words(BuildContext context) {
    final MoodDraft d = _capture.draft;
    final MoodFeeling? f = d.cantSay ? null : d.activeFeeling;
    final TextStyle guide = DialTypeScale.bodyS.copyWith(
      color: DialColors.of(context).muted,
      height: 1.4,
    );
    if (f == null) {
      return _section(context, MoodSheetCopy.words, <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            d.cantSay ? MoodSheetCopy.nothingToName : MoodSheetCopy.wordsGuide,
            style: guide,
          ),
        ),
      ]);
    }
    final Map<String, int> uses = ref.watch(
      moodWordUsesProvider(widget.moodID),
    );
    final List<String> shortlist = moodShortlist(f.family, uses);
    return _section(context, MoodSheetCopy.wordFor, <Widget>[
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: <Widget>[
          for (final String id in <String>[
            ...shortlist,
            if (f.word != null && !shortlist.contains(f.word)) f.word!,
          ])
            MoodChip(
              key: MoodSheet.wordKey(id),
              label: moodWord(id)?.label ?? id,
              on: f.word == id,
              onTap: () => _change(() => _capture.setWord(id)),
            ),
          MoodChip(
            key: MoodSheet.allWordsKey,
            label: MoodSheetCopy.allWords(f.family),
            outlined: true,
            onTap: () => unawaited(_openWords(f.family, uses)),
          ),
        ],
      ),
    ]);
  }

  Future<void> _openWords(String family, Map<String, int> uses) async {
    final String? picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => MoodWordSheet(
        family: family,
        uses: uses,
        selected: _capture.draft.activeFeeling?.word,
      ),
    );
    if (!mounted || picked == null) return;
    if (_capture.draft.activeFeeling?.word == picked) return;
    _change(() => _capture.setWord(picked));
  }

  Widget _noteSection(BuildContext context) =>
      _section(context, MoodSheetCopy.note, <Widget>[
        MoodNoteField(
          controller: _note,
          focusNode: _noteFocus,
          onChanged: _noteChanged,
          errorText: _noteError,
          unfocusOnTapOutside: false,
          helperText: !_capture.draft.answered && moodNoteOf(_note.text) != null
              ? MoodSheetCopy.noteWaits
              : null,
        ),
      ]);

  Widget _aboutSection(BuildContext context) {
    final List<Vice> habits =
        ref.watch(unarchivedViceListProvider).value ?? const <Vice>[];
    final List<Vice> picked = <Vice>[
      for (final Vice v in habits)
        if (_about.contains(moodHabitTag(v.id))) v,
    ];
    void toggle(String tag) => setState(() {
      if (_about.contains(tag)) {
        _about.remove(tag);
      } else if (_about.length < maxMoodAbout) {
        _about.add(tag);
      }
      if (_saved != null) _sync();
    });
    return _section(context, MoodSheetCopy.about, <Widget>[
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: <Widget>[
          for (final MapEntry<String, String> a in moodAboutLabels.entries)
            MoodChip(
              key: MoodSheet.aboutKey(a.key),
              label: a.value,
              on: _about.contains(a.key),
              dense: true,
              onTap: () => toggle(a.key),
            ),
          if (habits.isNotEmpty)
            MoodChip(
              key: MoodSheet.habitKey,
              label: picked.isEmpty
                  ? MoodSheetCopy.aHabit
                  : picked.map((Vice v) => v.name).join(', '),
              trailing: Transform.rotate(
                angle: _habitsOpen ? 0 : math.pi,
                child: const TrainIcon(TrainGlyph.up, size: 16),
              ),
              on: picked.isNotEmpty,
              expanded: _habitsOpen,
              dense: true,
              onTap: () => setState(() => _habitsOpen = !_habitsOpen),
            ),
        ],
      ),
      if (_habitsOpen && habits.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (final Vice v in habits)
                MoodChip(
                  key: MoodSheet.aboutKey(moodHabitTag(v.id)),
                  label: v.name,
                  on: _about.contains(moodHabitTag(v.id)),
                  dense: true,
                  onTap: () => toggle(moodHabitTag(v.id)),
                ),
            ],
          ),
        ),
    ]);
  }
}

/// One feeling so far: its family's dot, its word or family, its strength,
/// and a cross that removes it. The active one, which the word chips act on,
/// has the heavier edge.
class _FeelingChip extends StatelessWidget {
  const _FeelingChip({
    super.key,
    required this.index,
    required this.feeling,
    required this.active,
    required this.onSelect,
    required this.onRemove,
  });

  final int index;
  final MoodFeeling feeling;
  final bool active;
  final VoidCallback onSelect;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final MoodFeelingDisplay shown = moodFeelingDisplay(
      feeling,
      MoodColors.of(context),
    );
    final OutlinedBorder shape = Skin.of(context).pill(
      BorderSide(
        color: active ? scheme.primary : scheme.outline,
        width: active ? 2 : 1,
      ),
    );
    return Semantics(
      button: true,
      selected: active,
      label: 'Feeling ${index + 1}: ${moodFeelingWords(feeling)}',
      onTap: onSelect,
      customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
        const CustomSemanticsAction(label: 'Remove'): onRemove,
      },
      excludeSemantics: true,
      child: SkinChrome(
        part: SkinPart.chip,
        states: <WidgetState>{if (active) WidgetState.selected},
        child: Material(
          color: scheme.surface,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onSelect,
            customBorder: shape,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const SizedBox(width: 10),
                  Container(
                    width: 10,
                    height: 10,
                    decoration: ShapeDecoration(
                      color: shown.hue.fill,
                      shape: Skin.of(context).circle(),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      shown.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DialTypeScale.label.copyWith(fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    feeling.strength == null ? '–' : '${feeling.strength}/5',
                    style: DialTypeScale.bodyS.copyWith(
                      fontSize: 13,
                      color: colors.muted,
                    ),
                  ),
                  InkResponse(
                    key: MoodSheet.removeKey(index),
                    onTap: onRemove,
                    radius: 18,
                    child: SizedBox.square(
                      dimension: 40,
                      child: Center(
                        child: Text(
                          '×',
                          style: DialTypeScale.label.copyWith(
                            fontSize: 17,
                            color: colors.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A chip of the wheel's sheet, dressed as the skin dresses chips: a word, an
/// about tag, "+ Mixed" or "All … words" ([outlined], an action rather than a
/// choice).
class MoodChip extends StatelessWidget {
  const MoodChip({
    super.key,
    required this.label,
    required this.onTap,
    this.on = false,
    this.outlined = false,
    this.dense = false,
    this.expanded,
    this.trailing,
  });

  final String label;
  final Widget? trailing;
  final VoidCallback onTap;
  final bool on;
  final bool outlined;
  final bool dense;
  // For a chip that opens more chips under it.
  final bool? expanded;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final Color ground = on
        ? scheme.primary
        : outlined
        ? Colors.transparent
        : scheme.surfaceContainerLow;
    final Color ink = on ? scheme.onPrimary : scheme.onSurface;
    final OutlinedBorder shape = Skin.of(context).pill(
      BorderSide(
        color: on ? ground : scheme.outline,
        width: outlined ? 1.5 : 1,
      ),
    );
    return Semantics(
      button: true,
      selected: outlined && expanded == null ? null : on,
      expanded: expanded,
      child: SkinChrome(
        part: SkinPart.chip,
        states: <WidgetState>{if (on) WidgetState.selected},
        child: Material(
          color: ground,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            customBorder: shape,
            overlayColor: WidgetStatePropertyAll<Color>(
              skinInk(context, SkinPart.chip, ink.withValues(alpha: 0.12)),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: dense ? 12 : 14,
                  vertical: 6,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        skinLabel(context, label),
                        textAlign: TextAlign.center,
                        style: DialTypeScale.label.copyWith(
                          color: ink,
                          fontSize: dense ? 13 : 14,
                          fontWeight: outlined
                              ? FontWeight.w500
                              : FontWeight.w600,
                          height: 1.2,
                        ),
                      ),
                    ),
                    if (trailing case final Widget t)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: 4),
                        child: IconTheme.merge(
                          data: IconThemeData(color: ink),
                          child: t,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Every word of a family: a row per everyday word, the finer words under
/// it as chips on the row, the rows in the order of the person's own use.
/// Pops the word picked.
class MoodWordSheet extends StatelessWidget {
  const MoodWordSheet({
    super.key,
    required this.family,
    required this.uses,
    this.selected,
  });

  final String family;
  final Map<String, int> uses;
  final String? selected;

  @override
  Widget build(BuildContext context) {
    final MediaQueryData media = MediaQuery.of(context);
    final DialColors colors = DialColors.of(context);
    final List<MoodWordRow> rows = moodWordRows(family, uses);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.82),
      child: MediaQuery(
        data: media.copyWith(
          textScaler: media.textScaler.clamp(maxScaleFactor: 2),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                DialSpace.m,
                14,
                DialSpace.s,
                8,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        MoodSheetCopy.wordSheetTitle(family),
                        style: DialTypeScale.displayM.copyWith(fontSize: 18),
                      ),
                    ),
                  ),
                  MoodChip(
                    label: MoodSheetCopy.close,
                    outlined: true,
                    dense: true,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.only(bottom: 16 + media.padding.bottom),
                children: <Widget>[
                  for (final MoodWordRow row in rows)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: colors.line)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: <Widget>[
                            _MainWord(
                              word: row.word,
                              on: selected == row.word.id,
                            ),
                            for (final MoodWordDef w in row.finer)
                              MoodChip(
                                key: MoodSheet.wordKey(w.id),
                                label: w.label,
                                on: selected == w.id,
                                dense: true,
                                onTap: () => Navigator.of(context).pop(w.id),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MainWord extends StatelessWidget {
  const _MainWord({required this.word, required this.on});

  final MoodWordDef word;
  final bool on;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final OutlinedBorder shape = RoundedRectangleBorder(
      borderRadius: skinRadius(context, 10),
    );
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        key: MoodSheet.wordKey(word.id),
        color: on ? scheme.primary : Colors.transparent,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).pop(word.id),
          customBorder: shape,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 96),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Text(
                word.label,
                style: DialTypeScale.displayM.copyWith(
                  fontSize: 15,
                  color: on ? scheme.onPrimary : scheme.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
