// The photos, the album and the food log as a coach turn carries them
// (docs/fitness/coach-food-photos.md): part of what [coachTurnRequest]
// sends. No Firestore id is among it.

import 'dart:convert';
import 'dart:typed_data';

import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/train/coach/album.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/turn.dart' show coachText;
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/nutrients.dart';

const int requestAlbum = 60;
const int requestMealDays = 7;
const int maxRequestMeals = 60;
const int requestFoods = 80;

/// The most recently used saved foods whose batch, if any, carries what went
/// into it.
const int requestFoodsWithItems = 20;

/// The meals a turn shows the coach, oldest first, each with its handle: the
/// last [requestMealDays] days, the newest [maxRequestMeals]. The reply's
/// `fix_meal` names them by it, so the request and the reply must be given
/// the same list and the same [unshared].
List<(String, LoggedMeal)> requestMeals(
  List<LoggedMeal> meals,
  DateTime now, {
  Set<String> unshared = const <String>{},
}) {
  String when(LoggedMeal m) => '${dayKey(m.entry.day)} ${m.entry.time ?? '~'}';
  final List<LoggedMeal> recent =
      <LoggedMeal>[
        for (final LoggedMeal m in meals)
          if (m.editable &&
              !m.entry.settled &&
              !keptBack(m.entry, unshared) &&
              daysBetween(m.entry.day, startOfDay(now)) < requestMealDays)
            m,
      ]..sort((LoggedMeal a, LoggedMeal b) {
        final int by = when(a).compareTo(when(b));
        return by != 0 ? by : a.createdAt.compareTo(b.createdAt);
      });
  final int from = recent.length > maxRequestMeals
      ? recent.length - maxRequestMeals
      : 0;
  return <(String, LoggedMeal)>[
    for (final (int i, LoggedMeal m) in recent.sublist(from).indexed)
      ('e${i + 1}', m),
  ];
}

/// Whether the coach may not see [m] (docs/fitness/one-event.md, "What the
/// coach gets"): the person did not tell it, and it counts as a habit whose
/// taps they keep to themselves.
bool keptBack(MealEntry m, Set<String> unshared) =>
    m.via != null &&
    unshared.isNotEmpty &&
    m.items.any(
      (MealItem i) =>
          i.counts?.any((ItemCount c) => unshared.contains(c.habit)) ?? false,
    );

/// The new ones a turn may name, as the server allows.
const int maxNewMeals = 60;

Map<String, Object?> _day(
  DateTime day,
  NutrientTotals t, {
  Iterable<Nutrient> keep = Nutrient.values,
  bool partial = false,
}) => <String, Object?>{
  'date': dayKey(day),
  if (partial) 'partial': true,
  'totals': t.sum.only(keep).toJson(),
  if (keep.any((Nutrient n) => t[n] != null && t.shareOf(n) < 1))
    'known': <String, Object?>{
      for (final Nutrient n in keep)
        if (t[n] != null && t.shareOf(n) < 1) n.name: numberOut(t.shareOf(n)),
    },
};

/// The request's `food`. [meals] are the food log's documents; what an older
/// build kept in [state] counts in the totals too. [spoke] is when the coach
/// last did, null if it never has: what was logged since is `new`.
Map<String, Object?> foodRequest(
  CoachState state,
  List<LoggedMeal> meals,
  DateTime now, {
  DateTime? spoke,
}) {
  final DateTime today = startOfDay(now);
  final List<LoggedMeal> all = <LoggedMeal>[
    for (final LoggedMeal m in meals)
      if (!m.entry.settled && !keptBack(m.entry, state.unshared)) m,
    for (final MealRecord m in state.meals) m.logged,
  ];
  final List<LoggedMeal> kept = <LoggedMeal>[
    for (final LoggedMeal m in meals)
      if (keptBack(m.entry, state.unshared)) m,
  ];
  bool on(List<LoggedMeal> list, DateTime day) =>
      list.any((LoggedMeal m) => daysBetween(m.entry.day, day) == 0);
  final List<(String, LoggedMeal)> shown = requestMeals(
    meals,
    now,
    unshared: state.unshared,
  );
  final List<String> fresh = <String>[
    for (final (String id, LoggedMeal m) in shown)
      if (spoke == null || m.entry.at.isAfter(spoke)) id,
  ];
  return <String, Object?>{
    'today': _day(today, dayTotals(all, today), partial: on(kept, today)),
    'days': <Object?>[
      for (int i = requestMealDays; i > 0; i--)
        if (on(all, addDays(today, -i)) || on(kept, addDays(today, -i)))
          _day(
            addDays(today, -i),
            dayTotals(all, addDays(today, -i)),
            keep: Nutrient.onLabel,
            partial: on(kept, addDays(today, -i)),
          ),
    ],
    'meals': <Object?>[
      for (final (String id, LoggedMeal m) in shown)
        <String, Object?>{
          'id': id,
          'day': dayKey(m.entry.day),
          'time': ?m.entry.time,
          'text': coachText(m.entry.text, maxMealText),
          'items': <Object?>[
            for (final MealItem i in m.entry.items)
              <String, Object?>{
                'name': coachText(i.name, maxFoodName),
                'amount': numberOut(i.amount),
                'unit': i.unit.name,
                'est': i.est,
                if (i.nutrients.kcal case final double v) 'kcal': numberOut(v),
                if (i.nutrients.proteinG case final double v)
                  'proteinG': numberOut(v),
                for (final Nutrient n in const <Nutrient>[
                  Nutrient.caffeineMg,
                  Nutrient.alcoholG,
                  Nutrient.creatineG,
                ])
                  if (i.nutrients[n] case final double v when v > 0)
                    n.name: numberOut(v),
                if (m.entry.via != null) 'tap': true,
              },
          ],
        },
    ],
    'foods': <Object?>[
      for (final (int i, Food f)
          in state.foods.reversed.take(requestFoods).indexed)
        <String, Object?>{
          'name': coachText(f.name, maxFoodName),
          'brand': ?coachText(f.brand, maxFoodBrand),
          'unit': f.unit.name,
          'per100': f.per100.only(Nutrient.onLabel).toJson(),
          if (f.serving case final double v) 'serving': numberOut(v),
          if (f.pack case final double v) 'pack': numberOut(v),
          'source': f.source.name,
          if (f.batch case final FoodBatch b)
            'batch': <String, Object?>{
              if (b.madeG case final double g) 'madeG': numberOut(g),
              'servings': ?b.servings,
              // What went in, for a correction: of the batches used most
              // recently only, since every turn carries the list.
              if (i < requestFoodsWithItems)
                'items': <Object?>[
                  for (final BatchItem x in b.items)
                    <String, Object?>{
                      'name': coachText(x.name, maxFoodName),
                      'amount': numberOut(x.amount),
                      'unit': x.unit.name,
                    },
                ],
            },
        },
    ],
    if (fresh.isNotEmpty)
      'new': fresh.length <= maxNewMeals
          ? fresh
          : fresh.sublist(fresh.length - maxNewMeals),
  };
}

Map<String, Object?> _photo(AlbumPhoto p) => <String, Object?>{
  'id': p.id,
  'day': dayKey(p.at),
  'kind': ?p.kind?.name,
  'note': ?coachText(p.note, maxPhotoNote),
};

/// The request's `album`: the newest [requestAlbum], oldest first.
List<Map<String, Object?>> albumRequest(List<AlbumPhoto> album) =>
    <Map<String, Object?>>[
      for (final AlbumPhoto p
          in album.length > requestAlbum
              ? album.sublist(album.length - requestAlbum)
              : album)
        _photo(p),
    ];

/// One of the request's `photos`.
Map<String, Object?> photoRequest(AlbumPhoto p, Uint8List jpeg) =>
    <String, Object?>{..._photo(p), 'data': base64Encode(jpeg)};
