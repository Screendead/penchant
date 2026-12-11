// Which taps are still to be finished, which meals lost theirs, and which of
// the coach's a tap may be (docs/fitness/one-event.md, "Logging" and "The
// same thing told twice"). Pure.

import 'package:tracker/data/activity_content.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/one_event/event_book.dart';
import 'package:tracker/one_event/event_desk.dart';
import 'package:tracker/one_event/one_event.dart' show CoachHas;
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';

/// How far back a tap is finished.
const Duration finishWithin = Duration(days: 7);

/// The entries of [entries] whose habit has a usual, made since it was set
/// and in the last [finishWithin], that no item names and that have no meal
/// of their own, and that the coach did not log; oldest first.
List<ViceActivity> unfinished(
  Iterable<ViceActivity> entries,
  EventBook book,
  CoachState state,
  DateTime now,
) => <ViceActivity>[
  for (final ViceActivity a in entries)
    if (state.usualOf(a.viceID) case (:final Usual usual, food: _)
        when !a.locked &&
            _tapped(a) &&
            !isBeside(a.id, a.viceID) &&
            a.createdAt.toDate().isAfter(usual.at) &&
            now.difference(a.createdAt.toDate()) <= finishWithin &&
            book[a.id] == null &&
            book.meal(a.id) == null)
      a,
]..sort((ViceActivity a, ViceActivity b) => a.createdAt.compareTo(b.createdAt));

/// Taps' meals nobody has touched whose entry is not among [entries]: it was
/// deleted where nothing knew of the meal.
List<LoggedMeal> strays(EventBook book, Iterable<ViceActivity> entries) {
  final Set<String> there = <String>{
    for (final ViceActivity a in entries) a.id,
  };
  return <LoggedMeal>[
    for (final LoggedMeal m in book.meals)
      if (m.entry.via == MealVia.tap &&
          !m.entry.settled &&
          m.entry.items.every((MealItem i) => i.guess) &&
          !there.contains(m.id))
        m,
  ];
}

bool _tapped(ViceActivity a) =>
    a.loggedVia != LoggedVia.coach && a.loggedVia != LoggedVia.food;

/// The coach's entry nearest a new one, [id] of [habit] at [at], that no
/// other tap has answered: none since the coach was told of it. [near] are
/// the entries around it.
CoachHas? coachsOwn(
  String id,
  String habit,
  DateTime at,
  Iterable<ViceActivity> near,
  EventBook book, {
  Set<String> answered = const <String>{},
}) {
  bool close(ViceActivity a, DateTime to) =>
      a.createdAt.toDate().difference(to).abs() <= matchWithin;
  CoachHas? best;
  for (final ViceActivity c in near) {
    if (c.viceID != habit || c.loggedVia != LoggedVia.coach) continue;
    if (c.id == id || answered.contains(c.id) || !close(c, at)) continue;
    final DateTime when = c.createdAt.toDate();
    final DateTime told = book[c.id]?.meal.entry.at ?? c.writtenAt ?? when;
    if (near.any(
      (ViceActivity t) =>
          t.id != id &&
          t.viceID == habit &&
          _tapped(t) &&
          close(t, when) &&
          (t.writtenAt ?? t.createdAt.toDate()).isAfter(told),
    )) {
      continue;
    }
    if (best == null ||
        when.difference(at).abs() < best.at.difference(at).abs()) {
      best = (entry: c.id, habit: habit, at: when);
    }
  }
  return best;
}
