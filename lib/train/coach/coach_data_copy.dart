// The text Settings' "Copy coach data" puts on the clipboard, for the person
// to paste to the app's developer (docs/architecture/training.md, "Copy coach
// data"). Only the coach chat, saved foods, recent meals, the
// kitchen and its plans: never journal entries, habits, Health, body
// answers, training logs, the other member's summary or a uid.

import 'dart:convert';

import 'package:tracker/data/day.dart';
import 'package:tracker/train/coach/album.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';

const int copiedMessages = 40;
const int copiedMealDays = 3;

/// The undo record's fields that hold food; any other is about training,
/// memory or habits, and the album's names photo documents.
const Set<String> _foodChanges = <String>{'foods', 'meals'};

/// Actions whose words name a habit and its amount, a weight, the coach's
/// memory, a body answer or a retest.
const Set<String> _wordless = <String>{
  'log_habit',
  'log_weight',
  'remember',
  'forget',
  'ask_intake',
  'mark_stale',
  'record_retest',
};

/// What a food or meal item counts as names habits and their entries.
const String _countsLeftOut = 'left out (habit links)';

/// Everything the copy holds, read on the device. A null list is a section
/// that would not load, which the text says rather than show it empty.
class CoachDataInput {
  const CoachDataInput({
    required this.now,
    required this.today,
    required this.version,
    required this.caps,
    required this.messages,
    required this.foods,
    required this.album,
    required this.undos,
    required this.meals,
    required this.household,
    required this.kitchen,
    required this.plans,
    required this.selfUid,
  });

  final DateTime now;

  /// The start of the local day.
  final DateTime today;
  final String? version;
  final List<String> caps;

  /// In any order.
  final List<CoachMessage>? messages;
  final List<Food>? foods;
  final List<AlbumPhoto> album;
  final List<UndoRecord> undos;

  /// Every meal loaded; the copy keeps the last [copiedMealDays] days and
  /// any an action in the chat wrote.
  final List<LoggedMeal>? meals;
  final bool household;
  final List<LoggedKitchenItem>? kitchen;
  final List<LoggedMealPlan>? plans;

  /// Only to rename the members a stored household plan names by uid.
  final String? selfUid;
}

String _two(int n) => n.toString().padLeft(2, '0');

String _when(DateTime t) {
  final DateTime l = t.toLocal();
  return '${l.year}-${_two(l.month)}-${_two(l.day)} '
      '${_two(l.hour)}:${_two(l.minute)}';
}

String _day(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

String _json(Object? v) => jsonEncode(_uncounted(v));

String _photo(String doc, Map<String, AlbumPhoto> byDoc) {
  final AlbumPhoto? p = byDoc[doc];
  if (p == null) return '(a photo no longer in the album)';
  final String kind = p.kind == null ? '' : ' ${p.kind!.name}';
  final String note = p.note == null ? '' : ': ${p.note}';
  return '${p.id}$kind$note';
}

Map<String, Object?> _outcome(ActionOutcome o) {
  final Map<String, Object?> m = o.toJson()..remove('matched');
  if (_wordless.contains(o.type)) {
    m
      ..remove('summary')
      ..remove('what')
      ..remove('was')
      ..remove('now');
  }
  return m;
}

Map<String, Object?>? _stored(UndoRecord u) {
  final Map<String, Object?> changes = <String, Object?>{
    for (final MapEntry<String, Object?> e in u.changes.entries)
      if (_foodChanges.contains(e.key)) e.key: e.value,
  };
  final MealUndo? meal = u.meal;
  if (changes.isEmpty && meal == null) return null;
  return <String, Object?>{
    if (changes.isNotEmpty) 'changes': changes,
    if (meal != null)
      'meal': <String, Object?>{
        'doc': meal.doc,
        'was': ?meal.was?.toJson(),
        'now': ?meal.now,
      },
  };
}

Object? _uncounted(Object? v) => switch (v) {
  final Map<String, Object?> m => <String, Object?>{
    for (final MapEntry<String, Object?> e in m.entries)
      e.key: e.key == 'counts' && e.value != null
          ? _countsLeftOut
          : _uncounted(e.value),
  },
  final List<Object?> l => <Object?>[for (final Object? x in l) _uncounted(x)],
  _ => v,
};

Map<String, Object?> _meal(LoggedMeal m) => <String, Object?>{
  'id': ?m.id,
  ...m.entry.toJson()..remove('v'),
};

/// [plan] with its members named `you` and `partner`, never by uid.
MealPlan _unnamed(MealPlan plan, String? selfUid) {
  final Set<String> members = <String>{
    ...plan.kcals.keys,
    for (final PlanDay d in plan.days)
      for (final PlannedMeal m in d.meals) ...<String>{
        ...m.cooks,
        ...m.portions.keys,
        ?m.made?.by,
      },
  };
  return plan.rekeyed(<String, String>{
    for (final String k in members)
      k: k == selfUid || k == youKey ? youKey : partnerKey,
  });
}

void _section(StringBuffer out, String heading) {
  out
    ..writeln()
    ..writeln('## $heading');
}

const String _unavailable = '(not loaded on this device)';

/// The copy, as plain text with one JSON object per line where structure
/// matters.
String coachDataText(CoachDataInput d) {
  final StringBuffer out = StringBuffer()
    ..writeln('# Penchant coach data')
    ..writeln('app: ${d.version ?? 'unknown'}')
    ..writeln(
      'copied: ${_when(d.now)} (UTC${d.now.timeZoneOffset.isNegative ? '-' : '+'}'
      '${_two(d.now.timeZoneOffset.inHours.abs())}:'
      '${_two(d.now.timeZoneOffset.inMinutes.abs() % 60)})',
    )
    ..writeln('caps: ${d.caps.join(', ')}')
    ..writeln('kitchen: ${d.household ? 'household' : 'own'}');

  final Map<String, AlbumPhoto> byDoc = <String, AlbumPhoto>{
    for (final AlbumPhoto p in d.album) p.doc: p,
  };
  final Map<String, UndoRecord> undoById = <String, UndoRecord>{
    for (final UndoRecord u in d.undos) u.id: u,
  };
  final Map<String, LoggedMeal> mealById = <String, LoggedMeal>{
    for (final LoggedMeal m in d.meals ?? const <LoggedMeal>[])
      if (m.id case final String id) id: m,
  };

  _section(out, 'Coach chat (last $copiedMessages messages, oldest first)');
  final List<CoachMessage>? messages = d.messages;
  if (messages == null) {
    out.writeln(_unavailable);
  } else {
    out.writeln(
      'Tool inputs are not stored. Each action shows what the app did, the '
      'food it changed (from its undo record, while one is kept), and the '
      'meal it wrote, when loaded.',
    );
    final List<CoachMessage> shown = (<CoachMessage>[...messages]
      ..sort((CoachMessage a, CoachMessage b) => a.at.compareTo(b.at)));
    for (final CoachMessage m in shown.skip(
      shown.length > copiedMessages ? shown.length - copiedMessages : 0,
    )) {
      final String who = switch (m.role) {
        MessageRole.person => 'you',
        MessageRole.coach => 'coach',
        MessageRole.event => 'event',
      };
      final String trigger = m.role == MessageRole.coach && m.trigger != null
          ? ' (${m.trigger!.name})'
          : '';
      out
        ..writeln()
        ..writeln('[${_when(m.at)}] $who$trigger:');
      if (m.text case final String t) {
        for (final String line in t.split('\n')) {
          out.writeln('  $line');
        }
      }
      if (m.medal case final String medal) out.writeln('  medal: $medal');
      if (m.undid case final String u) out.writeln('  undid: $u');
      for (final String doc in m.photos) {
        out.writeln('  photo: ${_photo(doc, byDoc)}');
      }
      for (final ActionOutcome o in m.outcomes) {
        out
          ..writeln(
            '  action ${o.type}: '
            '${o.applied ? 'applied' : 'refused (${o.reason ?? 'no reason'})'}',
          )
          ..writeln('    outcome: ${_json(_outcome(o))}');
        if (o.undo case final String id) {
          final UndoRecord? u = undoById[id];
          final Map<String, Object?>? stored = u == null ? null : _stored(u);
          out.writeln(
            u == null
                ? '    stored: (its undo record is no longer kept)'
                : stored == null
                ? '    stored: (no food in its undo record)'
                : '    stored: ${_json(stored)}',
          );
        }
        if (mealById[o.meal] case final LoggedMeal meal) {
          out.writeln('    meal now: ${_json(_meal(meal))}');
        }
      }
    }
  }

  final List<Food>? foods = d.foods;
  _section(out, 'Saved foods (${foods?.length ?? 0})');
  if (foods == null) {
    out.writeln(_unavailable);
  } else {
    for (final Food f in foods) {
      out.writeln(_json(f.toJson()));
    }
  }

  final DateTime from = addDays(d.today, -(copiedMealDays - 1));
  final List<LoggedMeal>? meals = d.meals == null
      ? null
      : (<LoggedMeal>[
          for (final LoggedMeal m in d.meals!)
            if (!m.entry.day.isBefore(from)) m,
        ]..sort(
          (LoggedMeal a, LoggedMeal b) => a.entry.at.compareTo(b.entry.at),
        ));
  _section(out, 'Meals since ${_day(from)} (${meals?.length ?? 0})');
  if (meals == null) {
    out.writeln(_unavailable);
  } else {
    for (final LoggedMeal m in meals) {
      out.writeln(_json(_meal(m)));
    }
  }

  final List<LoggedKitchenItem>? kitchen = d.kitchen;
  _section(
    out,
    'Kitchen, ${d.household ? 'household' : 'own'} (${kitchen?.length ?? 0})',
  );
  if (kitchen == null) {
    out.writeln(_unavailable);
  } else {
    for (final LoggedKitchenItem i in kitchen) {
      out.writeln(
        _json(<String, Object?>{'id': i.id, ...i.entry.toJson()..remove('v')}),
      );
    }
  }

  final DateTime monday = addDays(d.today, -(d.today.weekday - 1));
  final Set<DateTime> weeks = <DateTime>{monday, addDays(monday, 7)};
  final List<LoggedMealPlan>? plans = d.plans == null
      ? null
      : <LoggedMealPlan>[
          for (final LoggedMealPlan p in d.plans!)
            if (weeks.contains(p.plan.weekStart)) p,
        ];
  _section(out, 'Meal plans, this week and next (${plans?.length ?? 0})');
  if (plans == null) {
    out.writeln(_unavailable);
  } else {
    for (final LoggedMealPlan p in plans) {
      out.writeln(
        _json(<String, Object?>{
          'id': p.id,
          ..._unnamed(p.plan, d.selfUid).toJson()..remove('v'),
        }),
      );
    }
  }
  return out.toString();
}
