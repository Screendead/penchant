// Train's exercise figures (lib/train/figures/). Every id is pumped at several points of its loop and must paint
// without an exception. With a directory, it also writes a contact sheet of every still pose, light and dark, and a
// strip of four frames across each loop, and drift.txt: how far each hand and foot travels over the loop, for checking
// that what should be planted stays put:
//   flutter test test/train_figures_render_test.dart --dart-define=RENDER_DIR=<dir>
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/train_theme.dart';
import 'package:tracker/train/figures/exercise_figure.dart';
import 'package:tracker/train/figures/figures.dart';

import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

Widget _app(
  Brightness brightness,
  Widget child, {
  bool still = false,
  PenchantTheme theme = PenchantTheme.paper,
}) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: appTheme(brightness, theme),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: still),
    child: Scaffold(body: child),
  ),
);

Future<void> _shoot(
  WidgetTester tester,
  GlobalKey key,
  String name,
) => tester.runAsync(() async {
  final ui.Image image =
      await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary)
          .toImage(pixelRatio: 2);
  final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
  await File('$_dir/$name.png').writeAsBytes(png!.buffer.asUint8List());
});

void main() {
  testWidgets('every figure animates and paints at points across its loop', (
    WidgetTester tester,
  ) async {
    for (final String id in <String>[...figureIds, 'unknown']) {
      await tester.pumpWidget(
        _app(Brightness.light, Center(child: ExerciseFigure(figure: id))),
      );
      await tester.pump(const Duration(milliseconds: 370));
      expect(tester.takeException(), isNull, reason: id);
    }
    for (final String id in figureIds) {
      for (final double? t in <double?>[null, 0, 0.2, 0.45, 0.7, 0.95]) {
        await tester.pumpWidget(
          _app(Brightness.dark, ExerciseFigureFrame(figure: id, t: t)),
        );
        expect(tester.takeException(), isNull, reason: '$id at $t');
      }
    }
  });

  testWidgets('every figure paints in the themes that draw it themselves', (
    WidgetTester tester,
  ) async {
    for (final String theme in <String>['neon', 'terminal']) {
      for (final String id in figureIds) {
        for (final double t in <double>[0, 0.45]) {
          await tester.pumpWidget(
            _app(
              Brightness.dark,
              ExerciseFigureFrame(figure: id, t: t, width: 360),
              theme: PenchantTheme.byId(theme),
            ),
          );
          expect(tester.takeException(), isNull, reason: '$theme, $id at $t');
        }
      }
    }
  });

  testWidgets('cross-fades a change of figure, even back and forth', (
    WidgetTester tester,
  ) async {
    for (final String id in <String>['squat', 'plank', 'squat', 'run']) {
      await tester.pumpWidget(
        _app(Brightness.light, Center(child: ExerciseFigure(figure: id))),
      );
      await tester.pump(const Duration(milliseconds: 40));
      expect(tester.takeException(), isNull, reason: id);
    }
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(ExerciseFigureFrame), findsOneWidget);
  });

  testWidgets('holds still without animations', (WidgetTester tester) async {
    await tester.pumpWidget(
      _app(
        Brightness.light,
        const ExerciseFigure(figure: 'squat'),
        still: true,
      ),
    );
    expect(
      tester.widget<ExerciseFigureFrame>(find.byType(ExerciseFigureFrame)).t,
      isNull,
    );
    await tester.pumpWidget(
      _app(
        Brightness.light,
        const ExerciseFigure(figure: 'run', animate: false),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      tester.widget<ExerciseFigureFrame>(find.byType(ExerciseFigureFrame)).t,
      isNull,
    );
  });

  group('renders', () {
    setUpAll(loadRenderFonts);

    for (final Brightness brightness in Brightness.values) {
      testWidgets('the contact sheet, ${brightness.name}', (
        WidgetTester tester,
      ) async {
        const double cell = 170;
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = Size(
          cell * 6 * 2,
          205 * ((figureIds.length + 5) ~/ 6) * 2.0,
        );
        addTearDown(tester.view.reset);
        final GlobalKey key = GlobalKey();
        await tester.pumpWidget(
          _app(
            brightness,
            RepaintBoundary(
              key: key,
              child: Builder(
                builder: (BuildContext context) => ColoredBox(
                  color: Theme.of(context).colorScheme.surface,
                  child: Wrap(
                    children: <Widget>[
                      for (final String id in figureIds)
                        SizedBox(
                          width: cell,
                          height: 205,
                          child: Column(
                            children: <Widget>[
                              ExerciseFigureFrame(figure: id, size: cell),
                              Text(id),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await _shoot(tester, key, 'figures-${brightness.name}');
      }, skip: _dir.isEmpty);
    }

    // A dozen figures in every theme, as each draws them.
    for (final PenchantTheme theme in PenchantTheme.all) {
      for (final Brightness brightness in theme.brightnesses) {
        testWidgets('${theme.name}, ${brightness.name}', (
          WidgetTester tester,
        ) async {
          tester.view.devicePixelRatio = 2;
          tester.view.physicalSize = const Size(1440, 1160);
          addTearDown(tester.view.reset);
          final GlobalKey key = GlobalKey();
          await tester.pumpWidget(
            _app(
              brightness,
              RepaintBoundary(
                key: key,
                child: Builder(
                  builder: (BuildContext context) => ColoredBox(
                    color: Theme.of(context).colorScheme.surface,
                    child: Column(
                      children: <Widget>[
                        const ExerciseFigureFrame(
                          figure: 'hammock',
                          size: 190,
                          width: 720,
                        ),
                        Wrap(
                          children: <Widget>[
                            for (final String id in figureIds.skip(1).take(8))
                              ExerciseFigureFrame(
                                figure: id,
                                size: 180,
                                t: 0.45,
                                accent: TrainColors.of(
                                  context,
                                ).phase(TrainPhase.work).fill,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              theme: theme,
            ),
          );
          await _shoot(tester, key, 'theme-${theme.id}-${brightness.name}');
        }, skip: _dir.isEmpty);
      }
    }

    test('drift', () {
      final StringBuffer out = StringBuffer();
      for (final String id in figureIds) {
        final FigureDef def = figureDefs[id]!;
        final List<String> moves = <String>[];
        for (final String joint in <String>[
          'toe',
          'heel',
          'toe2',
          'heel2',
          'wrist',
          'wrist2',
        ]) {
          // The hammock's far arm is out of sight.
          if (!def.rig(0).j.containsKey(joint)) continue;
          Rect? span;
          for (int i = 0; i < 48; i++) {
            final Offset p = def.rig(i / 48)[joint];
            span =
                span?.expandToInclude(Rect.fromLTWH(p.dx, p.dy, 0, 0)) ??
                Rect.fromLTWH(p.dx, p.dy, 0, 0);
          }
          moves.add(
            '$joint ${(span!.width * 100).round()}x${(span.height * 100).round()}',
          );
        }
        out.writeln('$id: ${moves.join(', ')} (cm)');
      }
      File('$_dir/drift.txt').writeAsStringSync(out.toString());
    }, skip: _dir.isEmpty);

    for (final String id in figureIds) {
      testWidgets('frames of $id', (WidgetTester tester) async {
        const double cell = 200;
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = const Size(cell * 4 * 2, cell * 2);
        addTearDown(tester.view.reset);
        final GlobalKey key = GlobalKey();
        await tester.pumpWidget(
          _app(
            Brightness.light,
            RepaintBoundary(
              key: key,
              child: Builder(
                builder: (BuildContext context) => ColoredBox(
                  color: Theme.of(context).colorScheme.surface,
                  child: Row(
                    children: <Widget>[
                      for (final double t in <double>[0, 0.25, 0.5, 0.75])
                        ExerciseFigureFrame(figure: id, size: cell, t: t),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await _shoot(tester, key, 'frames-$id');
      }, skip: _dir.isEmpty);
    }
  });
}
