// The first-run safety screen (docs/fitness/evidence.md §1.2–1.3): the
// questions as the evidence words them and the rule that reads the answers.
// An answer that is missing, of the wrong type or out of range counts as the
// worst one, so a broken screen can only ever send someone to a doctor.

import 'package:tracker/train/model.dart';

enum GateAnswerKind { yesNo, frequencySeverity }

class GateQuestion {
  const GateQuestion({
    required this.id,
    required this.text,
    required this.kind,
    this.detail,
  });

  final String id;
  final String text;
  final GateAnswerKind kind;

  /// A line under the question.
  final String? detail;
}

/// The questions in order: section A (any yes: see a doctor first), section B
/// (DSQ-PEM items 1–5, Cotler 2018), section C (symptoms in the last 7 days).
///
/// Yes/no answers are `bool`; frequency and severity answers are
/// `({int frequency, int severity})`, each 0 to 4 on [gateFrequencyLabels]
/// and [gateSeverityLabels]. DSQ-PEM item 9 (how long feeling worse lasts) is
/// left out: neither answer kind fits it and the rule never reads it.
///
/// A7 is put as a yes/no question; the evidence words it as a choice between
/// two reasons, of which the second counts as yes, and both are kept.
const List<GateQuestion> gateQuestions = <GateQuestion>[
  GateQuestion(
    id: 'A1',
    text:
        'Since your most recent illness, such as COVID-19, have you had '
        'chest pain or chest '
        'tightness, at rest or when active?',
    kind: GateAnswerKind.yesNo,
  ),
  GateQuestion(
    id: 'A2',
    text:
        'Have you had palpitations: a racing, pounding or irregular heartbeat '
        'at rest, or out of proportion to what you were doing?',
    kind: GateAnswerKind.yesNo,
  ),
  GateQuestion(
    id: 'A3',
    text:
        'Have you fainted or nearly fainted, during or after activity or on '
        'standing up?',
    kind: GateAnswerKind.yesNo,
  ),
  GateQuestion(
    id: 'A4',
    text:
        'Do you get breathless out of proportion to what you are doing? For '
        'example, can you not walk 500 m on the flat without stopping for '
        'breath?',
    kind: GateAnswerKind.yesNo,
  ),
  GateQuestion(
    id: 'A5',
    text:
        'Was that illness severe: hospital, oxygen, or a diagnosis of '
        'myocarditis, pericarditis or a blood clot?',
    kind: GateAnswerKind.yesNo,
  ),
  GateQuestion(
    id: 'A6',
    text:
        'Since the illness, have any symptoms lasted or come back: fever, '
        'cough, loss of smell, dizziness on standing, brain fog, or tiredness '
        "that rest doesn't fix?",
    kind: GateAnswerKind.yesNo,
  ),
  GateQuestion(
    id: 'A7',
    text:
        'Do you spend most of the day lying down because you feel too tired, '
        'unwell, dizzy, breathless or sore to stay upright?',
    kind: GateAnswerKind.yesNo,
    detail:
        'Answer no if it is habit or comfort: you could be up and active '
        'without paying for it later.',
  ),
  GateQuestion(
    id: 'A8',
    text:
        'Has a doctor told you that you have a heart condition, or that you '
        'should only exercise under supervision? Do you take medicine for '
        'blood pressure or heart rhythm?',
    kind: GateAnswerKind.yesNo,
  ),
  GateQuestion(
    id: 'B1',
    text: 'Dead, heavy feeling after starting to exercise',
    kind: GateAnswerKind.frequencySeverity,
  ),
  GateQuestion(
    id: 'B2',
    text:
        'Next day soreness or fatigue after non-strenuous, everyday '
        'activities',
    kind: GateAnswerKind.frequencySeverity,
  ),
  GateQuestion(
    id: 'B3',
    text: 'Mentally tired after the slightest effort',
    kind: GateAnswerKind.frequencySeverity,
  ),
  GateQuestion(
    id: 'B4',
    text: 'Minimum exercise makes you physically tired',
    kind: GateAnswerKind.frequencySeverity,
  ),
  GateQuestion(
    id: 'B5',
    text: 'Physically drained or sick after mild activity',
    kind: GateAnswerKind.frequencySeverity,
  ),
  GateQuestion(
    id: 'C1',
    text:
        'In the last 7 days, have you had fever, new cough, unusual '
        'breathlessness, palpitations or loss of smell?',
    kind: GateAnswerKind.yesNo,
  ),
];

/// Section B's instruction and scales, verbatim from Cotler 2018.
const String gateSymptomInstructions =
    'For each symptom below, please circle one number for frequency and one '
    'number for severity.';
const String gateFrequencyQuestion =
    'Throughout the past 6 months, how often have you had this symptom?';
const List<String> gateFrequencyLabels = <String>[
  'None of the time',
  'A little of the time',
  'About half the time',
  'Most of the time',
  'All of the time',
];
const String gateSeverityQuestion =
    'Throughout the past 6 months, how much has this symptom bothered you?';
const List<String> gateSeverityLabels = <String>[
  'Symptom not present',
  'Mild',
  'Moderate',
  'Severe',
  'Very severe',
];

/// The way back in after "see a doctor first" (§1.3): answered yes, section A
/// is skipped and sections B and C decide. Put in the answers under its id.
const GateQuestion gateDoctorClearance = GateQuestion(
  id: 'cleared',
  text:
      'A doctor has assessed me since these symptoms and cleared me to '
      'exercise.',
  kind: GateAnswerKind.yesNo,
);

const Map<String, String> _doctorReasons = <String, String>{
  'A1': 'You have had chest pain or tightness since the illness.',
  'A2': 'You have had palpitations.',
  'A3': 'You have fainted or nearly fainted.',
  'A4': 'You get breathless out of proportion to what you are doing.',
  'A5': 'The illness was severe, or it affected your heart or caused a clot.',
  'A6': 'Symptoms from the illness have lasted or come back.',
  'A7': 'You lie down because you feel too unwell to stay upright.',
  'A8':
      'You have a heart condition, take heart or blood-pressure medicine, or '
      'were told to exercise only under supervision.',
};

/// Evidence §1.3, in its order: any section A yes sees a doctor first; else
/// any DSQ-PEM item at frequency ≥ 2 and severity ≥ 2 (Cotler's "2, 2", read
/// as at least, so 4/4 cannot pass) paces; else a section C yes waits 7
/// symptom-free days; else the normal programme.
GateResult gateOutcome(Map<String, Object> answers) {
  final bool cleared = answers[gateDoctorClearance.id] == true;
  final List<GateQuestion> a = _section('A');
  if (!cleared) {
    final List<String> reasons = <String>[
      for (final GateQuestion q in a)
        if (answers[q.id] == true) _doctorReasons[q.id]!,
    ];
    if (a.any((GateQuestion q) => answers[q.id] is! bool)) {
      reasons.add(
        'Not every question was answered, so check with a doctor '
        'first to be safe.',
      );
    }
    if (reasons.isNotEmpty) {
      return GateResult(GateOutcome.seeDoctor, reasons: reasons);
    }
  }
  if (_section('B').any((GateQuestion q) => _pem(answers[q.id]))) {
    return const GateResult(
      GateOutcome.pacing,
      reasons: <String>[
        'Your answers suggest effort can leave you worse for hours or days '
            'afterwards. Gentle pacing is safer than a fixed plan, and it is '
            'worth telling your GP.',
      ],
    );
  }
  if (_yes(answers['C1'])) {
    return const GateResult(
      GateOutcome.normal,
      waitDays: 7,
      reasons: <String>[
        'You have had symptoms in the last 7 days. Start once you have had 7 '
            'days without them.',
      ],
    );
  }
  return const GateResult(
    GateOutcome.normal,
    reasons: <String>['Nothing in your answers needs a doctor first.'],
  );
}

List<GateQuestion> _section(String letter) => <GateQuestion>[
  for (final GateQuestion q in gateQuestions)
    if (q.id.startsWith(letter)) q,
];

/// Anything but a plain `false` is a yes.
bool _yes(Object? answer) => answer != false;

/// Positive unless a well-formed answer has frequency or severity below 2.
bool _pem(Object? answer) {
  if (answer is! ({int frequency, int severity})) return true;
  final int f = answer.frequency;
  final int s = answer.severity;
  if (f < 0 || f > 4 || s < 0 || s > 4) return true;
  return f >= 2 && s >= 2;
}
