// Train 2 as designed: every screen drawn as a still mock from the kit in lib/train/ui/ and invented data, at
// 390x844 in light and dark, the dense ones again at twice the text size, and one wide Mac frame. A screen that
// scrolls is also written at its full height (-full). The next wave builds the real screens to these pictures.
// Skipped unless a directory is given:
//   flutter test test/train_design_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/app_theme.dart';

import 'render_fonts.dart';
import 'train_design/mock_after.dart';
import 'train_design/mock_places.dart';
import 'train_design/mock_player.dart';
import 'train_design/mock_session.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

class _Mock {
  const _Mock(
    this.build, {
    this.large = false,
    this.size = const Size(390, 844),
  });

  final Widget Function() build;
  // Also rendered at twice the text size.
  final bool large;
  final Size size;
}

final Map<String, _Mock> _mocks = <String, _Mock>{
  'today': _Mock(MockToday.new, large: true),
  'today-done': _Mock(MockTodayDone.new),
  'today-wide': _Mock(MockToday.new, size: const Size(1280, 800)),
  'plan': _Mock(MockPlan.new),
  'progress': _Mock(MockProgress.new),
  'player-set': _Mock(MockPlayerSet.new, large: true),
  'player-moves': _Mock(MockPlayerMoves.new),
  'player-rest': _Mock(MockPlayerRest.new),
  'player-heart': _Mock(MockPlayerHeart.new),
  'player-wide': _Mock(MockPlayerSet.new, size: const Size(1280, 800)),
  'set-fix': _Mock(MockSetFix.new),
  'breach-asking': _Mock(() => const MockBreach(MockBreachStage.asking)),
  'breach-verdict': _Mock(
    () => const MockBreach(MockBreachStage.verdict),
    large: true,
  ),
  'breach-stop': _Mock(() => const MockBreach(MockBreachStage.stop)),
  'detail': _Mock(MockDetail.new, large: true),
  'debrief-done': _Mock(MockDebriefDone.new),
  'debrief-feedback': _Mock(MockDebriefFeedback.new, large: true),
  'debrief-coach': _Mock(MockDebriefCoach.new),
  'loads-plates': _Mock(MockLoadsPlates.new, large: true),
  'loads-list': _Mock(MockLoadsList.new),
  'settings': _Mock(MockSettings.new),
  'settings-kit': _Mock(MockSettingsKit.new),
};

void main() {
  setUpAll(loadRenderFonts);

  for (final MapEntry<String, _Mock> mock in _mocks.entries) {
    for (final (String look, Brightness brightness, double textScale)
        in <(String, Brightness, double)>[
          ('light', Brightness.light, 1),
          ('dark', Brightness.dark, 1),
          if (mock.value.large) ('large', Brightness.light, 2),
        ]) {
      testWidgets('Train 2 mock, ${mock.key}, $look', (
        WidgetTester tester,
      ) async {
        final Size size = mock.value.size;
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = size * 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final GlobalKey frame = GlobalKey();

        Future<void> shoot(String name) => tester.runAsync(() async {
          final ui.Image image =
              await (frame.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          final File file = File('$_dir/train2-$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(png!.buffer.asUint8List());
        });

        await tester.pumpWidget(
          RepaintBoundary(
            key: frame,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: appTheme(Brightness.light),
              darkTheme: appTheme(Brightness.dark),
              home: mock.value.build(),
            ),
          ),
        );
        // Lets every one-shot animation finish; loops are given a fixed t.
        await tester.pump(const Duration(seconds: 2));
        // The large look is for what the text does, so it is the whole page.
        if (textScale == 1) {
          await shoot('${mock.key}-$look');
        }

        final Iterable<ScrollableState> scrolls = tester
            .stateList<ScrollableState>(find.byType(Scrollable))
            .where(
              (ScrollableState s) =>
                  s.position.axis == Axis.vertical &&
                  s.position.maxScrollExtent > 0,
            );
        if (scrolls.isNotEmpty) {
          final double extra = scrolls.first.position.maxScrollExtent;
          tester.view.physicalSize = Size(size.width, size.height + extra) * 2;
          await tester.pump(const Duration(milliseconds: 500));
          await shoot(
            textScale == 1 ? '${mock.key}-$look-full' : '${mock.key}-$look',
          );
        } else if (textScale != 1) {
          await shoot('${mock.key}-$look');
        }
        await tester.pumpWidget(const SizedBox.shrink());
      }, skip: _dir.isEmpty);
    }
  }
}
