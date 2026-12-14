// What the eye cannot see until the phone is warm: how many frames each
// theme draws on Today. Every theme is held to its own declared rates while
// someone is using the app, to nothing beyond what Paper draws once they
// have stopped, behind a sheet, in Low Power Mode and on a hot device, and
// to one backdrop. test/skin_perf_test.dart measures the rest by hand.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/providers/appearance_provider.dart';

import 'render_fonts.dart';
import 'skin_today.dart';

int _drawn = 0;
bool _counting = false;

// Frames the binding drew in [seconds], pumped at the display's rate.
Future<int> _frames(WidgetTester tester, int seconds) async {
  final int before = _drawn;
  for (int i = 0; i < seconds * 60; i++) {
    await tester.pump(const Duration(microseconds: 1000000 ~/ 60));
  }
  return _drawn - before;
}

Future<void> _wait(WidgetTester tester, int seconds) async {
  for (int i = 0; i < seconds * 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

SkinHostState _host(WidgetTester tester) =>
    tester.state<SkinHostState>(find.byType(SkinHost));

typedef _Counts = ({
  int used,
  int idle,
  int sheet,
  int button,
  int saving,
  int hot,
});

const int _span = 4;

// Today in [theme]: frames in [_span] seconds just after a touch, after 31 s
// without one, under an open sheet, under a sheet with a filled button on it
// (which a theme may animate), 4 s after a touch in Low Power Mode, and on a
// hot device.
Future<_Counts> _count(WidgetTester tester, PenchantTheme theme) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    ThemeChoice.key: theme.id,
  });
  final Override opened = savedThemeProvider.overrideWithValue(theme);
  Future<void> mount(SkinBudget budget) async {
    await tester.pumpWidget(const SizedBox());
    await pumpToday(tester, GlobalKey(), opened, budget: budget);
  }

  await mount(SkinBudget.normal);
  expect(
    find.byType(SkinBackdrop),
    theme.skin.backdrop == null ? findsNothing : findsOneWidget,
    reason: 'a second backdrop is painted every frame, hidden',
  );
  _host(tester).stir();
  final int used = await _frames(tester, _span);
  if (identical(theme.skin, Skin.none)) {
    expect(_host(tester).ticking, isFalse, reason: 'Paper runs no clock');
  }
  await _wait(tester, 31);
  final int idle = await _frames(tester, _span);
  expect(_host(tester).ticking, isFalse, reason: 'idle');

  _host(tester).stir();
  final NavigatorState navigator = tester.state<NavigatorState>(
    find.byType(Navigator).first,
  );
  Future<int> under(Widget child) async {
    unawaited(
      showModalBottomSheet<void>(
        context: navigator.context,
        builder: (BuildContext context) =>
            SizedBox(height: 200, child: Center(child: child)),
      ),
    );
    await _wait(tester, 2);
    _host(tester).stir();
    final int frames = await _frames(tester, _span);
    navigator.pop();
    await _wait(tester, 2);
    return frames;
  }

  final int sheet = await under(const Text('A sheet'));
  final int button = await under(
    FilledButton(onPressed: () {}, child: const Text('Done')),
  );

  await mount(SkinBudget.saving);
  _host(tester).stir();
  await _wait(tester, 4);
  final int saving = await _frames(tester, _span);

  await mount(SkinBudget.none);
  _host(tester).stir();
  await _wait(tester, 1);
  final int hot = await _frames(tester, _span);
  expect(_host(tester).ticking, isFalse, reason: 'hot');
  await tester.pumpWidget(const SizedBox());
  return (
    used: used,
    idle: idle,
    sheet: sheet,
    button: button,
    saving: saving,
    hot: hot,
  );
}

// The most a theme says anything of its own repaints in a second at rest.
int _rate(Skin skin) => <int>[
  if (skin.backdrop case final SkinLayer l when l.animated) l.fps,
  if (skin.veil case final SkinLayer l when l.animated) l.fps,
  if (skin.animatesDial || skin.animatesBeads) skin.dialFps,
  for (final SkinPart part in SkinPart.values)
    if (skin.animates(part)) skin.ambientFps(part),
].fold(0, math.max);

void main() {
  setUpAll(loadRenderFonts);

  _Counts? paper;

  for (final PenchantTheme theme in PenchantTheme.all) {
    testWidgets('${theme.id} keeps to its frame budget on Today', (
      WidgetTester tester,
    ) async {
      todayFrame(tester, theme.brightnesses.last);
      if (!_counting) {
        _counting = true;
        SchedulerBinding.instance.addPersistentFrameCallback((_) => _drawn++);
      }
      await todayAfternoon(tester, () async {
        // What the app draws by itself (the Day Dial's clock).
        final _Counts own = paper ??= await _count(tester, PenchantTheme.paper);
        if (theme.id == PenchantTheme.paper.id) {
          expect(own.used, lessThanOrEqualTo(_span + 2));
          return;
        }
        final int rate = _rate(theme.skin);
        expect(rate, lessThanOrEqualTo(30), reason: 'a rate it declares');
        final _Counts got = await _count(tester, theme);
        // Two rates that do not divide each other share frames unevenly.
        expect(
          got.used,
          lessThanOrEqualTo(own.used + (rate + 4) * _span),
          reason: 'at rest, just touched',
        );
        expect(got.idle, lessThanOrEqualTo(own.idle + 1), reason: 'idle');
        expect(got.sheet, lessThanOrEqualTo(own.sheet + 1), reason: 'sheet');
        // The button may move at its own rate; the veil and what the sheet
        // covers may not move with it.
        const SkinPart filled = SkinPart.filledButton;
        final int blink = theme.skin.animates(filled)
            ? theme.skin.ambientFps(filled)
            : 0;
        expect(
          got.button,
          lessThanOrEqualTo(own.button + 1 + blink * _span),
          reason: 'a sheet with a filled button on it',
        );
        expect(
          got.saving,
          lessThanOrEqualTo(own.saving + 1),
          reason: 'Low Power Mode, 4 s after a touch',
        );
        expect(got.hot, lessThanOrEqualTo(own.hot + 1), reason: 'hot');
      });
    });
  }
}
