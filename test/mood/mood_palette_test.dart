import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/mood_palette.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/mood/mood_vocabulary.dart';

// The mood colours in every theme, in each brightness it offers: the
// contrast floors their roles promise, and a distance from every habit
// colour, since the habit hues mean habits only.

// OKLab distance under which two colours read as near the same: about two
// and a half just-noticeable differences.
const double _habitDistance = 0.06;
const double _familyDistance = 0.03;
// Washes are pale (or dark) by design, so closer, but never alike.
const double _washDistance = 0.02;

double _distance(Color a, Color b) {
  final List<double> x = moodOklab(a);
  final List<double> y = moodOklab(b);
  return math.sqrt(
    math.pow(x[0] - y[0], 2) +
        math.pow(x[1] - y[1], 2) +
        math.pow(x[2] - y[2], 2),
  );
}

Color _opaque(Color c, Color ground) =>
    c.a >= 1 ? c : Color.alphaBlend(c, ground);

void main() {
  for (final PenchantTheme theme in PenchantTheme.all) {
    for (final Brightness b in theme.brightnesses) {
      group('${theme.id} ${b.name}', () {
        final DialPalette p = theme.palette(b);
        final Map<String, MoodHue> hues = moodHuesFor(p);
        final Color bg = _opaque(p.bg, const Color(0xFF000000));
        final List<Color> grounds = <Color>[
          bg,
          _opaque(p.surface, bg),
          _opaque(p.surface2, bg),
        ];

        test('every family has colours', () {
          expect(hues.keys, <String>[
            for (final MoodFamilyDef f in moodFamilies) f.id,
          ]);
        });

        test('fills read as marks and inks as text on every ground', () {
          for (final MapEntry<String, MoodHue> e in hues.entries) {
            for (final Color g in grounds) {
              expect(
                moodContrast(e.value.fill, g),
                greaterThanOrEqualTo(3),
                reason: '${e.key} fill',
              );
              expect(
                moodContrast(e.value.ink, g),
                greaterThanOrEqualTo(4.5),
                reason: '${e.key} ink',
              );
            }
            expect(
              moodContrast(e.value.ink, e.value.wash),
              greaterThanOrEqualTo(4.5),
              reason: '${e.key} ink on wash',
            );
            expect(
              moodContrast(_opaque(p.text, grounds[1]), e.value.wash),
              greaterThanOrEqualTo(4.5),
              reason: '${e.key} text on wash',
            );
          }
        });

        test('no mood colour is near a habit colour', () {
          final List<Color> habit = <Color>[...p.data, ...p.dataInk];
          for (final MapEntry<String, MoodHue> e in hues.entries) {
            for (final Color m in <Color>[e.value.fill, e.value.ink]) {
              for (final Color h in habit) {
                expect(
                  _distance(m, _opaque(h, bg)),
                  greaterThanOrEqualTo(_habitDistance),
                  reason: '${e.key} $m near habit $h',
                );
              }
            }
          }
        });

        test('the families are told apart', () {
          final List<MapEntry<String, MoodHue>> all = hues.entries.toList();
          for (int i = 0; i < all.length; i++) {
            for (int j = i + 1; j < all.length; j++) {
              expect(
                _distance(all[i].value.fill, all[j].value.fill),
                greaterThanOrEqualTo(_familyDistance),
                reason: '${all[i].key} and ${all[j].key}',
              );
              expect(
                _distance(all[i].value.wash, all[j].value.wash),
                greaterThanOrEqualTo(_washDistance),
                reason: '${all[i].key} and ${all[j].key} washes',
              );
            }
          }
        });
      });
    }
  }

  test('the app theme carries the colours, and a bare theme falls back', () {
    final ThemeData theme = appTheme(Brightness.light, PenchantTheme.paper);
    expect(theme.extension<MoodColors>(), isNotNull);
    expect(
      theme.extension<MoodColors>()!.family('joy').fill,
      moodHuesFor(DialPalette.light)['joy']!.fill,
    );
    expect(
      MoodColors.light.family('later-family').fill,
      DialPalette.light.muted,
    );
  });
}
