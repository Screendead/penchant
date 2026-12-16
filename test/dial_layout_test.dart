import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/dial_layout.dart';
import 'package:tracker/data/fan_layout.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/widgets/day_dial.dart';

import 'dst.dart';
import 'fakes.dart';

void main() {
  group('time on the face', () {
    test('is the wall-clock minute, seconds included', () {
      expect(minuteOfDay(DateTime(2026, 11, 5, 21, 10, 30)), 21 * 60 + 10.5);
      expect(minuteOfDay(DateTime(2026, 11, 5)), 0);
    });

    final DateTime? transition = firstDstTransitionDay(2026);
    test('puts an entry on a day that gains or loses an hour where its clock '
        'time is', () {
      final DateTime day = transition!;
      final DateTime afternoon = DateTime(day.year, day.month, day.day, 14);
      // The time since midnight is an hour off on such a day.
      expect(afternoon.difference(day).inMinutes, isNot(14 * 60));
      expect(minuteOfDay(afternoon), 14 * 60);
      expect(dialAngle(minuteOfDay(afternoon)), closeTo(pi * 2 / 3, 1e-9));
    }, skip: transition == null ? noDstSkipReason : false);
  });

  group('bead size', () {
    test("is the middle of the habit's entries", () {
      expect(typicalQuantity(<int>[1, 1, 9]), 1);
      expect(typicalQuantity(<int>[10, 20, 35, 15]), 17.5);
      expect(typicalQuantity(<int>[]), 1);
      // Legacy zero quantities say nothing about a typical entry.
      expect(typicalQuantity(<int>[0, 0, 4]), 4);
      expect(typicalQuantity(<int>[0]), 1);
    });
  });

  group('a dense hour', () {
    List<double> minutes(int n, double first, double step) => <double>[
      for (int i = 0; i < n; i++) first + step * i,
    ];

    test("numbers an arc's entries that read alike, so each is an action", () {
      final Vice coffee = Vice(
        id: 'c',
        name: 'Coffee',
        unit: Unit.drink,
        ownerID: ownerID,
        createdAt: fakeVice('c').createdAt,
        archived: false,
      );
      DialEntry at(String id, int minute) => DialEntry(
        id: id,
        vice: coffee,
        mark: const HabitMark(0),
        quantity: 1,
        at: DateTime(2026, 11, 5, 8, minute),
      );
      final List<(String, DialEntry)> actions = DayDial.arcActions(<DialEntry>[
        at('a', 5),
        at('b', 5),
        at('c', 7),
        at('d', 5),
      ], alwaysUse24Hour: true);
      expect(
        <String>[for (final (String l, _) in actions) l],
        <String>[
          'Coffee, 1 drink at 08:05',
          'Coffee, 1 drink at 08:05 (2)',
          'Coffee, 1 drink at 08:07',
          'Coffee, 1 drink at 08:05 (3)',
        ],
      );
      expect(
        <String>[for (final (_, DialEntry e) in actions) e.id],
        <String>['a', 'b', 'c', 'd'],
      );
    });
  });

  group('the summary', () {
    final DateTime today = DateTime(2026, 11, 5);
    final List<Vice> habits = <Vice>[
      Vice(
        id: 'c',
        name: 'Coffee',
        unit: Unit.drink,
        ownerID: ownerID,
        createdAt: fakeVice('c').createdAt,
        archived: false,
      ),
      Vice(
        id: 'l',
        name: 'Late nights',
        unit: Unit.time,
        ownerID: ownerID,
        createdAt: fakeVice('l').createdAt,
        archived: false,
      ),
    ];

    test('names the day, each total, and the first and last entry', () {
      expect(
        DayDial.summary(
          today,
          today,
          habits,
          <int>[5, 1],
          <DateTime>[
            DateTime(2026, 11, 5, 20, 50),
            DateTime(2026, 11, 5, 0, 40),
          ],
          alwaysUse24HourFormat: true,
        ),
        'Today, ${dayPillDate(today, today)}. Coffee 5 drinks, '
        'Late nights 1 time. First entry 00:40, last 20:50.',
      );
    });

    test('says one entry once, and a clear day as nothing recorded', () {
      final DateTime yesterday = addDays(today, -1);
      expect(
        DayDial.summary(
          yesterday,
          today,
          habits,
          <int>[1, 0],
          <DateTime>[DateTime(2026, 11, 4, 8, 10)],
          alwaysUse24HourFormat: true,
        ),
        endsWith('Coffee 1 drink, Late nights 0 times. One entry, at 08:10.'),
      );
      expect(
        DayDial.summary(
          addDays(today, -5),
          today,
          habits,
          <int>[0, 0],
          const <DateTime>[],
          alwaysUse24HourFormat: true,
        ),
        '${formatDay(addDays(today, -5))}. Coffee 0 drinks, '
        'Late nights 0 times. Nothing recorded.',
      );
    });

    test("an arc names its hour, then each habit's total in habit order", () {
      DialEntry entry(int h, int hour, int minute, int q) => DialEntry(
        id: '$h-$hour-$minute',
        vice: habits[h],
        mark: HabitMark(h),
        quantity: q,
        at: DateTime(2026, 11, 5, hour, minute),
      );
      expect(
        DayDial.arcLabel(8, <DialEntry>[
          entry(1, 8, 5, 1),
          entry(0, 8, 10, 2),
          entry(0, 8, 40, 1),
        ], alwaysUse24Hour: true),
        '3 entries from 08:00 to 09:00: Coffee 3 drinks, Late nights 1 time',
      );
      expect(
        DayDial.arcLabel(23, <DialEntry>[
          entry(0, 23, 5, 1),
          entry(0, 23, 50, 1),
        ], alwaysUse24Hour: true),
        '2 entries from 23:00 to 00:00: Coffee 2 drinks',
      );
    });

    test('a stored typical replaces the day\'s median for its habit only', () {
      final List<DialEntry> entries = <DialEntry>[
        for (final int q in <int>[10, 20, 30])
          DialEntry(
            id: 'm$q',
            vice: habits[0],
            mark: const HabitMark(0),
            quantity: q,
            at: today,
          ),
        DialEntry(
          id: 'n',
          vice: habits[1],
          mark: const HabitMark(1),
          quantity: 4,
          at: today,
        ),
      ];
      expect(
        DayDial.typicals(entries, stored: <String, double>{'c': 5, 'x': 9}),
        <String, double>{'c': 5, 'l': 4},
      );
      expect(
        DayDial.layout(
          entries,
          stored: <String, double>{'c': 5},
        )['m20']!.radius,
        beadRadius(20, 5),
      );
      expect(DayDial.layout(entries)['m20']!.radius, beadRadius(20, 20));
    });
  });
}
