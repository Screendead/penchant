import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/gate.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/train_actions.dart';
import 'package:tracker/train/widgets/gate_cards.dart';

/// The safety questions one card at a time, then what they conclude. Writes
/// nothing: [onDone] gets the rule's result and whether a return from pacing
/// was confirmed, and the page decides what to store.
class TrainGate extends StatefulWidget {
  const TrainGate({
    super.key,
    required this.onDone,
    this.firstRun = false,
    this.cleared = false,
    this.pacingNow = false,
    this.onNotCleared,
  });

  final void Function(GateResult result, {required bool returnConfirmed})
  onDone;

  /// Before any plan exists: an opening card, and setup follows the result.
  final bool firstRun;

  /// The way back after "see a doctor first" (evidence §1.3): he confirms a
  /// doctor's clearance, then answers sections B and C.
  final bool cleared;

  /// He is pacing because a check-in saw him worse the day after a session,
  /// so a clear result alone does not end it.
  final bool pacingNow;

  /// The clearance was answered "not yet": nothing changes.
  final VoidCallback? onNotCleared;

  static const String introTitle = 'A few safety questions first';
  static const String introBody =
      'Before Train sets you a plan it asks what a doctor would: about your '
      'heart, your breathing, and how effort leaves you feeling. Your '
      'answers decide whether you start the programme, start more gently, '
      'or see a doctor first. They are sealed in your journal.';
  static const String introAction = 'Begin';
  static const String next = 'Next';
  static const String back = 'Back';
  static const String change = 'Change an answer';
  static const String clearedYes = 'Yes, cleared';
  static const String clearedNo = 'Not yet';

  /// Asked only of someone pacing whose answers came back clear (§1.3: two
  /// clear screens in a row and a clinician's agreement).
  static const GateQuestion returnQuestion = GateQuestion(
    id: 'return',
    text:
        'Were your answers also clear the last time you took these '
        'questions, four weeks or more ago, and does a clinician agree you '
        'are ready for the full programme?',
    kind: GateAnswerKind.yesNo,
    detail:
        'Both need to be true to leave pacing. If either is not, you keep '
        'pacing and answer again in four weeks.',
  );
  static const String stillPacing =
      'These answers are clear, which is a good sign. Leaving pacing takes '
      'two clear sets in a row, four weeks apart, and a clinician’s '
      'agreement, so pacing carries on for now.';

  static String actionLabel(GateOutcome outcome, {required bool firstRun}) =>
      !firstRun
      ? 'Save'
      : switch (outcome) {
          GateOutcome.normal => 'Set up your plan',
          GateOutcome.pacing => 'Set up pacing',
          GateOutcome.seeDoctor => 'Set it up for later',
        };

  @override
  State<TrainGate> createState() => _TrainGateState();
}

class _TrainGateState extends State<TrainGate> {
  final Map<String, Object> _answers = <String, Object>{};

  // Grows and shrinks with the answers: the follow-ups and the pacing walk
  // join only when the answers call for them.
  List<GateQuestion> get _questions =>
      gateQuestionsFor(_answers, cleared: widget.cleared);
  late bool _intro = widget.firstRun;
  int _index = 0;
  GateResult? _result;
  bool _askReturn = false;
  bool? _returnPick;
  bool? _returnConfirmed;

  final GlobalKey _top = GlobalKey();

  GateQuestion get _question => _questions[_index];

  /// Each step replaces the last in place, so a page scrolled down to Next
  /// would otherwise show the next question's empty scales with its title
  /// above the fold, reading as the same question cleared.
  void _toTop() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final BuildContext? top = _top.currentContext;
    if (top != null && top.mounted) Scrollable.ensureVisible(top);
  });

  void _step(VoidCallback change) {
    setState(change);
    _toTop();
  }

  void _next() {
    if (_question.id == gateDoctorClearance.id &&
        _answers[_question.id] != true) {
      widget.onNotCleared?.call();
      return;
    }
    if (_index < _questions.length - 1) {
      _step(() => _index++);
      return;
    }
    final GateResult result = gateOutcome(_answers);
    _step(() {
      _result = result;
      _askReturn = widget.pacingNow && result.outcome == GateOutcome.normal;
      _returnConfirmed = null;
    });
  }

  void _back() => _step(() {
    if (_result != null) {
      _result = null;
      _askReturn = false;
      _returnPick = null;
    } else if (_index > 0) {
      _index--;
    } else {
      _intro = widget.firstRun;
    }
  });

  @override
  Widget build(BuildContext context) =>
      KeyedSubtree(key: _top, child: _build(context));

  Widget _build(BuildContext context) {
    if (_intro) {
      return _Intro(onBegin: () => _step(() => _intro = false));
    }

    final GateResult? result = _result;
    if (result == null) {
      final GateQuestion q = _question;
      final bool clearance = q.id == gateDoctorClearance.id;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          GateQuestionCard(
            // A fresh card for each question: its scales start unpicked.
            key: ValueKey<String>(q.id),
            question: q,
            answer: _answers[q.id],
            onAnswer: (Object a) => setState(() => _answers[q.id] = a),
            number: _index + 1,
            of: _questions.length,
            yesLabel: clearance ? TrainGate.clearedYes : 'Yes',
            noLabel: clearance ? TrainGate.clearedNo : 'No',
          ),
          const SizedBox(height: DialSpace.m),
          FilledButton(
            onPressed: _answers.containsKey(q.id) ? _next : null,
            child: const Text(TrainGate.next),
          ),
          if (_index > 0 || widget.firstRun)
            TextButton(onPressed: _back, child: const Text(TrainGate.back)),
        ],
      );
    }

    if (_askReturn && _returnConfirmed == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          GateQuestionCard(
            question: TrainGate.returnQuestion,
            answer: _returnPick,
            onAnswer: (Object a) => setState(() => _returnPick = a == true),
          ),
          const SizedBox(height: DialSpace.m),
          FilledButton(
            onPressed: _returnPick == null
                ? null
                : () => _step(() => _returnConfirmed = _returnPick),
            child: const Text(TrainGate.next),
          ),
          TextButton(onPressed: _back, child: const Text(TrainGate.back)),
        ],
      );
    }

    final bool confirmed = _returnConfirmed ?? false;
    final GateOutcome settled = settledGate(
      result,
      pacingNow: widget.pacingNow,
      returnConfirmed: confirmed,
    );
    final GateResult shown = settled == result.outcome
        ? result
        : const GateResult(
            GateOutcome.pacing,
            reasons: <String>[TrainGate.stillPacing],
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        GateResultCard(
          result: shown,
          action: FilledButton(
            onPressed: () => widget.onDone(result, returnConfirmed: confirmed),
            child: ButtonWords(
              TrainGate.actionLabel(settled, firstRun: widget.firstRun),
            ),
          ),
        ),
        const SizedBox(height: DialSpace.xs),
        TextButton(
          onPressed: _back,
          child: Text(
            TrainGate.change,
            style: TextStyle(color: DialColors.of(context).muted),
          ),
        ),
      ],
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro({required this.onBegin});

  final VoidCallback onBegin;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: DialSpace.xl),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Semantics(
            header: true,
            child: Text(
              TrainGate.introTitle,
              style: DialType.of(context).displayL,
            ),
          ),
        ),
        const SizedBox(height: DialSpace.s),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(TrainGate.introBody, style: theme.textTheme.bodyLarge),
        ),
        const SizedBox(height: DialSpace.xl),
        FilledButton(
          onPressed: onBegin,
          child: const Text(TrainGate.introAction),
        ),
      ],
    );
  }
}

/// A button's label that may run to two lines at large text sizes and still
/// sit inside its pill.
class ButtonWords extends StatelessWidget {
  const ButtonWords(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Text(text, textAlign: TextAlign.center),
  );
}
