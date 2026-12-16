import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/insights/payoff.dart';
import 'package:tracker/insights/replacement.dart';
import 'package:tracker/insights/replacement_copy.dart';
import 'package:tracker/insights/stats.dart';

final HabitFall _fall = HabitFall(
  habitId: 'cigarettes',
  day: DateTime(2026, 3, 3),
  from: DateTime(2025, 12, 2),
  before: 12,
  since: 1.5,
  sinceDays: 60,
);

Replacement rise(
  String riser, {
  double before = 2,
  double since = 5,
  double p = 0.001,
  bool began = false,
}) => Replacement(
  fall: _fall,
  riserId: riser,
  before: before,
  since: since,
  baselineDays: 91,
  sinceDays: 60,
  effect: since - before,
  interval: Interval((since - before) / 2, (since - before) * 1.5),
  pValue: p,
  began: began,
);

void main() {
  final Replacement vape = rise('vape');
  final Replacement tea = rise(
    'tea',
    before: 0,
    since: 0.4,
    p: 0.01,
    began: true,
  );

  test('a rise reads as what the journal holds, around the same time, and '
      'never as one habit taking the place of another', () {
    for (final String text in <String>[
      replacementSentence(vape, 'Vape', 'en'),
      replacementLine(vape, 'Vape', 'en'),
      replacementSentence(tea, 'Tea', 'en'),
      replacementLine(tea, 'Tea', 'en'),
    ]) {
      expect(text, isNot(contains('replace')));
      expect(text, isNot(contains('instead')));
    }
  });
}
