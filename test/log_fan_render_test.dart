// Renders the open Log fan to PNGs under Paper (light and dark) and Terminal,
// with 0, 1, 2, 4, 5 and 7 habits (one named with an emoji), at 320 and 390 pt
// wide, at the default text size and the largest, and once with the clock
// in the hub in place of Say it. Skipped unless a directory
// is given:
//   flutter test test/log_fan_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/widgets/log_fan.dart';

import 'fakes.dart';
import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

final List<Vice> _all = <Vice>[
  fakeVice('booze', name: 'Booze'),
  fakeVice('caffeine', name: 'Caffeine'),
  fakeVice('pouch', name: 'Nicotine Pouch'),
  fakeVice('emoji', name: '🍫'),
  fakeVice('sugar', name: 'Sugar'),
  fakeVice('scroll', name: 'Doomscrolling'),
  fakeVice('late', name: 'Late nights'),
];

void main() {
  setUpAll(loadRenderFonts);

  for (final (String id, Brightness brightness) in <(String, Brightness)>[
    ('paper', Brightness.light),
    ('paper', Brightness.dark),
    ('terminal', Brightness.dark),
  ]) {
    for (final int habits in <int>[0, 1, 2, 4, 5, 7]) {
      for (final double width in <double>[320, 390]) {
        for (final (double text, bool say) in <(double, bool)>[
          (1, true),
          (3, true),
          if (habits == 4 && width == 390) (1, false),
        ]) {
          final String name =
              'fan-$id-${brightness.name}-h$habits-w${width.round()}'
              '-t${text.round()}${say ? '' : '-clock'}';
          testWidgets(
            'renders $name',
            (WidgetTester tester) => withClock(
              // The clock in the hub reads the same on every run.
              Clock.fixed(DateTime(2026, 12, 9, 15, 30)),
              () async {
                tester.view.devicePixelRatio = 3;
                tester.view.physicalSize =
                    Size(width, width < 390 ? 568 : 844) * 3;
                tester.view.padding = const FakeViewPadding(
                  top: 47 * 3,
                  bottom: 34 * 3,
                );
                tester.platformDispatcher.platformBrightnessTestValue =
                    brightness;
                tester.platformDispatcher.textScaleFactorTestValue = text;
                addTearDown(tester.view.reset);
                addTearDown(
                  tester.platformDispatcher.clearPlatformBrightnessTestValue,
                );
                addTearDown(
                  tester.platformDispatcher.clearTextScaleFactorTestValue,
                );
                final PenchantTheme theme = PenchantTheme.byId(id);
                final List<Vice> vices = _all.take(habits).toList();
                final Map<String, HabitMark> marks = habitMarks(vices);
                final GlobalKey frame = GlobalKey();
                await tester.pumpWidget(
                  RepaintBoundary(
                    key: frame,
                    child: MaterialApp(
                      debugShowCheckedModeBanner: false,
                      theme: appTheme(Brightness.light, theme),
                      darkTheme: appTheme(Brightness.dark, theme),
                      builder: (BuildContext context, Widget? child) =>
                          SkinHost(child: child!),
                      home: Scaffold(
                        body: Align(
                          alignment: const Alignment(0, 0.86),
                          child: LogButton(
                            habits: <FanHabit>[
                              for (final Vice v in vices)
                                (vice: v, mark: marks[v.id]!),
                            ],
                            onLog: (_, _) {},
                            onRecord: (_) {},
                            onFood: () {},
                            onWorkout: () {},
                            onWeight: () {},
                            onSay: say ? () {} : null,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
                await tester.pump();
                await tester.tap(find.byType(LogButton));
                for (int i = 0; i < 60; i++) {
                  await tester.pump(const Duration(milliseconds: 50));
                }
                await tester.runAsync(() async {
                  final ui.Image image =
                      await (frame.currentContext!.findRenderObject()!
                              as RenderRepaintBoundary)
                          .toImage(pixelRatio: 3);
                  final ByteData? png = await image.toByteData(
                    format: ui.ImageByteFormat.png,
                  );
                  await File(
                    '$_dir/$name.png',
                  ).writeAsBytes(png!.buffer.asUint8List());
                });
              },
            ),
            skip: _dir.isEmpty,
          );
        }
      }
    }
  }
}
