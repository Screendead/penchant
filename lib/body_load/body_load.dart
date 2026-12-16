import 'dart:math';

// How much of a day's caffeine or alcohol is still in the body, minute by
// minute, as population estimates: a fast, a middle and a slow clearer.
// Never a blood level: no body weight, sex or Widmark factor goes in.

enum LoadKind { caffeine, alcohol }

// One entry's caffeine in mg, or its alcohol in grams, taken at [at].
typedef Dose = ({DateTime at, double amount});

abstract final class CaffeineModel {
  // First-order absorption at this rate puts the peak about 45 to 55 minutes
  // after the entry.
  static const double absorbPerHour = 4;
  // Half-lives in hours: the range between people, and the middle named.
  static const double fastHalfLife = 3;
  static const double middleHalfLife = 5;
  static const double slowHalfLife = 7;
}

abstract final class AlcoholModel {
  // Each drink reaches the body evenly over this long.
  static const int absorbMinutes = 40;
  // Grams cleared an hour: the NHS's one unit (8 g) an hour, and the range.
  static const double fastGramsPerHour = 10;
  static const double middleGramsPerHour = 8;
  static const double slowGramsPerHour = 6;
}

// How far back an entry still counts: last night's late coffee this morning.
const Duration loadLookback = Duration(hours: 36);

// Below this the amount reads as gone: half the smallest figure the readout
// prints.
double clearBelow(LoadKind kind) => kind == LoadKind.caffeine ? 2.5 : 0.5;

// The caffeine in mg still in the body at [hours] after one dose of [mg],
// by the Bateman function with no loss before absorption.
double caffeineLeft(double mg, double hours, double halfLife) {
  if (hours <= 0) return 0;
  const double ka = CaffeineModel.absorbPerHour;
  final double ke = ln2 / halfLife;
  return mg * ka / (ka - ke) * (exp(-ke * hours) - exp(-ka * hours));
}

// The amount in the body at [from] and each minute after it, for [minutes]
// minutes. Alcohol is one pool: absorption fills it and the liver takes a
// fixed rate from it, so two drinks clear no faster than one.
List<double> loadSeries(
  LoadKind kind,
  List<Dose> doses,
  double rate,
  DateTime from,
  int minutes,
) => switch (kind) {
  LoadKind.caffeine => <double>[
    for (int i = 0; i < minutes; i++)
      doses.fold(
        0,
        (double sum, Dose d) =>
            sum +
            caffeineLeft(
              d.amount,
              from.add(Duration(minutes: i)).difference(d.at).inSeconds / 3600,
              rate,
            ),
      ),
  ],
  LoadKind.alcohol => _alcoholSeries(doses, rate, from, minutes),
};

List<double> _alcoholSeries(
  List<Dose> doses,
  double gramsPerHour,
  DateTime from,
  int minutes,
) {
  if (doses.isEmpty) return List<double>.filled(minutes, 0);
  final DateTime start = doses
      .map((Dose d) => d.at)
      .reduce((DateTime a, DateTime b) => a.isBefore(b) ? a : b);
  final DateTime first = start.isBefore(from) ? start : from;
  final int lead = from.difference(first).inMinutes;
  final double perMinute = gramsPerHour / 60;
  double body = 0;
  final List<double> out = <double>[];
  for (int i = 0; i < lead + minutes; i++) {
    final DateTime t = first.add(Duration(minutes: i));
    for (final Dose d in doses) {
      final int since = (t.difference(d.at).inSeconds / 60).floor();
      if (since >= 0 && since < AlcoholModel.absorbMinutes) {
        body += d.amount / AlcoholModel.absorbMinutes;
      }
    }
    body = max(0, body - perMinute);
    if (i >= lead) out.add(body);
  }
  return out;
}

// A habit's load over a window from [from], a minute apiece, for each of the
// three clearers.
class LoadCurve {
  LoadCurve._(
    this.kind,
    this.doses,
    this.from,
    this.fast,
    this.middle,
    this.slow,
  );

  factory LoadCurve.of(
    LoadKind kind,
    List<Dose> doses,
    DateTime from,
    int minutes,
  ) {
    final (double f, double m, double s) = switch (kind) {
      LoadKind.caffeine => (
        CaffeineModel.fastHalfLife,
        CaffeineModel.middleHalfLife,
        CaffeineModel.slowHalfLife,
      ),
      LoadKind.alcohol => (
        AlcoholModel.fastGramsPerHour,
        AlcoholModel.middleGramsPerHour,
        AlcoholModel.slowGramsPerHour,
      ),
    };
    List<double> run(double rate) =>
        loadSeries(kind, doses, rate, from, minutes);
    return LoadCurve._(kind, doses, from, run(f), run(m), run(s));
  }

  final LoadKind kind;
  final List<Dose> doses;
  final DateTime from;
  final List<double> fast;
  final List<double> middle;
  final List<double> slow;

  int get minutes => middle.length;

  int _index(DateTime t) =>
      t.difference(from).inMinutes.clamp(0, middle.length - 1);

  // What the middle clearer has absorbed at [t].
  double at(DateTime t) => middle[_index(t)];

  // What is still to be absorbed at [t].
  double pending(DateTime t) => doses.fold(0, (double sum, Dose d) {
    final double hours = t.difference(d.at).inSeconds / 3600;
    if (hours < 0) return sum;
    return sum +
        switch (kind) {
          LoadKind.caffeine =>
            d.amount * exp(-CaffeineModel.absorbPerHour * hours),
          // The series absorbs a drink's first minute at once.
          LoadKind.alcohol =>
            d.amount *
                max(
                  0,
                  1 - ((hours * 60).floor() + 1) / AlcoholModel.absorbMinutes,
                ),
        };
  });

  // Alcohol still to clear counts the drink not yet absorbed; caffeine "in
  // you" is what has reached the body.
  double shown(DateTime t) =>
      at(t) + (kind == LoadKind.alcohol ? pending(t) : 0);

  // The first minute after [after] at which the middle clearer is clear, or
  // null when it is not within the window.
  DateTime? clearAfter(DateTime after) {
    final double gone = clearBelow(kind);
    for (int i = _index(after); i < middle.length; i++) {
      final DateTime t = from.add(Duration(minutes: i));
      if (middle[i] < gone && pending(t) < gone) return t;
    }
    return null;
  }
}
