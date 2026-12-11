// Works out what each step of one event does to its documents
// (docs/fitness/one-event.md): the amounts, the matching, the entries a meal
// makes and takes, and the strength each entry gets from its item. Pure, so a
// Firestore transaction may run it more than once; give each run its own desk.

import 'dart:math' as math;

import 'package:tracker/data/activity_content.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/habit_strength.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/one_event/asking.dart';
import 'package:tracker/one_event/event_book.dart';
import 'package:tracker/one_event/event_change.dart';
import 'package:tracker/train/coach/messages.dart' show MatchedEntry;
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart' show MealWrite;
import 'package:tracker/train/food/nutrients.dart';

/// How far apart a tap and what the coach was told may be and still be one.
const Duration matchWithin = Duration(hours: 2);

/// Grams of pure alcohol in a millilitre.
const double alcoholDensity = 0.789;

/// The id of the entry that a tap [entry] makes for another [habit].
String besideID(String entry, String habit) =>
    '$entry-${habit.length > 8 ? habit.substring(0, 8) : habit}';

/// Whether [id] is one [besideID] gave an entry of [habit]: it came with a
/// tap, and is never completed or matched on its own.
bool isBeside(String id, String habit) {
  final int dash = id.indexOf('-');
  return dash > 0 && id == besideID(id.substring(0, dash), habit);
}

/// "14:10", as a meal keeps it.
String mealTime(DateTime at) =>
    '${'${at.hour}'.padLeft(2, '0')}:${'${at.minute}'.padLeft(2, '0')}';

/// [item]'s counts at [now], the same thing in another amount: a serving or a
/// pack scales them, and so does going back to one; g or ml leaves them, for a
/// smaller can is still one. [food] gives the sizes where the unit changed.
List<ItemCount> rescaled(
  List<ItemCount> counts,
  MealItem was,
  MealItem now, {
  Food? food,
}) {
  if (now.unit.measured) return counts;
  final double? before = was.unit == now.unit
      ? was.amount
      : food?.amountOf(was.amount, was.unit);
  final double? after = was.unit == now.unit
      ? now.amount
      : food?.amountOf(now.amount, now.unit);
  return before == null || after == null
      ? counts
      : <ItemCount>[
          for (final ItemCount c in counts) c.at(c.amount * after / before),
        ];
}

/// The strength one of a habit has, where [amount] of it held [n]: mg, or
/// percent by volume of the habit's serving. Null when it is not known or is
/// outside what an entry takes.
double? strengthFrom(HabitStrength s, Nutrients n, double amount) {
  if (!s.unit.alcohol) {
    final double? mg = n[Nutrient.caffeineMg];
    return mg == null ? null : readCaffeineMg(roundStrength(mg / amount));
  }
  final double? g = n[Nutrient.alcoholG];
  return g == null
      ? null
      : readAbv(
          roundStrength(g / amount / alcoholDensity / s.servingMl! * 100),
        );
}

class EventDesk {
  /// [habits] null while the list has not loaded: every habit is then taken
  /// to be there. [entries] are those an event names and those a tap may be
  /// matched among, without any this device cannot open.
  EventDesk({
    required this.now,
    required this.newEntryId,
    this.foods = const <Food>[],
    this.habits,
    this.zone,
    Iterable<EntryRecord> entries = const <EntryRecord>[],
    Iterable<LoggedMeal> meals = const <LoggedMeal>[],
  }) : _entries = <String, EntryRecord>{
         for (final EntryRecord e in entries) e.id: e,
       },
       _meals = <String, LoggedMeal>{
         for (final LoggedMeal m in meals) ?m.id: m,
       };

  final DateTime now;
  final String Function() newEntryId;
  List<Food> foods;
  final List<Vice>? habits;
  final String? zone;

  final Map<String, EntryRecord> _entries;
  final Map<String, LoggedMeal> _meals;
  EventBook? _book;
  EventChange _change = EventChange.none;
  List<MatchedEntry> _matched = <MatchedEntry>[];

  /// Entries one step has given to an item, so none of its others takes them.
  final Set<String> _claimed = <String>{};

  EventBook get _food => _book ??= EventBook(_meals.values);

  EntryRecord? entry(String id) => _entries[id];
  LoggedMeal? meal(String id) => _meals[id];

  /// What has changed since the last call, each document once.
  EventChange take() {
    final EventChange c = _change;
    _change = EventChange.none;
    return c;
  }

  /// The taps taken since the last call.
  List<MatchedEntry> takeMatched() {
    final List<MatchedEntry> m = _matched;
    _matched = <MatchedEntry>[];
    return m;
  }

  // ------------------------------------------------------------- documents

  void _put(EntryRecord to) {
    final EntryRecord? was = _entries[to.id];
    if (was != null && was.same(to)) return;
    _entries[to.id] = to;
    _change = _change.then(
      EventChange(
        entries: <EntryChange>[EntryChange(was: was, now: to)],
      ),
    );
  }

  void _drop(String id) {
    final EntryRecord? was = _entries.remove(id);
    if (was == null) return;
    _change = _change.then(
      EventChange(entries: <EntryChange>[EntryChange(was: was)]),
    );
  }

  void _write(String id, MealEntry? to, {DateTime? createdAt}) {
    final LoggedMeal? was = _meals[id];
    if (was == null && to == null) return;
    final DateTime made = was?.createdAt ?? createdAt ?? now;
    if (to == null) {
      _meals.remove(id);
    } else {
      _meals[id] = LoggedMeal(to, id: id, createdAt: made);
    }
    _book = null;
    _change = _change.then(
      EventChange(
        meals: <MealWrite>[
          MealWrite(
            id,
            createdAt: made,
            creates: was == null,
            entry: to,
            was: was?.entry,
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------------- amounts

  Vice? _habit(String id) {
    for (final Vice v in habits ?? const <Vice>[]) {
      if (v.id == id) return v;
    }
    return null;
  }

  bool _live(String habit) =>
      habits == null || _habit(habit)?.archived == false;

  List<HabitAmount> _wanted(FoodCounts counts, double amount) => <HabitAmount>[
    for (final HabitAmount h in counts.of(amount))
      if (_live(h.habit)) h,
  ];

  /// [e] with the strength [item] gives one of its habit. [was] is the item
  /// it had before: a strength that came from that one goes with it.
  EntryRecord _strong(EntryRecord e, MealItem item, {MealItem? was}) {
    final HabitStrength? s = _habit(e.habit)?.strength;
    if (s == null) return e;
    final bool alcohol = s.unit.alcohol;
    final double? own = alcohol ? e.content.abv : e.content.caffeineMg;
    double? to = strengthFrom(s, item.nutrients, e.measure);
    if (item.guess && own != null) to = own;
    if (to == null) {
      final double? before = was == null || own == null
          ? null
          : <double?>[
              for (final ItemCount c in was.counts ?? const <ItemCount>[])
                if (c.entry == e.id) strengthFrom(s, was.nutrients, c.amount),
            ].firstOrNull;
      to = before != null && before == own ? null : own;
    }
    if (to == own) return e;
    return e.holding(
      e.content.withStrength(
        abv: alcohol ? to : e.content.abv,
        caffeineMg: alcohol ? e.content.caffeineMg : to,
      ),
    );
  }

  EntryRecord _made(
    String id,
    HabitAmount h,
    DateTime at,
    LoggedVia? via, {
    DateTime? writtenAt,
    String? zone,
  }) => EntryRecord(
    id: id,
    habit: h.habit,
    quantity: 1,
    at: at,
    content: ActivityContent(
      zone: zone ?? this.zone,
      writtenAt: writtenAt ?? now,
      loggedVia: via,
    ),
  ).counting(h.amount);

  // ------------------------------------------------------------------ taps

  /// A tap [e], with what its habit usually goes with. Null, with the entry
  /// alone, when nothing does or it comes to more than an item may be.
  LoggedMeal? tap(EntryRecord e, ({Usual usual, Food food})? goes) {
    final MealItem? item = goes == null ? null : _guess(e, goes);
    if (item == null) {
      _put(e);
      return null;
    }
    _eat(e, item);
    return _meals[e.id];
  }

  MealItem? _guess(EntryRecord e, ({Usual usual, Food food}) goes) {
    final Food food = goes.food;
    final AmountUnit unit = goes.usual.unit;
    // A food saved again by the other measure keeps its usual's figure.
    final AmountUnit as = !unit.measured
        ? unit
        : food.unit == FoodUnit.g
        ? AmountUnit.g
        : AmountUnit.ml;
    return eatenOf(
      food,
      figure(goes.usual.amount * e.measure),
      as,
    )?.counting(null, guess: true);
  }

  // [item] as the tap [e]'s food: its own count is what was tapped.
  void _eat(EntryRecord e, MealItem item) {
    final MealItem? was = _food[e.id]?.item;
    final List<ItemCount> counts = _beside(e, item, was);
    final MealItem eaten = item.counting(counts, guess: item.guess);
    _put(_strong(e, eaten, was: was));
    for (final ItemCount c in counts) {
      if (c.entry == e.id) continue;
      final EntryRecord? there = _entries[c.entry];
      _put(
        _strong(
          there?.counting(c.amount) ??
              _made(
                c.entry,
                HabitAmount(c.habit, c.amount),
                e.at,
                e.content.loggedVia,
                writtenAt: e.content.writtenAt,
                zone: e.content.zone,
              ),
          eaten,
          was: was,
        ),
      );
    }
    _dropLeft(was, counts);
    final EntryFood? named = _food[e.id];
    if (named != null) {
      final MealEntry m = named.meal.entry;
      _write(
        named.meal.id!,
        m
            .withItem(named.index, eaten)
            .copyWith(
              text: m.via == MealVia.tap && m.items.length == 1
                  ? eaten.name
                  : null,
            ),
      );
      return;
    }
    _write(
      e.id,
      MealEntry(
        day: startOfDay(e.at),
        time: mealTime(e.at),
        text: eaten.name,
        items: <MealItem>[eaten],
        at: e.content.writtenAt ?? e.at,
        via: MealVia.tap,
      ),
      createdAt: e.at,
    );
  }

  // The entries [item] counts as beside the tap [e], those of [was] kept for
  // the habits they share.
  List<ItemCount> _beside(EntryRecord e, MealItem item, MealItem? was) {
    final Food? food = item.saved ? foodNamed(foods, item.name) : null;
    final double? of = food?.amountOf(item.amount, item.unit);
    final List<HabitAmount> wanted = food?.counts == null || of == null
        ? const <HabitAmount>[]
        : _wanted(food!.counts!, of);
    final Map<String, String> had = <String, String>{
      for (final ItemCount c in was?.counts ?? const <ItemCount>[])
        c.habit: c.entry,
    };
    return <ItemCount>[
      ItemCount(habit: e.habit, amount: e.measure, entry: e.id),
      for (final HabitAmount h in wanted)
        if (h.habit != e.habit)
          ItemCount(
            habit: h.habit,
            amount: h.amount,
            entry: had[h.habit] ?? _freeBeside(e.id, h.habit),
          ),
    ];
  }

  String _freeBeside(String entry, String habit) {
    final String id = besideID(entry, habit);
    final EntryRecord? there = _entries[id];
    return there == null || there.habit == habit ? id : newEntryId();
  }

  void _dropLeft(MealItem? was, List<ItemCount> kept) {
    for (final ItemCount c in was?.counts ?? const <ItemCount>[]) {
      if (!kept.any((ItemCount k) => k.entry == c.entry)) _drop(c.entry);
    }
  }

  /// The food entry [id] was: [item], or none. False when the entry is gone.
  bool setFood(String id, MealItem? item) {
    final EntryRecord? e = _entries[id];
    if (e == null) return false;
    if (item != null) {
      _eat(e, item);
      return true;
    }
    final EntryFood? named = _food[id];
    final MealItem? was = named?.item;
    if (was != null) {
      _put(
        _strong(
          e,
          MealItem(
            name: was.name,
            amount: was.amount,
            unit: was.unit,
            est: was.est,
            nutrients: Nutrients.none,
          ),
          was: was,
        ),
      );
      _dropLeft(was, <ItemCount>[
        ItemCount(habit: e.habit, amount: e.measure, entry: id),
      ]);
      if (named!.meal.id != id) {
        _without(named);
      } else if (named.meal.entry.items.length > 1) {
        _without(named);
        return true;
      }
    }
    // Says so, or the next open would give it the usual again.
    final LoggedMeal? own = _meals[id];
    _write(
      id,
      own?.entry.copyWith(items: const <MealItem>[]) ??
          MealEntry(
            day: startOfDay(e.at),
            time: mealTime(e.at),
            text: was?.name ?? 'No food',
            items: const <MealItem>[],
            at: e.content.writtenAt ?? e.at,
            via: MealVia.tap,
          ),
      createdAt: e.at,
    );
    return true;
  }

  // ----------------------------------------------------------- told, picked

  /// A meal the coach was told of ([via] null) or a food picked, logged under
  /// [id]: its items count as their foods do, or did when had again, or as
  /// what they hold says while nobody was asked; the coach's take the taps
  /// they match. [another] holds the items that are one more.
  MealEntry log(
    String id,
    MealEntry entry, {
    Set<int> another = const <int>{},
  }) {
    _claimed.clear();
    final (DateTime at, bool known) = _when(entry);
    final List<MealItem> items = <MealItem>[
      for (final (int i, MealItem x) in entry.items.indexed)
        _count(
          x,
          _asFood(x) ?? _asBefore(x) ?? countsByContent(x, habits),
          at: at,
          known: known,
          match: entry.via == null && !another.contains(i),
          via: entry.via == null ? LoggedVia.coach : LoggedVia.food,
        ),
    ];
    final MealEntry counted = entry.copyWith(items: items);
    _write(id, counted, createdAt: now);
    return counted;
  }

  /// An entry of [habit] the coach was told of, on [day] at [time] as a meal
  /// keeps them: the taps it matches take its count, as an item's do, unless
  /// it is [another]; else it is an entry of its own. [taken] are taps an
  /// earlier one took. The entry, the first tap where it took any, and the
  /// taps it took; null when the habit is gone or archived.
  ({EntryRecord entry, List<String> took})? logHabit(
    String habit,
    double amount,
    DateTime day,
    String? time, {
    bool another = false,
    Iterable<String> taken = const <String>[],
  }) {
    if (!_live(habit)) return null;
    _claimed
      ..clear()
      ..addAll(taken);
    final (DateTime at, bool known) = _when(
      MealEntry(
        day: day,
        time: time,
        text: '',
        items: const <MealItem>[],
        at: now,
      ),
    );
    final HabitAmount h = HabitAmount(habit, amount);
    final List<(EntryRecord, double)> taps = another
        ? const <(EntryRecord, double)>[]
        : _matching(h, at, known, tapsOnly: true);
    for (final (EntryRecord e, double n) in taps) {
      _matched.add((entry: e.id, habit: e.habit, at: e.at));
      _claimed.add(e.id);
      editEntry(e.counting(n));
    }
    if (taps.isNotEmpty) {
      return (
        entry: _entries[taps.first.$1.id]!,
        took: <String>[for (final (EntryRecord e, _) in taps) e.id],
      );
    }
    final EntryRecord made = _made(newEntryId(), h, at, LoggedVia.coach);
    _put(made);
    return (entry: made, took: const <String>[]);
  }

  // What [x] counts as by its food, else by what it holds while that was
  // never asked; null when neither says.
  List<HabitAmount>? _asOwn(MealItem x) =>
      _asFood(x) ?? countsByContent(x, habits);

  // What [x] counts as by its food; null when that was never asked.
  List<HabitAmount>? _asFood(MealItem x) {
    final Food? food = x.saved ? foodNamed(foods, x.name) : null;
    final FoodCounts? c = food?.counts;
    final double? of = food?.amountOf(x.amount, x.unit);
    return c == null || of == null ? null : _wanted(c, of);
  }

  // What [x], had again, counted as the last time.
  List<HabitAmount>? _asBefore(MealItem x) {
    if (x.counts == null) return null;
    final Map<String, double> by = <String, double>{};
    for (final ItemCount c in x.counts!) {
      if (_live(c.habit)) by[c.habit] = (by[c.habit] ?? 0) + c.amount;
    }
    return <HabitAmount>[
      for (final MapEntry<String, double> e in by.entries)
        HabitAmount(e.key, countOf(e.value)),
    ];
  }

  // When a meal was eaten, for its entries, and whether that was said.
  (DateTime, bool) _when(MealEntry m) {
    final String? t = m.time;
    final bool today = daysBetween(m.day, startOfDay(now)) == 0;
    if (t == null) {
      return today
          ? (now, true)
          : (DateTime(m.day.year, m.day.month, m.day.day, 12), false);
    }
    final DateTime at = DateTime(
      m.day.year,
      m.day.month,
      m.day.day,
      int.parse(t.substring(0, 2)),
      int.parse(t.substring(3)),
    );
    return (at.isAfter(now) ? now : at, true);
  }

  // [x] with an entry for each of [wanted]: one of [pool], a tap it matches,
  // or a new one.
  MealItem _count(
    MealItem x,
    List<HabitAmount>? wanted, {
    required DateTime at,
    required bool known,
    required bool match,
    required LoggedVia? via,
    Map<String, List<String>>? pool,
    MealItem? was,
  }) {
    if (wanted == null) return x;
    final List<ItemCount> counts = <ItemCount>[];
    final List<HabitAmount> left = <HabitAmount>[];
    final Map<String, List<String>> came = pool ?? <String, List<String>>{};
    final List<String> loose = <String>[];
    void claim(EntryRecord e, double amount) {
      _claimed.add(e.id);
      counts.add(ItemCount(habit: e.habit, amount: amount, entry: e.id));
    }

    for (final HabitAmount h in wanted) {
      final String? mine = _from(came, h.habit);
      if (mine != null) {
        claim(_entries[mine]!, h.amount);
        continue;
      }
      final List<(EntryRecord, double)> taps = match
          ? _matching(h, at, known)
          : const <(EntryRecord, double)>[];
      for (final (EntryRecord e, double amount) in taps) {
        _matched.add((entry: e.id, habit: e.habit, at: e.at));
        loose.addAll(_release(e.id, came));
        claim(e, amount);
      }
      if (taps.isEmpty) left.add(h);
    }
    final Map<String, EntryRecord> fresh = <String, EntryRecord>{};
    for (final HabitAmount h in left) {
      final String? mine = _from(came, h.habit);
      final EntryRecord e = mine == null
          ? _made(newEntryId(), h, at, via)
          : _entries[mine]!;
      if (mine == null) fresh[e.id] = e;
      claim(e, h.amount);
    }
    final MealItem eaten = x.counting(counts);
    for (final ItemCount c in counts) {
      final EntryRecord e = fresh[c.entry] ?? _entries[c.entry]!;
      _put(_strong(e.counting(c.amount), eaten, was: was));
    }
    for (final String id in loose) {
      if (!_claimed.contains(id)) _drop(id);
    }
    return eaten;
  }

  String? _from(Map<String, List<String>> pool, String habit) {
    final List<String>? ids = pool[habit];
    while (ids != null && ids.isNotEmpty) {
      final String id = ids.removeAt(0);
      if (_entries.containsKey(id) && !_claimed.contains(id)) return id;
    }
    return null;
  }

  // The taps [h] is, nearest first: as many as make it up, or the nearest
  // alone, which then counts what the item does.
  List<(EntryRecord, double)> _matching(
    HabitAmount h,
    DateTime at,
    bool known, {
    bool tapsOnly = false,
  }) {
    Duration apart(EntryRecord e) => e.at.difference(at).abs();
    final List<EntryRecord> near = <EntryRecord>[
      for (final EntryRecord e in _entries.values)
        if (e.habit == h.habit &&
            !_claimed.contains(e.id) &&
            !isBeside(e.id, e.habit) &&
            (!tapsOnly ||
                (e.content.loggedVia != LoggedVia.coach &&
                    e.content.loggedVia != LoggedVia.food)) &&
            (known ? apart(e) <= matchWithin : daysBetween(e.at, at) == 0) &&
            switch (_food[e.id]) {
              null => true,
              final EntryFood f => f.item.guess && f.meal.id == e.id,
            })
          e,
    ]..sort((EntryRecord a, EntryRecord b) => apart(a).compareTo(apart(b)));
    if (near.isEmpty) return const <(EntryRecord, double)>[];
    final List<(EntryRecord, double)> taken = <(EntryRecord, double)>[];
    double left = h.amount;
    for (final EntryRecord e in near) {
      if (left < leastCount) break;
      if (e.measure > left + leastCount / 2) continue;
      taken.add((e, e.measure));
      left -= e.measure;
    }
    if (taken.isEmpty) return <(EntryRecord, double)>[(near.first, h.amount)];
    if (left >= leastCount) {
      taken[0] = (taken[0].$1, countOf(taken[0].$2 + left));
    }
    return taken;
  }

  // Takes the tap [id]'s own meal away; the entries that came with it go to
  // [pool], and are returned for what nothing then claims to be dropped.
  List<String> _release(String id, Map<String, List<String>> pool) {
    final LoggedMeal? own = _meals[id];
    if (own == null) return const <String>[];
    final List<String> came = <String>[];
    for (final MealItem i in own.entry.items) {
      for (final ItemCount c in i.counts ?? const <ItemCount>[]) {
        if (c.entry == id) continue;
        (pool[c.habit] ??= <String>[]).add(c.entry);
        came.add(c.entry);
      }
    }
    _write(id, null);
    return came;
  }

  /// Meal [id] with [to] in its place, as `fix_meal` changes it: what its
  /// items counted as stays with the item that stands for each.
  MealEntry? fix(String id, MealEntry to) {
    final LoggedMeal? m = _meals[id];
    if (m == null) return null;
    _claimed.clear();
    final List<MealItem> had = m.entry.items;
    final bool moved =
        daysBetween(m.entry.day, to.day) != 0 || m.entry.time != to.time;
    if (identical(to.items, had)) {
      _write(id, to);
      if (moved) _moved(m.entry, to);
      return to;
    }
    final bool tap = m.entry.via == MealVia.tap;
    final Map<String, List<String>> pool = <String, List<String>>{};
    final Map<int, MealItem> stands = <int, MealItem>{};
    for (final MealItem old in had) {
      if (old.counts?.isEmpty ?? true) continue;
      int at = to.items.indexWhere(
        (MealItem x) => x.name.toLowerCase() == old.name.toLowerCase(),
      );
      if (stands.containsKey(at)) at = -1;
      if (at < 0 && had.length == 1 && (tap || to.items.length == 1)) {
        final bool ownWay =
            !tap && to.items.length == 1 && _asOwn(to.items.single) != null;
        if (!ownWay) at = 0;
      }
      if (at >= 0) {
        stands[at] = old;
      } else {
        for (final ItemCount c in old.counts!) {
          (pool[c.habit] ??= <String>[]).add(c.entry);
        }
      }
    }
    final (DateTime at, bool known) = _when(to);
    final List<MealItem> items = <MealItem>[];
    for (final (int i, MealItem x) in to.items.indexed) {
      final MealItem? old = stands[i];
      if (old == null) {
        items.add(
          _count(
            x,
            _asOwn(x),
            at: at,
            known: known,
            match: m.entry.via == null,
            via: switch (m.entry.via) {
              null => LoggedVia.coach,
              MealVia.food => LoggedVia.food,
              MealVia.tap => _entries[id]?.content.loggedVia,
            },
            pool: pool,
          ),
        );
        continue;
      }
      final MealItem eaten = x.counting(
        rescaled(old.counts!, old, x, food: foodNamed(foods, old.name)),
      );
      _recount(eaten, old);
      items.add(eaten);
    }
    for (final List<String> ids in pool.values) {
      for (final String e in ids) {
        if (e != id && !_claimed.contains(e)) _drop(e);
      }
    }
    final MealEntry next = to.copyWith(items: items);
    _write(id, next);
    if (moved) _moved(next, to);
    return next;
  }

  // The entries [item] names, counting what it says.
  void _recount(MealItem item, MealItem was) {
    for (final ItemCount c in item.counts ?? const <ItemCount>[]) {
      if (_entries[c.entry] case final EntryRecord e) {
        _put(_strong(e.counting(c.amount), item, was: was));
      }
    }
  }

  // [m]'s entries, when its day or time became [to]'s. With no time given each
  // keeps its own, on the new day.
  void _moved(MealEntry m, MealEntry to) {
    for (final MealItem i in m.items) {
      for (final ItemCount c in i.counts ?? const <ItemCount>[]) {
        final EntryRecord? e = _entries[c.entry];
        if (e == null) continue;
        final DateTime at = _when(
          to.time == null ? to.copyWith(time: mealTime(e.at)) : to,
        ).$1;
        if (mealTime(at) != mealTime(e.at) || daysBetween(at, e.at) != 0) {
          _put(e.movedTo(at));
        }
      }
    }
  }

  // -------------------------------------------------- what the person edits

  /// The item at [index] of meal [id] as [item], the same thing in another
  /// amount, or taken out with its entries.
  void setItem(String id, int index, MealItem? item) {
    final LoggedMeal m = _meals[id]!;
    if (item == null) {
      _dropLeft(m.entry.items[index], const <ItemCount>[]);
      _without((meal: m, index: index));
      return;
    }
    final MealItem was = m.entry.items[index];
    final List<ItemCount>? counts = was.counts;
    final MealItem eaten = item.counting(
      counts == null
          ? null
          : rescaled(counts, was, item, food: foodNamed(foods, was.name)),
    );
    _recount(eaten, was);
    _write(id, m.entry.withItem(index, eaten));
  }

  void _without(EntryFood f) {
    final MealEntry left = f.meal.entry.withItem(f.index, null);
    _write(f.meal.id!, left.items.isEmpty ? null : left);
  }

  void removeMeal(String id) {
    for (final MealItem i in _meals[id]?.entry.items ?? const <MealItem>[]) {
      _dropLeft(i, const <ItemCount>[]);
    }
    _write(id, null);
  }

  /// Entry [id] deleted, with the item it was and that item's other entries.
  void removeEntry(String id) {
    final EntryFood? f = _food[id];
    _drop(id);
    if (f != null) {
      _dropLeft(f.item, const <ItemCount>[]);
      _without(f);
    } else if (_meals[id]?.entry.settled ?? false) {
      _write(id, null);
    }
  }

  /// Entry [to], which the person changed, its food and what came with it
  /// kept in step.
  void editEntry(EntryRecord to) {
    final EntryRecord was = _entries[to.id] ?? to;
    final EntryFood? f = _food[to.id];
    _put(to);
    final LoggedMeal? own = _meals[to.id];
    if (own != null && instantOutMinute(was.at) != instantOutMinute(to.at)) {
      for (final MealItem i in own.entry.items) {
        for (final ItemCount c in i.counts ?? const <ItemCount>[]) {
          final EntryRecord? e = _entries[c.entry];
          if (e != null && e.id != to.id) _put(e.movedTo(to.at));
        }
      }
      _write(
        to.id,
        own.entry.copyWith(day: startOfDay(to.at), time: mealTime(to.at)),
      );
    }
    final double by = to.measure / was.measure;
    if (f == null || !by.isFinite || (by - 1).abs() < 1e-9) return;
    final MealItem item = f.item;
    final double amount = figure(item.amount * by);
    if (amount <= 0 || amount > maxFoodAmount) return;
    final MealItem eaten = item.withAmount(amount).counting(<ItemCount>[
      for (final ItemCount c in item.counts!)
        c.entry == to.id ? c.at(to.measure) : c.at(c.amount * by),
    ], guess: item.guess);
    for (final ItemCount c in eaten.counts!) {
      final EntryRecord? e = _entries[c.entry];
      if (e != null && e.id != to.id) _put(e.counting(c.amount));
    }
    _write(f.meal.id!, _meals[f.meal.id]!.entry.withItem(f.index, eaten));
  }

  /// The item at [index] of meal [id] counts as [counts] says, asked after it
  /// was logged.
  void countItem(String id, int index, FoodCounts counts) {
    final LoggedMeal m = _meals[id]!;
    final MealItem x = m.entry.items[index];
    final double? of = foodNamed(foods, x.name)?.amountOf(x.amount, x.unit);
    if (of == null) return;
    if (m.entry.via == MealVia.tap && _entries[id] != null) {
      _eat(_entries[id]!, x);
      return;
    }
    _countAgain(id, index, _wanted(counts, of));
  }

  /// The item at [index] of meal [id], which two habits of one kind kept from
  /// counting, counts as [habit] beside whatever else it holds enough for;
  /// with none, as only that. False when that is not known.
  bool chooseFor(String id, int index, String? habit) {
    final MealItem? x = _meals[id]?.entry.items.elementAtOrNull(index);
    final List<HabitAmount>? wanted = x == null
        ? null
        : countsByContent(x, habits, chosen: habit, answered: true);
    if (wanted == null) return false;
    _countAgain(id, index, wanted);
    return true;
  }

  // The item at [index] of meal [id] as [wanted]: the entries it named go to
  // those habits first, and one left over goes unless it was a tap.
  void _countAgain(String id, int index, List<HabitAmount> wanted) {
    final LoggedMeal m = _meals[id]!;
    final MealItem x = m.entry.items[index];
    _claimed.clear();
    final Map<String, List<String>> pool = <String, List<String>>{};
    for (final ItemCount c in x.counts ?? const <ItemCount>[]) {
      (pool[c.habit] ??= <String>[]).add(c.entry);
    }
    final (DateTime at, bool known) = _when(m.entry);
    final MealItem eaten = _count(
      x,
      wanted,
      at: at,
      known: known,
      match: m.entry.via == null,
      via: m.entry.via == null ? LoggedVia.coach : LoggedVia.food,
      pool: pool,
      was: x,
    );
    for (final List<String> ids in pool.values) {
      for (final String e in ids) {
        final LoggedVia? via = _entries[e]?.content.loggedVia;
        if (!_claimed.contains(e) &&
            (via == LoggedVia.coach || via == LoggedVia.food)) {
          _drop(e);
        }
      }
    }
    _write(id, m.entry.withItem(index, eaten));
  }

  /// The taps meal [id] took go back to what [before] says they were, and the
  /// meal gets entries of its own. Without [before] they keep what they count
  /// and, where [usual] knows one, are given their food again.
  bool split(
    String id, {
    EventChange before = EventChange.none,
    ({Usual usual, Food food})? Function(String habit)? usual,
  }) {
    final LoggedMeal? m = _meals[id];
    if (m == null) return false;
    final (DateTime at, _) = _when(m.entry);
    final List<String> taken = <String>[];
    final List<MealItem> items = <MealItem>[
      for (final MealItem i in m.entry.items)
        i.counting(
          i.counts == null
              ? null
              : <ItemCount>[
                  for (final ItemCount c in i.counts!)
                    if (_entries[c.entry] case final EntryRecord e?
                        when e.content.loggedVia != LoggedVia.coach &&
                            e.content.loggedVia != LoggedVia.food)
                      () {
                        taken.add(e.id);
                        final EntryRecord mine = _strong(
                          _made(
                            newEntryId(),
                            HabitAmount(c.habit, c.amount),
                            at,
                            LoggedVia.coach,
                          ),
                          i,
                        );
                        _put(mine);
                        return ItemCount(
                          habit: c.habit,
                          amount: c.amount,
                          entry: mine.id,
                        );
                      }()
                    else
                      c,
                ],
          guess: i.guess,
        ),
    ];
    if (taken.isEmpty) return false;
    _write(id, m.entry.copyWith(items: items));
    for (final EntryChange c in before.entries) {
      final EntryRecord? was = c.was;
      if (was == null) continue;
      final EntryRecord? e = _entries[was.id];
      // What was answered since stays; only what the match changed goes back.
      _put(
        e == null
            ? was
            : _measured(e, was).holding(
                e.content.withStrength(
                  abv: was.content.abv,
                  caffeineMg: was.content.caffeineMg,
                ),
              ),
      );
    }
    for (final MealWrite w in before.meals) {
      if (w.id != id && w.was != null) {
        _write(w.id, w.was, createdAt: w.createdAt);
      }
    }
    if (before.isEmpty) {
      for (final String t in taken) {
        final EntryRecord e = _entries[t]!;
        final ({Usual usual, Food food})? goes = isBeside(t, e.habit)
            ? null
            : usual?.call(e.habit);
        if (goes != null && _food[t] == null) tap(e, goes);
      }
    }
    return true;
  }

  /// The taps [took] a `log_habit` took, back to what [before] says they
  /// were, and an entry of the coach's own for what they counted, at the
  /// first one's time. Null when none of them is left.
  EntryRecord? splitHabit(EventChange before, List<String> took) {
    final List<EntryRecord> left = <EntryRecord>[
      for (final String id in took) ?_entries[id],
    ];
    if (left.isEmpty) return null;
    double counted = 0;
    for (final EntryRecord e in left) {
      final EntryChange? c = before.entries
          .where((EntryChange c) => c.id == e.id && c.was != null)
          .firstOrNull;
      counted += c?.now?.measure ?? e.measure;
      if (c != null) editEntry(e.counting(c.was!.measure));
    }
    final EntryRecord mine = _made(
      newEntryId(),
      HabitAmount(left.first.habit, countOf(counted)),
      left.first.at,
      LoggedVia.coach,
    );
    _put(mine);
    return mine;
  }

  static EntryRecord _measured(EntryRecord e, EntryRecord as) =>
      e.counting(as.measure).movedTo(as.at);

  /// What [change] did, taken back. Null when an entry it made or changed is
  /// no longer as it left it; one already gone is nothing to take back.
  bool undo(EventChange change) {
    for (final EntryChange c in change.entries) {
      final EntryRecord? e = _entries[c.id];
      final EntryRecord? left = c.now;
      if (left == null ? e != null : e != null && !e.sameFigures(left)) {
        return false;
      }
      if (c.was != null && left != null && e == null) return false;
    }
    for (final EntryChange c in change.entries.reversed) {
      final EntryRecord? was = c.was;
      final EntryRecord? e = _entries[c.id];
      if (was == null) {
        _drop(c.id);
      } else {
        _put(
          e == null
              ? was
              : _measured(e, was).holding(
                  e.content.withStrength(
                    abv: was.content.abv,
                    caffeineMg: was.content.caffeineMg,
                  ),
                ),
        );
      }
    }
    for (final MealWrite w in change.meals.reversed) {
      _write(w.id, w.was, createdAt: w.createdAt);
    }
    return true;
  }
}

/// The times whose taps [m] may be, for the entries to look among.
(DateTime, DateTime) mealSpan(MealEntry m, DateTime now) {
  final DateTime day = startOfDay(m.day);
  if (m.time == null && daysBetween(m.day, startOfDay(now)) != 0) {
    return (day, addDays(day, 1));
  }
  final DateTime at = m.time == null
      ? now
      : DateTime(
          day.year,
          day.month,
          day.day,
          int.parse(m.time!.substring(0, 2)),
          int.parse(m.time!.substring(3)),
        );
  return (
    at.subtract(matchWithin),
    at.add(matchWithin + const Duration(minutes: 1)),
  );
}

/// [t] to the minute, which is all a meal keeps of it.
int instantOutMinute(DateTime t) => t.millisecondsSinceEpoch ~/ 60000;

/// [amount] of [food] as a meal's item; null when the food has no such size
/// or it is more than an item may be.
MealItem? eatenOf(Food food, double amount, AmountUnit unit) {
  if (amount <= 0 || amount > maxFoodAmount) return null;
  return MealItemSpec(
    name: food.name,
    saved: true,
    amount: math.min(amount, maxFoodAmount),
    unit: unit,
  ).resolve(<Food>[food]).$1;
}
