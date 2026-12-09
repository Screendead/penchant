import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/chat_words.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/model.dart';

SessionLog _log(String id, DateTime at) => SessionLog(
  id: id,
  sessionKey: 'k',
  plannedFor: DateTime(at.year, at.month, at.day),
  outcome: SessionOutcome.done,
  loggedAt: at,
);

CoachMessage _coach(DateTime at, {CoachTrigger? trigger}) =>
    CoachMessage(role: MessageRole.coach, at: at, text: 'x', trigger: trigger);

void main() {
  test('every refusal Train 2 added has its own words', () {
    for (final String code in <String>[
      'load',
      'moves',
      'bounds',
      'no_breach',
      'rest_sec',
      'stop_verdict',
      'one_decide',
      'breach_turn',
      'needs_update',
      'no_decide',
    ]) {
      expect(refusalWords[code], isNotNull, reason: code);
    }
    expect(
      outcomeLine(
        const ActionOutcome(
          type: 'decide',
          applied: false,
          reason: 'one_decide',
        ),
      ),
      'Make the call mid-session: not done, it had already made the call',
    );
  });

  test('a refused load shows the stored hint; an unknown action asks for an '
      'update', () {
    const ActionOutcome load = ActionOutcome(
      type: 'adjust_dose',
      applied: false,
      reason: 'load',
      summary: 'Row: 15 kg is not a load the kit makes; nearest 14 or 16 kg',
    );
    expect(outcomeHint(load), load.summary);
    const ActionOutcome unknown = ActionOutcome(
      type: '?',
      applied: false,
      reason: 'unknown_type',
    );
    expect(refusedForUpdate(unknown), isTrue);
    expect(outcomeHint(unknown), 'Update Penchant to let your coach do this.');
    expect(
      outcomeHint(const ActionOutcome(type: 'log_meal', applied: true)),
      isNull,
    );
  });

  test('a load reads in the person’s units', () {
    expect(loadWords(20, pounds: true), '44 lb');
    expect(loadWords(12.5), '12.5 kg');
  });

  test('old and new values survive the stored message', () {
    const ActionOutcome o = ActionOutcome(
      type: 'adjust_dose',
      applied: true,
      what: 'Goblet squat',
      was: '3 × 8–12, 12 kg',
      now: '4 × 6–8, 16 kg',
    );
    final CoachMessage back = CoachMessage.fromJson(
      CoachMessage(
        role: MessageRole.coach,
        at: DateTime(2026, 12, 9),
        text: 'x',
        outcomes: const <ActionOutcome>[o],
      ).toJson(),
    )!;
    final ActionOutcome read = back.outcomes.single;
    expect((read.what, read.was, read.now), (o.what, o.was, o.now));
  });

  test('feedback reads as what the person said', () {
    expect(
      feedbackSentences(
        const SessionFeedback(
          enjoy: 2,
          load: LoadFeel.hard,
          steps: <StepFeedback>[
            (step: 0, feel: StepFeel.hard),
            (step: 1, feel: StepFeel.hard),
          ],
          pain: <PainArea>[PainArea.knee],
          blockers: <Blocker>[Blocker.time],
          next: NextWish.less,
        ),
        stepName: (int i) => <String>['Squat', 'Row'][i],
      ),
      <String>[
        'I didn’t enjoy it.',
        'The load was too hard.',
        'Squat and Row felt hard.',
        'My knee hurt.',
        'Time got in the way.',
        'Next time, less.',
      ],
    );
  });

  test('a decision line names the call and who made it', () {
    expect(
      decideSummary(BreachVerdict.rest, 'keep it easy', restSec: 120),
      'Rest 2 min: keep it easy',
    );
    expect(
      deviceDecisionLine(
        const BreachRecord(
          kind: BreachKind.hrHigh,
          step: 0,
          value: 170,
          verdict: BreachVerdict.rest,
          by: BreachBy.device,
        ),
        stepName: 'Squat',
      ),
      startsWith('Your heart rate went above its range at Squat.'),
    );
  });

  test('a debrief links to the session logged since the coach last spoke', () {
    final List<CoachMessage> thread = <CoachMessage>[
      _coach(DateTime(2026, 12, 7, 19)),
      _coach(DateTime(2026, 12, 8, 19, 6), trigger: CoachTrigger.afterSession),
    ];
    final SessionLog before = _log('a', DateTime(2026, 12, 7, 18));
    final SessionLog match = _log('b', DateTime(2026, 12, 8, 19));
    final SessionLog later = _log('c', DateTime(2026, 12, 8, 20));
    expect(
      debriefedLog(thread, 1, <SessionLog>[before, match, later])?.id,
      'b',
    );
    expect(debriefedLog(thread, 1, <SessionLog>[before, later]), isNull);
    expect(debriefedLog(thread, 0, <SessionLog>[match]), isNull);
  });

  test('days and due dates read plainly', () {
    final DateTime today = DateTime(2026, 12, 9);
    expect(chatDayWords(DateTime(2026, 12, 9), today), 'Today');
    expect(chatDayWords(DateTime(2026, 12, 8), today), 'Yesterday');
    expect(chatDayWords(DateTime(2026, 12, 7), today), 'Monday 7 December');
    expect(chatDayWords(DateTime(2025, 12, 7), today), '7 December 2025');
    expect(dueWords(DateTime(2026, 12, 13), today), 'By Sunday');
    expect(dueWords(DateTime(2026, 12, 10), today), 'Due tomorrow');
    expect(dueWords(DateTime(2027, 1, 2), today), 'By 2 January 2027');
  });
}
