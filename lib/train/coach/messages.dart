// One coachMessages document's sealed content
// (docs/fitness/coach-contract.md, "Storage"): something the person said,
// the coach's reply with what became of its actions, or an event the device
// recorded (a medal). Written once, never updated.

import 'package:tracker/train/coach/actions.dart' show Grade;
import 'package:tracker/train/coach/read.dart';
import 'package:tracker/train/coach/rewards.dart' show knownMedal;

const String coachMessagesCollection = 'coachMessages';
const String coachStateCollection = 'coachState';

/// The most a person's message may be.
const int maxPersonMessage = 1000;

/// The most a message's content may encode to: the field envelope pads to
/// 4096 bytes at most.
const int maxMessageBytes = 4000;

/// The most photos one message may carry.
const int maxMessagePhotos = 6;

/// What a meal's or food's summary puts before figures that are an estimate.
const String estimateWord = 'about ';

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

/// An entry the person had tapped that the coach's meal took
/// (docs/fitness/one-event.md, "The same thing told twice").
typedef MatchedEntry = ({String entry, String habit, DateTime at});

MatchedEntry? _matchedIn(Object? json) {
  final Map<String, Object?> m = mapIn(json);
  final String? entry = textIn(m['entry'], 200);
  final String? habit = textIn(m['habit'], 128);
  final DateTime? at = instantIn(m['at']);
  return entry == null || habit == null || at == null
      ? null
      : (entry: entry, habit: habit, at: at);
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
    this.what,
    this.was,
    this.now,
    this.day,
    this.meal,
    this.est = false,
    this.matched = const <MatchedEntry>[],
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

  /// On an applied change to the plan: the thing changed ("Goblet squat"),
  /// and its value before and after ("12.5 kg", "15 kg"), in the person's
  /// units at the time. Shown on the device; never sent.
  final String? what;
  final String? was;
  final String? now;

  /// On a meal logged or changed: its day, for a screen to open.
  final DateTime? day;

  /// That meal's document, unless the action deleted it. Never sent.
  final String? meal;

  /// Whether any of that meal's figures is an estimate.
  final bool est;

  /// The taps that meal took. Never sent: the coach may not see them all.
  final List<MatchedEntry> matched;

  /// This without the words, to fit a message: what a screen opens stays.
  ActionOutcome get bare => ActionOutcome(
    type: type,
    applied: applied,
    reason: reason,
    day: day,
    meal: meal,
    matched: matched,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'applied': applied,
    'reason': ?reason,
    'summary': ?summary,
    'undo': ?undo,
    'link': ?link,
    'what': ?what,
    'was': ?was,
    'now': ?now,
    if (day case final DateTime d) 'day': dayOut(d),
    'meal': ?meal,
    if (est) 'est': true,
    if (matched.isNotEmpty)
      'matched': <Object?>[
        for (final MatchedEntry m in matched)
          <String, Object?>{
            'entry': m.entry,
            'habit': m.habit,
            'at': instantOut(m.at),
          },
      ],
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
      what: textIn(m['what'], 80),
      was: textIn(m['was'], 60),
      now: textIn(m['now'], 60),
      day: dayIn(m['day']),
      meal: textIn(m['meal'], 40),
      est: m['est'] == true,
      matched: listOf<MatchedEntry>(m['matched'], _matchedIn, max: 12),
    );
  }
}

/// A turn's cost in US dollars, or null when it is not one.
double? costIn(Object? v) =>
    v is num && v.isFinite && v >= 0 && v < 100 ? v.toDouble() : null;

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
    this.cost,
    this.photos = const <String>[],
  });

  final MessageRole role;
  final DateTime at;

  /// The person's words or the coach's; null for a bare event, and for
  /// photos sent without words.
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

  /// On a coach message: what the turn's model calls cost, in US dollars.
  /// Null on one written before the server said.
  final double? cost;

  /// On a person's message: the `coachPhotos` documents sent with it. One
  /// the person has since deleted is still named here.
  final List<String> photos;

  CoachMessage copyWith({
    DateTime? at,
    String? text,
    List<ActionOutcome>? outcomes,
  }) => CoachMessage(
    role: role,
    at: at ?? this.at,
    text: text ?? this.text,
    trigger: trigger,
    outcomes: outcomes ?? this.outcomes,
    verdictWeek: verdictWeek,
    verdictGrade: verdictGrade,
    commendation: commendation,
    medal: medal,
    undid: undid,
    cost: cost,
    photos: photos,
  );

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
    'cost': ?cost,
    if (photos.isNotEmpty) 'photos': photos,
  };

  /// Null unless role and time read, and a person's or coach's message has
  /// text (a person's with photos needs none). Never throws.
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
    final List<String> photos = role == MessageRole.person
        ? listOf<String>(
            m['photos'],
            (Object? id) => textIn(id, 128),
            max: maxMessagePhotos,
          )
        : const <String>[];
    if (role != MessageRole.event && text == null && photos.isEmpty) {
      return null;
    }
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
      cost: costIn(m['cost']),
      photos: photos,
    );
  }
}
