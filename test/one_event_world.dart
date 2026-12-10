// Two devices and the server between them, for "one event, logged once"
// (docs/fitness/one-event.md): writes are applied, so a test reads what is
// left, not what was called.

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/activity_content.dart';
import 'package:tracker/data/category.dart';
import 'package:tracker/data/habit_strength.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/one_event/event_book.dart';
import 'package:tracker/one_event/event_reads.dart';
import 'package:tracker/one_event/one_event.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/writes/tracker_writes.dart';

import 'fake_sealer.dart';
import 'fake_writes.dart';
import 'fakes.dart';

final DateTime now = DateTime(2026, 12, 9, 18);
DateTime at(int hour, [int minute = 0]) => DateTime(2026, 12, 9, hour, minute);

Vice habit(
  String id, {
  bool archived = false,
  HabitStrength? strength,
  ViceCategory category = ViceCategory.other,
}) => Vice(
  id: id,
  name: id,
  unit: fakeVice(id).unit,
  ownerID: ownerID,
  createdAt: Timestamp.fromMillisecondsSinceEpoch(0),
  archived: archived,
  strength: strength,
  category: category,
);

final Vice energy = habit(
  'energyDrinks',
  category: ViceCategory.caffeine,
  strength: const HabitStrength.caffeine(),
);
final Vice junk = habit('junkFoods', category: ViceCategory.food);
final Vice beer = habit(
  'beers',
  category: ViceCategory.alcohol,
  strength: const HabitStrength.alcohol(
    unit: StrengthUnit.ukUnit,
    servingMl: 330,
  ),
);

FoodCounts counts(double size, Map<String, double> of) => FoodCounts(
  size: size,
  habits: <HabitAmount>[
    for (final MapEntry<String, double> e in of.entries)
      HabitAmount(e.key, e.value),
  ],
);

Food drink({FoodCounts? as, String name = 'Energy drink'}) => Food(
  name: name,
  unit: FoodUnit.ml,
  per100: const Nutrients(<Nutrient, double>{
    Nutrient.kcal: 47,
    Nutrient.caffeineMg: 32,
  }),
  pack: 500,
  source: FoodSource.label,
  at: DateTime(2026, 12),
  counts: as,
);

final Food both = drink(
  as: counts(500, <String, double>{energy.id: 1, junk.id: 1}),
);
final Food crisps = Food(
  name: 'Crisps',
  unit: FoodUnit.g,
  per100: const Nutrients(<Nutrient, double>{Nutrient.kcal: 520}),
  serving: 30,
  source: FoodSource.label,
  at: DateTime(2026, 12),
  counts: counts(30, <String, double>{junk.id: 1}),
);

Usual usual(Food f, {DateTime? since}) => Usual(
  food: f.name,
  amount: 1,
  unit: f.pack == null ? AmountUnit.serving : AmountUnit.pack,
  at: since ?? DateTime(2026, 12, 2),
);

CoachState joined({
  List<Food>? foods,
  Map<String, Usual>? usuals,
  Set<String> unshared = const <String>{},
}) => CoachState(
  foods: foods ?? <Food>[both, crisps],
  usuals: usuals ?? <String, Usual>{energy.id: usual(both)},
  unshared: unshared,
);

ViceActivity entryOf(
  String id,
  Vice vice,
  DateTime when, {
  double amount = 1,
  LoggedVia? via = LoggedVia.widget,
  bool pending = false,
  double? caffeineMg,
}) {
  final StoredMeasure m = storedMeasure(
    amount == amount.roundToDouble() ? amount.round() : amount,
  );
  return ViceActivity(
    id: id,
    viceID: vice.id,
    quantity: m.quantity,
    amount: m.amount,
    ownerID: ownerID,
    createdAt: Timestamp.fromDate(when),
    writtenAt: when,
    loggedVia: via,
    caffeineMg: caffeineMg,
    pending: pending,
  );
}

class Server {
  final Map<String, ViceActivity> entries = <String, ViceActivity>{};
  final Map<String, LoggedMeal> meals = <String, LoggedMeal>{};
}

/// One device: what it holds, what it has still to send, and the app on it.
class Device {
  Device(
    this.server, {
    CoachState? state,
    List<Vice>? habits,
    this.name = 'phone',
  }) : habits = habits ?? <Vice>[energy, junk, beer] {
    coach = Coach(state ?? joined());
    container = ProviderContainer(
      overrides: [
        userProvider.overrideWith(
          (Ref ref) => Stream<User?>.value(FakeUser(ownerID)),
        ),
        sealerProvider.overrideWithValue(FakeSealer()),
        trackerWritesProvider.overrideWithValue(writes),
        mealStoreProvider.overrideWithValue(_Meals(this)),
        eventReadsProvider.overrideWithValue(_Reads(this)),
        coachStoreProvider.overrideWithValue(coach),
        viceListProvider.overrideWithValue(AsyncData<List<Vice>>(this.habits)),
        memoryJournal(),
      ],
    );
    container.listen(userProvider, (_, _) {});
    container.listen(coachStateProvider, (_, _) {});
    container.listen(eventBookProvider, (_, _) {});
  }

  final Server server;
  final String name;
  final List<Vice> habits;
  late final Coach coach;
  late final ProviderContainer container;
  late final Writes writes = Writes(this);
  bool online = true;

  /// What the server answers the next creates of entries of this habit with.
  Object? Function(Write write)? refuses;

  final Map<String, ViceActivity> entries = <String, ViceActivity>{};
  final Map<String, LoggedMeal> meals = <String, LoggedMeal>{};
  final StreamController<List<LoggedMeal>> _log =
      StreamController<List<LoggedMeal>>.broadcast();
  final List<void Function()> _queue = <void Function()>[];
  final Set<String> _unsent = <String>{};

  OneEvent get events => container.read(oneEventProvider);
  EventBook get book => container.read(eventBookProvider);

  /// The providers' first values.
  Future<void> open() async {
    await settle();
    tell();
    await settle();
  }

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  void tell() => _log.add(meals.values.toList());

  void entry(String id, ViceActivity? to) {
    if (to == null) {
      entries.remove(id);
    } else {
      entries[id] = to;
    }
    _send(id, () {
      if (to == null) {
        server.entries.remove(id);
      } else {
        server.entries[id] = to;
      }
    });
  }

  void meal(String id, LoggedMeal? to) {
    if (to == null) {
      meals.remove(id);
    } else {
      meals[id] = to;
    }
    _send(id, () {
      if (to == null) {
        server.meals.remove(id);
      } else {
        server.meals[id] = to;
      }
    });
    tell();
  }

  void _send(String id, void Function() write) {
    if (online) {
      write();
    } else {
      _queue.add(write);
      _unsent.add(id);
    }
  }

  bool unsent(String id) => _unsent.contains(id);

  /// Back online: what was queued goes, then what the server has comes.
  void connect() {
    online = true;
    for (final void Function() write in _queue) {
      write();
    }
    _queue.clear();
    _unsent.clear();
    sync();
  }

  void sync() {
    entries
      ..clear()
      ..addAll(server.entries);
    meals
      ..clear()
      ..addAll(server.meals);
    tell();
  }

  ViceActivity of(String id) => entries[id]!;

  /// The entries of [vice], for how many and how much.
  List<num> amounts(Vice vice) => <num>[
    for (final ViceActivity a in entries.values)
      if (a.viceID == vice.id) a.measure,
  ];

  void dispose() {
    container.dispose();
    unawaited(_log.close());
  }
}

class Writes extends FakeTrackerWrites {
  Writes(this.device);

  final Device device;
  static int _made = 0;

  @override
  String newActivityID() => '${device.name}${++_made}';

  @override
  SentWrite recordActivity(
    String activityID, {
    required String ownerID,
    required String viceID,
    required int quantity,
    double? amount,
    required DateTime createdAt,
    List<String> triggers = const <String>[],
    int? urge,
    String? note,
    LoggedVia? loggedVia,
    double? abv,
    double? caffeineMg,
    ActivityContent? restoring,
  }) {
    final SentWrite sent = super.recordActivity(
      activityID,
      ownerID: ownerID,
      viceID: viceID,
      quantity: quantity,
      amount: amount,
      createdAt: createdAt,
      restoring: restoring,
    );
    if (device.refuses?.call(writes.last) case final Object e) {
      return SentWrite(
        Future<void>.error(e),
        collection: sent.collection,
        id: sent.id,
        op: sent.op,
      );
    }
    device.entry(
      activityID,
      _entry(activityID, viceID, quantity, amount, createdAt, restoring!),
    );
    return sent;
  }

  ViceActivity _entry(
    String id,
    String habit,
    int quantity,
    double? amount,
    DateTime at,
    ActivityContent c,
  ) => ViceActivity(
    id: id,
    viceID: habit,
    quantity: quantity,
    amount: amount,
    ownerID: ownerID,
    createdAt: Timestamp.fromDate(at),
    triggers: c.triggers,
    urge: c.urge,
    note: c.note,
    zone: c.zone,
    writtenAt: c.writtenAt,
    loggedVia: c.loggedVia,
    abv: c.abv,
    caffeineMg: c.caffeineMg,
  );

  @override
  SentWrite updateActivity(
    String activityID, {
    int? quantity,
    double? amount,
    DateTime? createdAt,
    ActivityContent? content,
  }) {
    final ViceActivity? was = device.entries[activityID];
    if (was != null) {
      device.entry(
        activityID,
        _entry(
          activityID,
          was.viceID,
          quantity ?? was.quantity,
          amount ?? was.amount,
          createdAt ?? was.createdAt.toDate(),
          content ?? was.content,
        ),
      );
    }
    return super.updateActivity(
      activityID,
      quantity: quantity,
      amount: amount,
      createdAt: createdAt,
      content: content,
    );
  }

  @override
  SentWrite deleteActivity(String activityID) {
    device.entry(activityID, null);
    return super.deleteActivity(activityID);
  }
}

class _Meals implements MealStore {
  _Meals(this.device);

  final Device device;
  int _made = 0;

  @override
  Stream<List<LoggedMeal>> watch(String uid, DateTime since) =>
      device._log.stream;

  @override
  Future<LoggedMeal?> read(String id) async => device.meals[id];

  @override
  String newId() => '${device.name}Meal${++_made}';

  @override
  Future<SentWrite> write(String uid, MealWrite change) async {
    final LoggedMeal? was = device.meals[change.id];
    final MealEntry? e = change.entry;
    device.meal(
      change.id,
      e == null
          ? null
          : LoggedMeal(
              e,
              id: change.id,
              createdAt: was?.createdAt ?? change.createdAt,
            ),
    );
    return SentWrite(
      Future<void>.value(),
      collection: 'meals',
      id: change.id,
      op: e == null
          ? WriteOp.delete
          : change.creates
          ? WriteOp.create
          : WriteOp.update,
    );
  }
}

class _Reads implements EventReads {
  _Reads(this.device);

  final Device device;

  ViceActivity _sent(ViceActivity a) => ViceActivity(
    id: a.id,
    viceID: a.viceID,
    quantity: a.quantity,
    amount: a.amount,
    ownerID: a.ownerID,
    createdAt: a.createdAt,
    triggers: a.triggers,
    note: a.note,
    writtenAt: a.writtenAt,
    loggedVia: a.loggedVia,
    abv: a.abv,
    caffeineMg: a.caffeineMg,
    pending: device.unsent(a.id),
  );

  @override
  Future<List<ViceActivity>> entries(
    String uid,
    Iterable<String> ids, {
    bool fresh = false,
  }) async => <ViceActivity>[
    for (final String id in ids)
      ?(fresh && device.online ? device.server.entries[id] : null) ??
          device.entries[id],
  ];

  @override
  Future<List<ViceActivity>?> between(
    String uid,
    DateTime from,
    DateTime to, {
    required bool server,
  }) async => server && !device.online
      ? null
      : <ViceActivity>[
          for (final ViceActivity a
              in (server ? device.server.entries : device.entries).values)
            if (!a.createdAt.toDate().isBefore(from) &&
                a.createdAt.toDate().isBefore(to))
              _sent(a),
        ];

  @override
  Future<List<LoggedMeal>?> mealsSince(
    String uid,
    DateTime since, {
    required bool server,
  }) async => server && !device.online
      ? null
      : (server ? device.server.meals : device.meals).values.toList();

  @override
  Future<bool> gone(String uid, String id) async =>
      device.online && !device.server.entries.containsKey(id);
}

class Coach implements CoachStore {
  Coach(this.state);

  CoachState state;
  final List<CoachMessage> messages = <CoachMessage>[];
  final StreamController<CoachState?> _states =
      StreamController<CoachState?>.broadcast();

  void set(CoachState to) => _states.add(state = to);

  @override
  Stream<CoachState?> watchState(String uid) async* {
    yield state;
    yield* _states.stream;
  }

  @override
  Future<CoachState> update(
    String uid,
    CoachState Function(CoachState current) change,
  ) async {
    set(change(state).copyWith(rev: state.rev + 1));
    return state;
  }

  @override
  Stream<List<StoredMessage>> watchMessages(String uid, {int limit = 50}) =>
      Stream<List<StoredMessage>>.value(const <StoredMessage>[]);

  @override
  Future<CoachMessage?> readMessage(String id) async => null;

  @override
  String newMessageId() => 'm${messages.length}';

  @override
  Future<String> addMessage(
    String uid,
    CoachMessage message, {
    String? id,
  }) async {
    messages.add(message);
    return id ?? newMessageId();
  }

  @override
  Future<void> forget(String uid) async {}
}

/// Runs [body] at [when], on [now]'s day.
Future<T> atTime<T>(DateTime when, Future<T> Function() body) =>
    withClock(Clock.fixed(when), body);
