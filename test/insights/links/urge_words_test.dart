import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/urge_check_in.dart';
import 'package:tracker/insights/links/urge_links.dart';
import 'package:tracker/insights/stats.dart';

// The eye reads the cards; this holds what it cannot see on one screen: no
// branch of any comparison's words says why, praises, or counts urges
// passed, and a refusal for too few days names a count that is short.

// The locale as the page gives it, on a device set to 24-hour time.
final LinkNames _names = (
  habit: 'Wine',
  unit: Unit.drink,
  locale: localeForFormatting(const <Locale>[Locale('en', 'GB')]),
  hour24: true,
);

Link _link(
  LinkTest test, {
  required int units,
  required int exposed,
  LinkRefusal? refusal,
  Map<String, double> figures = const <String, double>{},
}) => Link(
  test: test.id,
  habitId: 'wine',
  subject: 's',
  direction: LinkDirection.beforeHabit,
  units: units,
  exposed: exposed,
  effect: refusal == null ? 0.3 : null,
  interval: refusal == null ? const Interval(0.1, 0.5) : null,
  pValue: refusal == null ? 0.001 : null,
  floor: 0.1,
  figures: <String, double>{
    'after': 0.7,
    'higher': 0.7,
    'other': 0.4,
    'cut': 3,
    ...figures,
  },
  refusal: refusal,
);

void main() {
  test('every card and refusal stays neutral, and a refusal for too few '
      'days names a count that is short', () {
    final RegExp loaded = RegExp(
      r'\b(because|causes?d?|leads? to|makes? you|streak|resist|gave in|'
      r'well done|passed|good|bad)\b',
      caseSensitive: false,
    );
    final RegExp count = RegExp(r'(\d+) of (\d+)$');
    for (final LinkTest test in urgeLinkTests) {
      for (final Map<String, double> figures in <Map<String, double>>[
        const <String, double>{'before': 1125, 'noted': 1},
        const <String, double>{'noted': 0},
      ]) {
        for (final (int units, int exposed) in const <(int, int)>[
          (0, 0),
          (12, 5),
          (40, 3),
          (40, 10),
          (40, 36),
          (40, 20),
        ]) {
          for (final LinkRefusal? refusal in <LinkRefusal?>[
            // A finding always has its figures.
            if (figures.containsKey('before')) null,
            ...LinkRefusal.values,
          ]) {
            final LinkWords words = test.words(
              _link(
                test,
                units: units,
                exposed: exposed,
                refusal: refusal,
                figures: figures,
              ),
              _names,
            );
            final String all = '${words.headline} ${words.detail}';
            expect(words.headline, isNotEmpty, reason: all);
            expect(words.detail, isNotEmpty, reason: all);
            expect(loaded.hasMatch(all), isFalse, reason: all);
            if (figures.containsKey('before') &&
                test.id == checkInBeforeUseId) {
              expect(all, contains('18:45'));
            }
            if (refusal == LinkRefusal.tooFewDays) {
              if (count.firstMatch(words.detail) case final RegExpMatch m) {
                expect(
                  int.parse(m.group(1)!),
                  lessThan(int.parse(m.group(2)!)),
                  reason: all,
                );
              }
            }
          }
        }
      }
    }
  });
}
