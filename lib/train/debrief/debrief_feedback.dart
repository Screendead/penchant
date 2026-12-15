// The debrief's second part: the questions about the session. One page,
// every answer a tap and none of them needed, and one line in the person's
// own words.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/debrief/debrief_facts.dart';
import 'package:tracker/train/debrief/debrief_words.dart';
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/figures/exercise_figure.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/design/skins/skin_shape.dart';

class DebriefFeedbackForm extends StatefulWidget {
  const DebriefFeedbackForm({
    super.key,
    required this.title,
    required this.exercises,
    required this.onSend,
    required this.onClose,
    this.onLater,
    this.initial,
    this.initialNote,
    this.toCoach = true,
    this.editing = false,
  });

  /// The session's title.
  final String title;
  final List<ExerciseDone> exercises;
  final SessionFeedback? initial;
  final String? initialNote;

  /// Whether the answers go on to a coach, for the words.
  final bool toCoach;

  /// The person is changing answers already saved.
  final bool editing;

  /// Saves; the words to show when it could not, else null.
  final Future<String?> Function(SessionFeedback feedback, String? note) onSend;
  final VoidCallback? onLater;
  final VoidCallback onClose;

  @override
  State<DebriefFeedbackForm> createState() => _DebriefFeedbackFormState();
}

class _DebriefFeedbackFormState extends State<DebriefFeedbackForm> {
  late LoadFeel? _load = widget.initial?.load;
  late int? _enjoy = widget.initial?.enjoy;
  late final Map<int, StepFeel> _steps = <int, StepFeel>{
    for (final StepFeedback s
        in widget.initial?.steps ?? const <StepFeedback>[])
      s.step: s.feel,
  };
  late final Set<PainArea> _pain = <PainArea>{...?widget.initial?.pain};
  late final Set<Blocker> _blockers = <Blocker>{...?widget.initial?.blockers};
  late NextWish? _next = widget.initial?.next;
  late final TextEditingController _note = TextEditingController(
    text: widget.initialNote,
  );
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _note.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  SessionFeedback get _feedback => SessionFeedback(
    enjoy: _enjoy,
    load: _load,
    steps: <StepFeedback>[
      for (final ExerciseDone e in widget.exercises)
        if (_steps[e.step] case final StepFeel feel) (step: e.step, feel: feel),
    ],
    pain: <PainArea>[
      for (final PainArea p in PainArea.values)
        if (_pain.contains(p)) p,
    ],
    blockers: <Blocker>[
      for (final Blocker b in Blocker.values)
        if (_blockers.contains(b)) b,
    ],
    next: _next,
  );

  bool get _answered =>
      !_feedback.isEmpty || _note.text.trim().isNotEmpty || widget.editing;

  void _tap(VoidCallback change) {
    HapticFeedback.selectionClick();
    setState(() {
      change();
      _error = null;
    });
  }

  void _toggle<T>(Set<T> set, T value, int most) => _tap(() {
    if (!set.remove(value) && set.length < most) set.add(value);
  });

  Future<void> _send() async {
    if (_sending) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _sending = true;
      _error = null;
    });
    final String note = _note.text.trim();
    final String? error = await widget.onSend(
      _feedback,
      note.isEmpty ? null : note,
    );
    if (!mounted) return;
    setState(() {
      _sending = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    final DialColors dial = DialColors.of(context);
    final int questions = widget.exercises.isEmpty ? 5 : 6;
    return TrainRoute(
      close: true,
      eyebrow: '${widget.title} · $questions quick questions',
      title: 'How was it?',
      onBack: widget.onClose,
      pinned: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_error case final String error)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: DialTypeScale.bodyS.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ),
          TrainButton(
            label: widget.editing
                ? 'Save'
                : widget.toCoach
                ? 'Send to your coach'
                : 'Save',
            large: true,
            hue: train.accent,
            onPressed: _answered && !_sending ? _send : null,
          ),
          if (widget.onLater != null)
            Center(
              child: TrainButton(
                label: 'Later',
                kind: TrainButtonKind.quiet,
                expand: false,
                onPressed: _sending ? null : widget.onLater,
              ),
            ),
        ],
      ),
      children: <Widget>[
        _Question(
          askWholeSession,
          TrainChoiceChips<LoadFeel>(
            options: <(LoadFeel, String)>[
              for (final LoadFeel v in LoadFeel.values) (v, loadFeelWord(v)),
            ],
            selected: <LoadFeel>{?_load},
            even: true,
            hue: train.accent,
            onTap: (LoadFeel v) => _tap(() => _load = _load == v ? null : v),
          ),
        ),
        _Question(
          askEnjoyed,
          TrainScale(
            value: _enjoy,
            lowLabel: enjoyLow,
            highLabel: enjoyHigh,
            hue: train.accent,
            onChanged: (int v) => _tap(() => _enjoy = _enjoy == v ? null : v),
          ),
        ),
        if (widget.exercises.isNotEmpty)
          _Question(
            widget.exercises.length == 1 ? askOneExercise : askEachExercise,
            hint: widget.exercises.length == 1
                ? oneExerciseHint
                : eachExerciseHint,
            TrainCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: TrainRows(
                inset: 16,
                children: <Widget>[
                  for (final ExerciseDone e in widget.exercises)
                    _FeelRow(
                      exercise: e,
                      feel: _steps[e.step],
                      onTap: (StepFeel v) => _tap(() {
                        if (_steps[e.step] == v) {
                          _steps.remove(e.step);
                        } else {
                          _steps[e.step] = v;
                        }
                      }),
                    ),
                ],
              ),
            ),
          ),
        _Question(
          askHurt,
          hint: hurtHint,
          TrainChoiceChips<PainArea>(
            options: <(PainArea, String)>[
              for (final PainArea v in PainArea.values) (v, painAreaWord(v)),
            ],
            selected: _pain,
            hue: train.accent,
            onTap: (PainArea v) => _toggle(_pain, v, maxFeedbackPain),
          ),
        ),
        _Question(
          askInTheWay,
          hint: inTheWayHint,
          TrainChoiceChips<Blocker>(
            options: <(Blocker, String)>[
              for (final Blocker v in Blocker.values) (v, blockerWord(v)),
            ],
            selected: _blockers,
            hue: train.accent,
            onTap: (Blocker v) => _toggle(_blockers, v, maxFeedbackBlockers),
          ),
        ),
        _Question(
          askNextTime,
          TrainChoiceChips<NextWish>(
            options: <(NextWish, String)>[
              for (final NextWish v in nextWishOrder) (v, nextWishWord(v)),
            ],
            selected: <NextWish>{?_next},
            even: true,
            hue: train.accent,
            onTap: (NextWish v) => _tap(() => _next = _next == v ? null : v),
          ),
        ),
        TextField(
          controller: _note,
          minLines: 2,
          maxLines: 4,
          maxLength: maxDebriefNote,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          style: DialTypeScale.body.copyWith(
            color: theme.colorScheme.onSurface,
          ),
          decoration: InputDecoration(
            hintText: widget.toCoach ? askAnythingElse : askAnythingElseAlone,
            hintStyle: DialTypeScale.body.copyWith(color: dial.muted),
            counterText: '',
            filled: true,
            fillColor: theme.colorScheme.surfaceContainerLow,
            contentPadding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            enabledBorder: OutlineInputBorder(
              borderRadius: skinRadius(context, DialRadius.tile),
              borderSide: BorderSide(color: dial.line),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: skinRadius(context, DialRadius.tile),
              borderSide: BorderSide(
                color: theme.colorScheme.onSurface,
                width: 2,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Question extends StatelessWidget {
  const _Question(this.words, this.answer, {this.hint});

  final String words;
  final String? hint;
  final Widget answer;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: DialSpace.xl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Semantics(
            header: true,
            child: Text(
              words,
              style: DialTypeScale.displayM.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ),
        if (hint != null)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              hint!,
              style: DialTypeScale.bodyS.copyWith(
                color: DialColors.of(context).muted,
              ),
            ),
          ),
        const SizedBox(height: 10),
        answer,
      ],
    ),
  );
}

class _FeelRow extends StatelessWidget {
  const _FeelRow({
    required this.exercise,
    required this.feel,
    required this.onTap,
  });

  final ExerciseDone exercise;
  final StepFeel? feel;
  final ValueChanged<StepFeel> onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    final DialColors dial = DialColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              DecoratedBox(
                decoration: BoxDecoration(
                  color: dial.surface2,
                  borderRadius: skinRadius(context, 10),
                ),
                child: SizedBox.square(
                  dimension: 36,
                  child: Center(
                    child: ExcludeSemantics(
                      child: ExerciseFigure(
                        figure: exercise.figure ?? 'generic',
                        size: 31,
                        animate: false,
                        accent: train.phase(TrainPhase.work).fill,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      exercise.name,
                      style: DialTypeScale.label.copyWith(
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    if (exercise.done.isNotEmpty)
                      Text(
                        exercise.done,
                        style: DialTypeScale.bodyS.copyWith(color: dial.muted),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Semantics(
            container: true,
            label: 'How ${exercise.name} felt',
            child: TrainChoiceChips<StepFeel>(
              options: <(StepFeel, String)>[
                for (final StepFeel v in StepFeel.values) (v, stepFeelWord(v)),
              ],
              selected: <StepFeel>{?feel},
              dense: true,
              even: true,
              hue: train.accent,
              onTap: onTap,
            ),
          ),
        ],
      ),
    );
  }
}
