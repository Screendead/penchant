// The app's shell and its one Today as built, for a look beside the stills
// Jack picked (docs/pitch/round-26, design B): every state of the day, the
// Log fan and the other places in the bar and the rail. Skipped unless a
// directory is given:
//   flutter test test/one_today_render_test.dart --dart-define=RENDER_DIR=<dir>
// Add --dart-define=RENDER_ONLY=<name> for one scene.
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:cryptography/cryptography.dart' show AesGcm;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/household/household_key.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/household_summary.dart';
import 'package:tracker/household/household_summary_providers.dart';
import 'package:tracker/main.dart' show generateRoute;
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_activity_history_provider.dart';
import 'package:tracker/say_it/entry_reader.dart';
import 'package:tracker/train/body/body_health.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/food/ui/food_page.dart'
    show FoodTab, FoodView, FoodViewNotifier, foodViewProvider;
import 'package:tracker/train/kitchen/dependent.dart';
import 'package:tracker/train/kitchen/dependent_store.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/home/train_place.dart' show TrainingView;
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/watch_workouts.dart';
import 'package:tracker/trends/trends_sheet.dart';
import 'package:tracker/widgets/day_dial.dart';
import 'package:tracker/widgets/log_fan.dart';

import 'fake_sealer.dart';
import 'fake_writes.dart';
import 'fakes.dart';
import 'kitchen_fixtures.dart';
import 'render_fonts.dart';
import 'shell_harness.dart';
import 'train_food_ui_fixtures.dart' show food, meal, oats, of, skyr, soya;

const String _dir = String.fromEnvironment('RENDER_DIR');
const String _only = String.fromEnvironment('RENDER_ONLY');
// A theme by id, under its skin's effect layer as main.dart has it; Paper
// when unset. Files gain the id.
const String _skin = String.fromEnvironment('SKIN');
final PenchantTheme _theme = _skin.isEmpty
    ? PenchantTheme.paper
    : PenchantTheme.byId(_skin);

// The pitch's Wednesday, at 15:30.
final DateTime _today = DateTime(2026, 12, 9);
DateTime _at(int hour, int minute, {int back = 0}) =>
    DateTime(_today.year, _today.month, _today.day - back, hour, minute);
final DateTime _now = _at(15, 30);

Vice _habit(
  String name,
  int order, {
  Unit unit = Unit.item,
  String? many,
  String? one,
}) => Vice(
  id: name.toLowerCase(),
  name: name,
  unit: unit,
  unitLabel: many,
  unitSingular: one,
  ownerID: ownerID,
  createdAt: Timestamp.fromDate(DateTime.utc(2026, 1, order)),
  archived: false,
);

final List<Vice> _five = <Vice>[
  _habit('Coffee', 1, many: 'cups', one: 'cup'),
  _habit('Junk food', 2),
  _habit('Alcohol', 3, unit: Unit.drink),
  _habit('Late nights', 4, unit: Unit.time),
  _habit('Energy drinks', 5, many: 'cans', one: 'can'),
];
final List<Vice> _nine = <Vice>[
  ..._five,
  _habit('Scrolling before I get out of bed', 6, unit: Unit.minute),
  _habit('Biting nails', 7, unit: Unit.time),
  _habit('Takeaway', 8),
  _habit('Online shopping', 9, unit: Unit.time),
];

typedef _Entry = (String, int, int, int);

const List<_Entry> _pitch = <_Entry>[
  ('late nights', 0, 40, 1),
  ('coffee', 7, 40, 1),
  ('coffee', 10, 45, 1),
  ('energy drinks', 14, 10, 1),
  ('junk food', 14, 10, 1),
];
final List<_Entry> _heavy = <_Entry>[
  ..._pitch,
  ('coffee', 8, 5, 2),
  ('biting nails', 8, 20, 1),
  ('scrolling before i get out of bed', 7, 5, 35),
  ('biting nails', 9, 15, 1),
  ('biting nails', 9, 40, 1),
  ('coffee', 11, 30, 1),
  ('takeaway', 12, 50, 1),
  ('online shopping', 13, 15, 1),
  ('biting nails', 13, 45, 1),
  ('coffee', 14, 30, 1),
  ('biting nails', 15, 5, 1),
];

List<ViceActivity> _entries(List<_Entry> of, DateTime day) => <ViceActivity>[
  for (final (String habit, int hour, int minute, int n) in of)
    if (DateTime(day.year, day.month, day.day, hour, minute) case final at
        when !at.isAfter(_now))
      fakeActivity(habit, n, at),
];

List<ViceActivity> _history(ViceActivityGraphQuery q) {
  int seed = q.viceID.length * 7919;
  int next(int bound) {
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    return (seed >> 8) % bound;
  }

  return <ViceActivity>[
    for (DateTime d = q.start; d.isBefore(q.end); d = addDays(d, 1))
      for (int i = next(3); i >= 0; i--)
        fakeActivity(q.viceID, 1, d.add(Duration(hours: 7 + i * 3 + next(3)))),
  ];
}

final Food _wrap = food('Chicken wrap', const <Nutrient, double>{
  Nutrient.kcal: 230,
  Nutrient.proteinG: 12,
}, serving: 220);
final Food _flatWhite = food(
  'Flat white',
  const <Nutrient, double>{
    Nutrient.kcal: 45,
    Nutrient.proteinG: 2.6,
    Nutrient.caffeineMg: 40,
  },
  unit: FoodUnit.ml,
  serving: 200,
);

final Food _drink = food(
  'Energy drink',
  const <Nutrient, double>{
    Nutrient.kcal: 47,
    Nutrient.proteinG: 0,
    Nutrient.caffeineMg: 32,
  },
  unit: FoodUnit.ml,
  serving: 500,
);

// [item], counted as each of [habits] by the entry at [minute].
MealItem _counted(MealItem item, List<String> habits, DateTime at) =>
    item.counting(<ItemCount>[
      for (final String h in habits)
        ItemCount(habit: h, amount: 1, entry: fakeActivity(h, 1, at).id),
    ]);

LoggedMeal _cup(DateTime day, int hour, int minute) =>
    meal('cup$hour${day.day}', day, 'Flat white', <MealItem>[
      _counted(of(_flatWhite, 200), <String>[
        'coffee',
      ], DateTime(day.year, day.month, day.day, hour, minute)),
    ], time: '${'$hour'.padLeft(2, '0')}:$minute');

// All of the pitch's five things eaten or drunk: two go unmarked.
List<LoggedMeal> _meals(DateTime day) => <LoggedMeal>[
  _cup(day, 7, 40),
  meal('porridge${day.day}', day, 'Porridge with skyr', <MealItem>[
    of(oats, 60),
    of(skyr, 150),
    of(soya, 1, AmountUnit.serving),
  ], time: '08:10'),
  _cup(day, 10, 45),
  meal('lunch${day.day}', day, 'Chicken wrap', <MealItem>[
    of(_wrap, 220),
  ], time: '13:05'),
  meal('drink${day.day}', day, 'Energy drink, 500 ml', <MealItem>[
    _counted(of(_drink, 500), <String>[
      'energy drinks',
      'junk food',
    ], DateTime(day.year, day.month, day.day, 14, 10)),
  ], time: '14:10'),
];

TrainingProfile _profile({
  int? startWeek = 6,
  Set<int> weekdays = const <int>{1, 2, 3, 5, 6},
}) => TrainingProfile(
  weekSetAt: DateTime(2026, 12, 7, 8),
  startedOn: DateTime(2026, 11, 2),
  birthYear: 1990,
  startWeek: startWeek,
  weekdays: weekdays,
  equipment: const <Equipment>{Equipment.dumbbells},
  bodyKg: 72,
);

List<ScheduledSession> _ahead(TrainingProfile p, [DateTime? from]) => upcoming(
  profile: p,
  logs: const <SessionLog>[],
  readiness: const Readiness.unknown(),
  now: from ?? _now,
);

SessionLog _done(
  ScheduledSession s,
  String id, {
  required DateTime from,
  int minutes = 42,
  SessionOutcome outcome = SessionOutcome.done,
  bool answered = true,
}) => SessionLog(
  id: id,
  sessionKey: s.plan.key,
  plannedFor: startOfDay(s.at),
  outcome: outcome,
  startedAt: outcome == SessionOutcome.skipped ? null : from,
  loggedAt: from.add(Duration(minutes: minutes)),
  effort: answered && outcome != SessionOutcome.skipped ? 13 : null,
  feltNextDay: answered ? Felt.values.first : null,
  served: snapshotOf(s.plan)?.forLog,
  ref: s.ref,
  results: <SetLog>[
    for (int i = 0; i < 12; i++) SetLog(step: 1 + i ~/ 3, reps: 10, kg: 12.5),
  ],
);

final TrainingProfile _p = _profile();
final TrainingProfile _resting = _profile(weekdays: const <int>{1, 2, 4, 5});
// Yesterday's and Monday's, yesterday's with its next-morning check open.
final List<SessionLog> _earlier = <SessionLog>[
  _done(
    _ahead(_p, _at(6, 0, back: 1)).first,
    'tue',
    from: _at(18, 5, back: 1),
    answered: false,
  ),
  _done(_ahead(_p, _at(6, 0, back: 2)).first, 'mon', from: _at(18, 0, back: 2)),
];

List<StoredMessage> _said(
  String words, {
  CoachTrigger? trigger,
  DateTime? at,
}) => <StoredMessage>[
  StoredMessage(
    'm1',
    CoachMessage(
      role: MessageRole.coach,
      at: at ?? _at(8, 0),
      trigger: trigger ?? CoachTrigger.message,
      text: words,
    ),
  ),
];
final List<StoredMessage> _line = _said(
  'Take the 12.5s and stop two short of failure.',
);

CoachState _owing(TrainingProfile p) => CoachState(
  intake: IntakeState(finishedAt: DateTime(2026, 11, 20)),
  ledger: <LedgerEntry>[
    LedgerEntry(
      ref: SessionRef(addDays(_today, -4), 1),
      snapshot: snapshotOf(
        weekSessions(
          6,
          equipment: p.equipment,
          cardio: p.cardio,
        ).firstWhere((SessionPlan s) => s.kind != SessionKind.strength),
      ),
      closedAt: addDays(_today, -3),
    ),
  ],
  closedThrough: addDays(_today, -1),
);
final CoachState _settled = CoachState(
  intake: IntakeState(finishedAt: DateTime(2026, 11, 20)),
  closedThrough: addDays(_today, -1),
);

const Size _phone = Size(390, 844);
const Size _mac = Size(1280, 800);
const Size _rail = Size(1180, 820);
// iOS's largest accessibility size, about 310% of the default.
const double _largest = 3.1;

class _Scene {
  const _Scene({
    this.habits,
    this.entries = _pitch,
    this.fed = true,
    this.profile,
    this.trained = true,
    this.logs,
    this.coach,
    this.chat,
    this.coachOn = true,
    this.place = TrainPlace.today,
    this.size = _phone,
    this.scale = 1,
    this.looks = const <Brightness>[Brightness.light],
    this.offline = false,
    this.full = false,
    this.then,
    this.foodTab,
    this.home,
  });

  final List<Vice>? habits;
  final List<_Entry> entries;
  final bool fed;
  final TrainingProfile? profile;
  final bool trained;
  final List<SessionLog>? logs;
  final CoachState? coach;
  final List<StoredMessage>? chat;
  final bool coachOn;
  final TrainPlace place;
  final Size size;
  final double scale;
  final List<Brightness> looks;
  final bool offline;
  // At the height that shows all of the page.
  final bool full;
  final Future<void> Function(WidgetTester tester)? then;
  // The Food place's tab to open on.
  final FoodTab? foodTab;
  // A household's phone, for tonight's card; null outside one.
  final _Home? home;

  _Scene at({Size? size, double? scale, bool? full}) => _Scene(
    habits: habits,
    entries: entries,
    fed: fed,
    profile: profile,
    trained: trained,
    logs: logs,
    coach: coach,
    chat: chat,
    coachOn: coachOn,
    place: place,
    size: size ?? this.size,
    scale: scale ?? this.scale,
    offline: offline,
    full: full ?? this.full,
    then: then,
    home: home,
  );
}

const Set<String> _states = <String>{
  'empty',
  'yesterday',
  'no-habits',
  'no-train-top',
  'done',
  'done-unanswered',
  'skipped',
  'rest',
  'rest-owed',
  'nothing-planned',
  'placement',
  'coach-off',
};

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(seconds: 2));
}

Future<void> _toEnd(WidgetTester tester) async {
  await tester.drag(find.byType(DayDial), const Offset(0, -1200));
  await _settle(tester);
}

Future<void> _openFan(WidgetTester tester) async {
  await tester.tap(find.byType(LogButton));
  await _settle(tester);
}

Future<void> _openFood(WidgetTester tester) async {
  await _openFan(tester);
  await tester.tap(find.byKey(LogButton.foodWedge));
  await _settle(tester);
}

Future<void> _scrollFoodDay(WidgetTester tester) async {
  await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
  await _settle(tester);
}

Future<void> _openWorkout(WidgetTester tester) async {
  await _openFan(tester);
  await tester.tap(find.text(LogButton.workout));
  await _settle(tester);
}

Future<void> _openTrends(WidgetTester tester) async {
  await tester.ensureVisible(find.byType(TrendsStrip));
  await _settle(tester);
  await tester.tap(find.byType(TrendsStrip));
  await _settle(tester);
}

Future<void> _toProgress(WidgetTester tester) async {
  await tester.tap(find.text(TrainingView.progress.label));
  await _settle(tester);
}

// The Food place on [tab], at the height that shows all of it.
Future<void> Function(WidgetTester) _toFoodTab(FoodTab? tab) =>
    (WidgetTester tester) async {
      if (tab != null) {
        await tester.tap(find.text(tab.label));
        await _settle(tester);
      }
      final double more = tester
          .stateList<ScrollableState>(find.byType(Scrollable))
          .where((ScrollableState s) => s.position.axis == Axis.vertical)
          .fold(
            0,
            (double most, ScrollableState s) =>
                s.position.maxScrollExtent > most
                ? s.position.maxScrollExtent
                : most,
          );
      final Size now = tester.view.physicalSize / 2;
      tester.view.physicalSize = Size(now.width, now.height + more) * 2;
      await _settle(tester);
    };

Future<void> _toFoodTrends(WidgetTester tester) async {
  await tester.tap(find.text(FoodTab.trends.label));
  await _settle(tester);
}

Future<void> _yesterday(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Previous day'));
  await _settle(tester);
}

Future<void> _openMenu(WidgetTester tester) async {
  await tester.tap(find.byKey(Homepage.menuKey));
  await _settle(tester);
}

final List<SessionLog> _doneToday = <SessionLog>[
  _done(_ahead(_p).first, 'today', from: _at(14, 35), minutes: 41),
  ..._earlier,
];

// A household of two on the pitch's Wednesday: Alex (this account's owner)
// and Sam, a child on the dinner, and the kitchen's items closest to their
// dates; invented.
const String _sam = 'sam';

typedef _Home = ({
  String phone,
  bool paired,
  List<String> cook,
  ({int hour, int minute, String by})? made,
});

_Home _on(
  String phone, {
  List<String> cook = const <String>[_sam],
  ({int hour, int minute, String by})? made,
  bool paired = true,
}) => (phone: phone, paired: paired, cook: cook, made: made);

final HouseholdOpen _household = HouseholdOpen(
  const HouseholdRecord(
    hid: 'h1',
    members: <String>[ownerID, _sam],
    createdBy: ownerID,
    keyID: 'k1',
    joinedWith: 'i1',
  ),
  HouseholdKey(List<int>.filled(32, 3)),
  aes256: AesGcm.with256bits(),
);

List<LoggedMealPlan> _homePlans(_Home h) {
  final LoggedMealPlan week = kitchenPlans(next: false).single;
  final Map<String, Object?> json = week.plan.toJson();
  final Map<String, Object?> wednesday =
      (json['days']! as List<Object?>)[2]! as Map<String, Object?>;
  (wednesday['meals']! as List<Object?>)[2] = <String, Object?>{
    'slot': 'dinner',
    'time': '18:30',
    'name': 'Salmon traybake with greens',
    'servings': 3,
    'per': <String, Object?>{
      'kcal': 640,
      'proteinG': 42,
      'carbG': 58,
      'fatG': 24,
      'fibreG': 9,
    },
    'minutes': 35,
    'ingredients': <Object?>[
      <String, Object?>{'name': 'Salmon fillets', 'amount': 2, 'unit': 'item'},
      <String, Object?>{'name': 'New potatoes', 'amount': 500, 'unit': 'g'},
      <String, Object?>{'name': 'Spinach', 'amount': 100, 'unit': 'g'},
    ],
    'steps': <String>[
      'Roast the halved potatoes for 20 minutes at 200 °C.',
      'Add the salmon and roast 12 minutes more.',
      'Wilt the spinach in the hot tray and serve.',
    ],
    'portions': <String, Object?>{ownerID: 1, _sam: 1},
    if (h.cook.isNotEmpty) 'cook': h.cook,
    'children': <String, Object?>{'child1': 0.5},
    if (h.made case (:final int hour, :final int minute, :final String by))
      'made': <String, Object?>{
        'at': _at(hour, minute).millisecondsSinceEpoch,
        'by': by,
      },
  };
  return <LoggedMealPlan>[
    LoggedMealPlan(
      MealPlan.fromJson(json)!,
      id: week.id,
      createdAt: week.createdAt,
      rev: 4,
    ),
  ];
}

List<LoggedKitchenItem> _homeKitchen() => <LoggedKitchenItem>[
  for (final LoggedKitchenItem k in kitchenItems())
    LoggedKitchenItem(
      k.entry.copyWith(
        useBy: () => switch (k.name) {
          'Spinach' => _today,
          'Salmon fillets' => addDays(_today, 1),
          'Greek yoghurt' => addDays(_today, 2),
          'Milk' => addDays(_today, 5),
          _ => k.entry.useBy,
        },
      ),
      id: k.id,
      createdAt: k.createdAt,
      rev: 1,
    ),
];

Future<void> _toTonight(WidgetTester tester) async {
  await tester.drag(find.byType(DayDial), const Offset(0, -380));
  await _settle(tester);
}

final Map<String, _Scene> _scenes = <String, _Scene>{
  'today': const _Scene(looks: Brightness.values),
  'today-end': const _Scene(looks: Brightness.values, then: _toEnd),
  'tonight-alex': _Scene(
    home: _on(ownerID),
    looks: Brightness.values,
    then: _toTonight,
  ),
  'tonight-sam': _Scene(
    home: _on(_sam),
    looks: Brightness.values,
    then: _toTonight,
  ),
  'tonight-nobody': _Scene(
    home: _on(ownerID, cook: const <String>[]),
    looks: Brightness.values,
    then: _toTonight,
  ),
  'tonight-cooked': _Scene(
    home: _on(ownerID, made: (hour: 15, minute: 12, by: _sam)),
    looks: Brightness.values,
    then: _toTonight,
  ),
  'tonight-offline': _Scene(
    home: _on(ownerID),
    offline: true,
    then: _toTonight,
  ),
  'tonight-unpaired': _Scene(
    home: _on(ownerID, paired: false),
    looks: Brightness.values,
    then: _toTonight,
  ),
  'tonight-alex-large': _Scene(
    home: _on(ownerID),
    scale: 2,
    looks: Brightness.values,
    full: true,
  ),
  'tonight-sam-320-largest': _Scene(
    home: _on(_sam),
    size: const Size(320, 568),
    scale: _largest,
    full: true,
  ),
  'today-mac': const _Scene(size: _mac, looks: Brightness.values),
  'today-largest': const _Scene(scale: _largest),
  'today-large': const _Scene(scale: 2, full: true),
  'today-large-top': const _Scene(scale: 2),
  'today-pro-max': const _Scene(size: Size(440, 956)),
  'today-se': const _Scene(size: Size(375, 667)),
  'today-320': const _Scene(size: Size(320, 568)),
  'today-ipad': const _Scene(size: Size(820, 1180)),
  'today-880': const _Scene(size: Size(880, 720)),
  'today-850': const _Scene(size: Size(850, 720)),
  'today-1050': const _Scene(size: Size(1050, 720)),
  'today-landscape': const _Scene(size: Size(956, 440)),
  'today-mac-large': const _Scene(size: _mac, scale: 2),
  'today-1728': const _Scene(size: Size(1728, 1050)),
  'nine': _Scene(habits: _nine, entries: _heavy, full: true),
  'nine-top': _Scene(habits: _nine, entries: _heavy),
  'nine-mac': _Scene(habits: _nine, entries: _heavy, size: _mac),
  'empty': const _Scene(
    entries: <_Entry>[],
    fed: false,
    looks: Brightness.values,
  ),
  'yesterday': const _Scene(then: _yesterday, looks: Brightness.values),
  'new-person': const _Scene(
    habits: <Vice>[],
    entries: <_Entry>[],
    fed: false,
    trained: false,
  ),
  'no-habits': const _Scene(habits: <Vice>[], entries: <_Entry>[]),
  'no-train': const _Scene(trained: false, full: true),
  'no-train-top': const _Scene(trained: false),
  'offline': const _Scene(offline: true),
  'done': _Scene(
    logs: _doneToday,
    chat: _said(
      'Every set landed inside the range and the last squats still moved '
      'well. That is the sign to step the load up next time.',
      trigger: CoachTrigger.afterSession,
      at: _at(15, 20),
    ),
    looks: Brightness.values,
  ),
  'done-unanswered': _Scene(
    logs: <SessionLog>[
      _done(_ahead(_p).first, 'today', from: _at(14, 35), answered: false),
    ],
    chat: const <StoredMessage>[],
  ),
  'skipped': _Scene(
    logs: <SessionLog>[
      _done(
        _ahead(_p).first,
        'today',
        from: _at(14, 35),
        outcome: SessionOutcome.skipped,
      ),
    ],
  ),
  'rest': _Scene(profile: _resting, logs: const <SessionLog>[]),
  'rest-owed': _Scene(
    profile: _resting,
    logs: const <SessionLog>[],
    coach: _owing(_resting),
  ),
  'nothing-planned': _Scene(
    logs: const <SessionLog>[],
    coach: CoachState(
      runsPlan: true,
      intake: IntakeState(finishedAt: DateTime(2026, 11, 20)),
      weeks: <AuthoredWeek>[
        for (final int w in const <int>[0, 7])
          AuthoredWeek(
            weekStart: addDays(_today, w - 2),
            sessions: const <PlannedSession>[],
            setAt: _at(8, 0, back: 2),
          ),
      ],
    ),
  ),
  'placement': _Scene(profile: _profile(startWeek: null)),
  'coach-off': const _Scene(coachOn: false, chat: <StoredMessage>[]),
  'fan': const _Scene(then: _openFan, looks: Brightness.values),
  'fan-nine': _Scene(habits: _nine, then: _openFan),
  'fan-large': const _Scene(then: _openFan, scale: 2),
  'fan-mac': const _Scene(size: _mac, then: _openFan),
  'fan-880': const _Scene(size: Size(880, 720), then: _openFan),
  'fan-food': _Scene(
    then: _openFood,
    coach: _settled.copyWith(foods: <Food>[_drink, _flatWhite, _wrap]),
  ),
  'fan-workout': const _Scene(then: _openWorkout, looks: Brightness.values),
  'fan-workout-rest': _Scene(
    profile: _resting,
    logs: const <SessionLog>[],
    coach: _owing(_resting),
    then: _openWorkout,
  ),
  'trends': const _Scene(then: _openTrends, looks: Brightness.values),
  'menu': const _Scene(then: _openMenu),
  'menu-mac': const _Scene(size: _mac, then: _openMenu),
  'plan': const _Scene(place: TrainPlace.training, looks: Brightness.values),
  'plan-new': const _Scene(place: TrainPlace.training, trained: false),
  'plan-mac': const _Scene(place: TrainPlace.training, size: _mac),
  'plan-largest': const _Scene(place: TrainPlace.training, scale: _largest),
  'plan-320': const _Scene(place: TrainPlace.training, size: Size(320, 568)),
  'progress': const _Scene(
    place: TrainPlace.training,
    then: _toProgress,
    looks: Brightness.values,
  ),
  'food': const _Scene(place: TrainPlace.food, looks: Brightness.values),
  'food-empty': const _Scene(
    place: TrainPlace.food,
    fed: false,
    looks: Brightness.values,
  ),
  'food-largest': const _Scene(place: TrainPlace.food, scale: _largest),
  'food-320': const _Scene(place: TrainPlace.food, size: Size(320, 568)),
  'food-320-largest': const _Scene(
    place: TrainPlace.food,
    size: Size(320, 568),
    scale: _largest,
    then: _scrollFoodDay,
  ),
  'food-trends': const _Scene(place: TrainPlace.food, then: _toFoodTrends),
  'food-1180': const _Scene(place: TrainPlace.food, size: _rail),
  'food-meals': _Scene(
    place: TrainPlace.food,
    then: _toFoodTab(FoodTab.meals),
    looks: Brightness.values,
  ),
  'food-kitchen': _Scene(
    place: TrainPlace.food,
    then: _toFoodTab(FoodTab.kitchen),
    looks: Brightness.values,
  ),
  'food-meals-320': _Scene(
    place: TrainPlace.food,
    size: const Size(320, 568),
    then: _toFoodTab(FoodTab.meals),
  ),
  // Opened on the tab: the Day tab's picker overflows at this size.
  'food-meals-320-largest': _Scene(
    place: TrainPlace.food,
    size: const Size(320, 568),
    scale: _largest,
    foodTab: FoodTab.meals,
    then: _toFoodTab(null),
  ),
  'food-meals-largest': _Scene(
    place: TrainPlace.food,
    scale: _largest,
    then: _toFoodTab(FoodTab.meals),
  ),
  'food-mac': const _Scene(place: TrainPlace.food, size: _mac),
  'today-1180': const _Scene(size: _rail, looks: Brightness.values),
  'coach': _Scene(
    place: TrainPlace.coach,
    coach: _owing(_p),
    looks: Brightness.values,
  ),
  'coach-mac': _Scene(place: TrainPlace.coach, coach: _owing(_p), size: _mac),
  'coach-large': _Scene(place: TrainPlace.coach, coach: _owing(_p), scale: 2),
};

class _FoodOn extends FoodViewNotifier {
  _FoodOn(this.on);

  final FoodTab on;

  @override
  FoodView build() => (tab: on, day: null);
}

class _Reader implements EntryReader {
  const _Reader();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

List<Override> _overrides(_Scene s) {
  final _Home? home = s.home;
  final User user = FakeUser(home?.phone ?? ownerID);
  final List<SessionLog> logs = !s.trained
      ? const <SessionLog>[]
      : s.logs ?? _earlier;
  return <Override>[
    userProvider.overrideWith((Ref ref) => Stream<User?>.value(user)),
    // Unanswered, an empty list of habits is not yet a new account, whose
    // onboarding would show instead.
    offlineProvider.overrideWithValue(
      s.habits?.isEmpty ?? false
          ? const AsyncLoading<bool>()
          : AsyncData<bool>(s.offline),
    ),
    trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
    memoryJournal(),
    sealerProvider.overrideWithValue(FakeSealer()),
    ...shellOverrides(
      place: s.place,
      habits: s.habits ?? _five,
      days: (DateTime day) => _entries(s.entries, day),
      graph: _history,
    ),
    trainingProfileProvider.overrideWithValue(
      AsyncData<TrainingProfile?>(s.trained ? s.profile ?? _p : null),
    ),
    sessionLogsProvider.overrideWithValue(AsyncData<List<SessionLog>>(logs)),
    weighInsProvider.overrideWithValue(
      AsyncData<List<LoggedWeighIn>>(<LoggedWeighIn>[
        LoggedWeighIn(
          WeighIn(at: DateTime(2026, 12, 7, 7, 40), kg: 82.4),
          id: 'w1',
          createdAt: DateTime(2026, 12, 7, 7, 40),
        ),
      ]),
    ),
    bodyHealthProvider.overrideWith((ref) async => BodyHealth.none),
    everySessionLogProvider.overrideWithValue(
      AsyncData<List<SessionLog>>(logs),
    ),
    coachStateProvider.overrideWithValue(
      AsyncData<CoachState?>(s.coach ?? _settled),
    ),
    mealsProvider.overrideWithValue(
      AsyncData<List<LoggedMeal>>(<LoggedMeal>[
        if (s.fed)
          for (final int back in const <int>[0, 1])
            ..._meals(addDays(_today, -back)),
      ]),
    ),
    coachMessagesProvider.overrideWithValue(
      AsyncData<List<StoredMessage>>(
        s.trained ? s.chat ?? _line : const <StoredMessage>[],
      ),
    ),
    coachCallProvider.overrideWithValue(
      s.coachOn
          ? (Map<String, Object?> data, Duration timeout) async => null
          : null,
    ),
    entryReaderProvider.overrideWith(
      (Ref ref, EntryMode mode) => const _Reader(),
    ),
    readinessProvider.overrideWithValue(const Readiness.unknown()),
    if (s.foodTab case final FoodTab tab)
      foodViewProvider.overrideWith(() => _FoodOn(tab)),
    mealPlansProvider.overrideWithValue(
      AsyncData<List<LoggedMealPlan>>(
        home == null ? kitchenPlans() : _homePlans(home),
      ),
    ),
    kitchenItemsProvider.overrideWithValue(
      AsyncData<List<LoggedKitchenItem>>(
        home == null ? kitchenItems() : _homeKitchen(),
      ),
    ),
    if (home != null) ...<Override>[
      householdProvider.overrideWithValue(
        AsyncData<HouseholdState>(
          home.paired ? _household : const NoHousehold(),
        ),
      ),
      householdSummariesProvider.overrideWith(
        (Ref ref) => Stream<Map<String, HouseholdSummary>>.value(
          <String, HouseholdSummary>{
            ownerID: HouseholdSummary(at: _today, name: 'Alex'),
            _sam: HouseholdSummary(at: _today, name: 'Sam'),
          },
        ),
      ),
      dependentsProvider.overrideWithValue(
        AsyncData<List<LoggedDependent>>(<LoggedDependent>[
          LoggedDependent(
            Dependent(name: 'Robin', born: DateTime(2023, 6, 2), at: _today),
            id: 'child1',
            createdAt: _today,
          ),
        ]),
      ),
    ],
    claudeAllowedProvider.overrideWithValue(s.coachOn),
    watchWorkoutsProvider.overrideWithValue(null),
    liveWorkoutProvider.overrideWithValue(null),
  ];
}

void main() {
  setUpAll(loadRenderFonts);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  // A state of the day is drawn at twice the text size and on the Mac too.
  final List<(String, _Scene)> all = <(String, _Scene)>[
    for (final MapEntry<String, _Scene>(key: name, value: scene)
        in _scenes.entries) ...<(String, _Scene)>[
      (name, scene),
      if (_states.contains(name)) ...<(String, _Scene)>[
        ('$name-large', scene.at(scale: 2, full: true)),
        ('$name-mac', scene.at(size: _mac)),
      ],
    ],
  ];
  for (final (String name, _Scene scene) in all) {
    for (final Brightness look
        in _states.contains(name) ? Brightness.values : scene.looks) {
      testWidgets('one Today, $name, ${look.name}', (
        WidgetTester tester,
      ) async {
        final Size size = scene.size;
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = size * 2;
        if (size.width < 500 && size.height > 800) {
          tester.view.padding = const FakeViewPadding(
            top: 47 * 2,
            bottom: 34 * 2,
          );
        } else if (size.height < 500) {
          tester.view.padding = const FakeViewPadding(
            left: 62 * 2,
            right: 62 * 2,
            bottom: 21 * 2,
          );
        }
        tester.platformDispatcher.platformBrightnessTestValue = look;
        tester.platformDispatcher.textScaleFactorTestValue = scene.scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final GlobalKey frame = GlobalKey();

        await withClock(Clock.fixed(_now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: _overrides(scene),
              child: RepaintBoundary(
                key: frame,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: appTheme(Brightness.light, _theme),
                  darkTheme: appTheme(Brightness.dark, _theme),
                  onGenerateRoute: generateRoute,
                  builder: (BuildContext context, Widget? child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(alwaysUse24HourFormat: true),
                    child: _skin.isEmpty ? child! : SkinHost(child: child!),
                  ),
                  home: const Homepage(),
                ),
              ),
            ),
          );
          await _settle(tester);
          if (scene.full) {
            final double more = tester
                .stateList<ScrollableState>(find.byType(Scrollable))
                .fold(
                  0,
                  (double most, ScrollableState s) =>
                      s.position.maxScrollExtent > most
                      ? s.position.maxScrollExtent
                      : most,
                );
            tester.view.physicalSize =
                Size(size.width, size.height + more + 140) * 2;
            await _settle(tester);
          }
          await scene.then?.call(tester);
        });

        await tester.runAsync(() async {
          final ui.Image image =
              await (frame.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          await File(
            '$_dir/$name${_skin.isEmpty ? '' : '-$_skin'}-${look.name}.png',
          ).writeAsBytes(png!.buffer.asUint8List());
        });
      }, skip: _dir.isEmpty || (_only.isNotEmpty && _only != name));
    }
  }
}
