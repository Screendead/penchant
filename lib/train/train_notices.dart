import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/train/coach/actions.dart' show CheckInTopic;
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/messages.dart' show CoachTrigger;
import 'package:tracker/train/model.dart';

// Train's notifications keep [trainNoticeBase, + trainNoticeCount): clear of
// the reminder's 1 to 3, the experiment's 1000s, urges' 3000s and random
// check-ins' 5000s. Fixed slots, so a reschedule replaces rather than adds.
const int trainNoticeBase = 6000;
const int trainNoticeCount = 100;

/// Main sessions notified ahead. iOS keeps 64 pending notifications for the
/// whole app, so Train takes at most these plus one next-morning check.
const int trainSessionsAhead = 7;

const int trainCheckNoticeId = trainNoticeBase + trainSessionsAhead;

/// The coach's "gone quiet" notice, and the three check-ins it may set.
const int coachQuietNoticeId = trainNoticeBase + 50;
const int coachCheckInNoticeBase = coachQuietNoticeId + 1;
const int coachCheckInsAhead = 3;

/// The notice that intake answers are due again.
const int intakeReaskNoticeId = trainNoticeBase + 60;

/// How long after the last contact the coach's quiet notice fires, at the
/// profile's training time.
const Duration coachQuietAfter = Duration(hours: 48);

/// When the next-morning check asks: the morning after the session.
const int trainCheckMinute = 9 * 60;

const String trainRoute = '/train';

class TrainCopy {
  static String sessionBody(SessionPlan plan) =>
      '${plan.title} · ${plan.minutes} min';
  // Names no habit and no figure read from Health.
  static const String checkBody = 'How do you feel after yesterday’s session?';

  // The device's own words, used unless the coach set its own; neither ever
  // names a habit, an amount or a Health figure (noticeRefusal).
  static const String coachQuietBody =
      'Your coach is waiting to hear from you.';
  static const String reaskBody =
      'A few of your answers are due for an update.';
  static String coachCheckInBody(CheckInTopic topic) => switch (topic) {
    CheckInTopic.session => 'Your coach wants to hear how the session went.',
    CheckInTopic.week => 'Your coach is checking in on your week.',
    CheckInTopic.food => 'Your coach is checking in on what you’ve eaten.',
    CheckInTopic.general => 'Your coach is checking in.',
  };
}

/// One Train notification to schedule.
@immutable
class TrainNotice {
  const TrainNotice({
    required this.id,
    required this.at,
    required this.body,
    required this.payload,
  });

  final int id;
  final DateTime at;
  final String body;
  final String payload;

  @override
  bool operator ==(Object other) =>
      other is TrainNotice &&
      other.id == id &&
      other.at == at &&
      other.body == body &&
      other.payload == payload;

  @override
  int get hashCode => Object.hash(id, at, body, payload);
}

const String _sessionPrefix = 'train:';
const String _checkPrefix = 'train-check:';
const String _coachPrefix = 'coach:';

/// The re-ask notice's payload: it opens the questions.
const String trainReaskPayload = 'train-reask';

// Ids alone: a payload names nothing personal.
String trainSessionPayload(String scheduledID) => '$_sessionPrefix$scheduledID';

String trainCheckPayload(String logID) => '$_checkPrefix$logID';

String? trainSessionOfPayload(String? payload) =>
    _idAfter(_sessionPrefix, payload);

String? trainCheckOfPayload(String? payload) => _idAfter(_checkPrefix, payload);

String coachPayload(CoachTrigger trigger) => '$_coachPrefix${trigger.name}';

/// The trigger a coach notice opens: quiet or checkIn.
CoachTrigger? coachTriggerOfPayload(String? payload) =>
    switch (_idAfter(_coachPrefix, payload)) {
      'quiet' => CoachTrigger.quiet,
      'checkIn' => CoachTrigger.checkIn,
      _ => null,
    };

/// The weekly weigh-in's (lib/train/body/weigh_in_notice.dart).
const String weighInPayload = 'train-weigh-in';

bool isWeighInPayload(String? payload) => payload == weighInPayload;

bool isTrainPayload(String? payload) =>
    isWeighInPayload(payload) ||
    payload == trainReaskPayload ||
    trainSessionOfPayload(payload) != null ||
    trainCheckOfPayload(payload) != null ||
    coachTriggerOfPayload(payload) != null;

String? _idAfter(String prefix, String? payload) {
  if (payload == null || !payload.startsWith(prefix)) return null;
  final String id = payload.substring(prefix.length);
  return id.isEmpty ? null : id;
}

// Built from wall-clock fields, so a DST day keeps its time.
DateTime _onDay(DateTime day, int minute) =>
    DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60);

/// The first moment at the training time [trainAtMinute] that is at least
/// [coachQuietAfter] after [lastContact].
DateTime coachQuietAt(DateTime lastContact, int trainAtMinute) {
  final DateTime earliest = lastContact.add(coachQuietAfter);
  final DateTime at = _onDay(startOfDay(earliest), trainAtMinute);
  return at.isBefore(earliest)
      ? _onDay(addDays(startOfDay(earliest), 1), trainAtMinute)
      : at;
}

/// The coach's notices while it runs the plan: the quiet one, and the
/// pending check-ins still ahead, soonest first.
List<TrainNotice> coachNotices({
  required TrainingProfile profile,
  required CoachState? coach,
  required DateTime now,
}) {
  if (coach == null || !coach.runsPlan) return const <TrainNotice>[];
  final List<TrainNotice> notices = <TrainNotice>[];
  if (coach.lastContactAt case final DateTime last) {
    final DateTime at = coachQuietAt(last, profile.trainAtMinute);
    if (at.isAfter(now)) {
      notices.add(
        TrainNotice(
          id: coachQuietNoticeId,
          at: at,
          body: coach.quietNotice ?? TrainCopy.coachQuietBody,
          payload: coachPayload(CoachTrigger.quiet),
        ),
      );
    }
  }
  final List<PendingCheckIn> ahead = <PendingCheckIn>[
    for (final PendingCheckIn c in coach.checkIns)
      if (c.at.isAfter(now)) c,
  ]..sort((PendingCheckIn a, PendingCheckIn b) => a.at.compareTo(b.at));
  for (final (int i, PendingCheckIn c)
      in ahead.take(coachCheckInsAhead).indexed) {
    notices.add(
      TrainNotice(
        id: coachCheckInNoticeBase + i,
        at: c.at,
        body: c.text ?? TrainCopy.coachCheckInBody(c.topic),
        payload: coachPayload(CoachTrigger.checkIn),
      ),
    );
  }
  return notices;
}

/// The notice for the next time intake answers fall due, once each time:
/// the 8-week questions at the training time on the day they come due, and
/// answers the coach marked out of date at the first training time an hour
/// or more after the newest mark. Null when neither is still ahead.
TrainNotice? reaskNotice({
  required TrainingProfile profile,
  required CoachState? coach,
  required DateTime now,
}) {
  final IntakeState? intake = coach?.intake;
  if (intake == null || intake.finishedAt == null) return null;
  final DateTime since = intake.reaskedAt ?? intake.finishedAt!;
  final List<DateTime> due = <DateTime>[
    _onDay(
      addDays(startOfDay(since), intakeReaskWeeks * 7),
      profile.trainAtMinute,
    ),
  ];
  final Set<String> stale = intake.staleIds;
  if (stale.isNotEmpty) {
    final DateTime marked = <DateTime>[
      for (final String id in stale) intake.stale[id]!,
    ].reduce((DateTime a, DateTime b) => a.isAfter(b) ? a : b);
    final DateTime earliest = marked.add(const Duration(hours: 1));
    final DateTime at = _onDay(startOfDay(earliest), profile.trainAtMinute);
    due.add(
      at.isBefore(earliest)
          ? _onDay(addDays(startOfDay(earliest), 1), profile.trainAtMinute)
          : at,
    );
  }
  final List<DateTime> ahead =
      due.where((DateTime d) => d.isAfter(now)).toList()..sort();
  if (ahead.isEmpty) return null;
  return TrainNotice(
    id: intakeReaskNoticeId,
    at: ahead.first,
    body: TrainCopy.reaskBody,
    payload: trainReaskPayload,
  );
}

/// What Train should have waiting at [now]: the next [trainSessionsAhead]
/// main sessions not yet logged, at the profile's time on their days, a
/// 09:00 check the morning after the newest done session still without one,
/// the coach's notices ([coachNotices]) and the intake's ([reaskNotice]).
/// Nothing before setup or with notifications off.
List<TrainNotice> trainNotices({
  required TrainingProfile? profile,
  required List<ScheduledSession> upcoming,
  required List<SessionLog> logs,
  required DateTime now,
  CoachState? coach,
}) {
  if (profile == null || !profile.notify) return const <TrainNotice>[];
  final Set<(DateTime, String)> logged = <(DateTime, String)>{
    for (final SessionLog l in logs) (startOfDay(l.plannedFor), l.sessionKey),
  };
  final List<({ScheduledSession session, DateTime at})> sessions =
      <({ScheduledSession session, DateTime at})>[
        for (final ScheduledSession s in upcoming)
          if (s.plan.kind != SessionKind.snack &&
              !logged.contains((startOfDay(s.at), s.plan.key)))
            (session: s, at: _onDay(s.at, profile.trainAtMinute)),
      ]..sort((a, b) => a.at.compareTo(b.at));
  final List<TrainNotice> notices = <TrainNotice>[];
  for (final (:ScheduledSession session, :DateTime at) in sessions) {
    if (notices.length == trainSessionsAhead) break;
    if (!at.isAfter(now)) continue;
    notices.add(
      TrainNotice(
        id: trainNoticeBase + notices.length,
        at: at,
        body: TrainCopy.sessionBody(session.plan),
        payload: trainSessionPayload(session.id),
      ),
    );
  }
  SessionLog? check;
  DateTime? checkAt;
  for (final SessionLog l in logs) {
    if (l.outcome != SessionOutcome.done || l.feltNextDay != null) continue;
    final DateTime at = _onDay(
      addDays(startOfDay(l.loggedAt ?? l.plannedFor), 1),
      trainCheckMinute,
    );
    if (!at.isAfter(now)) continue;
    if (checkAt == null || at.isAfter(checkAt)) {
      check = l;
      checkAt = at;
    }
  }
  if (check != null && checkAt != null) {
    notices.add(
      TrainNotice(
        id: trainCheckNoticeId,
        at: checkAt,
        body: TrainCopy.checkBody,
        payload: trainCheckPayload(check.id),
      ),
    );
  }
  notices.addAll(coachNotices(profile: profile, coach: coach, now: now));
  if (reaskNotice(profile: profile, coach: coach, now: now)
      case final TrainNotice n) {
    notices.add(n);
  }
  return notices;
}

/// A tap on a Train notification waiting for the app to open `/train`. It
/// waits through sign-in.
final pendingTrainOpenProvider = NotifierProvider<PendingTrainOpen, bool>(
  PendingTrainOpen.new,
);

class PendingTrainOpen extends Notifier<bool> {
  @override
  bool build() => false;

  void request() => state = true;

  void clear() => state = false;
}

/// A tap on the re-ask notice waiting for the app to open the questions.
final pendingReaskOpenProvider = NotifierProvider<PendingReaskOpen, bool>(
  PendingReaskOpen.new,
);

class PendingReaskOpen extends Notifier<bool> {
  @override
  bool build() => false;

  void request() => state = true;

  void clear() => state = false;
}

/// A tap on a coach notice waiting for Train to open the chat and start the
/// turn it asks for.
final pendingCoachOpenProvider =
    NotifierProvider<PendingCoachOpen, CoachTrigger?>(PendingCoachOpen.new);

class PendingCoachOpen extends Notifier<CoachTrigger?> {
  @override
  CoachTrigger? build() => null;

  void request(CoachTrigger trigger) => state = trigger;

  void clear() => state = null;
}

/// The log id a next-morning check was tapped for, waiting for Train's
/// check-in sheet: it needs sign-in and the journal key to seal the answer.
final pendingTrainCheckProvider = NotifierProvider<PendingTrainCheck, String?>(
  PendingTrainCheck.new,
);

class PendingTrainCheck extends Notifier<String?> {
  // The launch tap can be heard by both the plugin's callback and its launch
  // details; a check answered this session is not asked again.
  final Set<String> _answered = <String>{};

  @override
  String? build() => null;

  void request(String logID) {
    if (_answered.contains(logID)) return;
    state = logID;
  }

  bool answered(String logID) => _answered.contains(logID);

  void markAnswered(String logID) => _answered.add(logID);

  void clear() => state = null;
}
