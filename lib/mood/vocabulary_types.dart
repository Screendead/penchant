import 'package:flutter/foundation.dart';

// The shapes of lib/mood/vocabulary.dart, which tools/mood-vocabulary.py
// writes from docs/design/mood/vocabulary.json. pleasantness and energy are
// hand-set starting values in -1..1.

@immutable
class MoodFamilyDef {
  const MoodFamilyDef({
    required this.id,
    required this.label,
    required this.order,
    required this.pleasantness,
    required this.energy,
    this.added = false,
  });

  /// Stored in sealed logs: never renamed.
  final String id;
  final String label;

  /// Its wedge, clockwise from 12 o'clock.
  final int order;
  final double pleasantness;
  final double energy;

  /// Not on the reference wheel.
  final bool added;
}

@immutable
class MoodWordDef {
  const MoodWordDef({
    required this.id,
    required this.label,
    required this.family,
    required this.parent,
    required this.pleasantness,
    required this.energy,
    this.added = false,
  });

  /// Stored in sealed logs: never renamed.
  final String id;
  final String label;
  final String family;

  /// The reference wheel's middle-ring word this one sits under, or null for
  /// a middle-ring word itself. Never stored.
  final String? parent;
  final double pleasantness;
  final double energy;
  final bool added;
}
