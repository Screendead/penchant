import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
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

/// When the next-morning check asks: the morning after the session.
const int trainCheckMinute = 9 * 60;

const String trainRoute = '/train';

class TrainCopy {
  static String sessionBody(SessionPlan plan) =>
      '${plan.title} · ${plan.minutes} min';
  // Names no habit and no figure read from Health.
  static const String checkBody = 'How do you feel after yesterday’s session?';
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

// Ids alone: a payload names nothing personal.
String trainSessionPayload(String scheduledID) => '$_sessionPrefix$scheduledID';

String trainCheckPayload(String logID) => '$_checkPrefix$logID';

String? trainSessionOfPayload(String? payload) =>
    _idAfter(_sessionPrefix, payload);

String? trainCheckOfPayload(String? payload) => _idAfter(_checkPrefix, payload);

bool isTrainPayload(String? payload) =>
    trainSessionOfPayload(payload) != null ||
    trainCheckOfPayload(payload) != null;

String? _idAfter(String prefix, String? payload) {
  if (payload == null || !payload.startsWith(prefix)) return null;
  final String id = payload.substring(prefix.length);
  return id.isEmpty ? null : id;
}

// Built from wall-clock fields, so a DST day keeps its time.
DateTime _onDay(DateTime day, int minute) =>
    DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60);

/// What Train should have waiting at [now]: the next [trainSessionsAhead]
/// main sessions not yet logged, at the profile's time on their days, and a
/// 09:00 check the morning after the newest done session still without one.
/// Nothing before setup or with notifications off.
List<TrainNotice> trainNotices({
  required TrainingProfile? profile,
  required List<ScheduledSession> upcoming,
  required List<SessionLog> logs,
  required DateTime now,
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
