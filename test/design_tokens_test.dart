import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';

import 'palette_names.dart';

// The Dart tokens against what they mirror: the colours against the design
// system's tokens.json, the rest against lib/design/tokens.json.
final Map<String, dynamic> _json =
    jsonDecode(File('lib/design/tokens.json').readAsStringSync())
        as Map<String, dynamic>;

final Map<String, dynamic> _system =
    jsonDecode(
          File(
            'docs/design-system/day-dial/project/tokens.json',
          ).readAsStringSync(),
        )
        as Map<String, dynamic>;

// The system's colours for one theme, by token name.
Map<String, Color> _systemColours(String theme) => <String, Color>{
  for (final dynamic token
      in (_system['color'] as Map<String, dynamic>)['tokens'] as List<dynamic>)
    (token as Map<String, dynamic>)['name'] as String: hexColor(
      (token['value'] as Map<String, dynamic>)[theme] as String,
    ),
};

void main() {
  for (final (String name, DialPalette palette, BeadTreatment bead) in [
    ('light', DialPalette.light, BeadTreatment.light),
    ('dark', DialPalette.dark, BeadTreatment.dark),
  ]) {
    test('the $name palette matches the design system', () {
      final Map<String, Color> system = _systemColours(name);
      final Map<String, Color> dart = paletteByName(palette);
      expect(dart.keys.toSet(), system.keys.toSet());
      for (final MapEntry<String, Color> entry in dart.entries) {
        expect(entry.value, system[entry.key], reason: '$name ${entry.key}');
      }
    });

    test('lib/design/tokens.json carries the system\'s $name colours', () {
      final Map<String, Color> system = _systemColours(name);
      final Map<String, dynamic> app =
          (_json['color'] as Map<String, dynamic>)[name]
              as Map<String, dynamic>;
      expect(system.keys, containsAll(app.keys));
      for (final MapEntry<String, dynamic> entry in app.entries) {
        expect(
          hexColor(entry.value as String),
          system[entry.key],
          reason: '$name ${entry.key}',
        );
      }
    });

    test('the $name bead treatment matches its rim and glow colours', () {
      for (int i = 0; i < 5; i++) {
        final Color rim = palette.dataRim[i];
        final Color glow = palette.dataGlow[i];
        if (bead.rimAlpha > 0) {
          expect(
            rim.withValues(alpha: 1),
            palette.dataInk[i].withValues(alpha: 1),
          );
        }
        if (bead.glowAlpha > 0) {
          expect(
            glow.withValues(alpha: 1),
            palette.data[i].withValues(alpha: 1),
          );
        }
        expect(
          rim.a,
          closeTo(bead.rimAlpha, 0.5 / 255),
          reason: 'data${i + 1}Rim',
        );
        expect(
          glow.a,
          closeTo(bead.glowAlpha, 0.5 / 255),
          reason: 'data${i + 1}Glow',
        );
      }
    });
  }

  test('the type scale matches tokens.json', () {
    final Map<String, dynamic> type = _json['type'] as Map<String, dynamic>;
    final Map<String, dynamic> families =
        type['families'] as Map<String, dynamic>;
    final Map<String, TextStyle> dart = <String, TextStyle>{
      'displayXL': DialTypeScale.displayXL,
      'displayL': DialTypeScale.displayL,
      'displayM': DialTypeScale.displayM,
      'dialNumeral': DialTypeScale.dialNumeral,
      'bodyL': DialTypeScale.bodyL,
      'body': DialTypeScale.body,
      'bodyS': DialTypeScale.bodyS,
      'label': DialTypeScale.label,
      'monoXL': DialTypeScale.monoXL,
      'monoL': DialTypeScale.monoL,
      'monoM': DialTypeScale.monoM,
      'monoS': DialTypeScale.monoS,
      'dialTime': DialTypeScale.dialTime,
    };
    final Map<String, dynamic> scale = type['scale'] as Map<String, dynamic>;
    expect(dart.keys.toSet(), scale.keys.toSet());
    for (final MapEntry<String, TextStyle> entry in dart.entries) {
      final Map<String, dynamic> spec =
          scale[entry.key] as Map<String, dynamic>;
      final TextStyle style = entry.value;
      expect(style.fontFamily, families[spec['family']], reason: entry.key);
      expect(style.fontWeight!.value, spec['weight'], reason: entry.key);
      expect(style.fontSize, spec['size'], reason: entry.key);
      expect(
        style.fontSize! * style.height!,
        closeTo((spec['line'] as num).toDouble(), 1e-9),
        reason: entry.key,
      );
      expect(style.letterSpacing, spec['tracking'] ?? 0, reason: entry.key);
      expect(
        style.fontFeatures,
        contains(const FontFeature.tabularFigures()),
        reason: entry.key,
      );
    }
  });

  test('spacing, radii and durations match tokens.json', () {
    expect(<String, double>{
      'xxs': DialSpace.xxs,
      'xs': DialSpace.xs,
      's': DialSpace.s,
      'm': DialSpace.m,
      'l': DialSpace.l,
      'xl': DialSpace.xl,
      'xxl': DialSpace.xxl,
      'xxxl': DialSpace.xxxl,
      'gutter': DialSpace.gutter,
    }, _json['space']);
    expect(<String, double>{
      'card': DialRadius.card,
      'sheet': DialRadius.sheet,
      'tile': DialRadius.tile,
      'pill': DialRadius.pill,
      'input': DialRadius.input,
      'iconTile': DialRadius.iconTile,
    }, _json['radius']);

    final Map<String, dynamic> size = _json['size'] as Map<String, dynamic>;
    expect(DialSize.logButton, size['logButton']);
    expect(DialSize.circleButton, size['circleButton']);
    expect(DialSize.pillHeight, size['pillHeight']);
    expect(DialSize.chipHeight, size['chipHeight']);
    expect(DialSize.tallyRow, size['tallyRow']);
    expect(
      DialSize.dialDiameter,
      (size['dial'] as Map<String, dynamic>)['diameter'],
    );

    final Map<String, dynamic> motion = _json['motion'] as Map<String, dynamic>;
    expect(<String, int>{
      'beadTravel': DialMotion.beadTravel.inMilliseconds,
      'landingRipple': DialMotion.landingRipple.inMilliseconds,
      'tallyRoll': DialMotion.tallyRoll.inMilliseconds,
      'dayContract': DialMotion.dayContract.inMilliseconds,
      'daySweep': DialMotion.daySweep.inMilliseconds,
      'cleanDayGlow': DialMotion.cleanDayGlow.inMilliseconds,
      'fadeThrough': DialMotion.fadeThrough.inMilliseconds,
      'containerTransform': DialMotion.containerTransform.inMilliseconds,
      'chartMorph': DialMotion.chartMorph.inMilliseconds,
      'pendingFill': DialMotion.pendingFill.inMilliseconds,
      'pendingRotation': DialMotion.pendingRotation.inMilliseconds,
      'bannerDrop': DialMotion.bannerDrop.inMilliseconds,
      'fanStagger': DialMotion.fanStagger.inMilliseconds,
      'fanClose': DialMotion.fanClose.inMilliseconds,
      'holdForAmount': DialMotion.holdForAmount.inMilliseconds,
      'undoWindow': DialMotion.undoWindow.inMilliseconds,
      'reducedFade': DialMotion.reducedFade.inMilliseconds,
    }, motion['duration']);

    final Map<String, dynamic> curves =
        motion['curves'] as Map<String, dynamic>;
    expect(curves['travel'], 'Curves.easeInOutCubic');
    expect(DialMotion.travel, Curves.easeInOutCubic);
    expect(curves['exit'], 'Curves.easeInCubic');
    expect(DialMotion.exit, Curves.easeInCubic);
    expect(curves['enter'], 'Curves.easeOutCubic');
    expect(DialMotion.enter, Curves.easeOutCubic);
    expect(
      curves['landing'],
      'SpringDescription(mass: 1, stiffness: 220, damping: 22)',
    );
    expect(DialMotion.landing.mass, 1);
    expect(DialMotion.landing.stiffness, 220);
    expect(DialMotion.landing.damping, 22);
  });

  group('themes', () {
    final Map<String, dynamic> themes = _json['themes'] as Map<String, dynamic>;

    test('tokens.json lists every theme but Paper, the system\'s own', () {
      expect(themes.keys.toSet().difference(<String>{'principle'}), <String>{
        for (final PenchantTheme t in PenchantTheme.all)
          if (t.id != PenchantTheme.paper.id) t.id,
      });
      expect(PenchantTheme.all.first, PenchantTheme.paper);
      expect(
        PenchantTheme.all.map((PenchantTheme t) => t.id).toSet().length,
        PenchantTheme.all.length,
      );
    });

    for (final PenchantTheme theme in PenchantTheme.all) {
      if (theme.id == PenchantTheme.paper.id) continue;
      for (final Brightness b in Brightness.values) {
        test('${theme.name} ${b.name} matches tokens.json', () {
          final Map<String, dynamic> json =
              (themes[theme.id] as Map<String, dynamic>)[b.name]
                  as Map<String, dynamic>;
          final DialPalette p = theme.palette(b);
          final DialPalette paper = PenchantTheme.paper.palette(b);
          // Rims and glows follow the bead treatment, so tokens.json leaves
          // them out, as it does Paper's.
          final Map<String, Color> dart = <String, Color>{
            for (final MapEntry<String, Color> e in paletteByName(p).entries)
              if (!e.key.endsWith('Rim') && !e.key.endsWith('Glow'))
                e.key: e.value,
          };
          expect(dart.keys.toSet(), json.keys.toSet());
          for (int i = 0; i < 5; i++) {
            expect(p.dataRim[i].a, paper.dataRim[i].a);
            expect(p.dataGlow[i].a, paper.dataGlow[i].a);
            if (p.dataRim[i].a > 0) {
              expect(p.dataRim[i].withValues(alpha: 1), p.dataInk[i]);
            }
            if (p.dataGlow[i].a > 0) {
              expect(p.dataGlow[i].withValues(alpha: 1), p.data[i]);
            }
          }
          for (final MapEntry<String, Color> entry in dart.entries) {
            expect(
              entry.value,
              hexColor(json[entry.key] as String),
              reason: '${theme.id} ${b.name} ${entry.key}',
            );
          }
          expect(theme.palette(b).brightness, b);
        });
      }
    }

    test('an unknown theme id is Paper', () {
      expect(PenchantTheme.byId('aurora'), PenchantTheme.paper);
      expect(PenchantTheme.byId(null), PenchantTheme.paper);
      expect(PenchantTheme.byId('midwinter'), PenchantTheme.midwinter);
    });
  });

  group('Train', () {
    final Map<String, dynamic> train = _json['train'] as Map<String, dynamic>;

    Map<String, Color> byName(TrainPalette p) => <String, Color>{
      for (final (String name, TrainHue hue) in <(String, TrainHue)>[
        ('dusk', p.dusk),
        ('tide', p.tide),
        ('leaf', p.leaf),
        ('sun', p.sun),
        ('flare', p.flare),
      ]) ...<String, Color>{
        name: hue.fill,
        '${name}Ink': hue.ink,
        '${name}Wash': hue.wash,
      },
      'onFill': p.onFill,
    };

    double luminance(Color c) {
      double linear(double s) => s <= 0.04045
          ? s / 12.92
          : math.pow((s + 0.055) / 1.055, 2.4).toDouble();
      return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b);
    }

    double contrast(Color a, Color b) {
      final double la = luminance(a);
      final double lb = luminance(b);
      return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
    }

    for (final (String name, TrainPalette palette, DialPalette base) in [
      ('light', TrainPalette.light, DialPalette.light),
      ('dark', TrainPalette.dark, DialPalette.dark),
    ]) {
      test('the $name hues match tokens.json', () {
        final Map<String, dynamic> json =
            (train['color'] as Map<String, dynamic>)[name]
                as Map<String, dynamic>;
        final Map<String, Color> dart = byName(palette);
        expect(dart.keys.toSet(), json.keys.toSet());
        for (final MapEntry<String, Color> entry in dart.entries) {
          expect(
            entry.value,
            hexColor(json[entry.key] as String),
            reason: '$name ${entry.key}',
          );
        }
      });

      test('no $name hue is a habit colour', () {
        final Set<Color> habits = <Color>{...base.data, ...base.dataInk};
        for (final MapEntry<String, Color> entry in byName(palette).entries) {
          expect(habits, isNot(contains(entry.value)), reason: entry.key);
        }
      });
    }

    for (final PenchantTheme theme in PenchantTheme.all) {
      for (final Brightness b in Brightness.values) {
        final String name = '${theme.name} ${b.name}';
        final TrainPalette palette = theme.train(b);
        final DialPalette base = theme.palette(b);
        test('the $name hues hold their contrast floors', () {
          for (final TrainHue hue in palette.hues) {
            for (final Color ground in <Color>[base.bg, base.surface]) {
              expect(contrast(hue.fill, ground), greaterThanOrEqualTo(3));
            }
            expect(
              contrast(palette.onFill, hue.fill),
              greaterThanOrEqualTo(4.5),
            );
            for (final Color ground in <Color>[
              base.bg,
              base.surface,
              base.surface2,
              hue.wash,
            ]) {
              expect(contrast(hue.ink, ground), greaterThanOrEqualTo(4.5));
            }
            expect(contrast(base.text, hue.wash), greaterThanOrEqualTo(4.5));
          }
        });
      }
    }

    test('numerals, the eyebrow and durations match tokens.json', () {
      final Map<String, dynamic> type = train['type'] as Map<String, dynamic>;
      final Map<String, dynamic> families =
          (_json['type'] as Map<String, dynamic>)['families']
              as Map<String, dynamic>;
      final Map<String, TextStyle> dart = <String, TextStyle>{
        'numeralXL': TrainTypeScale.numeralXL,
        'numeralL': TrainTypeScale.numeralL,
        'numeralM': TrainTypeScale.numeralM,
        'eyebrow': TrainTypeScale.eyebrow,
      };
      expect(<String>{...dart.keys, 'numerals', 'scaling'}, type.keys.toSet());
      for (final MapEntry<String, TextStyle> entry in dart.entries) {
        final Map<String, dynamic> spec =
            type[entry.key] as Map<String, dynamic>;
        final TextStyle style = entry.value;
        expect(style.fontFamily, families[spec['family']], reason: entry.key);
        expect(style.fontWeight!.value, spec['weight'], reason: entry.key);
        expect(style.fontSize, spec['size'], reason: entry.key);
        expect(
          style.fontSize! * style.height!,
          closeTo((spec['line'] as num).toDouble(), 1e-9),
          reason: entry.key,
        );
        expect(style.letterSpacing, spec['tracking'], reason: entry.key);
      }

      expect(<String, int>{
        'press': TrainMotion.press.inMilliseconds,
        'chipSelect': TrainMotion.chipSelect.inMilliseconds,
        'stepperSnap': TrainMotion.stepperSnap.inMilliseconds,
        'inboxResolve': TrainMotion.inboxResolve.inMilliseconds,
        'stepChange': TrainMotion.stepChange.inMilliseconds,
        'setDone': TrainMotion.setDone.inMilliseconds,
        'targetReached': TrainMotion.targetReached.inMilliseconds,
        'lastThree': TrainMotion.lastThree.inMilliseconds,
        'restBreath': TrainMotion.restBreath.inMilliseconds,
        'liveDot': TrainMotion.liveDot.inMilliseconds,
        'countUp': TrainMotion.countUp.inMilliseconds,
        'graphDraw': TrainMotion.graphDraw.inMilliseconds,
        'complete': TrainMotion.complete.inMilliseconds,
      }, (train['motion'] as Map<String, dynamic>)['duration']);
    });
  });

  test('the bundled fonts are the families the tokens name', () {
    final String pubspec = File('pubspec.yaml').readAsStringSync();
    for (final String family in <String>[
      DialFonts.display,
      DialFonts.text,
      DialFonts.mono,
    ]) {
      expect(pubspec, contains('- family: $family'));
      final String file = family.replaceAll(' ', '');
      expect(File('assets/fonts/$file-Variable.ttf').existsSync(), isTrue);
    }
    expect(
      File('assets/fonts/OFL.txt').readAsStringSync(),
      contains('SIL OPEN FONT LICENSE Version 1.1'),
    );
  });
}
