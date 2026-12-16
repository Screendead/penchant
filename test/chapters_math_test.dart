import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/chapters/chapters_math.dart';

// Weekly counts with Poisson noise around [rate], as habit totals scatter.
double _poisson(Random rng, double rate) {
  final double limit = exp(-rate);
  double p = rng.nextDouble();
  int k = 0;
  while (p > limit) {
    p *= rng.nextDouble();
    k++;
  }
  return k.toDouble();
}

double _normal(Random rng) =>
    sqrt(-2 * log(1 - rng.nextDouble())) * cos(2 * pi * rng.nextDouble());

void main() {
  test('finds two shifts planted across several series, within two weeks', () {
    const int n = 90;
    const List<int> planted = <int>[30, 62];
    for (int seed = 1; seed <= 5; seed++) {
      final Random rng = Random(seed);
      double era(List<double> levels, int t) =>
          levels[t < planted[0] ? 0 : (t < planted[1] ? 1 : 2)];
      final List<List<double?>> series = <List<double?>>[
        <double?>[
          for (int t = 0; t < n; t++)
            _poisson(rng, era(<double>[1.2, 3.4, 1.4], t)),
        ],
        <double?>[
          for (int t = 0; t < n; t++)
            _poisson(rng, era(<double>[11, 6, 12], t)),
        ],
        <double?>[
          for (int t = 0; t < n; t++)
            _poisson(rng, era(<double>[14, 14, 18], t)),
        ],
        // Weight, missing some weeks.
        <double?>[
          for (int t = 0; t < n; t++)
            t % 7 == 3
                ? null
                : era(<double>[84.5, 82.4, 83], t) + 0.4 * _normal(rng),
        ],
      ];
      final Segmentation s = segmentWeeks(series);
      expect(s.starts.length, 3, reason: 'seed $seed: ${s.starts}');
      for (int i = 0; i < planted.length; i++) {
        expect(
          (s.starts[i + 1] - planted[i]).abs(),
          lessThanOrEqualTo(2),
          reason: 'seed $seed: ${s.starts}',
        );
        expect(s.boundaries[i].sure, isTrue, reason: 'seed $seed');
      }
    }
  });

  test('finds no chapter in flat, noisy series', () {
    const int n = 120;
    for (int seed = 1; seed <= 10; seed++) {
      final Random rng = Random(100 + seed);
      final Segmentation s = segmentWeeks(<List<double?>>[
        <double?>[for (int t = 0; t < n; t++) _poisson(rng, 1.5)],
        <double?>[for (int t = 0; t < n; t++) _poisson(rng, 9)],
        <double?>[for (int t = 0; t < n; t++) _poisson(rng, 0.4)],
        <double?>[
          for (int t = 0; t < n; t++)
            t % 5 == 0 ? null : 80 + 0.5 * _normal(rng),
        ],
      ]);
      expect(s.starts, <int>[0], reason: 'seed $seed');
    }
  });
}
