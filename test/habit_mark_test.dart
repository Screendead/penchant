import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/tokens.dart';

import 'fakes.dart';

Vice _vice(String id, int day, {bool archived = false}) => Vice(
  id: id,
  name: id,
  unit: Unit.item,
  ownerID: ownerID,
  createdAt: Timestamp.fromDate(DateTime.utc(2026, 1, day)),
  archived: archived,
);

void main() {
  test('the oldest habit is first, whatever order the list is in', () {
    final Map<String, HabitMark> marks = habitMarks([
      _vice('walk', 3),
      _vice('coffee', 1),
      _vice('tea', 2),
    ]);

    expect(marks['coffee'], const HabitMark(0));
    expect(marks['tea'], const HabitMark(1));
    expect(marks['walk'], const HabitMark(2));
  });

  test('archived habits keep their place, so later colours do not move', () {
    final List<Vice> vices = [
      _vice('coffee', 1),
      _vice('tea', 2, archived: true),
      _vice('walk', 3),
    ];

    expect(habitMarks(vices)['walk']!.slot, 2);
  });

  test('the sixth habit takes the first colour again, as a ring', () {
    final Map<String, HabitMark> marks = habitMarks([
      for (int i = 1; i <= 5; i++) _vice('h$i', i),
      _vice('sixth', 6, archived: true),
    ]);

    expect(marks['sixth']!.slot, 0);
    expect(marks['sixth']!.style, HabitMarkStyle.ring);
    expect(marks['h1']!.style, HabitMarkStyle.filled);
  });

  test('equal creation times are ordered by id, the same every time', () {
    final List<Vice> legacy = [fakeVice('b'), fakeVice('c'), fakeVice('a')];

    final Map<String, HabitMark> marks = habitMarks(legacy);
    expect(marks, habitMarks(legacy.reversed));
    expect(marks['a'], const HabitMark(0));
    expect(marks['b'], const HabitMark(1));
    expect(marks['c'], const HabitMark(2));
  });

  test('no vices, no marks', () {
    expect(habitMarks(<Vice>[]), isEmpty);
  });
}
