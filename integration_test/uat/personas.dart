// Synthetic personas for user-acceptance testing: each one's journal, drawn
// from a generator seeded by the persona's id, so a persona holds the same
// history (relative to the day it is seeded) every time. No real data.
//
// integration_test/uat/seed_test.dart writes a persona through the app's own
// write paths; tools/uat/prepare.sh puts it on a simulator.

import 'dart:math';

import 'package:tracker/data/category.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/habit_strength.dart';
import 'package:tracker/data/trigger_tree.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/mood/vocabulary.dart';
import 'package:tracker/mood/vocabulary_types.dart';

/// Every persona's password. A test value for the local emulator only.
const String uatPassword = 'UatPersona-2026';

String uatEmail(String id) => 'uat-$id@example.com';

/// The Settings › Preview switches a persona turns on.
enum UatPreview {
  inYourSystem,
  chapters,
  callIt,
  raceLastTime,
  whenYouEat,
  mood,
}

class UatHabit {
  const UatHabit(
    this.name,
    this.unit,
    this.category, {
    this.unitLabel,
    this.unitSingular,
    this.strength,
  });

  final String name;
  final Unit unit;
  final ViceCategory category;
  final String? unitLabel;
  final String? unitSingular;
  final HabitStrength? strength;
}

class UatEntry {
  const UatEntry(
    this.habit,
    this.at, {
    this.quantity = 1,
    this.triggers = const <String>[],
    this.note,
  });

  /// The habit's name.
  final String habit;
  final DateTime at;
  final int quantity;

  /// Trigger paths from lib/data/trigger_tree.dart.
  final List<String> triggers;
  final String? note;
}

class UatDayNote {
  const UatDayNote(this.day, this.text, [this.triggers = const <String>[]]);

  final DateTime day;
  final String text;
  final List<String> triggers;
}

class UatMood {
  const UatMood(this.at, this.words, {this.note});

  final DateTime at;

  /// Word ids from lib/mood/vocabulary.dart, each with a strength 1 to 5.
  final List<(String, int)> words;
  final String? note;
}

class UatMealItem {
  const UatMealItem(this.name, this.kcal, this.proteinG);

  final String name;
  final double kcal;
  final double proteinG;
}

class UatMeal {
  const UatMeal(this.at, this.text, this.items);

  final DateTime at;
  final String text;
  final List<UatMealItem> items;
}

class UatCheckIn {
  const UatCheckIn(this.at, this.strength);

  final DateTime at;
  final int strength;
}

class UatJournal {
  UatJournal();

  final List<UatEntry> entries = <UatEntry>[];
  final List<UatDayNote> dayNotes = <UatDayNote>[];
  final List<UatMood> moods = <UatMood>[];
  final List<UatMeal> meals = <UatMeal>[];
  final List<UatCheckIn> checkIns = <UatCheckIn>[];
}

class UatPersona {
  const UatPersona(
    this.id, {
    this.habits = const <UatHabit>[],
    this.previews = const <UatPreview>{},
    this.checkIns = false,
    this.account = true,
    this.journal,
  });

  final String id;
  final List<UatHabit> habits;
  final Set<UatPreview> previews;

  /// Random check-ins switched on, as Settings would.
  final bool checkIns;

  /// False for a persona who signs up herself during the test.
  final bool account;
  final void Function(UatGen g)? journal;

  String get email => uatEmail(id);

  UatJournal build(DateTime now) {
    final UatGen g = UatGen(id, now);
    journal?.call(g);
    g.validate(this);
    return g.out;
  }
}

UatPersona? uatPersona(String id) =>
    uatPersonas.where((UatPersona p) => p.id == id).firstOrNull;

// Habits shared between personas.
const UatHabit _coffee = UatHabit(
  'Coffee',
  Unit.drink,
  ViceCategory.caffeine,
  unitLabel: 'cups',
  unitSingular: 'cup',
  strength: HabitStrength.caffeine(caffeineMg: 95),
);
const UatHabit _wine = UatHabit(
  'Wine',
  Unit.drink,
  ViceCategory.alcohol,
  unitLabel: 'glasses',
  unitSingular: 'glass',
  strength: HabitStrength.alcohol(
    unit: StrengthUnit.ukUnit,
    servingMl: 175,
    abv: 12.5,
  ),
);
const UatHabit _beer = UatHabit(
  'Beer',
  Unit.drink,
  ViceCategory.alcohol,
  unitLabel: 'pints',
  unitSingular: 'pint',
  strength: HabitStrength.alcohol(
    unit: StrengthUnit.ukUnit,
    servingMl: 568,
    abv: 4.5,
  ),
);
const UatHabit _water = UatHabit(
  'Water',
  Unit.drink,
  ViceCategory.other,
  unitLabel: 'glasses',
  unitSingular: 'glass',
);
const UatHabit _tea = UatHabit(
  'Tea',
  Unit.drink,
  ViceCategory.caffeine,
  unitLabel: 'cups',
  unitSingular: 'cup',
);
const UatHabit _cigarettes = UatHabit(
  'Cigarettes',
  Unit.item,
  ViceCategory.nicotine,
);
const UatHabit _walks = UatHabit('Walks', Unit.minute, ViceCategory.other);

const String _stressed = 'feeling/stressed';
const String _friends = 'social/friends';
const String _meeting = 'work/meeting';
const String _workingLate = 'work/working-late';
const String _longDay = 'work/long-day';
const String _relax = 'for/relax';
const String _tired = 'body/tired';
const String _bored = 'feeling/bored';
const String _alone = 'social/alone';
const String _done = 'work/done';

final List<UatPersona> uatPersonas = <UatPersona>[
  UatPersona(
    'maya',
    habits: const <UatHabit>[_coffee, _wine, _water],
    previews: const <UatPreview>{UatPreview.inYourSystem},
    journal: (UatGen g) => g.days(60, (DateTime day, int ago) {
      g.times('Coffee', day, g.around(2.4), from: 7, to: 15);
      g.times('Water', day, g.around(4), from: 8, to: 21);
      final bool weekend = day.weekday >= DateTime.friday;
      g.times('Wine', day, g.around(weekend ? 2.2 : 0.6), from: 18, to: 23);
    }),
  ),
  UatPersona(
    'tom',
    habits: const <UatHabit>[
      _cigarettes,
      _beer,
      UatHabit('Nicotine gum', Unit.item, ViceCategory.nicotine),
    ],
    journal: (UatGen g) => g.days(30, (DateTime day, int ago) {
      // From about 14 a day a month ago to about 5 now; the gum rises.
      final double progress = 1 - ago / 30;
      g.times(
        'Cigarettes',
        day,
        g.around(14 - 9 * progress),
        from: 7,
        to: 23,
        triggers: () => g.maybe(0.25, <String>[_stressed, _bored, _tired]),
      );
      g.times('Nicotine gum', day, g.around(1 + 5 * progress), from: 8, to: 22);
      final bool weekend = day.weekday >= DateTime.friday;
      g.times(
        'Beer',
        day,
        g.around(weekend ? 3 : 0.5),
        from: 18,
        to: 23,
        triggers: () => g.maybe(0.5, <String>[_friends, _done]),
      );
    }),
  ),
  UatPersona(
    'priya',
    habits: const <UatHabit>[
      _coffee,
      _tea,
      _wine,
      _beer,
      UatHabit('Gym', Unit.time, ViceCategory.other),
      UatHabit('Run', Unit.minute, ViceCategory.other),
      UatHabit('Takeaway', Unit.item, ViceCategory.food),
      UatHabit('Social media', Unit.minute, ViceCategory.other),
    ],
    previews: const <UatPreview>{UatPreview.chapters},
    journal: (UatGen g) => g.days(400, (DateTime day, int ago) {
      // About 150 days ago she cut her drinking by about two thirds.
      final bool before = ago > 150;
      final bool weekend = day.weekday >= DateTime.friday;
      g.times('Coffee', day, g.around(2), from: 7, to: 14);
      g.times('Tea', day, g.around(1.2), from: 10, to: 20);
      g.times(
        'Wine',
        day,
        g.around(before ? (weekend ? 2.5 : 1.2) : (weekend ? 1 : 0.2)),
        from: 18,
        to: 23,
        triggers: () => g.maybe(0.3, <String>[_relax, _friends, _stressed]),
      );
      g.times(
        'Beer',
        day,
        g.around(before ? (weekend ? 1.5 : 0.3) : (weekend ? 0.5 : 0)),
        from: 18,
        to: 23,
        triggers: () => g.maybe(0.4, <String>[_friends]),
      );
      if (g.chance(before ? 0.25 : 0.45)) g.once('Gym', day, 7, 19);
      if (g.chance(before ? 0.15 : 0.3)) {
        g.once('Run', day, 6, 19, quantity: 20 + g.n(40));
      }
      if (g.chance(before ? 0.25 : 0.12)) g.once('Takeaway', day, 18, 21);
      g.times(
        'Social media',
        day,
        g.around(3),
        from: 8,
        to: 23,
        quantity: () => 5 + g.n(40),
      );
      if (ago == 150) {
        g.note(day, 'Decided to cut back properly. Dry weekdays from now.', [
          _tired,
        ]);
      } else if (g.chance(0.06)) {
        g.note(
          day,
          g.pick(<String>[
            'Big week at work, slept badly.',
            'Lovely dinner with friends.',
            'Felt great after the run.',
            'Quiet day at home.',
            'Long day, too much screen time.',
          ]),
        );
      }
    }),
  ),
  UatPersona(
    'gareth',
    habits: const <UatHabit>[
      UatHabit(
        'Whisky',
        Unit.drink,
        ViceCategory.alcohol,
        unitLabel: 'drams',
        unitSingular: 'dram',
        strength: HabitStrength.alcohol(
          unit: StrengthUnit.ukUnit,
          servingMl: 35,
          abv: 40,
        ),
      ),
      _walks,
    ],
    journal: (UatGen g) => g.days(200, (DateTime day, int ago) {
      if (g.chance(0.2)) {
        g.times('Whisky', day, 1 + g.n(2), from: 20, to: 23);
      }
      if (g.chance(0.25)) {
        g.once('Walks', day, 9, 17, quantity: 20 + g.n(60));
      }
    }),
  ),
  UatPersona(
    'sam',
    habits: const <UatHabit>[_coffee, _wine],
    journal: (UatGen g) => g.days(180, (DateTime day, int ago) {
      final bool workday = day.weekday <= DateTime.friday;
      final bool stressful = workday && g.chance(0.35);
      final bool lateMeetings = workday && g.chance(0.2);
      final bool friends = !workday && g.chance(0.5);
      g.times('Coffee', day, g.around(stressful ? 4 : 2), from: 7, to: 16);
      if (stressful || lateMeetings) {
        // The pattern: wine late in the evening after a hard day.
        g.times(
          'Wine',
          day,
          g.around(2.5),
          from: 21,
          to: 24,
          triggers: () => <String>[
            if (stressful) _stressed,
            if (lateMeetings) _meeting,
            if (lateMeetings) _workingLate,
          ],
        );
      } else if (friends) {
        g.times(
          'Wine',
          day,
          g.around(2),
          from: 19,
          to: 23,
          triggers: () => <String>[_friends],
        );
      } else if (g.chance(0.2)) {
        g.times('Wine', day, 1, from: 19, to: 21);
      }
      if (g.chance(0.18)) {
        g.note(
          day,
          stressful
              ? g.pick(<String>[
                  'Deadline day. Needed a drink after.',
                  'Back-to-back calls until 8.',
                  'Manager moved the release again.',
                ])
              : lateMeetings
              ? 'Late call with the US team.'
              : friends
              ? 'Dinner with friends.'
              : 'Easy day.',
          <String>[if (stressful) _stressed, if (friends) _friends],
        );
      }
    }),
  ),
  UatPersona(
    'lena',
    habits: const <UatHabit>[
      _coffee,
      _wine,
      _cigarettes,
      UatHabit('Chocolate', Unit.item, ViceCategory.food),
    ],
    previews: const <UatPreview>{UatPreview.callIt},
    journal: (UatGen g) => g.days(120, (DateTime day, int ago) {
      final bool weekend = day.weekday >= DateTime.friday;
      g.times('Coffee', day, g.around(2.5), from: 7, to: 15);
      g.times('Wine', day, g.around(weekend ? 2 : 0.5), from: 18, to: 23);
      g.times('Cigarettes', day, g.around(weekend ? 5 : 2), from: 9, to: 23);
      g.times('Chocolate', day, g.around(0.8), from: 13, to: 22);
    }),
  ),
  UatPersona(
    'dan',
    habits: const <UatHabit>[_beer],
    journal: (UatGen g) => g.days(45, (DateTime day, int ago) {
      final bool weekend = day.weekday >= DateTime.friday;
      g.times('Beer', day, g.around(weekend ? 3 : 0.7), from: 18, to: 23);
    }),
  ),
  UatPersona(
    'alex',
    habits: const <UatHabit>[_coffee, _beer],
    previews: const <UatPreview>{UatPreview.raceLastTime},
    journal: (UatGen g) => g.days(45, (DateTime day, int ago) {
      final bool weekend = day.weekday >= DateTime.friday;
      g.times('Coffee', day, g.around(2), from: 7, to: 14);
      g.times('Beer', day, g.around(weekend ? 2.5 : 0.4), from: 18, to: 23);
    }),
  ),
  UatPersona(
    'jo',
    habits: const <UatHabit>[_coffee, _wine, _tea],
    previews: const <UatPreview>{UatPreview.whenYouEat},
    journal: (UatGen g) => g.days(42, (DateTime day, int ago) {
      g.times('Coffee', day, g.around(2), from: 7, to: 13);
      g.times('Tea', day, g.around(1.5), from: 10, to: 20);
      g.times('Wine', day, g.around(0.7), from: 18, to: 22);
      // Regular meals.
      g.meal(day, 7.5, 0.4, _breakfasts);
      g.meal(day, 12.75, 0.5, _lunches);
      g.meal(day, 19, 0.5, _dinners);
    }),
  ),
  UatPersona(
    'kemi',
    habits: const <UatHabit>[_coffee, _beer],
    previews: const <UatPreview>{UatPreview.whenYouEat},
    journal: (UatGen g) => g.days(42, (DateTime day, int ago) {
      final bool weekend = day.weekday >= DateTime.saturday;
      g.times('Coffee', day, g.around(3), from: weekend ? 10 : 8, to: 17);
      g.times('Beer', day, g.around(weekend ? 2 : 0.3), from: 19, to: 24);
      // Irregular, and later at weekends.
      final double shift = weekend ? 2.5 : 0;
      if (g.chance(0.6)) g.meal(day, 8.5 + shift, 1.5, _breakfasts);
      g.meal(day, 13 + shift, 1.5, _lunches);
      g.meal(day, 20 + shift * 0.6, 1.5, _dinners);
      if (g.chance(0.35)) g.meal(day, 16 + shift, 2, _snacks);
    }),
  ),
  UatPersona(
    'ellie',
    habits: const <UatHabit>[_coffee, _wine, _water],
    previews: const <UatPreview>{UatPreview.mood},
    checkIns: true,
    journal: (UatGen g) => g.days(30, (DateTime day, int ago) {
      g.times('Coffee', day, g.around(2), from: 7, to: 15);
      g.times('Water', day, g.around(4), from: 8, to: 21);
      final bool weekend = day.weekday >= DateTime.friday;
      final int wine = g.times(
        'Wine',
        day,
        g.around(weekend ? 2 : 0.4),
        from: 18,
        to: 23,
      );
      if (ago < 21) {
        g.moods(day, low: wine >= 3, perDay: 1 + g.n(2));
      }
      if (ago < 14 && g.chance(0.5)) g.checkIn(day, g.n(6));
    }),
  ),
  UatPersona(
    'marcus',
    habits: const <UatHabit>[_wine, _beer],
    previews: const <UatPreview>{UatPreview.mood},
    journal: (UatGen g) => g.days(60, (DateTime day, int ago) {
      final bool weekend = day.weekday >= DateTime.friday;
      final bool heavy = g.chance(weekend ? 0.6 : 0.2);
      final int drinks =
          g.times('Wine', day, g.around(heavy ? 3 : 0.5), from: 18, to: 23) +
          g.times('Beer', day, g.around(heavy ? 2 : 0.3), from: 17, to: 23);
      // The day after a heavy night reads lower too.
      if (ago < 21) g.moods(day, low: drinks >= 4, perDay: 1 + g.n(2));
    }),
  ),
  const UatPersona('nadia', account: false),
  UatPersona(
    'chris',
    habits: const <UatHabit>[
      _coffee,
      _beer,
      _wine,
      UatHabit('Vape', Unit.puff, ViceCategory.nicotine),
      _walks,
    ],
    journal: (UatGen g) => g.days(300, (DateTime day, int ago) {
      final bool weekend = day.weekday >= DateTime.friday;
      g.times('Coffee', day, g.around(2.2), from: 7, to: 15);
      g.times('Beer', day, g.around(weekend ? 2 : 0.3), from: 18, to: 23);
      g.times('Wine', day, g.around(weekend ? 1 : 0.3), from: 18, to: 23);
      g.times(
        'Vape',
        day,
        g.around(4),
        from: 9,
        to: 23,
        quantity: () => 3 + g.n(10),
      );
      if (g.chance(0.4)) g.once('Walks', day, 8, 19, quantity: 15 + g.n(45));
      if (g.chance(0.1)) {
        g.note(
          day,
          g.pick(<String>[
            'Pub quiz.',
            'Worked from home, walked at lunch.',
            'Bad night, tired all day.',
            'Long run of meetings.',
            'Football on, a few pints.',
          ]),
          g.maybe(0.5, <String>[_tired, _friends, _longDay, _alone]),
        );
      }
    }),
  ),
];

const List<List<UatMealItem>> _breakfasts = <List<UatMealItem>>[
  <UatMealItem>[UatMealItem('Porridge', 300, 10)],
  <UatMealItem>[UatMealItem('Toast and jam', 280, 7)],
  <UatMealItem>[UatMealItem('Yoghurt and granola', 350, 15)],
];
const List<List<UatMealItem>> _lunches = <List<UatMealItem>>[
  <UatMealItem>[UatMealItem('Chicken sandwich', 450, 28)],
  <UatMealItem>[UatMealItem('Soup', 250, 9), UatMealItem('Bread roll', 150, 5)],
  <UatMealItem>[UatMealItem('Salad bowl', 420, 18)],
];
const List<List<UatMealItem>> _dinners = <List<UatMealItem>>[
  <UatMealItem>[UatMealItem('Pasta bolognese', 650, 30)],
  <UatMealItem>[UatMealItem('Stir fry', 550, 25)],
  <UatMealItem>[UatMealItem('Fish and chips', 850, 32)],
  <UatMealItem>[UatMealItem('Curry and rice', 700, 26)],
];
const List<List<UatMealItem>> _snacks = <List<UatMealItem>>[
  <UatMealItem>[UatMealItem('Crisps', 180, 2)],
  <UatMealItem>[UatMealItem('Banana', 100, 1)],
];

// Low and high moods, by vocabulary word id.
const List<String> _lowWords = <String>[
  'tired',
  'stressed',
  'lonely',
  'anxious',
];
const List<String> _highWords = <String>['content', 'calm', 'proud', 'excited'];

class UatGen {
  UatGen(String id, this.now)
    : _rng = Random(id.codeUnits.fold<int>(17, (int h, int c) => h * 31 + c));

  final Random _rng;
  final DateTime now;
  final UatJournal out = UatJournal();

  bool chance(double p) => _rng.nextDouble() < p;
  int n(int below) => _rng.nextInt(below);
  T pick<T>(List<T> from) => from[_rng.nextInt(from.length)];

  // A whole count with [mean] on average.
  int around(double mean) {
    if (mean <= 0) return 0;
    final double x = mean + (_rng.nextDouble() - 0.5) * mean;
    final int whole = x.floor();
    return whole + (chance(x - whole) ? 1 : 0);
  }

  List<String> maybe(double p, List<String> from) =>
      chance(p) ? <String>[pick(from)] : const <String>[];

  /// [each] for every day from [count] - 1 days ago to today.
  void days(int count, void Function(DateTime day, int ago) each) {
    final DateTime today = startOfDay(now);
    for (int ago = count - 1; ago >= 0; ago--) {
      each(addDays(today, -ago), ago);
    }
  }

  // Today's day runs only to now, so its hours are squeezed into it: Today
  // shows the day's entries whatever time the persona is seeded.
  DateTime _at(DateTime day, double hour) {
    final double clamped = hour.clamp(0, 23.99);
    final Duration offset = Duration(minutes: (clamped * 60).round());
    if (day != startOfDay(now)) return day.add(offset);
    final Duration sofar = now.difference(day);
    return day.add(sofar * (clamped / 24) - const Duration(minutes: 1));
  }

  double _hour(double from, double to) =>
      from + _rng.nextDouble() * (to - from);

  /// [count] entries of [habit] between the hours [from] and [to]; returns
  /// the total quantity.
  int times(
    String habit,
    DateTime day,
    int count, {
    required double from,
    required double to,
    int Function()? quantity,
    List<String> Function()? triggers,
  }) {
    final List<double> hours = <double>[
      for (int i = 0; i < count; i++) _hour(from, to),
    ]..sort();
    int total = 0;
    for (final double h in hours) {
      final int q = quantity?.call() ?? 1;
      total += q;
      out.entries.add(
        UatEntry(
          habit,
          _at(day, h),
          quantity: q,
          triggers: triggers?.call() ?? const <String>[],
        ),
      );
    }
    return total;
  }

  void once(
    String habit,
    DateTime day,
    double from,
    double to, {
    int? quantity,
  }) => times(habit, day, 1, from: from, to: to, quantity: () => quantity ?? 1);

  void note(DateTime day, String text, [List<String> triggers = const []]) =>
      out.dayNotes.add(UatDayNote(day, text, triggers));

  void meal(
    DateTime day,
    double hour,
    double spread,
    List<List<UatMealItem>> from,
  ) {
    final List<UatMealItem> items = pick(from);
    out.meals.add(
      UatMeal(
        _at(day, hour + (_rng.nextDouble() - 0.5) * 2 * spread),
        items.map((UatMealItem i) => i.name).join(', '),
        items,
      ),
    );
  }

  void moods(DateTime day, {required bool low, required int perDay}) {
    for (int i = 0; i < perDay; i++) {
      final List<String> words = low ^ chance(0.15) ? _lowWords : _highWords;
      out.moods.add(
        UatMood(
          _at(day, _hour(9, 22)),
          <(String, int)>[(pick(words), 2 + n(4))],
          note: chance(0.2)
              ? pick(<String>[
                  'Slept badly.',
                  'Good chat with a friend.',
                  'Busy afternoon.',
                  'Nice walk at lunch.',
                ])
              : null,
        ),
      );
    }
  }

  void checkIn(DateTime day, int strength) =>
      out.checkIns.add(UatCheckIn(_at(day, _hour(10, 21)), strength));

  // An unknown trigger path or mood word reads as absent without an error,
  // so a typo here would silently thin the persona.
  void validate(UatPersona p) {
    final Set<String> habits = p.habits.map((UatHabit h) => h.name).toSet();
    final Set<String> paths = triggerPaths().toSet();
    final Set<String> words = moodWords.map((MoodWordDef w) => w.id).toSet();
    for (final UatEntry e in out.entries) {
      if (!habits.contains(e.habit)) throw StateError('no habit ${e.habit}');
      if (e.at.isAfter(now)) throw StateError('${e.habit} after now');
    }
    for (final String t in <String>[
      for (final UatEntry e in out.entries) ...e.triggers,
      for (final UatDayNote n in out.dayNotes) ...n.triggers,
    ]) {
      if (!paths.contains(t)) throw StateError('no trigger $t');
    }
    for (final UatMood m in out.moods) {
      for (final (String w, _) in m.words) {
        if (!words.contains(w)) throw StateError('no mood word $w');
      }
    }
  }
}

/// The family a mood word belongs to.
String uatMoodFamily(String word) =>
    moodWords.firstWhere((MoodWordDef w) => w.id == word).family;
