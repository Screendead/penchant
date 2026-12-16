// Train's exercise menu for the eye: every item any person can be served, its name over the still of the figure it
// is served with, grouped by kind, and the moves of each of the table's sequences in order. A name over the wrong
// drawing passes every other test, so look at these after changing the menu or a figure:
//   flutter test test/train_menu_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/figures/exercise_figure.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';

import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
const double _cell = 170;
const double _cellHeight = 232;
const int _across = 6;

typedef _Cell = ({String name, String note, String? figure});

Future<void> _sheet(
  WidgetTester tester,
  Brightness brightness,
  String file,
  List<(String, List<_Cell>)> rows,
) async {
  int lines = 0;
  for (final (String _, List<_Cell> cells) in rows) {
    lines += (cells.length + _across - 1) ~/ _across;
  }
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = Size(
    _cell * _across * 2,
    (lines * _cellHeight + rows.length * 44) * 2,
  );
  addTearDown(tester.view.reset);
  final GlobalKey key = GlobalKey();
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: appTheme(brightness),
      home: Scaffold(
        body: RepaintBoundary(
          key: key,
          child: Builder(
            builder: (BuildContext context) {
              final ThemeData theme = Theme.of(context);
              return ColoredBox(
                color: theme.colorScheme.surface,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    for (final (String title, List<_Cell> cells)
                        in rows) ...<Widget>[
                      SizedBox(
                        height: 44,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                          child: Text(title, style: theme.textTheme.titleLarge),
                        ),
                      ),
                      Wrap(
                        children: <Widget>[
                          for (final _Cell c in cells)
                            SizedBox(
                              width: _cell,
                              height: _cellHeight,
                              child: Column(
                                children: <Widget>[
                                  Text(
                                    c.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall,
                                  ),
                                  Text(
                                    c.note,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelSmall,
                                  ),
                                  ExerciseFigureFrame(
                                    figure: c.figure ?? 'generic',
                                    size: _cell - 4,
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    ),
  );
  await tester.runAsync(() async {
    final ui.Image image =
        await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary)
            .toImage(pixelRatio: 2);
    final ByteData? png = await image.toByteData(
      format: ui.ImageByteFormat.png,
    );
    await Directory(_dir).create(recursive: true);
    await File('$_dir/$file.png').writeAsBytes(png!.buffer.asUint8List());
  });
}

void main() {
  group('renders', () {
    setUpAll(loadRenderFonts);

    // Every item of every person's menu: the fullest kit, under each
    // activity.
    final Map<String, MenuItem> items = <String, MenuItem>{
      for (final CardioActivity cardio in CardioActivity.values)
        ...coachMenu(Equipment.values.toSet(), cardio: cardio).items,
    };
    final CoachMenu menu = CoachMenu(items.values);

    _Cell served(MenuItem item) {
      final Block b = blockForStep(
        item.variantClass == VariantClass.strength
            ? StepSpec(variant: item.id, sets: 2, reps: '8–12')
            : StepSpec(variant: item.id, seconds: 20),
        menu,
      );
      return (
        name: item.name,
        note: '${item.id} · ${b.figure}',
        figure: b.figure,
      );
    }

    List<_Cell> where(bool Function(MenuItem item) test) => <_Cell>[
      for (final MenuItem item in items.values)
        if (test(item)) served(item),
    ];

    List<_Cell> movesOf(Block b) => <_Cell>[
      for (final BlockMove m in b.moves)
        (
          name: m.name,
          note: '${m.variant} · ${m.duration.inSeconds} s',
          figure: m.figure,
        ),
    ];

    final List<(String, List<_Cell>)> strength = <(String, List<_Cell>)>[
      (
        'Strength: the table',
        where(
          (MenuItem i) =>
              i.variantClass == VariantClass.strength &&
              homeVariant(i.id) == null &&
              gymVariant(i.id) == null,
        ),
      ),
      (
        'Strength: home accessories',
        where((MenuItem i) => homeVariant(i.id) != null),
      ),
      ('Strength: the gym', where((MenuItem i) => gymVariant(i.id) != null)),
    ];
    final List<(String, List<_Cell>)> timed = <(String, List<_Cell>)>[
      ('Cardio', where((MenuItem i) => i.variantClass == VariantClass.cardio)),
      (
        'Breathing, warm-up, mobility and stretching',
        where((MenuItem i) => i.variantClass == VariantClass.mobility),
      ),
    ];
    final List<(String, List<_Cell>)> sequences = <(String, List<_Cell>)>[
      for (final SessionPlan plan in weekSessions(
        7,
        equipment: const <Equipment>{},
        cardio: CardioActivity.walking,
      ))
        if (plan.kind == SessionKind.strength)
          ('${plan.title}: warm-up', movesOf(plan.warmup.single)),
      (
        'Breathe and stretch',
        movesOf(
          weekSessions(
            1,
            equipment: const <Equipment>{},
            cardio: CardioActivity.walking,
          ).first.groups.single.blocks.single,
        ),
      ),
      for (final String id in <String>['warm-up', 'mobility', 'stretch'])
        (
          'A coach’s $id step of 5 minutes, no moves given',
          movesOf(blockForStep(StepSpec(variant: id, seconds: 300), menu)),
        ),
    ];

    for (final Brightness brightness in Brightness.values) {
      testWidgets('the menu, ${brightness.name}', (WidgetTester tester) async {
        await _sheet(
          tester,
          brightness,
          'menu-strength-${brightness.name}',
          strength,
        );
        await _sheet(
          tester,
          brightness,
          'menu-timed-${brightness.name}',
          timed,
        );
        await _sheet(
          tester,
          brightness,
          'menu-sequences-${brightness.name}',
          sequences,
        );
      }, skip: _dir.isEmpty);
    }
  });
}
