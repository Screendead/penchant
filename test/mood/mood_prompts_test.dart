import 'dart:math';

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/mood/mood_prompt_settings.dart';
import 'package:tracker/mood/mood_prompts.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/reminder/check_ins.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/widgets/check_in_sheet.dart';
import 'package:tracker/writes/rejected_writes.dart';

import '../check_in_test.dart' show FakeCheckInScheduler;
import '../fake_writes.dart';
import '../fakes.dart';

const CheckInWindow _window = CheckInWindow(
  TimeOfDay(hour: 9, minute: 0),
  TimeOfDay(hour: 21, minute: 0),
);

Future<void> _noWheel(BuildContext context, MoodPromptRequest request) async {}

void main() {
  group('the check-in pace', () {
    test('once, a few or every waking hour, each inside its own block', () {
      final Random random = Random(7);
      final DateTime day = DateTime(2026, 12, 15);
      for (final (CheckInFrequency f, int perDay) in <(CheckInFrequency, int)>[
        (CheckInFrequency.once, 1),
        (CheckInFrequency.few, 3),
        (CheckInFrequency.hourly, 12),
      ]) {
        expect(f.perDay(_window), perDay);
        final Duration block = Duration(minutes: _window.minutes ~/ perDay);
        for (int n = 0; n < 50; n++) {
          final List<DateTime> times = drawCheckInTimes(
            day,
            _window,
            random,
            count: perDay,
          );
          expect(times, hasLength(perDay));
          for (int i = 0; i < perDay; i++) {
            final DateTime from = DateTime(2026, 12, 15, 9).add(block * i);
            expect(times[i].isBefore(from), isFalse);
            expect(times[i].isBefore(from.add(block)), isTrue);
          }
        }
      }
    });

    test('every minute of a block is as likely as any other', () {
      // 20 bins of a block, 20 000 draws: a chi-square on 19 degrees of
      // freedom passes 43.8 one time in a thousand.
      for (final int perDay in <int>[1, 12]) {
        final Random random = Random(11);
        final int block = _window.minutes * 60 ~/ perDay;
        final List<int> bins = List<int>.filled(20, 0);
        final DateTime day = DateTime(2026, 12, 15);
        final DateTime start = DateTime(2026, 12, 15, 9);
        for (int n = 0; n < 20000 ~/ perDay; n++) {
          for (final DateTime at in drawCheckInTimes(
            day,
            _window,
            random,
            count: perDay,
          )) {
            final int into = at.difference(start).inSeconds % block;
            bins[into * 20 ~/ block]++;
          }
        }
        final double expected = bins.reduce((int a, int b) => a + b) / 20;
        final double chi = bins.fold(
          0,
          (double sum, int o) =>
              sum + (o - expected) * (o - expected) / expected,
        );
        expect(chi, lessThan(43.8), reason: '$perDay a day: $bins');
      }
    });

    test('a prompt’s odds are one minute of its block', () {
      expect(
        CheckInFrequency.once.minuteOdds(_window),
        closeTo(1 / 720, 1e-12),
      );
      expect(CheckInFrequency.few.minuteOdds(_window), closeTo(1 / 240, 1e-12));
      expect(
        CheckInFrequency.hourly.minuteOdds(_window),
        closeTo(1 / 60, 1e-12),
      );
    });

    test('an hourly pace keeps fewer days waiting, never under two', () {
      expect(CheckInFrequency.once.daysAhead(_window), checkInDaysAhead);
      expect(CheckInFrequency.few.daysAhead(_window), checkInDaysAhead);
      expect(CheckInFrequency.hourly.daysAhead(_window), 2);
      const CheckInWindow long = CheckInWindow(
        TimeOfDay(hour: 5, minute: 0),
        TimeOfDay(hour: 23, minute: 30),
      );
      expect(CheckInFrequency.hourly.perDay(long), checkInMaxPerDay);
      expect(CheckInFrequency.hourly.daysAhead(long), checkInMinDaysAhead);
      for (final CheckInFrequency f in CheckInFrequency.values) {
        expect(
          f.perDay(long) * f.daysAhead(long),
          lessThanOrEqualTo(checkInNoticeBudget),
        );
      }
    });
  });

  group('scheduling at a pace', () {
    late FakeCheckInScheduler scheduler;
    late ProviderContainer container;

    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{
        MoodPreview.enabledKey: true,
      });
      scheduler = FakeCheckInScheduler();
      container = ProviderContainer(
        overrides: <Override>[
          nudgeSchedulerProvider.overrideWithValue(scheduler),
          checkInRandomProvider.overrideWithValue(Random(3)),
          moodPromptRandomProvider.overrideWithValue(Random(4)),
          moodWheelOpenerProvider.overrideWithValue(_noWheel),
        ],
      );
      addTearDown(container.dispose);
    });

    test('every waking hour, each prompt in its own hour, mood ids apart, '
        'the payload carrying neither', () async {
      final DateTime now = DateTime(2026, 12, 15, 7);
      final CheckIns checkIns = container.read(checkInsProvider.notifier);
      container.read(moodPromptsActiveProvider);
      await container.read(moodPreviewProvider.notifier).set(true);
      await withClock(Clock.fixed(now), () async {
        expect(
          await checkIns.turnOn(frequency: CheckInFrequency.hourly),
          isTrue,
        );
      });
      expect(scheduler.scheduled, hasLength(24));
      final Set<(int, int)> hours = <(int, int)>{
        for (final CheckInPrompt p in scheduler.scheduled)
          (p.at.day, p.at.hour),
      };
      expect(hours, hasLength(24));

      final List<MoodPromptEntry> ledger = await container
          .read(moodPromptLedgerProvider)
          .entries();
      expect(ledger, hasLength(24));
      for (final MoodPromptEntry e in ledger) {
        final CheckInPrompt p = scheduler.scheduled.singleWhere(
          (CheckInPrompt p) => p.id == e.checkInID,
        );
        expect(e.kind, MoodPromptKind.checkIn);
        expect(e.promptedAt, p.at);
        expect(e.odds, closeTo(1 / 60, 1e-12));
        expect(e.until, DateTime(p.at.year, p.at.month, p.at.day + 1));
        expect(e.id, isNot(p.id));
        final String payload = checkInPayload(p);
        expect(payload, 'check-in:${p.id}:${p.at.millisecondsSinceEpoch}');
        expect(payload.contains(e.id), isFalse);
      }

      // A new pace redraws; the mood prompts follow.
      await withClock(Clock.fixed(now), () async {
        await checkIns.setFrequency(CheckInFrequency.once);
      });
      expect(scheduler.scheduled, hasLength(checkInDaysAhead));
      final List<MoodPromptEntry> after = await container
          .read(moodPromptLedgerProvider)
          .entries();
      expect(
        after.map((MoodPromptEntry e) => e.checkInID).toSet(),
        scheduler.scheduled.map((CheckInPrompt p) => p.id).toSet(),
      );
      expect(after.first.odds, closeTo(1 / 720, 1e-12));
    });

    test('with mood off, check-ins carry no mood prompts', () async {
      await container.read(moodPreviewProvider.notifier).set(false);
      await withClock(Clock.fixed(DateTime(2026, 12, 15, 7)), () async {
        await container.read(checkInsProvider.notifier).turnOn();
      });
      expect(scheduler.scheduled, hasLength(15));
      expect(await container.read(moodPromptLedgerProvider).entries(), isEmpty);
    });
  });

  group('at habit logs', () {
    test('every time always asks, never never does', () {
      final Random random = Random(1);
      for (int n = 0; n < 100; n++) {
        expect(drawEntryPrompt(MoodAtEntries.everyTime, random), 1);
        expect(drawEntryPrompt(MoodAtEntries.never, random), isNull);
      }
    });

    test('sometimes asks about one log in three, and says so', () {
      final Random random = Random(2);
      const int n = 30000;
      int asked = 0;
      for (int i = 0; i < n; i++) {
        final double? odds = drawEntryPrompt(MoodAtEntries.sometimes, random);
        if (odds == null) continue;
        expect(odds, moodSometimesOdds);
        asked++;
      }
      // Four standard errors of a binomial share.
      expect(asked / n, closeTo(1 / 3, 4 * sqrt(1 / 3 * 2 / 3 / n)));
    });
  });

  group('unanswered prompts', () {
    late ProviderContainer container;
    late FakeTrackerWrites writes;
    late MoodPromptLedger ledger;
    final DateTime now = DateTime(2026, 12, 15, 15);

    MoodPromptEntry entry(
      String id, {
      required DateTime at,
      required DateTime until,
      MoodPromptKind kind = MoodPromptKind.checkIn,
    }) => MoodPromptEntry(
      kind: kind,
      id: id,
      promptedAt: at,
      until: until,
      odds: 0.25,
      checkInID: kind == MoodPromptKind.checkIn ? 'c-$id' : null,
    );

    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      writes = FakeTrackerWrites();
      container = ProviderContainer(
        overrides: <Override>[
          trackerWritesProvider.overrideWithValue(writes),
          memoryJournal(),
        ],
      );
      addTearDown(container.dispose);
      ledger = container.read(moodPromptLedgerProvider);
    });

    Future<void> sweep({Set<String> open = const <String>{}}) =>
        withClock(Clock.fixed(now), () async {
          await ledger.sweep(
            writes: () => writes,
            rejected: () => container.read(rejectedWritesProvider.notifier),
            ownerID: ownerID,
            isOpen: open.contains,
          );
        });

    test('are written once past answering, at the prompt’s own id', () async {
      final DateTime at = DateTime(2026, 12, 15, 10, 12);
      await ledger.add(
        entry('gone', at: at, until: DateTime(2026, 12, 15, 13)),
      );
      await ledger.add(
        entry(
          'tapped',
          at: DateTime(2026, 12, 15, 14),
          until: DateTime(2026, 12, 15, 14),
          kind: MoodPromptKind.entry,
        ),
      );
      await sweep();
      expect(writes.writes.map((Write w) => (w.op, w.id)), <(String, String)>[
        ('recordUnansweredMoodPrompt', 'gone'),
        ('recordUnansweredMoodPrompt', 'tapped'),
      ]);
      final Write miss = writes.writes.first;
      expect(miss.fields['kind'], 'unanswered');
      expect(miss.fields['promptKind'], 'checkIn');
      expect(miss.fields['promptedAt'], at.millisecondsSinceEpoch);
      expect(miss.fields['odds'], 0.25);
      expect(writes.moods['gone']!.createdAt.toDate(), at);
      expect(writes.moods['tapped']!.content, isA<MoodMiss>());
      expect(await ledger.entries(), isEmpty);
      await sweep();
      expect(writes.writes, hasLength(2));
    });

    test('a logged prompt, one still open, one still answerable and one not '
        'yet come are not written', () async {
      writes.moods['logged'] = Mood(
        id: 'logged',
        ownerID: ownerID,
        createdAt: Timestamp.fromDate(DateTime(2026, 12, 15, 11)),
        content: const MoodLog(),
      );
      final DateTime past = DateTime(2026, 12, 15, 10);
      await ledger.add(entry('logged', at: past, until: past));
      await ledger.add(entry('open', at: past, until: past));
      await ledger.add(
        entry('answerable', at: past, until: DateTime(2026, 12, 15, 16)),
      );
      await ledger.add(
        entry(
          'later',
          at: DateTime(2026, 12, 15, 17),
          until: DateTime(2026, 12, 15, 18),
        ),
      );
      await sweep(open: <String>{'open'});
      expect(writes.writes, isEmpty);
      expect(
        (await ledger.entries()).map((MoodPromptEntry e) => e.id),
        <String>['open', 'answerable', 'later'],
      );
    });

    test('nothing is written or dropped while nothing answers the query, and '
        'nothing is asked while nothing is due', () async {
      await sweep();
      expect(writes.moodQueries, 0);
      writes.moodsUnreadable = true;
      final DateTime past = DateTime(2026, 12, 15, 10);
      await ledger.add(entry('gone', at: past, until: past));
      await sweep();
      expect(writes.writes, isEmpty);
      expect(await ledger.entries(), hasLength(1));
    });

    test('without the journal key nothing is written or dropped', () async {
      writes.canCreate = false;
      final DateTime past = DateTime(2026, 12, 15, 10);
      await ledger.add(entry('gone', at: past, until: past));
      await sweep();
      expect(writes.writes, isEmpty);
      expect(await ledger.entries(), hasLength(1));
    });

    test(
      'a check-in withdrawn closes its prompt; one not yet come goes',
      () async {
        final DateTime came = DateTime(2026, 12, 15, 14, 30);
        await ledger.add(
          entry('came', at: came, until: DateTime(2026, 12, 15, 17)),
        );
        await ledger.add(
          entry(
            'coming',
            at: DateTime(2026, 12, 15, 18),
            until: DateTime(2026, 12, 15, 21),
          ),
        );
        await withClock(Clock.fixed(now), () async {
          await ledger.syncCheckIns(
            const <CheckInPrompt>[],
            odds: 0.25,
            withdrawn: true,
          );
        });
        final List<MoodPromptEntry> left = await ledger.entries();
        expect(left.single.id, 'came');
        expect(left.single.until, now);
      },
    );

    test('a resync keeps each waiting prompt’s mood id', () async {
      final List<CheckInPrompt> waiting = <CheckInPrompt>[
        CheckInPrompt(
          id: 'a',
          at: DateTime(2026, 12, 15, 16),
          notificationId: 5000,
        ),
        CheckInPrompt(
          id: 'b',
          at: DateTime(2026, 12, 15, 19),
          notificationId: 5001,
        ),
      ];
      Future<List<MoodPromptEntry>> sync(List<CheckInPrompt> w) =>
          withClock(Clock.fixed(now), () async {
            await ledger.syncCheckIns(w, odds: 0.25);
            return ledger.entries();
          });
      final List<MoodPromptEntry> first = await sync(waiting);
      expect(first.map((MoodPromptEntry e) => e.checkInID), <String>['a', 'b']);
      final List<MoodPromptEntry> again = await sync(waiting);
      expect(
        again.map((MoodPromptEntry e) => e.id),
        first.map((MoodPromptEntry e) => e.id),
      );
      expect(await sync(waiting.take(1).toList()), hasLength(1));
    });
  });

  group('after a check-in is answered', () {
    Future<ProviderContainer> pump(
      WidgetTester tester, {
      required bool mood,
      required DateTime until,
    }) async {
      final DateTime asked = DateTime.now().subtract(
        const Duration(minutes: 5),
      );
      SharedPreferences.setMockInitialValues(<String, Object>{
        MoodPreview.enabledKey: mood,
        MoodPromptLedger.key: <String>[
          MoodPromptEntry(
            kind: MoodPromptKind.checkIn,
            id: 'mood-abc',
            promptedAt: asked,
            until: until,
            odds: 1 / 240,
            checkInID: 'abc',
          ).encode(),
        ],
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            userProvider.overrideWith((ref) => Stream.value(FakeUser(ownerID))),
            trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
            nudgeSchedulerProvider.overrideWithValue(FakeCheckInScheduler()),
            moodWheelOpenerProvider.overrideWithValue(_noWheel),
            memoryJournal(),
          ],
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            home: Scaffold(
              body: Consumer(
                builder: (BuildContext context, WidgetRef ref, _) {
                  ref.watch(userProvider);
                  ref.watch(moodPromptsActiveProvider);
                  return Center(
                    child: TextButton(
                      onPressed: () => CheckInSheet.show(
                        context,
                        checkInID: 'abc',
                        promptedAt: asked,
                      ),
                      child: const Text('open'),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(CheckInSheet.keyFor(2)));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      return ProviderScope.containerOf(tester.element(find.text('open')));
    }

    testWidgets('the wheel is asked for, at the prompt’s id and odds', (
      WidgetTester tester,
    ) async {
      final ProviderContainer c = await pump(
        tester,
        mood: true,
        until: DateTime.now().add(const Duration(hours: 1)),
      );
      final MoodPromptRequest? r = c.read(pendingMoodPromptProvider);
      expect(r?.id, 'mood-abc');
      expect(r?.kind, MoodPromptKind.checkIn);
      expect(r?.via, MoodVia.checkIn);
      expect(r?.odds, 1 / 240);
      final MoodLog log = r!.asked(const MoodLog(cantSay: true));
      expect(log.prompted, isTrue);
      expect(log.promptedAt, r.promptedAt);
      expect(
        c.read(pendingMoodPromptProvider.notifier).isOpen('mood-abc'),
        isTrue,
      );
    });

    testWidgets('not once the day it came is over', (
      WidgetTester tester,
    ) async {
      final ProviderContainer c = await pump(
        tester,
        mood: true,
        until: DateTime.now().subtract(const Duration(minutes: 1)),
      );
      expect(c.read(pendingMoodPromptProvider), isNull);
    });

    testWidgets('not with mood off', (WidgetTester tester) async {
      final ProviderContainer c = await pump(
        tester,
        mood: false,
        until: DateTime.now().add(const Duration(hours: 1)),
      );
      expect(c.read(pendingMoodPromptProvider), isNull);
    });
  });

  group('after a habit log', () {
    Future<(FakeTrackerWrites, List<MoodPromptRequest>)> run(
      WidgetTester tester, {
      required bool logs,
    }) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        MoodPreview.enabledKey: true,
        MoodAtEntriesSetting.key: MoodAtEntries.everyTime.name,
      });
      final FakeTrackerWrites writes = FakeTrackerWrites();
      final List<MoodPromptRequest> asked = <MoodPromptRequest>[];
      Future<void> wheel(BuildContext context, MoodPromptRequest r) async {
        asked.add(r);
        if (!logs) return;
        writes.recordMood(
          r.id,
          ownerID: ownerID,
          createdAt: clock.now(),
          log: r.asked(const MoodLog(cantSay: true)),
        );
      }

      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            userProvider.overrideWith((ref) => Stream.value(FakeUser(ownerID))),
            trackerWritesProvider.overrideWithValue(writes),
            moodWheelOpenerProvider.overrideWithValue(wheel),
            memoryJournal(),
          ],
          child: MaterialApp(
            home: Consumer(
              builder: (BuildContext context, WidgetRef ref, _) {
                ref.watch(userProvider);
                ref.watch(moodPromptsActiveProvider);
                ref.watch(moodAtEntriesProvider);
                return TextButton(
                  onPressed: () async {
                    askMoodAfterLog(ref, activityID: 'entry-1', viceID: 'v1');
                    await openPendingMoodPrompt(
                      context,
                      ProviderScope.containerOf(context, listen: false),
                    );
                  },
                  child: const Text('log'),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('log'));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      return (writes, asked);
    }

    testWidgets('every time opens the wheel for that entry; closed with '
        'nothing logged, its silence is written at its id', (
      WidgetTester tester,
    ) async {
      final (FakeTrackerWrites writes, List<MoodPromptRequest> asked) =
          await run(tester, logs: false);
      final MoodPromptRequest r = asked.single;
      expect(r.kind, MoodPromptKind.entry);
      expect(r.odds, 1);
      expect(r.activityID, 'entry-1');
      expect(r.viceID, 'v1');
      final Write miss = writes.writes.single;
      expect(miss.op, 'recordUnansweredMoodPrompt');
      expect(miss.id, r.id);
      expect(miss.fields['promptKind'], 'entry');
    });

    testWidgets('a log at its id leaves no silence', (
      WidgetTester tester,
    ) async {
      final (FakeTrackerWrites writes, List<MoodPromptRequest> asked) =
          await run(tester, logs: true);
      expect(writes.writes.map((Write w) => (w.op, w.id)), <(String, String)>[
        ('recordMood', asked.single.id),
      ]);
      expect(writes.moods[asked.single.id]!.content, isA<MoodLog>());
    });
  });

  test('the estimate: a few check-ins a day and some logs, about ten weeks; '
      'nothing asked, none', () {
    const CheckInSettings few = CheckInSettings(enabled: true, window: _window);
    expect(
      moodFindingsEstimate(
        atEntries: MoodAtEntries.sometimes,
        entriesPerWeek: 14,
        checkIns: few,
      ).weeks,
      10,
    );
    expect(
      moodFindingsEstimate(
        atEntries: MoodAtEntries.never,
        entriesPerWeek: 14,
        checkIns: CheckInSettings.off,
      ).weeks,
      isNull,
    );
    expect(
      moodFindingsEstimate(
        atEntries: MoodAtEntries.everyTime,
        entriesPerWeek: 0,
        checkIns: few.copyWith(frequency: CheckInFrequency.hourly),
      ).weeks,
      moodFindingsMinWeeks,
    );
  });
}
