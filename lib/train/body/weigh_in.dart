// A dated weigh-in (docs/architecture/food-and-kitchen.md, "Weigh-ins"): the body
// weight and, optionally, the tape measurements the body-fat estimate reads.
// The whole of it is the sealed content of one `weighIns` document; this file
// is the only guard of what is inside.

import 'package:tracker/data/training.dart' show maxBodyKg, minBodyKg;

/// Where a weigh-in was made.
enum WeighInVia {
  /// The weigh-in sheet: the Log button, the notification, Progress.
  sheet,

  /// Train's settings, About you.
  settings,

  /// The coach's log_weight.
  coach;

  static WeighInVia read(Object? value) =>
      values.where((WeighInVia v) => v.name == value).firstOrNull ?? sheet;
}

/// A tape measurement and the centimetres it may take.
enum Tape {
  waist(40, 250),
  neck(20, 80),
  hips(50, 250);

  const Tape(this.minCm, this.maxCm);

  final double minCm;
  final double maxCm;

  String get field => '${name}Cm';

  /// [cm] to one place, or null outside the bounds.
  double? bounded(Object? cm) {
    if (cm is! num || !cm.isFinite) return null;
    final double v = (cm * 10).roundToDouble() / 10;
    return v >= minCm && v <= maxCm ? v : null;
  }
}

/// [kg] to two places, or null outside [minBodyKg] to [maxBodyKg].
double? boundedKg(Object? kg) {
  if (kg is! num || !kg.isFinite) return null;
  final double v = (kg * 100).roundToDouble() / 100;
  return v >= minBodyKg && v <= maxBodyKg ? v : null;
}

class WeighIn {
  const WeighIn({
    required this.at,
    required this.kg,
    this.waistCm,
    this.neckCm,
    this.hipsCm,
    this.via = WeighInVia.sheet,
  });

  /// When it was weighed: the device's wall clock, to the minute.
  final DateTime at;
  final double kg;
  final double? waistCm;
  final double? neckCm;
  final double? hipsCm;
  final WeighInVia via;

  double? cm(Tape t) => switch (t) {
    Tape.waist => waistCm,
    Tape.neck => neckCm,
    Tape.hips => hipsCm,
  };

  bool get measured => waistCm != null || neckCm != null || hipsCm != null;

  WeighIn copyWith({
    DateTime? at,
    double? kg,
    double? Function()? waistCm,
    double? Function()? neckCm,
    double? Function()? hipsCm,
  }) => WeighIn(
    at: at ?? this.at,
    kg: kg ?? this.kg,
    waistCm: waistCm == null ? this.waistCm : waistCm(),
    neckCm: neckCm == null ? this.neckCm : neckCm(),
    hipsCm: hipsCm == null ? this.hipsCm : hipsCm(),
    via: via,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'v': 1,
    'at': at.millisecondsSinceEpoch,
    'kg': kg,
    Tape.waist.field: ?waistCm,
    Tape.neck.field: ?neckCm,
    Tape.hips.field: ?hipsCm,
    'via': via.name,
  };

  /// Null when [json] has no time or no weight in bounds. A measurement out
  /// of bounds reads as absent.
  static WeighIn? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? at = json['at'];
    final double? kg = boundedKg(json['kg']);
    if (at is! int || kg == null) return null;
    return WeighIn(
      at: DateTime.fromMillisecondsSinceEpoch(at),
      kg: kg,
      waistCm: Tape.waist.bounded(json[Tape.waist.field]),
      neckCm: Tape.neck.bounded(json[Tape.neck.field]),
      hipsCm: Tape.hips.bounded(json[Tape.hips.field]),
      via: WeighInVia.read(json['via']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is WeighIn &&
      other.at == at &&
      other.kg == kg &&
      other.waistCm == waistCm &&
      other.neckCm == neckCm &&
      other.hipsCm == hipsCm &&
      other.via == via;

  @override
  int get hashCode => Object.hash(at, kg, waistCm, neckCm, hipsCm, via);
}

/// A weigh-in as stored: its document and what it holds.
class LoggedWeighIn {
  const LoggedWeighIn(this.entry, {required this.id, required this.createdAt});

  final WeighIn entry;
  final String id;

  /// The document's plaintext time, fixed at its first write; [WeighIn.at]
  /// is the weigh-in's own, which an edit may move.
  final DateTime createdAt;

  DateTime get at => entry.at;
  double get kg => entry.kg;

  @override
  bool operator ==(Object other) =>
      other is LoggedWeighIn &&
      other.id == id &&
      other.entry == entry &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, entry, createdAt);
}

/// [all] newest first by their own time.
List<LoggedWeighIn> newestFirst(Iterable<LoggedWeighIn> all) =>
    all.toList()..sort((LoggedWeighIn a, LoggedWeighIn b) {
      final int byTime = b.at.compareTo(a.at);
      return byTime != 0 ? byTime : b.id.compareTo(a.id);
    });
