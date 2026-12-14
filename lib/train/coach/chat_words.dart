// The conversation's words for everything the coach and the device record:
// what each action did or why it was refused, a mid-session decision, the
// person's structured feedback, a breach the device answered itself, and
// which session a debrief speaks of. Pure, so the chat and its tests agree.

import 'package:tracker/data/day.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/talk.dart' show TalkFailure;
import 'package:tracker/train/coach/turn.dart' show dateWords, weekdayName;
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/food/ui/food_day.dart' show estimateMark;
import 'package:tracker/train/model.dart';
import 'package:tracker/train/widgets/train_words.dart' show durationWords;

/// A day heading in the thread: "Today", "Yesterday", "Monday 7 December",
/// "2 November", "2 November 2025".
String chatDayWords(DateTime day, DateTime today) {
  final int ago = daysBetween(startOfDay(day), startOfDay(today));
  if (ago == 0) return 'Today';
  if (ago == 1) return 'Yesterday';
  final String date = dateWords(day);
  if (ago > 0 && ago < 7) return '${weekdayName(day)} $date';
  return day.year == today.year ? date : '$date ${day.year}';
}

String chatClock(DateTime at) =>
    '${at.hour.toString().padLeft(2, '0')}:'
    '${at.minute.toString().padLeft(2, '0')}';

/// What a coach message cost to write: "$0.043".
String chatCost(double dollars) =>
    dollars < 0.001 ? r'under $0.001' : '\$${dollars.toStringAsFixed(3)}';

/// An action's name in the thread, for one that has no line of its own.
const Map<String, String> actionWords = <String, String>{
  'set_week': 'Set a week',
  'move_session': 'Move a session',
  'skip_session': 'Skip a session',
  'swap_exercise': 'Swap an exercise',
  'adjust_dose': 'Change a dose',
  'log_meal': 'Log a meal',
  'log_weight': 'Log a weigh-in',
  'kitchen_set': 'Note a part of the kitchen',
  'kitchen_add': 'Add to the kitchen',
  'kitchen_use': 'Take from the kitchen',
  'set_meal_plan': 'Plan the week\'s meals',
  'fix_meal': 'Change a meal',
  'save_food': 'Save a food',
  'save_batch': 'Save a batch',
  'note_photo': 'Note a photo',
  'remember': 'Make a note',
  'forget': 'Forget a note',
  'ask_intake': 'Ask you a question',
  'commend': 'Commend you',
  'weekly_verdict': 'Grade the week',
  'write_off_owed': 'Write off a session',
  'suggest_purchase': 'Suggest a purchase',
  'schedule_check_in': 'Set a check-in',
  'notify': 'Set a notification',
  'set_block': 'Set a training block',
  'record_retest': 'Record a re-test',
  'credit_workout': 'Credit a workout',
  'commit': 'Hold you to it',
  'end_session': 'End the session',
  'decide': 'Make the call mid-session',
  'mark_stale': 'Ask an answer again',
  'log_habit': 'Log a habit',
};

/// Why an action was not done, as the end of a sentence. Every refusal code
/// the device or the server can give (docs/fitness/coach-contract.md).
const Map<String, String> refusalWords = <String, String>{
  'past': 'that day has passed',
  'too_far': 'that’s too far ahead',
  'same_day': 'it’s already on that day',
  'off_menu': 'your kit doesn’t allow it',
  'per_day': 'there are two sessions that day already',
  'no_session': 'there’s no such session',
  'not_in_session': 'it isn’t in that session',
  'no_step': 'there’s no such step',
  'rounds': 'there’s no such round',
  'minutes': 'the session would be too long or too short',
  'steps': 'the session would have too many steps',
  'kind': 'it’s the wrong kind of exercise',
  'dose': 'the dose was out of bounds',
  'zone': 'the effort was out of bounds',
  'day': 'the day is outside that week',
  'week_start': 'that isn’t a week it can plan',
  'early': 'that week isn’t over',
  'late': 'that week was too long ago',
  'too_old': 'it was more than a week ago',
  'future': 'that day is still to come',
  'memory_full': 'its notes are full',
  'no_memory': 'there’s no such note',
  'too_many_questions': 'too many questions are open',
  'one_a_week': 'it can do that once a week at most',
  'already_given': 'it was already given',
  'no_entry': 'there’s no such session',
  'not_owed': 'that session isn’t owed',
  'two_a_week': 'it can do that twice a week at most',
  'already_open': 'it was already suggested',
  'three_pending': 'three check-ins are set already',
  'hour': 'it has to be between 7:00 and 22:00',
  'too_many': 'that was too many changes at once',
  'same': 'nothing would change',
  'notice_words': 'a notification can’t hold figures or links',
  'notice_habit': 'a notification can’t name a habit',
  'phases': 'its phases don’t add up to the block',
  'no_retest': 'there’s no such re-test in this block',
  'state_full': 'the record is full',
  'no_workout': 'there’s no such workout',
  'already_credited': 'that workout is already credited',
  'logged_session': 'that workout was a logged session',
  'kept': 'that session was done',
  'too_many_open': 'five promises are open already',
  'no_link': 'it had no product page from a search',
  'link_unseen': 'no search found that link',
  'no_live': 'that works only inside a session',
  'done_already': 'that part is done',
  'ended': 'the session had ended',
  'not_started': 'the session hadn’t started',
  'load': 'your kit can’t make that load',
  'moves': 'its moves didn’t add up to the step',
  'bounds': 'the ranges it set were out of bounds',
  'no_breach': 'there was nothing to decide: no range was broken',
  'rest_sec': 'a rest needs a length from 15 seconds to 10 minutes',
  'stop_verdict':
      'carrying on isn’t possible once the heart rate reaches the session’s '
      'ceiling',
  'one_decide': 'it had already made the call',
  'breach_turn': 'mid-session it can only make the call or change this session',
  'no_photo': 'there’s no such photo',
  'no_food': 'that food isn’t saved',
  'no_meal': 'there’s no such meal',
  'unit': 'that food has no such size',
  'nutrients': 'the figures can’t be right',
  'energy': 'the energy doesn’t match the macros',
  'no_decide': 'it didn’t make the call in time, so the app did',
  'no_answer': 'there’s no such answer',
  'no_habits': 'your habits aren’t shared with your coach',
  'unknown_habit': 'there’s no habit of that name',
  'same_name': 'two of your habits have that name',
  'counted': 'a meal it logged already counts it',
  'needs_update': _update,
  'unknown_type': _update,
  'shape': 'it didn’t read',
};

const String _update = 'this version of Penchant can’t do that yet';

/// Whether a refusal means the app needs updating to take the action.
bool refusedForUpdate(ActionOutcome o) =>
    !o.applied && (o.reason == 'needs_update' || o.reason == 'unknown_type');

/// The line an outcome shows: an applied action's summary, or a refused
/// one's name and why.
String outcomeLine(ActionOutcome o) {
  if (o.applied) {
    return _mealLine(o) ??
        o.summary ??
        actionWords[o.type] ??
        _sentence(o.type.replaceAll('_', ' '));
  }
  final String what = actionWords[o.type] ?? 'A change';
  final String? why = refusalWords[o.reason];
  return why == null ? '$what: not done' : '$what: not done, $why';
}

// A meal's summary with its estimates marked as the Food page marks them.
// The stored line keeps the word, which the coach and an older build read.
String? _mealLine(ActionOutcome o) {
  final String? said = o.summary;
  final int at = o.est ? said?.lastIndexOf(': $estimateWord') ?? -1 : -1;
  if (at < 0) return null;
  final String figures = said!.substring(at + 2 + estimateWord.length);
  return '${said.substring(0, at)}: $estimateMark'
      '${figures.replaceAll(', ', ', $estimateMark')}';
}

/// What a refused outcome adds under its line: the device's hint (a load's
/// two nearest, say), or how to get the app that can.
String? outcomeHint(ActionOutcome o) {
  if (o.applied) return null;
  if (refusedForUpdate(o)) return 'Update Penchant to let your coach do this.';
  return o.summary;
}

String _sentence(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// A decision's words, as the player stores them in a `decide` outcome's
/// summary: "Rest 2 min: easy days only build a base if they stay easy".
String decideSummary(BreachVerdict verdict, String why, {int? restSec}) {
  final String call = switch (verdict) {
    BreachVerdict.carryOn => 'Carry on',
    BreachVerdict.rest =>
      restSec == null
          ? 'Rest'
          : 'Rest ${durationWords(Duration(seconds: restSec))}',
    BreachVerdict.ease => 'Ease off',
    BreachVerdict.push => 'Push on',
    BreachVerdict.skip => 'Skip the rest of this exercise',
    BreachVerdict.cooldown => 'Go to the cool-down',
    BreachVerdict.end => 'End the session',
  };
  final String line = '$call: ${why.trim()}';
  return line.length <= 160 ? line : '${line.substring(0, 159)}…';
}

/// The person's feedback on a session, as they would have said it.
List<String> feedbackSentences(
  SessionFeedback f, {
  String? Function(int step)? stepName,
}) {
  final List<String> out = <String>[
    if (f.enjoy case final int e)
      switch (e) {
        1 => 'I hated it.',
        2 => 'I didn’t enjoy it.',
        3 => 'It was all right.',
        4 => 'I enjoyed it.',
        _ => 'I loved it.',
      },
    if (f.load case final LoadFeel l)
      switch (l) {
        LoadFeel.easy => 'The load was too easy.',
        LoadFeel.right => 'The load was about right.',
        LoadFeel.hard => 'The load was too hard.',
      },
  ];
  for (final StepFeel feel in StepFeel.values) {
    final List<String> names = <String>[
      for (final StepFeedback s in f.steps)
        if (s.feel == feel) stepName?.call(s.step) ?? 'Step ${s.step + 1}',
    ];
    if (names.isEmpty) continue;
    final String who = _list(names);
    out.add(switch (feel) {
      StepFeel.easy => '$who felt easy.',
      StepFeel.right => '$who felt about right.',
      StepFeel.hard => '$who felt hard.',
      StepFeel.pain => '$who hurt.',
    });
  }
  if (f.pain.isNotEmpty) {
    out.add(
      'My ${_list(<String>[for (final PainArea p in f.pain) _painWords[p]!])} hurt.',
    );
  }
  if (f.blockers.isNotEmpty) {
    out.add(
      '${_sentence(_list(<String>[for (final Blocker b in f.blockers) _blockerWords[b]!]))} '
      'got in the way.',
    );
  }
  if (f.next case final NextWish n) {
    out.add(switch (n) {
      NextWish.more => 'Next time, more.',
      NextWish.same => 'Next time, the same.',
      NextWish.less => 'Next time, less.',
    });
  }
  return out;
}

const Map<PainArea, String> _painWords = <PainArea, String>{
  PainArea.neck: 'neck',
  PainArea.shoulder: 'shoulder',
  PainArea.elbow: 'elbow',
  PainArea.wrist: 'wrist',
  PainArea.upperBack: 'upper back',
  PainArea.lowerBack: 'lower back',
  PainArea.hip: 'hip',
  PainArea.knee: 'knee',
  PainArea.ankle: 'ankle',
  PainArea.foot: 'foot',
};

const Map<Blocker, String> _blockerWords = <Blocker, String>{
  Blocker.time: 'time',
  Blocker.energy: 'energy',
  Blocker.sleep: 'sleep',
  Blocker.stress: 'stress',
  Blocker.kit: 'kit',
  Blocker.space: 'space',
  Blocker.motivation: 'motivation',
  Blocker.soreness: 'soreness',
  Blocker.illness: 'being ill',
  Blocker.weather: 'the weather',
};

String _list(List<String> items) => switch (items.length) {
  0 => '',
  1 => items.single,
  _ => '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}',
};

/// A breach the device answered itself, the coach not reached:
/// "Your heart rate went above its range at Goblet squat. Your coach wasn’t
/// reached, so the app called a rest."
String deviceDecisionLine(BreachRecord b, {String? stepName}) {
  final String at = stepName == null ? '' : ' at $stepName';
  final String what = switch (b.kind) {
    BreachKind.hrHigh => 'Your heart rate went above its range$at.',
    BreachKind.hrLow => 'Your heart rate stayed under its range$at.',
    BreachKind.hrStop => 'Your heart rate reached the session’s ceiling$at.',
    BreachKind.kgHigh => 'A load went over its range$at.',
    BreachKind.kgLow => 'A load fell under its range$at.',
    BreachKind.repsHigh => 'A set went over its rep range$at.',
    BreachKind.repsLow => 'A set fell short of its rep range$at.',
  };
  final String call = switch (b.verdict) {
    BreachVerdict.carryOn => 'carried on',
    BreachVerdict.rest => 'called a rest',
    BreachVerdict.ease => 'eased off',
    BreachVerdict.push => 'carried on harder',
    BreachVerdict.skip => 'skipped the rest of the exercise',
    BreachVerdict.cooldown => 'went to the cool-down',
    BreachVerdict.end => 'ended the session',
  };
  return '$what Your coach wasn’t reached, so the app $call.';
}

/// What the coach is doing while a turn runs, from what opened it.
String thinkingWords(CoachTrigger? trigger) => switch (trigger) {
  CoachTrigger.afterSession => 'Your coach is reading your session',
  CoachTrigger.weekStart => 'Your coach is planning your week',
  CoachTrigger.verdictDue => 'Your coach is going over your week',
  CoachTrigger.checkIn => 'Your coach is checking in',
  CoachTrigger.intakeDone => 'Your coach is reading your answers',
  CoachTrigger.quiet => 'Your coach is writing to you',
  CoachTrigger.breach => 'Your coach is making the call',
  CoachTrigger.retry => 'Your coach is trying again',
  CoachTrigger.message || null => 'Your coach is writing',
};

/// A failed turn's notice: its title, what it means, and whether Retry can
/// help.
({String title, String body, bool retry}) failureWords(TalkFailure f) =>
    switch (f) {
      TalkFailure.enough => (
        title: 'That’s all for today',
        body:
            'Your coach has answered as much as it can today. Write again '
            'tomorrow; your plan carries on as it is.',
        retry: false,
      ),
      TalkFailure.offline => (
        title: 'You’re offline',
        body: 'Your words are kept. Try again once you’re back online.',
        retry: true,
      ),
      TalkFailure.timeout => (
        title: 'Your coach took too long',
        body: 'Nothing in your plan was changed.',
        retry: true,
      ),
      TalkFailure.noKey => (
        title: 'This device has no journal key',
        body:
            'Your coach’s notes are sealed with it. Enter your recovery key '
            'in Settings, then try again.',
        retry: true,
      ),
      TalkFailure.busy => (
        title: 'Your plan changed on another device',
        body: 'Nothing was lost. Try again.',
        retry: true,
      ),
      TalkFailure.full => (
        title: 'Your coach’s notes are full',
        body: 'Ask it to forget notes it no longer needs, then try again.',
        retry: true,
      ),
      TalkFailure.other => (
        title: 'Your coach didn’t answer',
        body: 'Something went wrong. Try again.',
        retry: true,
      ),
    };

/// The session a debrief speaks of: for the coach's `afterSession` message
/// at [index] in [messages] (oldest first), the latest log written after
/// the coach's message before it and no later than this one. Null for any
/// other message, or when no log fits.
SessionLog? debriefedLog(
  List<CoachMessage> messages,
  int index,
  List<SessionLog> logs,
) {
  final CoachMessage m = messages[index];
  if (m.role != MessageRole.coach || m.trigger != CoachTrigger.afterSession) {
    return null;
  }
  DateTime since = m.at.subtract(const Duration(days: 2));
  for (int i = index - 1; i >= 0; i--) {
    final CoachMessage before = messages[i];
    if (before.role == MessageRole.coach) {
      if (before.at.isAfter(since)) since = before.at;
      break;
    }
  }
  SessionLog? best;
  for (final SessionLog l in logs) {
    final DateTime? at = l.loggedAt;
    if (at == null || !at.isAfter(since) || at.isAfter(m.at)) continue;
    if (best == null || at.isAfter(best.loggedAt!)) best = l;
  }
  return best;
}
