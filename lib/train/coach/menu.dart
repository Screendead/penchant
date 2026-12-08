// The menu the coach authors from: every exercise variant and cardio or
// mobility step the person's kit allows, each under a stable id
// (docs/fitness/coach-contract.md, "Variant ids"). lib/train/programme.dart
// builds the real one; this file only holds its shape.

import 'package:tracker/train/model.dart';

/// What kind of step a variant is, which says which doses it takes.
enum VariantClass {
  /// Sets, reps (or a hold), rest, reps in reserve.
  strength,

  /// A timed stretch at a heart-rate or effort target.
  cardio,

  /// A timed stretch of breathing, mobility or stretching, effort at most.
  mobility,
}

/// `goblet-squat-db`: lower case words and digits joined by hyphens.
final RegExp variantIdPattern = RegExp(r'^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$');
const int variantIdMax = 40;

class MenuItem {
  const MenuItem({
    required this.id,
    required this.name,
    required this.variantClass,
    this.needs = const <Equipment>{},
    this.perSide = false,
  });

  /// Stable forever once shipped: logs and ledger entries name it.
  final String id;

  /// "Goblet squat"; not unique (two kits can share a name).
  final String name;
  final VariantClass variantClass;
  final Set<Equipment> needs;
  final bool perSide;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'class': variantClass.name,
    if (needs.isNotEmpty)
      'needs': <String>[for (final Equipment e in needs) e.name],
    if (perSide) 'perSide': true,
  };
}

class CoachMenu {
  CoachMenu(Iterable<MenuItem> items)
    : items = <String, MenuItem>{for (final MenuItem i in items) i.id: i};

  final Map<String, MenuItem> items;

  MenuItem? operator [](String id) => items[id];

  /// As the request carries it.
  List<Map<String, Object?>> toJson() => <Map<String, Object?>>[
    for (final MenuItem i in items.values) i.toJson(),
  ];
}
