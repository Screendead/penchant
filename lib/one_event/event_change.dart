// What logging, changing or deleting one event does to the documents that
// hold it (docs/fitness/one-event.md): entries of the tracker and meals of
// the food log, each with what it was, so any change can be taken back. Pure.

import 'package:tracker/data/activity_content.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/train/coach/read.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/meal_store.dart' show MealWrite;
import 'package:tracker/train/food/nutrients.dart' show numberOut;

/// An entry as an event holds it. One this device cannot open is never one.
class EntryRecord {
  const EntryRecord({
    required this.id,
    required this.habit,
    required this.quantity,
    required this.at,
    required this.content,
    this.amount,
  });

  EntryRecord.of(ViceActivity a)
    : id = a.id,
      habit = a.viceID,
      quantity = a.quantity,
      amount = a.amount,
      at = a.createdAt.toDate(),
      content = a.content;

  final String id;
  final String habit;
  final int quantity;
  final double? amount;
  final DateTime at;
  final ActivityContent content;

  double get measure => measureOf(quantity, amount).toDouble();

  bool sameFigures(EntryRecord o) =>
      o.habit == habit &&
      (o.measure - measure).abs() < leastCount / 2 &&
      instantOut(o.at) == instantOut(at);

  bool same(EntryRecord o) =>
      sameFigures(o) && !o.content.answersDiffer(content);

  /// Counting [to]; a whole number is stored as the quantity alone, unless
  /// the entry already holds an amount, which an update cannot remove.
  EntryRecord counting(double to) {
    final StoredMeasure m = storedMeasure(
      to == to.roundToDouble() ? to.round() : to,
      keepAmount: amount != null,
    );
    return _with(quantity: m.quantity, amount: m.amount);
  }

  EntryRecord movedTo(DateTime to) =>
      _with(quantity: quantity, amount: amount, at: to);

  EntryRecord holding(ActivityContent content) =>
      _with(quantity: quantity, amount: amount, content: content);

  EntryRecord _with({
    required int quantity,
    required double? amount,
    DateTime? at,
    ActivityContent? content,
  }) => EntryRecord(
    id: id,
    habit: habit,
    quantity: quantity,
    amount: amount,
    at: at ?? this.at,
    content: content ?? this.content,
  );

  /// With [content] false, only what says whether it has changed since.
  Map<String, Object?> toJson({bool content = true}) => <String, Object?>{
    'id': id,
    'habit': habit,
    'quantity': quantity,
    if (amount case final double a) 'amount': numberOut(a),
    'at': instantOut(at),
    if (content) 'content': this.content.toMap(),
  };

  static EntryRecord? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final String? id = textIn(m['id'], 200);
    final String? habit = textIn(m['habit'], 128);
    final int? quantity = intIn(m['quantity'], 1, 1 << 40);
    final DateTime? at = instantIn(m['at']);
    final Object? amount = m['amount'];
    if (id == null || habit == null || quantity == null || at == null) {
      return null;
    }
    return EntryRecord(
      id: id,
      habit: habit,
      quantity: quantity,
      amount: amount is num && amount.isFinite && amount > 0
          ? amount.toDouble()
          : null,
      at: at,
      content: ActivityContent.read(mapIn(m['content'])),
    );
  }
}

/// One entry made ([was] null), deleted ([now] null) or changed.
class EntryChange {
  const EntryChange({this.was, this.now}) : assert(was != null || now != null);

  final EntryRecord? was;
  final EntryRecord? now;

  String get id => (now ?? was)!.id;

  EntryChange get inverse => EntryChange(was: now, now: was);

  Map<String, Object?> toJson() => <String, Object?>{
    'was': ?was?.toJson(),
    'now': ?now?.toJson(content: false),
  };

  static EntryChange? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final EntryRecord? was = EntryRecord.fromJson(m['was']);
    final EntryRecord? now = EntryRecord.fromJson(m['now']);
    return was == null && now == null ? null : EntryChange(was: was, now: now);
  }
}

/// Every document one step changed, each once. Its writes are separate and
/// each is valid alone; entries go before meals.
class EventChange {
  const EventChange({
    this.entries = const <EntryChange>[],
    this.meals = const <MealWrite>[],
  });

  static const EventChange none = EventChange();

  final List<EntryChange> entries;

  /// A meal changed or deleted says what it was.
  final List<MealWrite> meals;

  bool get isEmpty => entries.isEmpty && meals.isEmpty;

  EventChange get inverse => EventChange(
    entries: <EntryChange>[
      for (final EntryChange e in entries.reversed) e.inverse,
    ],
    meals: <MealWrite>[
      for (final MealWrite m in meals.reversed)
        MealWrite(
          m.id,
          createdAt: m.createdAt,
          creates: m.entry == null,
          entry: m.was,
          was: m.entry,
        ),
    ],
  );

  /// Without the entry [id]: what is left for someone who writes it alone.
  EventChange without(String id) => EventChange(
    entries: <EntryChange>[
      for (final EntryChange e in entries)
        if (e.id != id) e,
    ],
    meals: meals,
  );

  /// This and then [next], as one change.
  EventChange then(EventChange next) {
    final Map<String, EntryChange> es = <String, EntryChange>{
      for (final EntryChange e in entries) e.id: e,
    };
    for (final EntryChange e in next.entries) {
      final EntryChange? first = es.remove(e.id);
      final EntryRecord? was = first == null ? e.was : first.was;
      if (was != null || e.now != null) {
        es[e.id] = EntryChange(was: was, now: e.now);
      }
    }
    final Map<String, MealWrite> ms = <String, MealWrite>{
      for (final MealWrite m in meals) m.id: m,
    };
    for (final MealWrite m in next.meals) {
      final MealWrite? first = ms.remove(m.id);
      if (first == null) {
        ms[m.id] = m;
      } else if (first.was != null || m.entry != null) {
        ms[m.id] = MealWrite(
          m.id,
          createdAt: first.createdAt,
          creates: first.was == null,
          entry: m.entry,
          was: first.was,
        );
      }
    }
    return EventChange(entries: es.values.toList(), meals: ms.values.toList());
  }
}
