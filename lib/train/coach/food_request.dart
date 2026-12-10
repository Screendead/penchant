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
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/nutrients.dart';

const int requestAlbum = 60;
const int requestMealDays = 7;
const int maxRequestMeals = 60;
const int requestFoods = 80;

/// The meals a turn shows the coach, oldest first, each with its handle: the
/// last [requestMealDays] days, the newest [maxRequestMeals]. The reply's
/// `fix_meal` names them by it, so the request and the reply must be given
/// the same list.
List<(String, LoggedMeal)> requestMeals(List<LoggedMeal> meals, DateTime now) {
  String when(LoggedMeal m) => '${dayKey(m.entry.day)} ${m.entry.time ?? '~'}';
  final List<LoggedMeal> recent =
      <LoggedMeal>[
        for (final LoggedMeal m in meals)
          if (m.editable &&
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

Map<String, Object?> _day(
  DateTime day,
  NutrientTotals t, {
  Iterable<Nutrient> keep = Nutrient.values,
}) => <String, Object?>{
  'date': dayKey(day),
  'totals': t.sum.only(keep).toJson(),
  if (keep.any((Nutrient n) => t[n] != null && t.shareOf(n) < 1))
    'known': <String, Object?>{
      for (final Nutrient n in keep)
        if (t[n] != null && t.shareOf(n) < 1) n.name: numberOut(t.shareOf(n)),
    },
};

/// The request's `food`. [meals] are the food log's documents; what an older
/// build kept in [state] counts in the totals too.
Map<String, Object?> foodRequest(
  CoachState state,
  List<LoggedMeal> meals,
  DateTime now,
) {
  final DateTime today = startOfDay(now);
  final List<LoggedMeal> all = <LoggedMeal>[
    ...meals,
    for (final MealRecord m in state.meals) m.logged,
  ];
  return <String, Object?>{
    'today': _day(today, dayTotals(all, today)),
    'days': <Object?>[
      for (int i = requestMealDays; i > 0; i--)
        if (all.any(
          (LoggedMeal m) => daysBetween(m.entry.day, addDays(today, -i)) == 0,
        ))
          _day(
            addDays(today, -i),
            dayTotals(all, addDays(today, -i)),
            keep: Nutrient.onLabel,
          ),
    ],
    'meals': <Object?>[
      for (final (String id, LoggedMeal m) in requestMeals(meals, now))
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
              },
          ],
        },
    ],
    'foods': <Object?>[
      for (final Food f in state.foods.reversed.take(requestFoods))
        <String, Object?>{
          'name': coachText(f.name, maxFoodName),
          'brand': ?coachText(f.brand, maxFoodBrand),
          'unit': f.unit.name,
          'per100': f.per100.only(Nutrient.onLabel).toJson(),
          if (f.serving case final double v) 'serving': numberOut(v),
          if (f.pack case final double v) 'pack': numberOut(v),
          'source': f.source.name,
        },
    ],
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
