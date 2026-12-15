import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/mood_palette.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/mood/mood_display.dart';
import 'package:tracker/mood/mood_marks.dart';
import 'package:tracker/mood/mood_vocabulary.dart';
import 'package:tracker/mood/mood_wheel_seam.dart';
import 'package:tracker/mood/mood_writes.dart';
import 'package:tracker/providers/unarchived_vice_list_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/widgets/amount_sheet_frame.dart';
import 'package:tracker/widgets/pill_toggle.dart';

/// One mood log, to read and change: each feeling's word and strength, what it
/// was about; Delete with Undo. The wheel, once it lands, changes the rest.
class MoodLogSheet extends ConsumerStatefulWidget {
  const MoodLogSheet({super.key, required this.mood});

  final Mood mood;

  static const String title = 'How you felt';
  static const String wordLabel = 'Word';
  static const String strengthLabel = 'How strong';
  static const String aboutLabel = 'What it was about';
  static const String moreWords = 'More words';
  static const String saveLabel = 'Save';
  static const String deleteLabel = 'Delete';
  static const String wheelLabel = 'Change on the wheel';
  static const String removeLabel = 'Remove';
  static const String lockedMessage =
      'These feelings will not open on this device.';

  static const Key saveKey = ValueKey<String>('mood-save');
  static const Key deleteKey = ValueKey<String>('mood-delete');

  /// "Tuesday 15 December, 09:10", or "Tuesday 15 December overall".
  static String when(Mood mood, {required bool alwaysUse24HourFormat}) {
    final MoodLog? log = mood.log;
    if (log != null && log.span == MoodSpan.today) {
      final DateTime day = log.day == null
          ? mood.at
          : DateTime.tryParse(log.day!) ?? mood.at;
      return '${formatDay(day)} overall';
    }
    return formatDayAndTime(
      mood.at,
      alwaysUse24HourFormat: alwaysUse24HourFormat,
    );
  }

  static Future<void> show(BuildContext context, Mood mood) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => MoodLogSheet(mood: mood),
      );

  @override
  ConsumerState<MoodLogSheet> createState() => _MoodLogSheetState();
}

class _MoodLogSheetState extends ConsumerState<MoodLogSheet> {
  late List<MoodFeeling> _feelings = <MoodFeeling>[
    ...?widget.mood.log?.feelings,
  ];
  late List<String> _about = <String>[...?widget.mood.log?.about];
  // Families whose finer words are shown.
  final Set<String> _allWords = <String>{};

  MoodLog? get _read => widget.mood.log;

  bool get _changed {
    final MoodLog? log = _read;
    if (log == null) return false;
    return !_same(_feelings, log.feelings) || !_same(_about, log.about);
  }

  static bool _same<T>(List<T> a, List<T> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  MoodLog _changedLog() {
    final MoodLog log = _read!;
    return log.copyWith(
      feelings: _same(_feelings, log.feelings) ? null : _feelings,
      about: _about,
    );
  }

  void _setFeeling(int i, MoodFeeling f) =>
      setState(() => _feelings = <MoodFeeling>[..._feelings]..[i] = f);

  // A word or strength picked here has no touch behind it: the touch is where
  // the finger lifted, and it would now say something else.
  MoodFeeling _with(
    MoodFeeling f, {
    String? Function()? word,
    int? Function()? strength,
  }) => MoodFeeling(
    family: f.family,
    word: word == null ? f.word : word(),
    strength: strength == null ? f.strength : strength(),
    touch: strength == null ? f.touch : null,
    rest: f.rest,
  );

  Future<void> _save() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool h24 = MediaQuery.alwaysUse24HourFormatOf(context);
    final MoodLog changed = _changedLog();
    Navigator.of(context).pop();
    await saveMoodChange(
      ref,
      messenger,
      widget.mood,
      changed,
      alwaysUse24HourFormat: h24,
    );
  }

  Future<void> _delete() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool h24 = MediaQuery.alwaysUse24HourFormatOf(context);
    Navigator.of(context).pop();
    await deleteMoodWithUndo(
      ref,
      messenger,
      widget.mood,
      alwaysUse24HourFormat: h24,
    );
  }

  Future<void> _wheel(MoodWheelOpener open) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool h24 = MediaQuery.alwaysUse24HourFormatOf(context);
    final MoodLog? picked = await open(context, (
      initial: _changed ? _changedLog() : _read,
      activityID: _read?.activityID,
      habitName: null,
      at: widget.mood.at,
    ));
    if (picked == null || !mounted) return;
    Navigator.of(context).pop();
    await saveMoodChange(
      ref,
      messenger,
      widget.mood,
      picked,
      alwaysUse24HourFormat: h24,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final MoodColors moodColors = MoodColors.of(context);
    final bool h24 = MediaQuery.alwaysUse24HourFormatOf(context);
    final MoodLog? log = _read;
    final List<Vice> all = ref.watch(viceListProvider).value ?? const <Vice>[];
    final List<Vice> unarchived =
        ref.watch(unarchivedViceListProvider).value ?? const <Vice>[];
    final MoodWheelOpener? wheel = ref.watch(moodWheelOpenerProvider);
    final String detail = log == null ? '' : moodLogDetail(log, all);

    return AmountSheetFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    MoodLogSheet.title,
                    style: DialTypeScale.displayM.copyWith(fontSize: 20),
                  ),
                ),
              ),
              SheetCloseButton(onPressed: () => Navigator.of(context).pop()),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: DialSpace.m),
            child: Text(
              <String>[
                MoodLogSheet.when(widget.mood, alwaysUse24HourFormat: h24),
                if (detail.isNotEmpty) detail,
              ].join(' · '),
              style: moodMuted(context, size: 14),
            ),
          ),
          if (log == null)
            Text(MoodLogSheet.lockedMessage, style: theme.textTheme.bodyMedium)
          else ...<Widget>[
            if (log.cantSay || _feelings.isEmpty)
              MoodLogWords(log: log)
            else
              for (final (int i, MoodFeeling f) in _feelings.indexed)
                _FeelingEditor(
                  feeling: f,
                  hue: moodColors.family(f.family),
                  allWords: _allWords.contains(f.family),
                  onMoreWords: () => setState(() => _allWords.add(f.family)),
                  onWord: (String? w) =>
                      _setFeeling(i, _with(f, word: () => w)),
                  onStrength: (int? s) =>
                      _setFeeling(i, _with(f, strength: () => s)),
                  onRemove: _feelings.length > 1
                      ? () => setState(
                          () =>
                              _feelings = <MoodFeeling>[..._feelings]
                                ..removeAt(i),
                        )
                      : null,
                ),
            const SizedBox(height: DialSpace.m),
            _Label(MoodLogSheet.aboutLabel),
            Wrap(
              spacing: DialSpace.xs,
              runSpacing: DialSpace.xs,
              children: <Widget>[
                for (final String tag in <String>[
                  ...moodAboutTags,
                  for (final Vice v in unarchived) moodHabitTag(v.id),
                  // A habit since archived keeps its tag here.
                  for (final String t in _about)
                    if (moodTagHabit(t) != null &&
                        !unarchived.any((Vice v) => moodHabitTag(v.id) == t))
                      t,
                ])
                  if (moodAboutLabel(tag, all) case final String label)
                    _Pill(
                      label: label,
                      selected: _about.contains(tag),
                      exclusive: false,
                      onPressed:
                          _about.contains(tag) || _about.length < maxMoodAbout
                          ? () => setState(
                              () => _about = _about.contains(tag)
                                  ? (<String>[..._about]..remove(tag))
                                  : <String>[..._about, tag],
                            )
                          : null,
                    ),
              ],
            ),
          ],
          const SizedBox(height: DialSpace.l),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: DialSpace.xs,
            runSpacing: DialSpace.xs,
            children: <Widget>[
              if (log != null)
                TextButton(
                  key: MoodLogSheet.deleteKey,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    foregroundColor: scheme.error,
                  ),
                  onPressed: _delete,
                  child: const Text(MoodLogSheet.deleteLabel),
                ),
              if (log != null && wheel != null)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 48),
                  ),
                  onPressed: () => unawaited(_wheel(wheel)),
                  child: const Text(MoodLogSheet.wheelLabel),
                ),
              if (log != null)
                FilledButton(
                  key: MoodLogSheet.saveKey,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(96, 48),
                  ),
                  onPressed: _changed ? () => unawaited(_save()) : null,
                  child: const Text(MoodLogSheet.saveLabel),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FeelingEditor extends StatelessWidget {
  const _FeelingEditor({
    required this.feeling,
    required this.hue,
    required this.allWords,
    required this.onMoreWords,
    required this.onWord,
    required this.onStrength,
    required this.onRemove,
  });

  final MoodFeeling feeling;
  final MoodHue hue;
  final bool allWords;
  final VoidCallback onMoreWords;
  final ValueChanged<String?> onWord;
  final ValueChanged<int?> onStrength;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final List<MoodWordDef> words = moodWordsOf(feeling.family);
    final List<MoodWordDef> shown = <MoodWordDef>[
      for (final MoodWordDef w in words)
        if (allWords || w.parent == null || w.id == feeling.word) w,
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: DialSpace.m),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              MoodPetalMark(fill: hue.fill, size: 16),
              const SizedBox(width: DialSpace.xs),
              Expanded(
                child: Text(
                  moodFamilyLabel(feeling.family),
                  style: DialTypeScale.displayM.copyWith(
                    fontSize: 17,
                    color: hue.ink,
                  ),
                ),
              ),
              if (onRemove != null)
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                  onPressed: onRemove,
                  child: const Text(MoodLogSheet.removeLabel),
                ),
            ],
          ),
          const SizedBox(height: DialSpace.xs),
          if (words.isNotEmpty) ...<Widget>[
            const _Label(MoodLogSheet.wordLabel),
            Wrap(
              spacing: DialSpace.xs,
              runSpacing: DialSpace.xs,
              children: <Widget>[
                for (final MoodWordDef w in shown)
                  _Pill(
                    label: w.label,
                    selected: feeling.word == w.id,
                    hue: hue,
                    onPressed: () => onWord(feeling.word == w.id ? null : w.id),
                  ),
                if (shown.length < words.length)
                  _Pill(
                    label: MoodLogSheet.moreWords,
                    selected: false,
                    exclusive: false,
                    onPressed: onMoreWords,
                  ),
              ],
            ),
            const SizedBox(height: DialSpace.s),
          ],
          const _Label(MoodLogSheet.strengthLabel),
          Wrap(
            spacing: DialSpace.xs,
            runSpacing: DialSpace.xs,
            children: <Widget>[
              for (final (int i, String word) in moodStrengthWords.indexed)
                _Pill(
                  label: word,
                  selected: feeling.strength == i + 1,
                  hue: hue,
                  onPressed: () =>
                      onStrength(feeling.strength == i + 1 ? null : i + 1),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: DialSpace.xs),
    child: Text(text, style: moodMuted(context)),
  );
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.selected,
    required this.onPressed,
    this.hue,
    this.exclusive = true,
  });

  final String label;
  final bool selected;
  final VoidCallback? onPressed;
  final MoodHue? hue;
  final bool exclusive;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    return PillToggle(
      selected: selected,
      exclusive: exclusive,
      onPressed: onPressed,
      color: colors.surface2,
      selectedColor: hue?.wash ?? scheme.surfaceContainerLow,
      selectedSide: BorderSide(color: hue?.ink ?? scheme.onSurface, width: 1.5),
      restForeground: scheme.onSurface,
      minHeight: DialSize.minTapTarget,
      child: Text(label),
    );
  }
}
