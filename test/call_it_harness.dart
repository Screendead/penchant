import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:tracker/call_it/call_it_preview.dart';
import 'package:tracker/call_it/call_it_providers.dart';
import 'package:tracker/call_it/calls.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/insights/weekly_review.dart';
import 'package:tracker/insights/weekly_words.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/weekly_review_provider.dart';
import 'package:tracker/train/model.dart';

import 'fakes.dart';

/// A Monday morning: this week's call is open until midnight.
final DateTime callToday = DateTime(2026, 12, 14);
final DateTime callNow = DateTime(2026, 12, 14, 9, 12);

final List<Vice> callVices = <Vice>[
  Vice(
    id: 'coffee',
    name: 'Coffee',
    unit: Unit.drink,
    unitLabel: 'cups',
    unitSingular: 'cup',
    ownerID: ownerID,
    createdAt: Timestamp.fromDate(DateTime(2026, 3, 1)),
    archived: false,
  ),
  Vice(
    id: 'wine',
    name: 'Wine',
    unit: Unit.drink,
    unitLabel: 'glasses',
    unitSingular: 'glass',
    ownerID: ownerID,
    createdAt: Timestamp.fromDate(DateTime(2026, 3, 2)),
    archived: false,
  ),
];

// Eight finished weeks, oldest first: the call (lo, mid, hi) and the week.
// Wine is guessed low with narrow ranges; Coffee and sessions straddle.
const List<((int, int, int), int)> _wine = <((int, int, int), int)>[
  ((3, 4, 5), 9),
  ((3, 4, 5), 10),
  ((3, 4, 5), 8),
  ((3, 4, 5), 9),
  ((4, 5, 6), 8),
  ((4, 5, 6), 6),
  ((3, 4, 5), 4),
  ((3, 4, 5), 3),
];
const List<((int, int, int), int)> _coffee = <((int, int, int), int)>[
  ((10, 12, 14), 13),
  ((10, 12, 14), 9),
  ((11, 13, 14), 15),
  ((10, 12, 14), 11),
  ((10, 12, 14), 12),
  ((11, 12, 13), 10),
  ((11, 12, 14), 16),
  ((10, 12, 14), 12),
];
const List<((int, int, int), int)> _sessions = <((int, int, int), int)>[
  ((2, 3, 4), 3),
  ((2, 3, 4), 2),
  ((2, 3, 3), 3),
  ((2, 3, 4), 1),
  ((3, 3, 4), 3),
  ((2, 3, 4), 3),
  ((2, 3, 3), 2),
  ((2, 3, 4), 3),
];

DateTime _weekAgo(int i) => addDays(callToday, -7 * (8 - i));

List<WeekCall> pastCalls() => <WeekCall>[
  for (int i = 0; i < 8; i++)
    WeekCall(
      weekStart: _weekAgo(i),
      madeAt: _weekAgo(i).add(const Duration(hours: 8, minutes: 40)),
      items: <CallItem>[
        for (final (String id, List<((int, int, int), int)> rows)
            in <(String, List<((int, int, int), int)>)>[
              ('coffee', _coffee),
              ('wine', _wine),
              (sessionsItem, _sessions),
            ])
          CallItem(
            id: id,
            lo: rows[i].$1.$1,
            mid: rows[i].$1.$2,
            hi: rows[i].$1.$3,
          ),
      ],
    ),
];

/// Each week's entries spread over its days, plus this morning's coffee.
List<ViceActivity> callJournal() {
  final List<ViceActivity> out = <ViceActivity>[];
  for (int i = 0; i < 8; i++) {
    final DateTime week = _weekAgo(i);
    for (int n = 0; n < _coffee[i].$2; n++) {
      out.add(
        fakeActivity(
          'coffee',
          1,
          addDays(week, n % 7).add(Duration(hours: 8 + (n ~/ 7) * 5)),
        ),
      );
    }
    for (int n = 0; n < _wine[i].$2; n++) {
      out.add(
        fakeActivity(
          'wine',
          1,
          addDays(week, 6 - n % 5).add(Duration(hours: 19 + n ~/ 5)),
        ),
      );
    }
  }
  out.add(fakeActivity('coffee', 1, callToday.add(const Duration(hours: 8))));
  return out;
}

List<SessionLog> callSessions() => <SessionLog>[
  for (int i = 0; i < 8; i++)
    for (int n = 0; n < _sessions[i].$2; n++)
      SessionLog(
        id: 'session-$i-$n',
        sessionKey: 'w${i + 1}d${n + 1}',
        plannedFor: addDays(_weekAgo(i), n * 2),
        outcome: SessionOutcome.done,
      ),
];

class MemoryCallStore implements CallStore {
  MemoryCallStore(this.calls);

  List<WeekCall> calls;

  @override
  Future<List<WeekCall>> load() async => calls;

  @override
  Future<void> save(List<WeekCall> next) async => calls = next;
}

class _On extends CallItPreview {
  @override
  bool build() => true;
}

class _Today extends Today {
  @override
  DateTime build() => callToday;
}

List<Override> callItOverrides() {
  final List<ViceActivity> journal = callJournal();
  return <Override>[
    ...habitOverrides(callVices),
    callItPreviewProvider.overrideWith(_On.new),
    todayProvider.overrideWith(_Today.new),
    callStoreProvider.overrideWithValue(MemoryCallStore(pastCalls())),
    viceActivityRangeProvider.overrideWith(
      (Ref ref, ActivityRange range) =>
          AsyncData<List<ViceActivity>>(<ViceActivity>[
            for (final ViceActivity a in journal)
              if (!a.createdAt.toDate().isBefore(range.start) &&
                  a.createdAt.toDate().isBefore(range.end))
                a,
          ]),
    ),
    trainingProfileProvider.overrideWithValue(
      AsyncData<TrainingProfile?>(
        TrainingProfile(
          weekSetAt: addDays(callToday, -70),
          startedOn: addDays(callToday, -70),
          birthYear: 1990,
        ),
      ),
    ),
    sessionLogsProvider.overrideWithValue(
      AsyncData<List<SessionLog>>(callSessions()),
    ),
    weeklyWordsProvider.overrideWithValue(null),
    weeklyReviewProvider.overrideWithValue(
      AsyncData<WeeklyReview>(
        buildWeeklyReview(
          week: reviewWeek(callToday),
          vices: callVices,
          activities: journal,
        ),
      ),
    ),
    weeklyInsightsProvider.overrideWithValue(
      const AsyncData<WeeklyInsights>(
        WeeklyInsightsComputed(
          changes: (started: [], stopped: [], holding: []),
          collecting: [],
          floors: <String, double>{},
        ),
      ),
    ),
  ];
}
