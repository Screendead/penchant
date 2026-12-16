import 'dart:math';

/// A chapter is never shorter than this many weeks.
const int minChapterWeeks = 4;

const int maxChapters = 12;

/// The BIC-like penalty per boundary is this times series count times
/// log(weeks); set so flat, noisy journals come out as one chapter.
const double penaltyWeight = 1.5;

/// Moving-block bootstrap draws for each boundary's certainty.
const int boundaryResamples = 200;
const int bootstrapBlockWeeks = 4;

/// A resample agrees with a boundary when it has one this close.
const int agreeWeeks = 2;

/// A boundary held by fewer resamples than this is a "maybe".
const double sureShare = 0.5;

class Boundary {
  const Boundary({
    required this.week,
    required this.share,
    required this.giveOrTake,
  });

  /// The first week of the chapter it opens.
  final int week;

  /// Share of resamples with a boundary within [agreeWeeks] of [week].
  final double share;

  /// Weeks either side that the resamples' nearest boundaries mostly fall in.
  final int giveOrTake;

  bool get sure => share >= sureShare;
}

class Segmentation {
  const Segmentation({
    required this.starts,
    required this.boundaries,
    required this.centres,
    required this.scales,
  });

  /// Each chapter's first week, oldest first; the first is always 0.
  final List<int> starts;

  /// One per chapter after the first.
  final List<Boundary> boundaries;

  /// Per series, the robust centre and scale it was standardised by; a scale
  /// of 0 means the series held one value and took no part.
  final List<double> centres;
  final List<double> scales;
}

/// Splits weekly [series] (each the same length, null where a week has no
/// value) into chapters where their means shift together: optimal
/// partitioning under a summed Gaussian mean-shift cost on robustly
/// standardised values, then a moving-block bootstrap of the residuals for
/// each boundary's certainty. Deterministic for a given input.
Segmentation segmentWeeks(List<List<double?>> series, {int seed = 34}) {
  final int n = series.isEmpty ? 0 : series.first.length;
  final List<double> centres = <double>[];
  final List<double> scales = <double>[];
  final List<List<double?>> z = <List<double?>>[];
  for (final List<double?> s in series) {
    assert(s.length == n);
    final (double centre, double scale) = robustScale(s);
    centres.add(centre);
    scales.add(scale);
    if (scale > 0) {
      z.add(<double?>[
        for (final double? v in s) v == null ? null : (v - centre) / scale,
      ]);
    }
  }
  if (n < 2 * minChapterWeeks || z.isEmpty) {
    return Segmentation(
      starts: const <int>[0],
      boundaries: const <Boundary>[],
      centres: centres,
      scales: scales,
    );
  }

  double penalty = penaltyWeight * z.length * log(n);
  List<int> starts = _partition(z, penalty);
  while (starts.length > maxChapters) {
    penalty *= 1.25;
    starts = _partition(z, penalty);
  }

  final List<Boundary> boundaries = _certainty(z, starts, penalty, seed);
  return Segmentation(
    starts: starts,
    boundaries: boundaries,
    centres: centres,
    scales: scales,
  );
}

/// Median, and a noise scale from week-to-week differences so that a shift in
/// level does not widen the scale it is measured against. The differences'
/// root mean square, with any beyond five MADs clipped, since the MAD alone
/// is too coarse for small whole-number counts. Falls back to the values' own
/// spread when the differences are all zero.
(double, double) robustScale(List<double?> s) {
  final List<double> present = <double>[for (final double? v in s) ?v];
  if (present.length < 2) return (present.isEmpty ? 0 : present.first, 0);
  final double centre = _median(present);
  final List<double> diffs = <double>[
    for (int i = 1; i < s.length; i++)
      if (s[i] != null && s[i - 1] != null) s[i]! - s[i - 1]!,
  ];
  double scale = 0;
  if (diffs.length >= 2) {
    final double m = _median(diffs);
    final double mad =
        1.4826 * _median(<double>[for (final double d in diffs) (d - m).abs()]);
    final double clip = mad > 0 ? 5 * mad : double.infinity;
    double ss = 0;
    for (final double d in diffs) {
      final double c = d.abs() > clip ? clip : d;
      ss += c * c;
    }
    scale = sqrt(ss / diffs.length / 2);
  }
  if (scale == 0) {
    final double mean =
        present.reduce((double a, double b) => a + b) / present.length;
    double ss = 0;
    for (final double v in present) {
      ss += (v - mean) * (v - mean);
    }
    scale = sqrt(ss / (present.length - 1));
  }
  return (centre, scale);
}

double _median(List<double> xs) {
  final List<double> s = List<double>.of(xs)..sort();
  final int m = s.length ~/ 2;
  return s.length.isOdd ? s[m] : (s[m - 1] + s[m]) / 2;
}

/// Prefix sums per series over present weeks, for O(series) segment costs.
class _Prefix {
  _Prefix(List<List<double?>> z)
    : k = z.length,
      n = z.first.length,
      count = <List<int>>[],
      sum = <List<double>>[],
      squares = <List<double>>[] {
    for (final List<double?> s in z) {
      final List<int> c = List<int>.filled(n + 1, 0);
      final List<double> s1 = List<double>.filled(n + 1, 0);
      final List<double> s2 = List<double>.filled(n + 1, 0);
      for (int t = 0; t < n; t++) {
        final double? v = s[t];
        c[t + 1] = c[t] + (v == null ? 0 : 1);
        s1[t + 1] = s1[t] + (v ?? 0);
        s2[t + 1] = s2[t] + (v == null ? 0 : v * v);
      }
      count.add(c);
      sum.add(s1);
      squares.add(s2);
    }
  }

  final int k;
  final int n;
  final List<List<int>> count;
  final List<List<double>> sum;
  final List<List<double>> squares;

  /// Residual sum of squares of weeks [a, b) about each series' own mean.
  double cost(int a, int b) {
    double total = 0;
    for (int j = 0; j < k; j++) {
      final int c = count[j][b] - count[j][a];
      if (c == 0) continue;
      final double s1 = sum[j][b] - sum[j][a];
      total += squares[j][b] - squares[j][a] - s1 * s1 / c;
    }
    return total;
  }

  double mean(int j, int a, int b) {
    final int c = count[j][b] - count[j][a];
    return c == 0 ? 0 : (sum[j][b] - sum[j][a]) / c;
  }
}

/// Optimal partitioning with PELT's pruning, which stays exact because a
/// split never raises this cost.
List<int> _partition(List<List<double?>> z, double penalty) {
  final _Prefix p = _Prefix(z);
  final int n = p.n;
  final List<double> best = List<double>.filled(n + 1, double.infinity);
  final List<int> from = List<int>.filled(n + 1, 0);
  best[0] = -penalty;
  List<int> live = <int>[0];
  for (int t = minChapterWeeks; t <= n; t++) {
    double low = double.infinity;
    int arg = 0;
    for (final int s in live) {
      if (t - s < minChapterWeeks) continue;
      final double v = best[s] + p.cost(s, t) + penalty;
      if (v < low) {
        low = v;
        arg = s;
      }
    }
    best[t] = low;
    from[t] = arg;
    live = <int>[
      for (final int s in live)
        if (t - s < minChapterWeeks || best[s] + p.cost(s, t) <= low) s,
    ];
    if (t >= minChapterWeeks && low.isFinite) live.add(t);
  }
  final List<int> starts = <int>[];
  int t = n;
  while (t > 0) {
    t = from[t];
    starts.add(t);
  }
  return starts.reversed.toList();
}

List<Boundary> _certainty(
  List<List<double?>> z,
  List<int> starts,
  double penalty,
  int seed,
) {
  if (starts.length < 2) return const <Boundary>[];
  final _Prefix p = _Prefix(z);
  final int n = p.n;
  final int k = z.length;
  final List<int> ends = <int>[...starts.skip(1), n];
  final List<List<double?>> fitted = <List<double?>>[
    for (int j = 0; j < k; j++) List<double?>.filled(n, null),
  ];
  final List<List<double?>> residual = <List<double?>>[
    for (int j = 0; j < k; j++) List<double?>.filled(n, null),
  ];
  for (int c = 0; c < starts.length; c++) {
    for (int j = 0; j < k; j++) {
      final double m = p.mean(j, starts[c], ends[c]);
      for (int t = starts[c]; t < ends[c]; t++) {
        if (z[j][t] == null) continue;
        fitted[j][t] = m;
        residual[j][t] = z[j][t]! - m;
      }
    }
  }

  final Random rng = Random(seed);
  final List<List<int>> found = <List<int>>[];
  for (int r = 0; r < boundaryResamples; r++) {
    final List<int> source = <int>[];
    while (source.length < n) {
      final int at = rng.nextInt(n - bootstrapBlockWeeks + 1);
      for (int i = 0; i < bootstrapBlockWeeks && source.length < n; i++) {
        source.add(at + i);
      }
    }
    final List<List<double?>> drawn = <List<double?>>[
      for (int j = 0; j < k; j++)
        <double?>[
          for (int t = 0; t < n; t++)
            fitted[j][t] == null
                ? null
                : fitted[j][t]! + (residual[j][source[t]] ?? 0),
        ],
    ];
    found.add(_partition(drawn, penalty).skip(1).toList());
  }

  final List<Boundary> out = <Boundary>[];
  for (int b = 1; b < starts.length; b++) {
    final int week = starts[b];
    // Each resample's nearest boundary, looked for no further than halfway
    // to this one's neighbours, so it is not another boundary's.
    final int reach = max(
      agreeWeeks,
      min(week - starts[b - 1], ends[b] - week) ~/ 2,
    );
    int agree = 0;
    final List<int> offsets = <int>[];
    for (final List<int> f in found) {
      int? nearest;
      for (final int w in f) {
        final int d = (w - week).abs();
        if (d <= reach && (nearest == null || d < nearest)) nearest = d;
      }
      if (nearest == null) continue;
      offsets.add(nearest);
      if (nearest <= agreeWeeks) agree++;
    }
    offsets.sort();
    final int spread = offsets.isEmpty
        ? reach
        : offsets[min(offsets.length - 1, (offsets.length * 0.8).floor())];
    final ({double near, int spread}) profile = _profile(
      p,
      starts[b - 1],
      week,
      ends[b],
    );
    out.add(
      Boundary(
        week: week,
        share: min(agree / boundaryResamples, profile.near),
        // A boundary no resample keeps is as unsure as its reach.
        giveOrTake: max(
          1,
          max(
            profile.spread,
            offsets.length < boundaryResamples ~/ 4 ? reach : spread,
          ),
        ),
      ),
    );
  }
  return out;
}

/// Where the boundary at [week] could sit between its neighbours' starts
/// [from] and [to], holding them fixed: each place weighted by its
/// likelihood, exp(-cost/2) on unit-variance values. The residual bootstrap
/// alone keeps the fitted shift where it was found, so it is sure of a place
/// the data hardly prefers; this is not. Returns the weight within
/// [agreeWeeks] of [week] and the weeks either side holding 80% of it.
({double near, int spread}) _profile(_Prefix p, int from, int week, int to) {
  final List<int> places = <int>[
    for (int w = from + minChapterWeeks; w <= to - minChapterWeeks; w++) w,
  ];
  if (places.length < 2) return (near: 1, spread: 0);
  final List<double> cost = <double>[
    for (final int w in places) p.cost(from, w) + p.cost(w, to),
  ];
  final double least = cost.reduce(min);
  final List<double> weight = <double>[
    for (final double c in cost) exp(-(c - least) / 2),
  ];
  final double total = weight.reduce((double a, double b) => a + b);
  double near = 0;
  for (int i = 0; i < places.length; i++) {
    if ((places[i] - week).abs() <= agreeWeeks) near += weight[i];
  }
  int spread = 0;
  while (true) {
    double held = 0;
    for (int i = 0; i < places.length; i++) {
      if ((places[i] - week).abs() <= spread) held += weight[i];
    }
    if (held >= 0.8 * total || spread > to - from) break;
    spread++;
  }
  return (near: near / total, spread: spread);
}
