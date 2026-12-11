// [OneEvent] over [TrackerWrites] and [MealStore]: plans each step on an
// [EventDesk] and writes what it says, entries before meals.

import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/activity_content.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/one_event/event_book.dart';
import 'package:tracker/one_event/event_change.dart';
import 'package:tracker/one_event/event_desk.dart';
import 'package:tracker/one_event/event_reads.dart';
import 'package:tracker/one_event/finishing.dart';
import 'package:tracker/one_event/one_event.dart';
import 'package:tracker/providers/log_zone_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/proactive.dart' show settledValue;
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/nutrients.dart' show figure;
import 'package:tracker/train/intake/intake_store.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/settle_write.dart';
import 'package:tracker/writes/tracker_writes.dart';

class _Logged implements LoggedEvent {
  _Logged({
    required this.id,
    required this.also,
    required this.coachHas,
    required Future<void> Function() undo,
    this.sent,
    this.meal,
  }) : _undo = undo;

  final Future<void> Function() _undo;
  Future<void>? _undone;

  @override
  final String id;
  @override
  final SentWrite? sent;
  @override
  final LoggedMeal? meal;
  @override
  final List<ItemCount> also;
  @override
  final Future<CoachHas?> coachHas;
  @override
  Future<void> undo() => _undone ??= _undo();
}

class _Edit implements EventEdit {
  _Edit(this._service, this._made, {this.meal});

  final EventService _service;
  final Future<EventChange> _made;
  Future<void>? _undone;

  @override
  final LoggedMeal? meal;

  @override
  Future<void> undo() => _undone ??= () async {
    final EventChange c = await _made;
    await _service._next(() => _service._write(c.inverse));
  }();
}

class EventService implements OneEvent {
  EventService(this._ref);

  final Ref _ref;

  // One step plans and writes at a time, so none plans on what another is
  // about to change. Nothing in it waits for the server but a read of an
  // entry this device does not hold.
  Future<void> _queue = Future<void>.value();

  // The meals just written here, which the followed log may not show yet.
  final Map<String, (DateTime, LoggedMeal?)> _just =
      <String, (DateTime, LoggedMeal?)>{};
  static const Duration _justFor = Duration(seconds: 10);

  final Set<String> _answered = <String>{};
  String? _of;

  // What is held in memory is one person's.
  void _mine() {
    final String? uid = _uid;
    if (_of == uid) return;
    _of = uid;
    _just.clear();
    _answered.clear();
  }

  bool _finishing = false;
  bool _again = false;

  TrackerWrites get _writes => _ref.read(trackerWritesProvider);
  String? get _uid => _ref.read(userProvider).value?.uid;
  List<Vice>? get _habits => _ref.read(viceListProvider).value;
  CoachState get _state =>
      _ref.read(coachStateProvider).value ?? const CoachState();

  EventBook get _book => _with(_ref.read(eventBookProvider).meals);

  EventBook _with(Iterable<LoggedMeal> meals) {
    _mine();
    final DateTime now = clock.now();
    _just.removeWhere(
      (_, (DateTime, LoggedMeal?) j) => now.difference(j.$1) > _justFor,
    );
    return EventBook(<LoggedMeal>[
      for (final (_, LoggedMeal? m) in _just.values) ?m,
      for (final LoggedMeal m in meals)
        if (!_just.containsKey(m.id)) m,
    ]);
  }

  Future<T> _next<T>(Future<T> Function() step) {
    final Future<T> done = _queue.then((_) => step());
    _queue = done.then<void>((_) {}, onError: (Object _) {});
    return done;
  }

  EventDesk _desk(
    Iterable<ViceActivity> entries,
    EventBook book, {
    DateTime? now,
    List<Food>? foods,
  }) => EventDesk(
    now: now ?? clock.now(),
    newEntryId: () => _writes.newActivityID(),
    foods: foods ?? _state.foods,
    habits: _habits,
    zone: _ref.read(logZoneProvider),
    entries: <EntryRecord>[
      for (final ViceActivity a in entries)
        if (!a.locked) EntryRecord.of(a),
    ],
    meals: book.meals,
  );

  static Iterable<String> _named(LoggedMeal? m) => <String>[
    for (final MealItem i in m?.entry.items ?? const <MealItem>[])
      for (final ItemCount c in i.counts ?? const <ItemCount>[]) c.entry,
  ];

  Future<List<ViceActivity>> _read(Iterable<String> ids) async {
    final String? uid = _uid;
    return uid == null || ids.isEmpty
        ? const <ViceActivity>[]
        : _ref.read(eventReadsProvider).entries(uid, ids);
  }

  // ---------------------------------------------------------------- writes

  void _refuseUnwritable(EventChange c) {
    if (_uid == null || (c.entries.isNotEmpty && !_writes.canCreate)) {
      throw const CoachStateRefused('no_key');
    }
    if (c.meals.any((MealWrite m) => !(m.entry?.fits ?? true))) {
      throw const CoachStateRefused('too_long');
    }
  }

  @override
  Future<void> write(EventChange change) => _next(() => _write(change));

  Future<void> _write(EventChange c, {bool quiet = false}) async {
    if (c.isEmpty) return;
    _refuseUnwritable(c);
    for (final EntryChange e in c.entries) {
      unawaited(_follow(_entry(e), _what(e), quiet: quiet));
    }
    for (final MealWrite m in c.meals) {
      _hold(m);
    }
    final String? uid = _uid;
    final RejectedWrites rejected = _ref.read(rejectedWritesProvider.notifier);
    for (final MealWrite m in c.meals) {
      final SentWrite sent = await _ref.read(mealStoreProvider).write(uid!, m);
      unawaited(
        quiet
            ? _follow(sent, m.refused, quiet: true)
            : settleMeal(rejected, sent, m),
      );
    }
  }

  void _hold(MealWrite m) {
    _mine();
    final MealEntry? e = m.entry;
    _just[m.id] = (
      clock.now(),
      e == null ? null : LoggedMeal(e, id: m.id, createdAt: m.createdAt),
    );
  }

  SentWrite _entry(EntryChange c) {
    final EntryRecord? was = c.was;
    final EntryRecord? now = c.now;
    if (now == null) return _writes.deleteActivity(c.id);
    if (was == null) {
      return _writes.recordActivity(
        now.id,
        ownerID: _uid!,
        viceID: now.habit,
        quantity: now.quantity,
        amount: now.amount,
        createdAt: now.at,
        restoring: now.content,
      );
    }
    final bool counts =
        now.quantity != was.quantity || now.amount != was.amount;
    return _writes.updateActivity(
      now.id,
      quantity: counts ? now.quantity : null,
      // An update cannot take an amount away, so a whole number replaces it.
      amount: counts
          ? now.amount ?? (was.amount == null ? null : now.measure)
          : null,
      createdAt: now.at == was.at ? null : now.at,
      content: now.content.answersDiffer(was.content) ? now.content : null,
    );
  }

  String _what(EntryChange c) {
    final EntryRecord e = (c.now ?? c.was)!;
    final Vice? v = _habits?.where((Vice v) => v.id == e.habit).firstOrNull;
    final String entry = describeActivity(
      v?.name ?? 'An entry',
      v?.unit ?? Unit.fallback,
      e.measure,
      e.at,
      alwaysUse24HourFormat: PlatformDispatcher.instance.alwaysUse24HourFormat,
    );
    return c.was == null
        ? 'Not saved: $entry'
        : c.now == null
        ? 'Not deleted: $entry'
        : 'Change not saved: $entry';
  }

  // To the server's answer. A [quiet] refusal is dropped: nobody asked for
  // the write just now, and the next open finds what is still to do.
  Future<void> _follow(
    SentWrite sent,
    String what, {
    required bool quiet,
  }) async {
    if (quiet) {
      try {
        await settleWrite(sent.done, onRejectedLater: (_) {});
      } on FirebaseException {
        // As above.
      }
      return;
    }
    final RejectedWrites rejected = _ref.read(rejectedWritesProvider.notifier);
    final bool creates = sent.op == WriteOp.create;
    final void Function(FirebaseException) report = rejected.reporter(
      what,
      creates: creates ? sent.id : null,
      changes: creates ? null : sent.id,
    );
    try {
      await rejected.settle(sent, what);
    } on FirebaseException catch (e, stack) {
      reportError(e, stack, context: 'while writing what goes with an entry');
      report(e);
    }
  }

  // The meal in document [id] as now stored, null when it is gone: the log's,
  // or the stored one where the log does not hold it (still loading, or older
  // than it goes back). [shown] answers where nothing can.
  Future<LoggedMeal?> _stored(String id, LoggedMeal? shown) async {
    final EventBook book = _book;
    if (_just.containsKey(id) || book.meal(id) != null) return book.meal(id);
    try {
      return await _ref.read(mealStoreProvider).read(id);
    } on FirebaseException {
      return shown;
    }
  }

  EventBook _holding(LoggedMeal? meal) => meal == null
      ? _book
      : EventBook(<LoggedMeal>[
          meal,
          for (final LoggedMeal m in _book.meals)
            if (m.id != meal.id) m,
        ]);

  // [plan] run on a desk with [ids]' entries, and written. Null when it
  // returns false, having changed nothing, or when [of], the meal it is for, is
  // gone.
  Future<(EventChange, EventDesk)?> _step(
    Iterable<String> Function(EventBook book) ids,
    bool Function(EventDesk desk, EventBook book) plan, {
    List<Food>? foods,
    String? exceptEntry,
    String? of,
    LoggedMeal? shown,
  }) => _next(() async {
    final LoggedMeal? meal = of == null ? null : await _stored(of, shown);
    if (of != null && meal == null) return null;
    final List<ViceActivity> entries = await _read(ids(_holding(meal)));
    final EventBook book = _holding(meal);
    final EventDesk desk = _desk(entries, book, foods: foods);
    if (!plan(desk, book)) return null;
    EventChange change = desk.take();
    if (exceptEntry != null) change = change.without(exceptEntry);
    await _write(change);
    return (change, desk);
  });

  Future<EventEdit?> _edit(
    Iterable<String> Function(EventBook book) ids,
    bool Function(EventDesk desk, EventBook book) plan, {
    required String meal,
    List<Food>? foods,
    String? of,
    LoggedMeal? shown,
  }) async {
    final (EventChange, EventDesk)? done = await _step(
      ids,
      plan,
      foods: foods,
      of: of,
      shown: shown,
    );
    return done == null
        ? null
        : _Edit(
            this,
            Future<EventChange>.value(done.$1),
            meal: done.$2.meal(meal),
          );
  }

  // --------------------------------------------------------------- logging

  @override
  LoggedEvent tap({
    required Vice vice,
    required num amount,
    required DateTime at,
    required LoggedVia via,
    String? id,
    List<String> triggers = const <String>[],
    int? urge,
    String? note,
    double? abv,
    double? caffeineMg,
  }) {
    final StoredMeasure m = storedMeasure(amount);
    final EntryRecord tapped = EntryRecord(
      id: id ?? _writes.newActivityID(),
      habit: vice.id,
      quantity: m.quantity,
      amount: m.amount,
      at: at,
      content: ActivityContent(
        triggers: triggers,
        urge: urge,
        note: note,
        zone: _ref.read(logZoneProvider),
        writtenAt: clock.now(),
        loggedVia: via,
        abv: abv,
        caffeineMg: caffeineMg,
      ),
    );
    final EventDesk desk = _desk(
      const <ViceActivity>[],
      EventBook(const <LoggedMeal>[]),
    );
    final LoggedMeal? meal = desk.tap(tapped, _state.usualOf(vice.id));
    final EventChange change = desk.take();
    final EventChange rest = change.without(tapped.id);
    final SentWrite sent = _entry(
      change.entries.firstWhere((EntryChange e) => e.id == tapped.id),
    );
    if (!rest.isEmpty) {
      for (final MealWrite w in rest.meals) {
        _hold(w);
      }
      unawaited(
        _next(() => _write(rest)).then<void>(
          (_) {},
          onError: (Object e, StackTrace stack) =>
              reportError(e, stack, context: 'while logging what was eaten'),
        ),
      );
      // Refused, there is no event for the rest to be part of.
      unawaited(
        sent.done.then<void>(
          (_) {},
          onError: (Object _) => _next(() => _write(rest.inverse, quiet: true)),
        ),
      );
    }
    return _Logged(
      id: tapped.id,
      sent: sent,
      meal: meal,
      also: <ItemCount>[
        for (final MealItem i in meal?.entry.items ?? const <MealItem>[])
          for (final ItemCount c in i.counts ?? const <ItemCount>[])
            if (c.entry != tapped.id) c,
      ],
      coachHas: _coachHas(tapped.id, <String>{vice.id}, at),
      undo: () async {
        unawaited(
          _follow(
            _writes.deleteActivity(tapped.id),
            _what(EntryChange(was: tapped)),
            quiet: false,
          ),
        );
        await _rest(tapped.id);
      },
    );
  }

  // Never an error: the log is made, and this only adds to what is said of it.
  Future<CoachHas?> _coachHas(
    String id,
    Set<String> habits,
    DateTime at,
  ) async {
    try {
      return await _findCoachs(id, habits, at);
    } on Object catch (e, stack) {
      reportError(e, stack, context: 'while looking for the coach’s own');
      return null;
    }
  }

  Future<CoachHas?> _findCoachs(
    String id,
    Set<String> habits,
    DateTime at,
  ) async {
    final String? uid = _uid;
    final EventBook book = _book;
    final bool told = book.meals.any(
      (LoggedMeal m) =>
          m.entry.via == null &&
          daysBetween(m.entry.day, at).abs() <= 1 &&
          m.entry.items.any(
            (MealItem i) =>
                i.counts?.any((ItemCount c) => habits.contains(c.habit)) ??
                false,
          ),
    );
    final bool logged = _state.undos.any(
      (UndoRecord u) => u.logged.entries.any(
        (EntryChange c) => habits.contains((c.now ?? c.was)!.habit),
      ),
    );
    if (uid == null || !(told || logged)) return null;
    final List<ViceActivity>? near = await _ref
        .read(eventReadsProvider)
        .between(
          uid,
          at.subtract(matchWithin * 2),
          at.add(matchWithin * 2),
          server: false,
        );
    for (final String habit in habits) {
      final CoachHas? has = coachsOwn(
        id,
        habit,
        at,
        near ?? const <ViceActivity>[],
        book,
        answered: _answered,
      );
      if (has != null) return has;
    }
    return null;
  }

  @override
  Future<LoggedEvent> pickFood(
    Food food,
    double amount,
    AmountUnit unit, {
    DateTime? at,
  }) {
    final MealItem? item = eatenOf(food, amount, unit);
    if (item == null) throw ArgumentError.value(amount, 'amount');
    return _pick(food.name, <MealItem>[item], at, also: food);
  }

  @override
  Future<LoggedEvent> logAgain(MealEntry meal, {DateTime? at}) => _pick(
    meal.text,
    <MealItem>[for (final MealItem i in meal.items) i.counting(i.counts)],
    at,
  );

  Future<LoggedEvent> _pick(
    String text,
    List<MealItem> items,
    DateTime? at, {
    Food? also,
  }) async {
    final DateTime now = clock.now();
    final DateTime when = at ?? now;
    final String id = _ref.read(mealStoreProvider).newId();
    final (EventChange, EventDesk)? done = await _step(
      (_) => const <String>[],
      (EventDesk desk, _) {
        desk.log(
          id,
          MealEntry(
            day: startOfDay(when),
            time: mealTime(when),
            text: text,
            items: items,
            at: now,
            via: MealVia.food,
          ),
        );
        return true;
      },
      foods: <Food>[
        ..._state.foods,
        if (also != null && foodNamed(_state.foods, also.name) == null) also,
      ],
    );
    final LoggedMeal meal = done!.$2.meal(id)!;
    final List<ItemCount> counts = <ItemCount>[
      for (final MealItem i in meal.entry.items) ...?i.counts,
    ];
    return _Logged(
      id: id,
      meal: meal,
      also: counts,
      coachHas: _coachHas(id, <String>{
        for (final ItemCount c in counts) c.habit,
      }, when),
      undo: () => deleteMeal(meal),
    );
  }

  // -------------------------------------------------------------- changing

  @override
  Future<EventEdit?> setFood(
    String entry, {
    Food? food,
    double? amount,
    AmountUnit? unit,
  }) async {
    final MealItem? item = food == null
        ? null
        : eatenOf(food, amount ?? 1, unit ?? AmountUnit.serving);
    if (food != null && item == null) {
      throw ArgumentError.value(amount, 'amount');
    }
    // Its own meal, which a screen then shows, or the one that names it.
    final String meal = _book[entry]?.meal.id ?? entry;
    return _edit(
      (EventBook b) => <String>[entry, ..._named(b[entry]?.meal)],
      (EventDesk desk, _) => desk.setFood(entry, item),
      meal: meal,
      foods: <Food>[
        ..._state.foods,
        if (food != null && foodNamed(_state.foods, food.name) == null) food,
      ],
    );
  }

  @override
  Future<EventEdit?> editItem(LoggedMeal meal, int index, double? to) {
    final String id = meal.id!;
    final MealItem was = meal.entry.items[index];
    return _edit(
      (EventBook b) => _named(b.meal(id)),
      (EventDesk desk, _) {
        final List<MealItem>? items = desk.meal(id)?.entry.items;
        if (items == null ||
            index >= items.length ||
            items[index].name != was.name ||
            items[index].unit != was.unit ||
            items[index].amount != was.amount) {
          return false;
        }
        desk.setItem(
          id,
          index,
          to == null ? null : items[index].withAmount(to),
        );
        return true;
      },
      meal: id,
      of: id,
      shown: meal,
    );
  }

  @override
  Future<EventEdit?> deleteMeal(LoggedMeal meal) {
    final String id = meal.id!;
    return _edit(
      (EventBook b) => _named(b.meal(id)),
      (EventDesk desk, _) {
        desk.removeMeal(id);
        return true;
      },
      meal: id,
      of: id,
      shown: meal,
    );
  }

  @override
  SentWrite editEntry(
    ViceActivity was, {
    int? quantity,
    double? amount,
    DateTime? createdAt,
    ActivityContent? content,
  }) {
    final SentWrite sent = _writes.updateActivity(
      was.id,
      quantity: quantity,
      amount: amount,
      createdAt: createdAt,
      content: content,
    );
    if (was.locked || (quantity == null && createdAt == null)) return sent;
    final EntryRecord before = EntryRecord.of(was);
    final EntryRecord to = EntryRecord(
      id: before.id,
      habit: before.habit,
      quantity: quantity ?? before.quantity,
      amount: quantity == null ? before.amount : amount,
      at: createdAt ?? before.at,
      content: content ?? before.content,
    );
    final Future<(EventChange, EventDesk)?> rest = _next(() async {
      final EventBook book = _book;
      final List<ViceActivity> others = await _read(
        <String>{..._named(book[was.id]?.meal), ..._named(book.meal(was.id))}
          ..remove(was.id),
      );
      final EventDesk desk = _desk(<ViceActivity>[was, ...others], book);
      desk.editEntry(to);
      final EventChange change = desk.take().without(was.id);
      await _write(change);
      return (change, desk);
    });
    unawaited(
      rest.then<void>(
        (_) {},
        onError: (Object e, StackTrace stack) =>
            reportError(e, stack, context: 'while changing an entry’s food'),
      ),
    );
    unawaited(
      sent.done.then<void>(
        (_) {},
        onError: (Object _) async {
          final EventChange? made = (await rest)?.$1;
          if (made != null && !made.isEmpty) {
            await _next(() => _write(made.inverse, quiet: true));
          }
        },
      ),
    );
    return sent;
  }

  Future<EventChange> _rest(String entry, {DateTime? at}) async {
    if (at != null &&
        _ref.read(coachStateProvider).value != null &&
        _book.meal(entry) == null &&
        daysBetween(at, clock.now()) >= mealLogDays) {
      final LoggedMeal? old = await _ref.read(mealStoreProvider).read(entry);
      if (old != null) _just[entry] = (clock.now(), old);
    }
    final (EventChange, EventDesk)? done = await _step(
      (EventBook b) => <String>{..._named(b[entry]?.meal)}..remove(entry),
      (EventDesk desk, _) {
        desk.removeEntry(entry);
        return true;
      },
      exceptEntry: entry,
    );
    return done!.$1;
  }

  @override
  EventEdit deleteRest(String entry, {DateTime? at}) {
    final Future<EventChange> rest = _rest(entry, at: at).catchError((
      Object e,
      StackTrace stack,
    ) {
      reportError(e, stack, context: 'while deleting what went with an entry');
      return EventChange.none;
    });
    return _Edit(this, rest);
  }

  // ------------------------------------------------------------ told twice

  @override
  Future<void> sameOne(LoggedEvent tap, CoachHas coachs) {
    _answered.add(coachs.entry);
    return tap.undo();
  }

  @override
  Future<EventEdit?> itWasAnother(String meal) {
    final MealUndo? record = _state.undos.reversed
        .map((UndoRecord u) => u.meal)
        .where(
          (MealUndo? u) =>
              u?.doc == meal &&
              u!.entries.any((EntryChange e) => e.was != null),
        )
        .firstOrNull;
    final EventChange before = record?.beside ?? EventChange.none;
    return _edit(
      (EventBook b) => <String>{
        ..._named(b.meal(meal)),
        for (final EntryChange e in before.entries) e.id,
      },
      (EventDesk desk, _) =>
          desk.split(meal, before: before, usual: _state.usualOf),
      meal: meal,
      of: meal,
    );
  }

  @override
  Future<EventEdit?> itWasAnotherEntry(String undo) async {
    final UndoRecord? record = _state.undos
        .where((UndoRecord u) => u.id == undo)
        .firstOrNull;
    if (record == null || record.took.isEmpty) return null;
    EntryRecord? mine;
    final (EventChange, EventDesk)? done = await _step(
      (_) => <String>{
        ...record.took,
        for (final EntryChange c in record.logged.entries) c.id,
      },
      (EventDesk desk, _) =>
          (mine = desk.splitHabit(record.logged, record.took)) != null,
    );
    if (done == null) return null;
    // Undo now takes back the coach's own entry, and the taps are free again.
    await _ref
        .read(intakeStoreProvider)
        .update(
          (CoachState s) => s.copyWith(
            undos: <UndoRecord>[
              for (final UndoRecord u in s.undos)
                u.id == undo
                    ? u.withLogged(
                        EventChange(
                          entries: <EntryChange>[EntryChange(now: mine)],
                        ),
                        const <String>[],
                      )
                    : u,
            ],
          ),
          what: 'Not saved: an entry your coach logged',
        );
    return _Edit(this, Future<EventChange>.value(done.$1));
  }

  // ------------------------------------------------------------ asked once

  @override
  Future<IntakeSave> answer(
    Food food, {
    required FoodCounts counts,
    required Set<String> usual,
    required Set<String> unshared,
    LoggedMeal? meal,
  }) async {
    final DateTime now = clock.now();
    CoachState edit(CoachState s) =>
        answered(s, food.name, counts, usual, unshared, now);
    bool names(MealItem x) =>
        x.saved && x.name.toLowerCase() == food.name.toLowerCase();
    // The first answer is what the meals logged before it were waiting for.
    final bool first = foodNamed(_state.foods, food.name)?.counts == null;
    final Map<String, LoggedMeal> meals = <String, LoggedMeal>{
      if (first)
        for (final LoggedMeal m in _book.meals)
          if (m.id != null &&
              now.difference(m.createdAt) <= finishWithin &&
              m.entry.items.any(names))
            m.id!: m,
      if (meal?.id case final String id) id: meal!,
    };
    if (meals.isNotEmpty) {
      final CoachState after = edit(_state);
      for (final MapEntry<String, LoggedMeal> m in meals.entries) {
        try {
          await _onMeal(m.key, m.value, (EventDesk desk, LoggedMeal now) {
            for (final (int i, MealItem x) in now.entry.items.indexed) {
              if (names(x)) desk.countItem(m.key, i, counts);
            }
            return true;
          }, foods: after.foods);
        } on Exception catch (e, stack) {
          reportError(e, stack, context: 'while counting what was eaten');
        }
      }
    }
    return _ref
        .read(intakeStoreProvider)
        .update(edit, what: 'Not saved: what a food counts as');
  }

  @override
  Future<EventEdit?> chooseFor(
    LoggedMeal meal,
    int index,
    String? habit,
  ) async {
    final (EventChange, EventDesk)? done = await _onMeal(
      meal.id!,
      meal,
      (EventDesk desk, _) => desk.chooseFor(meal.id!, index, habit),
    );
    return done == null
        ? null
        : _Edit(
            this,
            Future<EventChange>.value(done.$1),
            meal: done.$2.meal(meal.id!),
          );
  }

  // [plan] run on meal [id] as stored, with the entries it names and, for one
  // the coach was told of, the taps it may take, and written. Null when the
  // meal is gone or [plan] changed nothing.
  Future<(EventChange, EventDesk)?> _onMeal(
    String id,
    LoggedMeal? shown,
    bool Function(EventDesk desk, LoggedMeal meal) plan, {
    List<Food>? foods,
  }) => _next(() async {
    final String? uid = _uid;
    final LoggedMeal? m = await _stored(id, shown);
    if (m == null) return null;
    final (DateTime, DateTime) span = mealSpan(m.entry, clock.now());
    final List<ViceActivity> entries = <ViceActivity>[
      ...await _read(<String>{
        if (m.entry.via == MealVia.tap) id,
        ..._named(m),
      }),
      if (uid != null && m.entry.via == null)
        ...?await _ref
            .read(eventReadsProvider)
            .between(uid, span.$1, span.$2, server: false),
    ];
    final EventDesk desk = _desk(entries, _holding(m), foods: foods);
    if (!plan(desk, m)) return null;
    final EventChange change = desk.take();
    await _write(change);
    return (change, desk);
  });

  @override
  Future<IntakeSave> setUsual(String habit, Usual? usual) => _ref
      .read(intakeStoreProvider)
      .update(
        (CoachState s) => s.copyWith(
          usuals: usual == null
              ? (<String, Usual>{...s.usuals}..remove(habit))
              : <String, Usual>{...s.usuals, habit: usual},
        ),
        what: 'Not saved: a habit’s usual food',
      );

  @override
  Future<IntakeSave> setShared(String habit, {required bool shared}) => _ref
      .read(intakeStoreProvider)
      .update(
        (CoachState s) => s.copyWith(
          unshared: shared
              ? (<String>{...s.unshared}..remove(habit))
              : <String>{...s.unshared, habit},
        ),
        what: 'Not saved: what your coach may see',
      );

  // ------------------------------------------------------------- finishing

  @override
  Future<void> complete() async {
    if (_finishing) {
      _again = true;
      return;
    }
    _finishing = true;
    try {
      do {
        _again = false;
        await _finish();
      } while (_again);
    } on Object catch (e, stack) {
      reportError(e, stack, context: 'while finishing taps made elsewhere');
    } finally {
      _finishing = false;
    }
  }

  Future<void> _finish() async {
    final String? uid = _uid;
    if (uid == null || !_writes.canCreate) return;
    final CoachState? state = await settledValue<CoachState?>(
      _ref,
      coachStateProvider,
    );
    if (state == null || !_ref.mounted) return;
    // A partner is refused for a habit that is gone, so the list comes first.
    if (await settledValue(_ref, viceListProvider) == null) return;
    final EventReads reads = _ref.read(eventReadsProvider);
    final DateTime now = clock.now();
    final DateTime soon = now.add(const Duration(minutes: 1));
    final DateTime from = now.subtract(finishWithin);
    // A meal may have been logged a while before the entry it names.
    const Duration earlier = Duration(days: 1);
    List<ViceActivity> entries =
        await reads.between(uid, from, soon, server: false) ??
        const <ViceActivity>[];
    EventBook book = _with(
      await reads.mealsSince(uid, from.subtract(earlier), server: false) ??
          const <LoggedMeal>[],
    );
    List<ViceActivity> taps = unfinished(entries, book, state, now);
    List<LoggedMeal> lost = <LoggedMeal>[
      for (final LoggedMeal m in strays(book, entries))
        if (m.createdAt.isAfter(from)) m,
    ];
    if (taps.isEmpty && lost.isEmpty) return;

    // This device's word is enough only for what it is itself still sending:
    // elsewhere the tap may have been finished, changed or undone since.
    if (lost.isNotEmpty || taps.any((ViceActivity a) => !a.pending)) {
      final List<ViceActivity>? theirs = await reads.between(
        uid,
        from,
        soon,
        server: true,
      );
      final List<LoggedMeal>? meals = theirs == null
          ? null
          : await reads.mealsSince(uid, from.subtract(earlier), server: true);
      if (meals == null) {
        taps = <ViceActivity>[
          for (final ViceActivity a in taps)
            if (a.pending) a,
        ];
        lost = const <LoggedMeal>[];
      } else {
        entries = theirs!;
        book = _with(meals);
        taps = unfinished(entries, book, state, now);
        final List<LoggedMeal> gone = <LoggedMeal>[];
        for (final LoggedMeal m in strays(book, entries)) {
          if (m.createdAt.isAfter(from) && await reads.gone(uid, m.id!)) {
            gone.add(m);
          }
        }
        lost = gone;
      }
    }
    if ((taps.isEmpty && lost.isEmpty) || _uid != uid) return;
    await _next(() async {
      final EventBook latest = _with(book.meals);
      final EventDesk desk = _desk(entries, latest, foods: state.foods);
      for (final LoggedMeal m in lost) {
        if (latest.meal(m.id!) != null) desk.removeMeal(m.id!);
      }
      for (final ViceActivity a in taps) {
        if (desk.meal(a.id) == null && latest[a.id] == null) {
          desk.tap(EntryRecord.of(a), state.usualOf(a.viceID));
        }
      }
      await _write(desk.take(), quiet: true);
    });
  }

  // ------------------------------------------------------ the coach's turn

  @override
  Future<EventDesk Function()> coachDesk({
    required DateTime now,
    DateTime? from,
    DateTime? to,
    Iterable<LoggedMeal> meals = const <LoggedMeal>[],
    Iterable<String> entries = const <String>[],
  }) async {
    final String? uid = _uid;
    final Set<String> ids = <String>{
      ...entries,
      for (final LoggedMeal m in meals) ..._named(m),
    };
    final Map<String, ViceActivity> found = <String, ViceActivity>{};
    if (uid != null && (ids.isNotEmpty || from != null)) {
      final EventReads reads = _ref.read(eventReadsProvider);
      if (from != null && to != null) {
        for (final ViceActivity a
            in await reads.between(uid, from, to, server: true) ??
                await reads.between(uid, from, to, server: false) ??
                const <ViceActivity>[]) {
          found[a.id] = a;
        }
      }
      for (final ViceActivity a in await reads.entries(
        uid,
        ids.where((String id) => !found.containsKey(id)),
        fresh: true,
      )) {
        found[a.id] = a;
      }
    }
    final EventBook book = _with(<LoggedMeal>[
      ...meals,
      for (final LoggedMeal m in _ref.read(eventBookProvider).meals)
        if (!meals.any((LoggedMeal x) => x.id == m.id)) m,
    ]);
    return () => _desk(found.values, book, now: now);
  }
}

/// [s] once the person has said what the food called [name] counts as.
CoachState answered(
  CoachState s,
  String name,
  FoodCounts counts,
  Set<String> usual,
  Set<String> unshared,
  DateTime now,
) {
  final Food? food = foodNamed(s.foods, name);
  if (food == null) return s;
  final Map<String, Usual> usuals = <String, Usual>{
    for (final MapEntry<String, Usual> e in s.usuals.entries)
      if (e.value.food.toLowerCase() != name.toLowerCase() ||
          usual.contains(e.key))
        e.key: e.value,
  };
  for (final String habit in usual) {
    final double each =
        counts.habits
            .where((HabitAmount h) => h.habit == habit)
            .firstOrNull
            ?.amount ??
        1;
    final double one = figure(counts.size / each);
    final (double, AmountUnit) amount = one == food.serving
        ? (1, AmountUnit.serving)
        : one == food.pack
        ? (1, AmountUnit.pack)
        : (one, food.unit == FoodUnit.g ? AmountUnit.g : AmountUnit.ml);
    final Usual? was = usuals[habit];
    if (was != null &&
        was.food.toLowerCase() == name.toLowerCase() &&
        was.amount == amount.$1 &&
        was.unit == amount.$2) {
      continue;
    }
    usuals[habit] = Usual(
      food: food.name,
      amount: amount.$1,
      unit: amount.$2,
      at: now,
    );
  }
  return s.copyWith(
    foods: <Food>[
      for (final Food f in s.foods)
        identical(f, food) ? f.copyWith(counts: counts) : f,
    ],
    usuals: usuals,
    unshared: <String>{
      for (final String h in s.unshared)
        if (!counts.habits.any((HabitAmount x) => x.habit == h)) h,
      ...unshared,
    },
  );
}
