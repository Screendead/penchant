// One coachMessages document's sealed content
// (docs/fitness/coach-contract.md, "Storage"): something the person said,
// the coach's reply with what became of its actions, or an event the device
// recorded (a medal). Written once, never updated.

import 'package:tracker/train/coach/actions.dart' show Grade;
import 'package:tracker/train/coach/read.dart';
import 'package:tracker/train/coach/rewards.dart' show knownMedal;
import 'package:tracker/train/loads.dart' show stepKgIn;

const String coachMessagesCollection = 'coachMessages';
const String coachStateCollection = 'coachState';

/// The most a person's message may be.
const int maxPersonMessage = 1000;

/// The most a message's content may encode to: the field envelope pads to
/// 4096 bytes at most.
const int maxMessageBytes = 4000;

enum MessageRole { person, coach, event }

/// What opened a coach turn.
enum CoachTrigger {
  /// The person wrote [CoachMessage.text].
  message,
  afterSession,
  weekStart,
  verdictDue,
  quiet,
  checkIn,
  intakeDone,

  /// The person tapped Retry on a failed turn.
  retry,

  /// A bound broke in the session under way; the request's `live` says
  /// which.
  breach,
}

/// One side of a change the coach made, as values the chat words itself
/// (in the person's units): the parts of a step's dose that changed, or the
/// day a session was on. Only what changed is set.
class ChangeSide {
  const ChangeSide({
    this.sets,
    this.reps,
    this.restSec,
    this.seconds,
    this.kg,
    this.rounds,
    this.day,
  });

  final int? sets;
  final String? reps;
  final int? restSec;
  final int? seconds;

  /// The load of one implement.
  final double? kg;
  final int? rounds;
  final DateTime? day;

  bool get isEmpty =>
      sets == null &&
      reps == null &&
      restSec == null &&
      seconds == null &&
      kg == null &&
      rounds == null &&
      day == null;

  Map<String, Object?> toJson() => <String, Object?>{
    'sets': ?sets,
    'reps': ?reps,
    'rest': ?restSec,
    'sec': ?seconds,
    'kg': ?kg,
    'rounds': ?rounds,
    if (day != null) 'day': dayOut(day!),
  };

  /// Null when nothing reads. Never throws.
  static ChangeSide? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final ChangeSide c = ChangeSide(
      sets: intIn(m['sets'], 1, 99),
      reps: textIn(m['reps'], 12),
      restSec: intIn(m['rest'], 0, 3600),
      seconds: intIn(m['sec'], 1, 14400),
      kg: stepKgIn(m['kg']),
      rounds: intIn(m['rounds'], 1, 99),
      day: dayIn(m['day']),
    );
    return c.isEmpty ? null : c;
  }
}

/// What the device did with one action.
class ActionOutcome {
  const ActionOutcome({
    required this.type,
    required this.applied,
    this.reason,
    this.summary,
    this.undo,
    this.link,
    this.was,
    this.now,
  });

  final String type;
  final bool applied;

  /// The refusal's code ("past", "off_menu"), when not applied.
  final String? reason;

  /// A line for the chat: "Moved Strength A to Thursday".
  final String? summary;

  /// The [UndoRecord] that takes it back, while the state holds one.
  final String? undo;

  /// A suggested purchase's product page.
  final String? link;

  /// What an applied change replaced and what it became, when it changed
  /// values (a dose, a day); absent on older messages.
  final ChangeSide? was;
  final ChangeSide? now;

  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'applied': applied,
    'reason': ?reason,
    'summary': ?summary,
    'undo': ?undo,
    'link': ?link,
    'was': ?was?.toJson(),
    'now': ?now?.toJson(),
  };

  static ActionOutcome? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final String? type = textIn(m['type'], 40);
    final Object? applied = m['applied'];
    if (type == null || applied is! bool) return null;
    return ActionOutcome(
      type: type,
      applied: applied,
      reason: textIn(m['reason'], 40),
      summary: textIn(m['summary'], 160),
      undo: textIn(m['undo'], 8),
      link: textIn(m['link'], 500),
      was: ChangeSide.fromJson(m['was']),
      now: ChangeSide.fromJson(m['now']),
    );
  }
}

class CoachMessage {
  const CoachMessage({
    required this.role,
    required this.at,
    this.text,
    this.trigger,
    this.outcomes = const <ActionOutcome>[],
    this.verdictWeek,
    this.verdictGrade,
    this.commendation,
    this.medal,
    this.undid,
  });

  final MessageRole role;
  final DateTime at;

  /// The person's words or the coach's; null for a bare event.
  final String? text;

  /// On a coach message: what opened the turn.
  final CoachTrigger? trigger;
  final List<ActionOutcome> outcomes;

  /// Set on the message holding a weekly verdict's paragraph.
  final DateTime? verdictWeek;
  final Grade? verdictGrade;

  /// A commendation's title, on the message holding its words.
  final String? commendation;

  /// A medal awarded, on an event.
  final String? medal;

  /// The undo record the person used, on the event that says so.
  final String? undid;

  Map<String, Object?> toJson() => <String, Object?>{
    'v': 1,
    'role': role.name,
    'at': instantOut(at),
    'text': ?text,
    'trigger': ?trigger?.name,
    if (outcomes.isNotEmpty)
      'outcomes': <Object?>[for (final ActionOutcome o in outcomes) o.toJson()],
    if (verdictWeek != null) 'verdictWeek': dayOut(verdictWeek!),
    'verdictGrade': ?verdictGrade?.letter,
    'commendation': ?commendation,
    'medal': ?medal,
    'undid': ?undid,
  };

  /// Null unless role and time read, and a person's or coach's message has
  /// text. Never throws.
  static CoachMessage? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final MessageRole? role = byName(MessageRole.values, m['role']);
    final DateTime? at = instantIn(m['at']);
    if (role == null || at == null) return null;
    final String? text = textIn(
      m['text'],
      role == MessageRole.person ? maxPersonMessage : 4000,
      allowNewlines: true,
    );
    if (role != MessageRole.event && text == null) return null;
    final Object? medal = m['medal'];
    return CoachMessage(
      role: role,
      at: at,
      text: text,
      trigger: byName(CoachTrigger.values, m['trigger']),
      outcomes: listOf<ActionOutcome>(
        m['outcomes'],
        ActionOutcome.fromJson,
        max: 24,
      ),
      verdictWeek: dayIn(m['verdictWeek']),
      verdictGrade: Grade.read(m['verdictGrade']),
      commendation: textIn(m['commendation'], 60),
      medal: medal is String && knownMedal(medal) ? medal : null,
      undid: textIn(m['undid'], 8),
    );
  }
}
