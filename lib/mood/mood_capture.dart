import 'package:flutter/foundation.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/mood/mood_display.dart';
import 'package:tracker/mood/mood_vocabulary.dart';

/// What the wheel holds while it is open: the feelings, which one the word
/// chips act on, and "can't say".
@immutable
class MoodDraft {
  const MoodDraft({
    this.feelings = const <MoodFeeling>[],
    this.active = -1,
    this.cantSay = false,
  });

  final List<MoodFeeling> feelings;
  final int active;
  final bool cantSay;

  /// A feeling or "can't say": something a log can hold.
  bool get answered => cantSay || feelings.isNotEmpty;

  MoodFeeling? get activeFeeling =>
      active >= 0 && active < feelings.length ? feelings[active] : null;
}

/// One feeling in words, for the status line: "Fear, very · Anxious".
String moodFeelingWords(MoodFeeling f) {
  final String? strength = moodStrengthWord(f.strength);
  final String? word = f.word == null ? null : moodWord(f.word!)?.label;
  return <String>[
    moodFamilyLabel(f.family) +
        (strength == null ? '' : ', ${strength.toLowerCase()}'),
    ?word,
  ].join(' · ');
}

/// The wheel's rules, from the prototype: a touch (or a keyboard pick, with no
/// strength) names a family. It corrects the active feeling unless "+ Mixed"
/// is armed, so a second touch never makes a mixed log by accident; a
/// correction within the same family keeps its word. Each change can be
/// undone, back to the sheet as it opened.
class MoodCapture {
  MoodCapture([this._draft = const MoodDraft()]);

  MoodDraft _draft;
  bool _armed = false;
  final List<({MoodDraft before, String label})> _history =
      <({MoodDraft before, String label})>[];

  MoodDraft get draft => _draft;

  /// "+ Mixed" is on: the next pick adds a second feeling.
  bool get armed => _armed;

  /// What the last change did, for the header; null before any.
  String? get status => _history.isEmpty ? null : _history.last.label;

  bool get canUndo => _history.isNotEmpty;

  String _change(MoodDraft next, String label) {
    _history.add((before: _draft, label: label));
    _draft = next;
    _armed = false;
    return label;
  }

  String pick(String family, {int? strength, MoodTouch? touch}) {
    MoodFeeling feeling = MoodFeeling(
      family: family,
      strength: strength,
      touch: touch,
    );
    final MoodDraft d = _draft;
    if (d.cantSay || d.feelings.isEmpty) {
      return _change(
        MoodDraft(feelings: <MoodFeeling>[feeling], active: 0),
        'Saved: ${moodFeelingWords(feeling)}',
      );
    }
    if (_armed && d.feelings.length < maxMoodFeelings) {
      return _change(
        MoodDraft(
          feelings: <MoodFeeling>[...d.feelings, feeling],
          active: d.feelings.length,
        ),
        'Added: ${moodFeelingWords(feeling)}',
      );
    }
    final MoodFeeling old = d.feelings[d.active];
    if (old.family == family) feeling = feeling.withWord(old.word);
    return _change(
      MoodDraft(
        feelings: <MoodFeeling>[
          for (int i = 0; i < d.feelings.length; i++)
            i == d.active ? feeling : d.feelings[i],
        ],
        active: d.active,
      ),
      'Changed to ${moodFeelingWords(feeling)}',
    );
  }

  /// Picks [word] for the active feeling, or takes it off if it is already
  /// picked. Null when there is no active feeling of the word's family.
  String? setWord(String word) {
    final MoodFeeling? f = _draft.activeFeeling;
    final MoodWordDef? def = moodWord(word);
    if (f == null || def == null || def.family != f.family) return null;
    final bool off = f.word == word;
    final MoodFeeling next = f.withWord(off ? null : word);
    return _change(
      MoodDraft(
        feelings: <MoodFeeling>[
          for (int i = 0; i < _draft.feelings.length; i++)
            i == _draft.active ? next : _draft.feelings[i],
        ],
        active: _draft.active,
      ),
      off
          ? 'Removed ${def.label}'
          : '${def.label} added to ${moodFamilyLabel(f.family)}',
    );
  }

  String toggleCantSay() => _draft.cantSay
      ? _change(const MoodDraft(), 'Can’t say cleared')
      : _change(const MoodDraft(cantSay: true), 'Saved: can’t say');

  String remove(int i) {
    final List<MoodFeeling> left = <MoodFeeling>[..._draft.feelings]
      ..removeAt(i);
    final int active = left.isEmpty
        ? -1
        : _draft.active >= i
        ? (_draft.active - 1).clamp(0, left.length - 1)
        : _draft.active;
    return _change(
      MoodDraft(feelings: left, active: active),
      'Removed ${moodFeelingWords(_draft.feelings[i])}',
    );
  }

  /// Makes feeling [i] the one the word chips act on. Not a change to undo.
  void select(int i) {
    if (i < 0 || i >= _draft.feelings.length) return;
    _draft = MoodDraft(
      feelings: _draft.feelings,
      active: i,
      cantSay: _draft.cantSay,
    );
    _armed = false;
  }

  void arm(bool on) {
    _armed = on && _draft.feelings.length == 1 && !_draft.cantSay;
  }

  /// Puts back the sheet as it was before the last change.
  void undo() {
    if (_history.isEmpty) return;
    _draft = _history.removeLast().before;
    _armed = false;
  }
}
