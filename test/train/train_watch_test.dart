import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/home/home_actions.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/more_pages.dart';
import 'package:tracker/train/train_watch.dart';
import 'package:tracker/train/watch_workouts.dart';

// The Workout app hand-off says only what it knows: a preview answers when
// its sheet closes, and the week's scheduling says how many sessions the
// iPhone's scheduler holds.
class _Watch implements WatchWorkouts {
  WatchSchedule week = const WatchSchedule(WatchScheduleOutcome.failed);
  bool scheduleThrows = false;
  int scheduled = 0;
  Completer<void> sheet = Completer<void>();
  bool previewThrows = false;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<bool> requestAccess({bool ask = true}) async => true;

  @override
  Future<WatchSchedule> scheduleWeek(
    List<ScheduledSession> sessions, {
    required int hrMax,
    required CardioActivity cardio,
  }) async {
    scheduled++;
    if (scheduleThrows) throw PlatformException(code: 'boom');
    return week;
  }

  @override
  Future<void> preview(
    ScheduledSession session, {
    required int hrMax,
    required CardioActivity cardio,
  }) async {
    if (previewThrows) throw PlatformException(code: 'busy');
    await sheet.future;
  }

  @override
  Future<Set<String>> completedIds(DateTime since) async => <String>{};
}

final ScheduledSession _session = ScheduledSession(
  plan: const SessionPlan(
    key: 'n-w03-int',
    kind: SessionKind.intervals,
    title: 'Intervals',
    minutes: 38,
  ),
  at: DateTime(2026, 12, 16, 18),
);

final TrainingProfile _profile = TrainingProfile(
  weekSetAt: DateTime(2026, 12, 1),
  startedOn: DateTime(2026, 12, 1),
  birthYear: 1990,
);

ProviderContainer _container(_Watch watch) {
  final ProviderContainer container = ProviderContainer(
    overrides: [
      watchWorkoutsProvider.overrideWithValue(watch),
      trainingProfileProvider.overrideWithValue(
        AsyncData<TrainingProfile?>(_profile),
      ),
      upcomingSessionsProvider.overrideWithValue(
        AsyncData<List<ScheduledSession>>(<ScheduledSession>[_session]),
      ),
    ],
  );
  container.listen(trainWatchProvider, (_, _) {});
  return container;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      TrainWatch.askedKey: true,
    });
  });

  test('the week’s outcome reaches the Watch page, and a short week is '
      'tried again', () {
    fakeAsync((FakeAsync async) {
      final _Watch watch = _Watch()
        ..week = const WatchSchedule(
          WatchScheduleOutcome.scheduled,
          sent: 3,
          built: 2,
          wanted: 2,
          held: 1,
        );
      final ProviderContainer container = _container(watch);
      addTearDown(container.dispose);
      async.elapse(TrainWatch.debounce * 2);
      final WatchSchedule? done = container.read(trainWatchProvider).schedule;
      expect(done, watch.week);
      expect(
        TrainWatchPage.scheduleWords(done!),
        'Only 1 of the coming week’s 3 sessions are scheduled. 1 is a kind '
        'the Workout app can’t run. 1 was not taken; Penchant tries again '
        'when your plan changes.',
      );

      // Not complete, so the same week is sent again at the next change.
      final int before = watch.scheduled;
      watch.week = const WatchSchedule(
        WatchScheduleOutcome.scheduled,
        sent: 1,
        built: 1,
        wanted: 1,
        held: 1,
      );
      unawaited(container.read(trainWatchProvider.notifier).ask());
      async.elapse(TrainWatch.debounce * 2);
      expect(watch.scheduled, greaterThan(before));
      expect(
        TrainWatchPage.scheduleWords(
          container.read(trainWatchProvider).schedule!,
        ),
        'This iPhone has scheduled the coming week’s 1 session. They appear '
        'in the Workout app on your Watch once it syncs.',
      );
    });
  });

  test('a scheduling the channel failed says so', () {
    fakeAsync((FakeAsync async) {
      final _Watch watch = _Watch()..scheduleThrows = true;
      final ProviderContainer container = _container(watch);
      addTearDown(container.dispose);
      async.elapse(TrainWatch.debounce * 2);
      final WatchSchedule done = container.read(trainWatchProvider).schedule!;
      expect(done.outcome, WatchScheduleOutcome.failed);
      expect(
        TrainWatchPage.scheduleWords(done),
        startsWith('The coming week could not be scheduled.'),
      );
    });
  });

  test('the native side’s map is read, and anything else is a failure', () {
    expect(
      WatchSchedule.fromWire(<String, Object?>{
        'outcome': 'scheduled',
        'sent': 4,
        'built': 4,
        'wanted': 4,
        'held': 4,
      }).complete,
      isTrue,
    );
    expect(
      WatchSchedule.fromWire(<String, Object?>{
        'outcome': 'notAuthorised',
      }).outcome,
      WatchScheduleOutcome.notAllowed,
    );
    expect(
      TrainWatchPage.scheduleWords(
        WatchSchedule.fromWire(<String, Object?>{'outcome': 'unsupported'}),
      ),
      TrainWatchPage.workoutAppUnavailable,
    );
    expect(WatchSchedule.fromWire(null).outcome, WatchScheduleOutcome.failed);
  });

  test('a preview answers only once its sheet is closed, and never claims '
      'the workout was sent', () {
    fakeAsync((FakeAsync async) {
      final _Watch watch = _Watch();
      final ProviderContainer container = _container(watch);
      addTearDown(container.dispose);
      async.flushMicrotasks();
      bool? shown;
      unawaited(
        container
            .read(trainWatchProvider.notifier)
            .preview(_session)
            .then((bool v) => shown = v),
      );
      async.elapse(const Duration(minutes: 5));
      expect(shown, isNull);
      watch.sheet.complete();
      async.flushMicrotasks();
      expect(shown, isTrue);
      expect(TrainActions.previewClosed, isNot(contains('Sent')));

      watch.previewThrows = true;
      shown = null;
      unawaited(
        container
            .read(trainWatchProvider.notifier)
            .preview(_session)
            .then((bool v) => shown = v),
      );
      async.flushMicrotasks();
      expect(shown, isFalse);
    });
  });
}
