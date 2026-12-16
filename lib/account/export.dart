import 'dart:convert';
import 'dart:ui';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';
import 'package:tracker/data/habit_strength.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/account/account.dart';
import 'package:tracker/account/account_copy.dart';
import 'package:tracker/data/activity_content.dart';
import 'package:tracker/data/activity_triggers.dart';
import 'package:tracker/data/check_in.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/mood.dart';
import 'package:tracker/mood/mood_display.dart' show describeMoodLog;
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/training.dart';
import 'package:tracker/data/urge.dart';
import 'package:tracker/household/household_lifecycle.dart';
import 'package:tracker/notes/follow_up.dart';
import 'package:tracker/one_event/event_book.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/food/spend/food_spend.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/model.dart';

@immutable
class ExportFile {
  const ExportFile({
    required this.name,
    required this.mimeType,
    this.contents = '',
    this.bytes,
    this.path,
  });

  final String name;
  final String mimeType;
  final String contents;

  /// A photo's, in place of [contents].
  final Uint8List? bytes;

  /// A file already written, shared from where it is rather than copied to a
  /// folder the share sheet never empties.
  final String? path;
}

List<ExportFile> exportFiles(AccountData data, DateTime exportedAt) {
  final String stamp = exportedAt.toUtc().toIso8601String().substring(0, 10);
  return <ExportFile>[
    ExportFile(
      name: 'penchant-entries-$stamp.csv',
      mimeType: 'text/csv',
      contents: exportCsv(data),
    ),
    ExportFile(
      name: 'penchant-export-$stamp.json',
      mimeType: 'application/json',
      contents: exportJson(data, exportedAt),
    ),
    // Only for someone who has written one, so nobody else gets an empty file.
    if (data.dayNotes.isNotEmpty)
      ExportFile(
        name: 'penchant-day-notes-$stamp.csv',
        mimeType: 'text/csv',
        contents: exportDayNotesCsv(data),
      ),
    if (data.urges.isNotEmpty)
      ExportFile(
        name: 'penchant-urges-$stamp.csv',
        mimeType: 'text/csv',
        contents: exportUrgesCsv(data),
      ),
    if (data.checkIns.isNotEmpty)
      ExportFile(
        name: 'penchant-check-ins-$stamp.csv',
        mimeType: 'text/csv',
        contents: exportCheckInsCsv(data),
      ),
    if (data.moods.isNotEmpty)
      ExportFile(
        name: 'penchant-moods-$stamp.csv',
        mimeType: 'text/csv',
        contents: exportMoodsCsv(data),
      ),
    if (data.trainingSessions.isNotEmpty)
      ExportFile(
        name: 'penchant-training-$stamp.csv',
        mimeType: 'text/csv',
        contents: exportTrainingSessionsCsv(data),
      ),
    if (data.meals.isNotEmpty)
      ExportFile(
        name: 'penchant-food-$stamp.csv',
        mimeType: 'text/csv',
        contents: exportFoodCsv(data),
      ),
    if (data.weighIns.isNotEmpty)
      ExportFile(
        name: 'penchant-weigh-ins-$stamp.csv',
        mimeType: 'text/csv',
        contents: exportWeighInsCsv(data),
      ),
    if (data.kitchenItems.isNotEmpty)
      ExportFile(
        name: 'penchant-kitchen-$stamp.csv',
        mimeType: 'text/csv',
        contents: exportKitchenCsv(data),
      ),
    if (data.foodSpend.isNotEmpty)
      ExportFile(
        name: 'penchant-food-spend-$stamp.csv',
        mimeType: 'text/csv',
        contents: exportFoodSpendCsv(data),
      ),
    ...householdExportFiles(data.household, stamp),
    for (final StoredDocument photo in data.coachPhotos)
      if (photo.data[openedPhotoField] case final Blob jpeg)
        ExportFile(
          name: 'penchant-photo-${_photoDay(photo)}-${photo.id}.jpg',
          mimeType: 'image/jpeg',
          bytes: jpeg.bytes,
        ),
  ];
}

String _photoDay(StoredDocument photo) => switch (photo.data['createdAt']) {
  final Timestamp t => dayKey(t.toDate()),
  _ => 'undated',
};

const List<String> csvHeader = <String>[
  'time',
  'vice',
  'quantity',
  'amount',
  'unit',
  'vice_id',
  'entry_id',
  'triggers',
  // Added later, so they come last and older columns keep their places.
  'urge',
  'note',
  'time_zone',
  'written_at',
  'logged_via',
  'follow_up_question',
  'follow_up_quote',
  'follow_up_answer',
  'own_abv',
  'own_caffeine_mg',
  'strength_total',
  'strength_unit',
  'food',
  'food_amount',
  'food_unit',
  'food_kcal',
  'food_is_usual',
  'meal_id',
];

// One row per activity, oldest first. An activity whose vice is gone keeps
// its vice id and leaves the name and unit blank. Triggers are joined with
// "; ", as stored: tree paths or free text.
String exportCsv(AccountData data) {
  final Map<String, Map<String, dynamic>> vices =
      <String, Map<String, dynamic>>{
        for (final StoredDocument vice in data.vices) vice.id: vice.data,
      };
  final List<StoredDocument> activities = List<StoredDocument>.of(
    data.activities,
  )..sort((a, b) => _sortKey(a).compareTo(_sortKey(b)));

  final EventBook foods = _foods(data);
  final StringBuffer csv = StringBuffer()..write(_csvRow(csvHeader));
  for (final StoredDocument activity in activities) {
    final Object? viceID = activity.data['viceID'];
    final Map<String, dynamic>? vice = vices[viceID];
    final ActivityContent content = ActivityContent.read(activity.data);
    final HabitStrength? strength = vice == null
        ? null
        : HabitStrength.read(vice);
    final EntryFood? food = foods[activity.id];
    // What the entry comes to in its habit's chosen unit, as Trends counts it.
    final double? total = strength?.of(
      ViceActivity.fromJson(
        id: activity.id,
        json: activity.data,
        opened: activity.data,
      ),
    );
    csv.write(
      _csvRow(<Object?>[
        _plain(activity.data['createdAt']),
        vice?['name'],
        activity.data['quantity'],
        activity.data['amount'],
        vice?['unit'],
        viceID,
        activity.id,
        content.triggers.join('; '),
        content.urge,
        content.note,
        content.zone,
        _plain(content.writtenAt),
        content.loggedVia?.name,
        content.followUp?.question,
        content.followUp?.quote,
        content.followUp?.answer,
        content.abv,
        content.caffeineMg,
        total,
        total == null ? null : strength?.unit.name,
        food?.item.name,
        _number(food?.item.amount),
        food?.item.unit.name,
        _number(food?.item.nutrients.kcal),
        if (food == null) null else food.item.guess,
        food?.meal.id,
      ]),
    );
  }
  return csv.toString();
}

num? _number(double? v) => v == null ? null : numberOut(v);

// The food log read as the app reads it; one that will not open is left out.
List<LoggedMeal> _meals(AccountData data) => <LoggedMeal>[
  for (final StoredDocument m in data.meals)
    if (MealEntry.fromJson(m.data) case final MealEntry e)
      LoggedMeal(
        e,
        id: m.id,
        createdAt: switch (m.data['createdAt']) {
          final Timestamp t => t.toDate(),
          _ => e.at,
        },
      ),
];

EventBook _foods(AccountData data) => EventBook(_meals(data));

const List<String> foodCsvHeader = <String>[
  'day',
  'time',
  'meal',
  'food',
  'amount',
  'unit',
  'estimate',
  'is_usual',
  'counts_as',
  'entry_ids',
  'logged_via',
  'logged_at',
  'meal_id',
];

// One row per thing eaten, by day, with what it counted as ("1 Energy drinks;
// 1 Junk food") and every nutrient known of it.
String exportFoodCsv(AccountData data) {
  final Map<String, Object?> names = <String, Object?>{
    for (final StoredDocument vice in data.vices) vice.id: vice.data['name'],
  };
  final List<LoggedMeal> meals = _meals(data)
    ..sort(
      (LoggedMeal a, LoggedMeal b) =>
          '${dayKey(a.entry.day)} ${a.entry.time ?? '~'}'.compareTo(
            '${dayKey(b.entry.day)} ${b.entry.time ?? '~'}',
          ),
    );
  final StringBuffer csv = StringBuffer()
    ..write(
      _csvRow(<Object?>[
        ...foodCsvHeader,
        for (final Nutrient n in Nutrient.values) n.name,
      ]),
    );
  for (final LoggedMeal m in meals) {
    for (final MealItem i in m.entry.items) {
      final List<ItemCount> counts = i.counts ?? const <ItemCount>[];
      csv.write(
        _csvRow(<Object?>[
          dayKey(m.entry.day),
          m.entry.time,
          m.entry.text,
          i.name,
          numberOut(i.amount),
          i.unit.name,
          i.est,
          i.guess,
          <String>[
            for (final ItemCount c in counts)
              '${numberOut(c.amount)} ${names[c.habit] ?? c.habit}',
          ].join('; '),
          <String>[for (final ItemCount c in counts) c.entry].join('; '),
          m.entry.via?.name ?? 'coach',
          _plain(m.entry.at),
          m.id,
          for (final Nutrient n in Nutrient.values) _number(i.nutrients[n]),
        ]),
      );
    }
  }
  return csv.toString();
}

const List<String> weighInsCsvHeader = <String>[
  'weighed_at',
  'kg',
  'waist_cm',
  'neck_cm',
  'hips_cm',
  'logged_via',
  'weigh_in_id',
];

// One row per weigh-in, oldest first; one that will not open is left out.
String exportWeighInsCsv(AccountData data) {
  final List<(String, WeighIn)> rows =
      <(String, WeighIn)>[
        for (final StoredDocument w in data.weighIns)
          if (WeighIn.fromJson(w.data) case final WeighIn e) (w.id, e),
      ]..sort(
        ((String, WeighIn) a, (String, WeighIn) b) =>
            a.$2.at.compareTo(b.$2.at),
      );
  final StringBuffer csv = StringBuffer()..write(_csvRow(weighInsCsvHeader));
  for (final (String id, WeighIn e) in rows) {
    csv.write(
      _csvRow(<Object?>[
        e.at.toIso8601String().substring(0, 16),
        numberOut(e.kg),
        _number(e.waistCm),
        _number(e.neckCm),
        _number(e.hipsCm),
        e.via.name,
        id,
      ]),
    );
  }
  return csv.toString();
}

const List<String> kitchenCsvHeader = <String>[
  'place',
  'name',
  'amount',
  'unit',
  'opened',
  'use_by',
  'set_at',
  'set_by',
  'item_id',
];

// One row per kitchen item, by place then name; one that will not open is
// left out. The person's own meal plans are in the JSON alone.
String exportKitchenCsv(AccountData data) => kitchenCsv(
  byPlace(<LoggedKitchenItem>[
    for (final StoredDocument k in data.kitchenItems)
      if (KitchenItem.fromJson(k.data) case final KitchenItem e)
        LoggedKitchenItem(e, id: k.id, createdAt: e.at),
  ]),
);

String kitchenCsv(List<LoggedKitchenItem> rows) {
  final StringBuffer csv = StringBuffer()..write(_csvRow(kitchenCsvHeader));
  for (final LoggedKitchenItem k in rows) {
    final KitchenItem e = k.entry;
    csv.write(
      _csvRow(<Object?>[
        e.place.name,
        e.name,
        _number(e.amount),
        e.unit?.name ?? '',
        e.opened ? 'yes' : '',
        e.useBy == null ? '' : dayKey(e.useBy!),
        e.at.toIso8601String().substring(0, 16),
        e.via.name,
        k.id,
      ]),
    );
  }
  return csv.toString();
}

const List<String> foodSpendCsvHeader = <String>[
  'shopped_at',
  'total',
  'currency',
  'shop',
  'note',
  'entered_by',
  'shop_id',
];

// One row per food shop, oldest first; one that will not open is left out.
String exportFoodSpendCsv(AccountData data) {
  final List<(String, FoodSpend)> rows =
      <(String, FoodSpend)>[
        for (final StoredDocument d in data.foodSpend)
          if (FoodSpend.fromJson(d.data) case final FoodSpend e) (d.id, e),
      ]..sort(
        ((String, FoodSpend) a, (String, FoodSpend) b) =>
            a.$2.at.compareTo(b.$2.at),
      );
  final StringBuffer csv = StringBuffer()..write(_csvRow(foodSpendCsvHeader));
  for (final (String id, FoodSpend e) in rows) {
    csv.write(
      _csvRow(<Object?>[
        e.at.toIso8601String().substring(0, 16),
        e.total.toStringAsFixed(2),
        e.currency,
        e.shop ?? '',
        e.note ?? '',
        e.via.name,
        id,
      ]),
    );
  }
  return csv.toString();
}

/// The household's files, beside the journal's: its kitchen, its plans and
/// this member's own summary. The other member's summary is never read.
List<ExportFile> householdExportFiles(HouseholdExport? h, String stamp) =>
    <ExportFile>[
      if (h != null && h.kitchen.isNotEmpty)
        ExportFile(
          name: 'penchant-household-kitchen-$stamp.csv',
          mimeType: 'text/csv',
          contents: kitchenCsv(h.kitchen),
        ),
      if (h != null && h.plans.isNotEmpty)
        ExportFile(
          name: 'penchant-household-meal-plans-$stamp.csv',
          mimeType: 'text/csv',
          contents: mealPlansCsv(h.plans),
        ),
      if (h != null && h.children.isNotEmpty)
        ExportFile(
          name: 'penchant-household-children-$stamp.json',
          mimeType: 'application/json',
          contents: const JsonEncoder.withIndent('  ').convert(h.children),
        ),
      if (h != null && h.batches.isNotEmpty)
        ExportFile(
          name: 'penchant-household-batches-$stamp.json',
          mimeType: 'application/json',
          contents: const JsonEncoder.withIndent('  ').convert(h.batches),
        ),
      if (h?.summary case final Map<String, Object?> summary)
        ExportFile(
          name: 'penchant-household-summary-$stamp.json',
          mimeType: 'application/json',
          contents: const JsonEncoder.withIndent('  ').convert(summary),
        ),
    ];

const List<String> mealPlansCsvHeader = <String>[
  'week_start',
  'day',
  'slot',
  'time',
  'name',
  'servings',
  'kcal',
  'protein_g',
  'carbs_g',
  'fat_g',
  'fibre_g',
  'minutes',
  'leftover_of',
  'ingredients',
  'day_kcal_target',
];

// One row per planned meal, by week, day and the plan's order. A leftover's
// figures are its source's, as the plan shows them.
String mealPlansCsv(List<LoggedMealPlan> plans) {
  final StringBuffer csv = StringBuffer()..write(_csvRow(mealPlansCsvHeader));
  for (final LoggedMealPlan p in plans) {
    for (final PlanDay d in p.plan.days) {
      for (final PlannedMeal m in d.meals) {
        final MealFigures? per = p.plan.figuresOf(m);
        csv.write(
          _csvRow(<Object?>[
            dayKey(p.weekStart),
            dayKey(d.day),
            m.slot.name,
            m.time ?? '',
            m.name,
            m.servings,
            _number(per?.kcal),
            _number(per?.proteinG),
            _number(per?.carbG),
            _number(per?.fatG),
            _number(per?.fibreG),
            m.minutes,
            m.leftover == null ? '' : dayKey(m.leftover!),
            <String>[
              for (final Ingredient i in m.ingredients)
                '${i.name} ${numberOut(i.amount)} ${i.unit.name}',
            ].join('; '),
            p.plan.targetOf(d),
          ]),
        );
      }
    }
  }
  return csv.toString();
}

const List<String> dayNotesCsvHeader = <String>[
  'day',
  'text',
  'triggers',
  // Added later, so they come last and older columns keep their places.
  'follow_up_question',
  'follow_up_quote',
  'follow_up_answer',
];

// One row per day note, by day. A note that would not open keeps its day and
// leaves the rest blank; the JSON keeps its envelope.
String exportDayNotesCsv(AccountData data) {
  final List<StoredDocument> notes = List<StoredDocument>.of(data.dayNotes)
    ..sort((a, b) => '${a.data['day']}'.compareTo('${b.data['day']}'));
  final StringBuffer csv = StringBuffer()..write(_csvRow(dayNotesCsvHeader));
  for (final StoredDocument note in notes) {
    final Object? text = note.data['text'];
    final FollowUp? followUp = FollowUp.read(note.data);
    csv.write(
      _csvRow(<Object?>[
        note.data['day'],
        text is String ? text : null,
        readTriggers(note.data[triggersField]).join('; '),
        followUp?.question,
        followUp?.quote,
        followUp?.answer,
      ]),
    );
  }
  return csv.toString();
}

const List<String> urgesCsvHeader = <String>[
  'time',
  'vice',
  'vice_id',
  'urge_id',
  'strength',
  'outcome',
  'outcome_at',
  'time_zone',
];

// One row per urge, oldest first. An urge that would not open keeps its time
// and habit and leaves the rest blank; the JSON keeps its envelope.
String exportUrgesCsv(AccountData data) {
  final Map<String, Map<String, dynamic>> vices =
      <String, Map<String, dynamic>>{
        for (final StoredDocument vice in data.vices) vice.id: vice.data,
      };
  final List<StoredDocument> urges = List<StoredDocument>.of(data.urges)
    ..sort((a, b) => _sortKey(a).compareTo(_sortKey(b)));
  final StringBuffer csv = StringBuffer()..write(_csvRow(urgesCsvHeader));
  for (final StoredDocument urge in urges) {
    final Object? viceID = urge.data['viceID'];
    final UrgeContent content = UrgeContent.read(urge.data);
    csv.write(
      _csvRow(<Object?>[
        _plain(urge.data['createdAt']),
        vices[viceID]?['name'],
        viceID,
        urge.id,
        content.strength,
        content.outcome?.name,
        _plain(content.outcomeAt),
        content.zone,
      ]),
    );
  }
  return csv.toString();
}

const List<String> checkInsCsvHeader = <String>[
  'time',
  'check_in_id',
  'strength',
  'prompted_at',
  'answered_via',
  'time_zone',
];

// One row per answered check-in, oldest first. One that would not open keeps
// its time and leaves the rest blank; the JSON keeps its envelope.
String exportCheckInsCsv(AccountData data) {
  final List<StoredDocument> checkIns = List<StoredDocument>.of(data.checkIns)
    ..sort((a, b) => _sortKey(a).compareTo(_sortKey(b)));
  final StringBuffer csv = StringBuffer()..write(_csvRow(checkInsCsvHeader));
  for (final StoredDocument checkIn in checkIns) {
    final CheckInContent content = CheckInContent.read(checkIn.data);
    csv.write(
      _csvRow(<Object?>[
        _plain(checkIn.data['createdAt']),
        checkIn.id,
        content.strength,
        _plain(content.promptedAt),
        content.via?.name,
        content.zone,
      ]),
    );
  }
  return csv.toString();
}

const List<String> moodsCsvHeader = <String>[
  'time',
  'mood_id',
  'kind',
  'feelings',
  'family_1',
  'word_1',
  'strength_1',
  'touch_x_1',
  'touch_y_1',
  'family_2',
  'word_2',
  'strength_2',
  'touch_x_2',
  'touch_y_2',
  'cant_say',
  'span',
  'day',
  'about',
  'via',
  'prompted',
  'prompt_kind',
  'prompted_at',
  'odds',
  'entry_id',
  'vocabulary',
  'time_zone',
  'note',
];

// One row per mood log or unanswered prompt, oldest first, ids as stored and
// the feelings in words. One that would not open keeps its time and leaves
// the rest blank; the JSON keeps its envelope.
String exportMoodsCsv(AccountData data) {
  final List<StoredDocument> moods = List<StoredDocument>.of(data.moods)
    ..sort((a, b) => _sortKey(a).compareTo(_sortKey(b)));
  final StringBuffer csv = StringBuffer()..write(_csvRow(moodsCsvHeader));
  for (final StoredDocument mood in moods) {
    final bool opened = !mood.data.containsKey(sealedField);
    final MoodContent? content = opened
        ? MoodContent.read(<String, Object?>{...mood.data})
        : null;
    final MoodLog? log = content is MoodLog ? content : null;
    final MoodMiss? miss = content is MoodMiss ? content : null;
    List<Object?> feeling(int i) {
      final MoodFeeling? f = log == null || i >= log.feelings.length
          ? null
          : log.feelings[i];
      return <Object?>[
        f?.family,
        f?.word,
        f?.strength,
        f?.touch?.x,
        f?.touch?.y,
      ];
    }

    csv.write(
      _csvRow(<Object?>[
        _plain(mood.data['createdAt']),
        mood.id,
        switch (content) {
          MoodLog() => MoodRecordKind.log.name,
          MoodMiss() => MoodRecordKind.unanswered.name,
          null => null,
        },
        log == null ? null : describeMoodLog(log),
        ...feeling(0),
        ...feeling(1),
        log?.cantSay,
        log?.span.name,
        log?.day,
        log?.about.join('; '),
        log?.via.name,
        log?.prompted,
        (log?.promptKind ?? miss?.promptKind)?.name,
        _plain(log?.promptedAt ?? miss?.promptedAt),
        log?.odds ?? miss?.odds,
        log?.activityID,
        log?.vocab,
        content?.zone,
        log?.note,
      ]),
    );
  }
  return csv.toString();
}

const List<String> trainingSessionsCsvHeader = <String>[
  'time',
  'session_id',
  'session',
  'planned_for',
  'outcome',
  'logged_at',
  'effort',
  'felt_after',
  'felt_next_day',
  'felt_next_day_at',
  'note',
  'time_zone',
];

// One row per logged Train session, oldest first. One that would not open
// keeps its time and leaves the rest blank; the JSON keeps its envelope.
String exportTrainingSessionsCsv(AccountData data) {
  final List<StoredDocument> sessions = List<StoredDocument>.of(
    data.trainingSessions,
  )..sort((a, b) => _sortKey(a).compareTo(_sortKey(b)));
  final StringBuffer csv = StringBuffer()
    ..write(_csvRow(trainingSessionsCsvHeader));
  for (final StoredDocument session in sessions) {
    final SessionLogContent? content = SessionLogContent.read(
      session.id,
      session.data,
    );
    final SessionLog? log = content?.log;
    csv.write(
      _csvRow(<Object?>[
        _plain(session.data['createdAt']),
        session.id,
        log?.sessionKey,
        log == null ? null : dayKey(log.plannedFor),
        log?.outcome.name,
        _plain(log?.loggedAt),
        log?.effort,
        log?.feltAfter?.name,
        log?.feltNextDay?.name,
        _plain(content?.feltNextDayAt),
        log?.note,
        content?.zone,
      ]),
    );
  }
  return csv.toString();
}

// Every stored field, unknown ones included, so nothing logged is lost, and
// on an entry the food it was. A
// photo that opened is a file of its own beside this one.
String exportJson(AccountData data, DateTime exportedAt) {
  List<Map<String, Object?>> documents(List<StoredDocument> docs) =>
      <Map<String, Object?>>[
        for (final StoredDocument doc in docs)
          <String, Object?>{
            'id': doc.id,
            for (final MapEntry<String, dynamic> field in doc.data.entries)
              field.key: _plain(field.value),
          },
      ];

  final EventBook foods = _foods(data);
  return const JsonEncoder.withIndent('  ').convert(<String, Object?>{
    'exportedAt': exportedAt.toUtc().toIso8601String(),
    'vices': documents(data.vices),
    'activities': <Map<String, Object?>>[
      for (final Map<String, Object?> a in documents(data.activities))
        <String, Object?>{
          ...a,
          if (foods['${a['id']}'] case final EntryFood f)
            'food': <String, Object?>{
              'meal': f.meal.id,
              'name': f.item.name,
              'amount': numberOut(f.item.amount),
              'unit': f.item.unit.name,
              if (f.item.guess) 'guess': true,
            },
        },
    ],
    'dayNotes': documents(data.dayNotes),
    'urges': documents(data.urges),
    'checkIns': documents(data.checkIns),
    'moods': documents(data.moods),
    'trainingProfiles': documents(data.trainingProfiles),
    'trainingSessions': documents(data.trainingSessions),
    'coachState': documents(data.coachState),
    'coachMessages': documents(data.coachMessages),
    'meals': documents(data.meals),
    weighInsCollection: documents(data.weighIns),
    kitchenItemsCollection: documents(data.kitchenItems),
    mealPlansCollection: documents(data.mealPlans),
    foodSpendCollection: documents(data.foodSpend),
    dependentsCollection: documents(data.dependents),
    'coachPhotos': documents(<StoredDocument>[
      for (final StoredDocument photo in data.coachPhotos)
        (
          id: photo.id,
          data: <String, dynamic>{...photo.data}..remove(openedPhotoField),
        ),
    ]),
  });
}

String _sortKey(StoredDocument doc) => '${_plain(doc.data['createdAt'])}';

Object? _plain(Object? value) {
  return switch (value) {
    Timestamp() => value.toDate().toUtc().toIso8601String(),
    DateTime() => value.toUtc().toIso8601String(),
    GeoPoint() => <String, double>{
      'latitude': value.latitude,
      'longitude': value.longitude,
    },
    DocumentReference() => value.path,
    Blob() => base64Encode(value.bytes),
    List<Object?>() => value.map(_plain).toList(),
    Map<Object?, Object?>() => <String, Object?>{
      for (final MapEntry<Object?, Object?> entry in value.entries)
        '${entry.key}': _plain(entry.value),
    },
    _ => value,
  };
}

// RFC 4180: quote a field holding a comma, quote or line break, and double
// any quote inside it. Lines end in CRLF.
String _csvRow(List<Object?> fields) =>
    '${fields.map(_csvField).join(',')}\r\n';

String _csvField(Object? value) {
  final String text = value == null ? '' : '$value';
  if (text.contains(RegExp(r'[",\r\n]'))) {
    return '"${text.replaceAll('"', '""')}"';
  }
  return text;
}

// The share sheet sits behind this so tests can capture what would be shared.
class ExportShare {
  const ExportShare();

  Future<void> share(
    List<ExportFile> files, {
    Rect? origin,
    String subject = AccountCopy.exportSubject,
  }) async {
    await SharePlus.instance.share(
      ShareParams(
        subject: subject,
        files: <XFile>[
          for (final ExportFile file in files)
            if (file.path case final String path)
              XFile(path, mimeType: file.mimeType, name: file.name)
            else
              XFile.fromData(
                file.bytes ?? utf8.encode(file.contents),
                mimeType: file.mimeType,
                name: file.name,
              ),
        ],
        fileNameOverrides: <String>[
          for (final ExportFile file in files) file.name,
        ],
        sharePositionOrigin: origin,
      ),
    );
  }

  /// [text] as text, with no file: nothing is left in the share folder.
  Future<void> shareText(String text, {Rect? origin, String? subject}) async {
    await SharePlus.instance.share(
      ShareParams(text: text, subject: subject, sharePositionOrigin: origin),
    );
  }
}
