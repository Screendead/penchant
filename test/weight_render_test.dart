// Renders the weight page, its card on Progress and the weigh-in sheet to
// PNGs on invented data, 390x844 in light and dark, and at full height where
// they scroll. Skipped unless a directory is given:
//   flutter test test/weight_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/body/body_health.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_sheet.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/body/weight_page.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/model.dart';

import 'fakes.dart';
import 'insights_harness.dart' show FixedToday;
import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

final DateTime _now = DateTime(2026, 12, 9, 20);
final DateTime _today = startOfDay(_now);

// Six months of weigh-ins, most Mondays and some days between, coming down
// from 86 kg with a scale's day-to-day noise; the latest four with a tape.
List<LoggedWeighIn> _weighIns() {
  final math.Random noise = math.Random(4);
  final List<LoggedWeighIn> out = <LoggedWeighIn>[];
  for (int d = 180; d >= 0; d--) {
    final DateTime day = addDays(_today, -d);
    if (day.weekday != DateTime.monday && noise.nextDouble() > 0.18) continue;
    final DateTime at = DateTime(day.year, day.month, day.day, 7, 40);
    final double kg = 86 - 4 * (180 - d) / 180 + (noise.nextDouble() - 0.5);
    final bool tape = d < 28 && day.weekday == DateTime.monday;
    out.add(
      LoggedWeighIn(
        WeighIn(
          at: at,
          kg: boundedKg(kg)!,
          waistCm: tape ? 92 - (28 - d) / 10 : null,
          neckCm: tape ? 39 : null,
        ),
        id: 'w$d',
        createdAt: at,
      ),
    );
  }
  return newestFirst(out);
}

BodyHealth _health() => BodyHealth(
  kg: <DateTime, double>{
    for (int d = 3; d < 60; d += 9) addDays(_today, -d): 83 + d / 40,
  },
  fatPct: <DateTime, double>{addDays(_today, -3): 21.4},
);

CoachState _coach({required String sex}) => CoachState(
  intake: IntakeState(
    answers: <String, IntakeAnswer>{
      sexId: IntakeAnswer(at: _today, choices: <String>[sex]),
      'body.height': IntakeAnswer(at: _today, number: 180),
    },
  ),
);

List<Override> _overrides({
  List<LoggedWeighIn>? weighIns,
  BodyHealth? health,
  String sex = sexMale,
}) => <Override>[
  userProvider.overrideWith((ref) => Stream<FakeUser>.value(FakeUser('u'))),
  todayProvider.overrideWith(() => FixedToday(_today)),
  trainingProfileProvider.overrideWithValue(
    AsyncData<TrainingProfile?>(
      TrainingProfile(weekSetAt: _today, startedOn: _today, birthYear: 1988),
    ),
  ),
  weighInsProvider.overrideWithValue(
    AsyncData<List<LoggedWeighIn>>(weighIns ?? _weighIns()),
  ),
  bodyHealthProvider.overrideWith((ref) async => health ?? _health()),
  coachStateProvider.overrideWithValue(
    AsyncData<CoachState?>(_coach(sex: sex)),
  ),
];

class _Scene {
  const _Scene(this.build, {this.overrides, this.act});

  final Widget Function() build;
  final List<Override> Function()? overrides;
  final Future<void> Function(WidgetTester tester)? act;
}

class _SheetGround extends StatelessWidget {
  const _SheetGround(this.sheet);

  final Widget sheet;

  @override
  Widget build(BuildContext context) => Material(
    color: DialColors.of(context).scrim,
    child: Align(
      alignment: Alignment.bottomCenter,
      child: SingleChildScrollView(child: sheet),
    ),
  );
}

final Map<String, _Scene> _scenes = <String, _Scene>{
  'weight': _Scene(() => WeightPage(today: _today)),
  'weight-year': _Scene(
    () => WeightPage(today: _today),
    act: (WidgetTester t) async {
      await t.tap(find.text(WeightRange.year.label));
      await t.pump(const Duration(seconds: 1));
    },
  ),
  'weight-empty': _Scene(
    () => WeightPage(today: _today),
    overrides: () =>
        _overrides(weighIns: const <LoggedWeighIn>[], health: BodyHealth.none),
  ),
  'weight-card': _Scene(
    () => Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(DialSpace.gutter),
        child: WeightCard(today: _today),
      ),
    ),
  ),
  'weigh-in-sheet': _Scene(
    () => const _SheetGround(WeighInSheet()),
    overrides: () => _overrides(sex: sexFemale),
    act: (WidgetTester t) async {
      await t.tap(find.byType(Switch).first);
      await t.pump(const Duration(milliseconds: 400));
    },
  ),
  'weigh-in-edit': _Scene(
    () => _SheetGround(WeighInSheet(editing: _weighIns().first)),
  ),
};

void main() {
  setUpAll(loadRenderFonts);

  for (final MapEntry<String, _Scene> scene in _scenes.entries) {
    for (final (String look, Brightness brightness) in <(String, Brightness)>[
      ('light', Brightness.light),
      ('dark', Brightness.dark),
    ]) {
      testWidgets('weight, ${scene.key}, $look', (WidgetTester tester) async {
        const Size size = Size(390, 844);
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = size * 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        final GlobalKey frame = GlobalKey();

        Future<void> shoot(String name) => tester.runAsync(() async {
          final ui.Image image =
              await (frame.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          final File file = File('$_dir/$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(png!.buffer.asUint8List());
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: scene.value.overrides?.call() ?? _overrides(),
            child: RepaintBoundary(
              key: frame,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: appTheme(Brightness.light),
                darkTheme: appTheme(Brightness.dark),
                home: scene.value.build(),
              ),
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        // A data change starts the chart's morph on the frame after it.
        await tester.pump(const Duration(seconds: 2));
        await tester.pump(const Duration(seconds: 2));
        await scene.value.act?.call(tester);
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);
        await shoot('${scene.key}-$look');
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
          await tester.pump(const Duration(seconds: 1));
          await shoot('${scene.key}-$look-full');
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        debugDefaultTargetPlatformOverride = null;
      }, skip: _dir.isEmpty);
    }
  }
}
