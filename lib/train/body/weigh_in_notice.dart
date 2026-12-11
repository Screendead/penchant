// The weekly weigh-in notification (round 27, Jack, 2026-12-11): a day and
// time the person picks, Monday 08:00 to start, which can be switched off.
// It never names a number; a tap opens the weigh-in sheet in the app, where
// the journal key is. The setting is this device's, in shared_preferences
// per uid: the scale is beside the phone, and an older build saving the
// profile could never turn a switched-off reminder back on.

import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/train_notices.dart';

/// Slots for the next weigh-ins: clear of the sessions (6000 to 6007) and the
/// coach's (6050 to 6053). Several, so a week without opening the app still
/// leaves the next ones waiting.
const int weighInNoticeBase = trainNoticeBase + 80;
const int weighInNoticesAhead = 4;

class WeighInNoticeCopy {
  static const String title = 'Weigh-in';
  static const String body = 'Step on the scale and log it.';
  static const String logAction = 'Log weight';
  static const String laterAction = 'Later';
}

@immutable
class WeighInNoticeSetting {
  const WeighInNoticeSetting({
    this.on = true,
    this.weekday = DateTime.monday,
    this.minute = 8 * 60,
  });

  final bool on;

  /// DateTime.monday to DateTime.sunday.
  final int weekday;

  /// Minutes after midnight.
  final int minute;

  WeighInNoticeSetting copyWith({bool? on, int? weekday, int? minute}) =>
      WeighInNoticeSetting(
        on: on ?? this.on,
        weekday: weekday ?? this.weekday,
        minute: minute ?? this.minute,
      );

  Map<String, Object?> toJson() => <String, Object?>{
    'on': on,
    'weekday': weekday,
    'minute': minute,
  };

  static WeighInNoticeSetting read(Object? json) {
    if (json is! Map) return const WeighInNoticeSetting();
    final Object? on = json['on'];
    final Object? weekday = json['weekday'];
    final Object? minute = json['minute'];
    return WeighInNoticeSetting(
      on: on is bool ? on : true,
      weekday: weekday is int && weekday >= 1 && weekday <= 7
          ? weekday
          : DateTime.monday,
      minute: minute is int && minute >= 0 && minute < 24 * 60
          ? minute
          : 8 * 60,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WeighInNoticeSetting &&
      other.on == on &&
      other.weekday == weekday &&
      other.minute == minute;

  @override
  int get hashCode => Object.hash(on, weekday, minute);
}

/// The next [weighInNoticesAhead] weigh-in times after [now], each at the
/// setting's day and time; one on a day that already has a weigh-in is
/// skipped. Nothing while switched off.
List<TrainNotice> weighInNotices(
  WeighInNoticeSetting setting, {
  required List<LoggedWeighIn> weighIns,
  required DateTime now,
}) {
  if (!setting.on) return const <TrainNotice>[];
  final Set<DateTime> weighed = <DateTime>{
    for (final LoggedWeighIn w in weighIns) startOfDay(w.at),
  };
  final DateTime today = startOfDay(now);
  DateTime day = addDays(today, (setting.weekday - today.weekday) % 7);
  final List<TrainNotice> out = <TrainNotice>[];
  while (out.length < weighInNoticesAhead) {
    // Built from wall-clock fields, so a DST day keeps its time.
    final DateTime at = DateTime(
      day.year,
      day.month,
      day.day,
      setting.minute ~/ 60,
      setting.minute % 60,
    );
    if (at.isAfter(now) && !weighed.contains(day)) {
      out.add(
        TrainNotice(
          id: weighInNoticeBase + out.length,
          at: at,
          body: WeighInNoticeCopy.body,
          payload: weighInPayload,
        ),
      );
    }
    day = addDays(day, 7);
  }
  return out;
}

String _key(String uid) => 'weighInNotice.$uid';

/// The signed-in person's setting on this device; null while it loads or
/// nobody is signed in.
final weighInNoticeProvider =
    AsyncNotifierProvider.autoDispose<WeighInNotice, WeighInNoticeSetting?>(
      WeighInNotice.new,
    );

class WeighInNotice extends AsyncNotifier<WeighInNoticeSetting?> {
  @override
  Future<WeighInNoticeSetting?> build() async {
    final String? uid = ref.watch(
      userProvider.select((AsyncValue<User?> u) => u.value?.uid),
    );
    if (uid == null) return null;
    try {
      final String? stored = (await SharedPreferences.getInstance()).getString(
        _key(uid),
      );
      return WeighInNoticeSetting.read(
        stored == null ? null : jsonDecode(stored),
      );
    } catch (_) {
      return const WeighInNoticeSetting();
    }
  }

  Future<void> set(WeighInNoticeSetting setting) async {
    final String? uid = ref.read(userProvider).value?.uid;
    if (uid == null) return;
    state = AsyncData<WeighInNoticeSetting?>(setting);
    try {
      await (await SharedPreferences.getInstance()).setString(
        _key(uid),
        jsonEncode(setting.toJson()),
      );
    } catch (_) {
      // Kept for this run; asked for again next launch.
    }
  }
}

/// A tap on the weigh-in notification, waiting for the app to open the
/// sheet: it needs sign-in and the journal key.
final pendingWeighInProvider = NotifierProvider<PendingWeighIn, DateTime?>(
  PendingWeighIn.new,
);

class PendingWeighIn extends Notifier<DateTime?> {
  @override
  DateTime? build() => null;

  void request() => state = clock.now();

  void clear() => state = null;
}
