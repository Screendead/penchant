// What the person says about a session once it is over
// (docs/fitness/coach-contract.md, "After a session"): a few taps, every part
// optional. Kept on the session's sealed log under short keys, and sent to
// the coach under long ones.

import 'package:tracker/train/coach/read.dart';

/// How the session's load felt as a whole.
enum LoadFeel { easy, right, hard }

/// How one step felt.
enum StepFeel { easy, right, hard, pain }

/// Where it hurt.
enum PainArea {
  neck,
  shoulder,
  elbow,
  wrist,
  upperBack,
  lowerBack,
  hip,
  knee,
  ankle,
  foot,
}

/// What got in the way.
enum Blocker {
  time,
  energy,
  sleep,
  stress,
  kit,
  space,
  motivation,
  soreness,
  illness,
  weather,
}

/// What the person wants of the next session.
enum NextWish { more, same, less }

const int maxFeedbackSteps = 12;
const int maxFeedbackPain = 6;
const int maxFeedbackBlockers = 6;

/// Most steps a session lists, so the highest step index is one less
/// (`maxSessionSteps` in lib/train/coach/session_spec.dart).
const int _maxStep = 19;

/// How the step at [step] in `SessionSpec.steps` felt.
typedef StepFeedback = ({int step, StepFeel feel});

class SessionFeedback {
  const SessionFeedback({
    this.enjoy,
    this.load,
    this.steps = const <StepFeedback>[],
    this.pain = const <PainArea>[],
    this.blockers = const <Blocker>[],
    this.next,
  });

  /// 1 (hated it) to 5 (loved it).
  final int? enjoy;
  final LoadFeel? load;
  final List<StepFeedback> steps;
  final List<PainArea> pain;
  final List<Blocker> blockers;
  final NextWish? next;

  bool get isEmpty =>
      enjoy == null &&
      load == null &&
      steps.isEmpty &&
      pain.isEmpty &&
      blockers.isEmpty &&
      next == null;

  int? get _enjoy => enjoy?.clamp(1, 5).toInt();

  Iterable<StepFeedback> get _steps => steps
      .where((StepFeedback s) => s.step >= 0 && s.step <= _maxStep)
      .take(maxFeedbackSteps);

  Iterable<String> get _pain =>
      pain.toSet().take(maxFeedbackPain).map((PainArea p) => p.name);

  Iterable<String> get _blockers =>
      blockers.toSet().take(maxFeedbackBlockers).map((Blocker b) => b.name);

  /// The log's `fb`: one-letter keys, a step as `[index, feel]`.
  Map<String, Object?> toStored() => <String, Object?>{
    'e': ?_enjoy,
    'l': ?load?.name,
    if (steps.isNotEmpty)
      's': <List<Object>>[
        for (final StepFeedback s in _steps) <Object>[s.step, s.feel.name],
      ],
    if (pain.isNotEmpty) 'p': _pain.toList(),
    if (blockers.isNotEmpty) 'b': _blockers.toList(),
    'n': ?next?.name,
  };

  /// Never throws: a part that will not read is absent, and null when
  /// nothing reads.
  static SessionFeedback? fromStored(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final SessionFeedback f = SessionFeedback(
      enjoy: intIn(m['e'], 1, 5),
      load: byName(LoadFeel.values, m['l']),
      steps: listOf<StepFeedback>(m['s'], (Object? raw) {
        if (raw is! List || raw.length != 2) return null;
        final int? step = intIn(raw[0], 0, _maxStep);
        final StepFeel? feel = byName(StepFeel.values, raw[1]);
        return step == null || feel == null ? null : (step: step, feel: feel);
      }, max: maxFeedbackSteps),
      pain: listOf<PainArea>(
        m['p'],
        (Object? v) => byName(PainArea.values, v),
        max: maxFeedbackPain,
      ),
      blockers: listOf<Blocker>(
        m['b'],
        (Object? v) => byName(Blocker.values, v),
        max: maxFeedbackBlockers,
      ),
      next: byName(NextWish.values, m['n']),
    );
    return f.isEmpty ? null : f;
  }

  /// The request's `logs[].feedback`.
  Map<String, Object?> toRequest() => <String, Object?>{
    'enjoy': ?_enjoy,
    'load': ?load?.name,
    if (steps.isNotEmpty)
      'steps': <Map<String, Object?>>[
        for (final StepFeedback s in _steps)
          <String, Object?>{'step': s.step, 'feel': s.feel.name},
      ],
    if (pain.isNotEmpty) 'pain': _pain.toList(),
    if (blockers.isNotEmpty) 'blockers': _blockers.toList(),
    'next': ?next?.name,
  };
}
