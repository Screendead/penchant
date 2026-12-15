import 'dart:async';
import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/fan_layout.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/widgets/log_fan.dart';

import 'fakes.dart';

// What the eye cannot see: that a theme's motion costs nothing when it
// should not run. Paper owns no ticker at all, and a skin's stop under
// reduce motion, off screen and in the background.

int _presses = 0;

Widget _app(
  PenchantTheme theme, {
  bool still = false,
  bool shown = true,
  SkinBudget budget = SkinBudget.normal,
}) => MaterialApp(
  // One ThemeData a theme, or rebuilding the app would cross-fade to an
  // equal one and schedule frames of its own.
  theme: _data.putIfAbsent(theme.id, () => appTheme(Brightness.dark, theme)),
  builder: (BuildContext context, Widget? child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: still),
    // The route off screen takes its backdrop with it.
    child: SkinHost(
      launch: true,
      budget: budget,
      child: TickerMode(enabled: shown, child: child!),
    ),
  ),
  home: Scaffold(
    body: Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          FilledButton(onPressed: () => _presses++, child: const Text('Save')),
          TrainButton(label: 'Start', onPressed: () => _presses++),
        ],
      ),
    ),
  ),
);

final Map<String, ThemeData> _data = <String, ThemeData>{};

int _scheduled() => SchedulerBinding.instance.transientCallbackCount;

SkinHostState _host(WidgetTester tester) =>
    tester.state<SkinHostState>(find.byType(SkinHost));

// The host steps at most 50 ms a tick, so time passes in frames.
Future<void> _run(WidgetTester tester, int seconds) async {
  for (int i = 0; i < seconds * 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('Paper schedules no frame, at rest or pressed', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app(PenchantTheme.paper));
    await tester.pump(const Duration(seconds: 1));
    expect(_scheduled(), 0);
    expect(_host(tester).ticking, isFalse);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(_host(tester).ticking, isFalse);
    expect(_host(tester).liveParticles, 0);
  });

  testWidgets('a skin moves nothing under reduce motion', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app(PenchantTheme.midwinter, still: true));
    await tester.pump(const Duration(seconds: 1));
    expect(_scheduled(), 0);
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(_host(tester).liveParticles, 0);
    await tester.pumpAndSettle();
    expect(_scheduled(), 0);
  });

  testWidgets('a skin stops off screen and in the background', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app(PenchantTheme.midwinter));
    await _run(tester, 8);
    expect(_host(tester).liveParticles, 0);
    expect(_host(tester).ticking, isTrue);

    // Its place hidden: the backdrop stops, and with it the one ticker.
    await tester.pumpWidget(_app(PenchantTheme.midwinter, shown: false));
    await tester.pump();
    expect(_host(tester).ticking, isFalse);
    expect(_scheduled(), 0);

    await tester.pumpWidget(_app(PenchantTheme.midwinter));
    await tester.pump();
    expect(_host(tester).ticking, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(_host(tester).ticking, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(_host(tester).ticking, isTrue);

    // A press throws particles and still reaches the button, the first
    // time as every time; they fall away and the pool empties.
    _presses = 0;
    // A frame passes between finger down and up, as on a device: a press
    // that rebuilt the control into a new shape would lose the tap.
    for (final String label in <String>['Start', 'Save']) {
      final TestGesture finger = await tester.startGesture(
        tester.getCenter(find.text(label)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await finger.up();
    }
    await tester.pump(const Duration(milliseconds: 300));
    expect(_presses, 2);
    expect(_host(tester).liveParticles, greaterThan(0));
    await _run(tester, 8);
    expect(_host(tester).liveParticles, 0);
  });

  testWidgets('ambient motion draws no frame the display asks for, slows '
      'when nobody touches the app, then stops and holds its time', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app(PenchantTheme.midwinter));
    await _run(tester, 8);
    // The snow falls on a timer: no ticker, so nothing is drawn between
    // its frames.
    expect(_host(tester).ticking, isTrue);
    expect(_scheduled(), 0);
    int fired = 0;
    void count() => fired++;
    _host(tester).ambientFrame.addListener(count);
    _host(tester).stir();
    await _run(tester, 2);
    final int awake = fired;
    expect(awake, inInclusiveRange(40, 50), reason: '24 a second');
    await _run(tester, 10);
    fired = 0;
    await _run(tester, 2);
    expect(fired, inInclusiveRange(14, 18), reason: '8 a second from 10 s');
    await _run(tester, 20);
    expect(_host(tester).ticking, isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);
    final double held = _host(tester).time;
    fired = 0;
    await _run(tester, 5);
    expect(fired, 0);
    expect(_host(tester).time, held);

    // A touch anywhere, taken by nothing, starts it again where it was.
    await tester.tapAt(const Offset(5, 5));
    await tester.pump(const Duration(milliseconds: 50));
    expect(_host(tester).ticking, isTrue);
    expect(_host(tester).time, lessThan(held + 0.2));
    _host(tester).ambientFrame.removeListener(count);
  });

  testWidgets('ambient motion follows the device: slower and soon at rest '
      'in Low Power Mode, none on a hot device, presses kept', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _app(PenchantTheme.midwinter, budget: SkinBudget.saving),
    );
    await _run(tester, 1);
    expect(_host(tester).liveParticles, greaterThan(0));
    int fired = 0;
    void count() => fired++;
    _host(tester).ambientFrame.addListener(count);
    _host(tester).stir();
    await _run(tester, 2);
    expect(fired, inInclusiveRange(18, 22), reason: '10 a second');
    await _run(tester, 8);
    expect(_host(tester).ticking, isFalse);

    await tester.pumpWidget(
      _app(PenchantTheme.midwinter, budget: SkinBudget.none),
    );
    await tester.pump();
    fired = 0;
    _presses = 0;
    await tester.tap(find.text('Save'));
    await _run(tester, 1);
    expect(_presses, 1);
    expect(fired, 0);
    expect(_host(tester).liveParticles, 0);
    expect(_host(tester).ticking, isFalse);
    _host(tester).ambientFrame.removeListener(count);
    await tester.pumpAndSettle();
  });

  testWidgets('nothing ambient moves behind a sheet', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app(PenchantTheme.midwinter));
    await _run(tester, 8);
    expect(_host(tester).ticking, isTrue);
    unawaited(
      showModalBottomSheet<void>(
        context: tester.element(find.text('Save')),
        builder: (BuildContext context) => const SizedBox(height: 120),
      ),
    );
    await _run(tester, 2);
    expect(_host(tester).ticking, isFalse);
    expect(tester.binding.hasScheduledFrame, isFalse);
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await _run(tester, 1);
    expect(_host(tester).ticking, isTrue);
  });

  testWidgets('a skin\'s faces reach styles read straight from the type '
      'scale, and leave with it', (WidgetTester tester) async {
    Widget app(PenchantTheme theme) => MaterialApp(
      theme: _data.putIfAbsent(
        theme.id,
        () => appTheme(Brightness.dark, theme),
      ),
      builder: (BuildContext context, Widget? child) => SkinHost(child: child!),
      home: const Scaffold(body: _Probe()),
    );
    String? family() =>
        tester.widget<Text>(find.text('probe')).style!.fontFamily;

    await tester.pumpWidget(app(PenchantTheme.paper));
    expect(family(), DialFonts.paperText);
    const PenchantTheme mono = PenchantTheme(
      id: 'mono',
      name: 'Mono',
      blurb: '',
      dark: DialPalette.dark,
      skin: _MonoFaced(),
    );
    await tester.pumpWidget(app(mono));
    await tester.pumpAndSettle();
    expect(family(), DialFonts.paperMono);
    expect(
      Theme.of(
        tester.element(find.text('probe')),
      ).textTheme.bodyMedium!.fontFamily,
      DialFonts.paperMono,
    );
    await tester.pumpWidget(const SizedBox());
    expect(DialFonts.text, DialFonts.paperText);
  });

  testWidgets('a card answers a tap, not a drag, nor a press its own '
      'button answered', (WidgetTester tester) async {
    final List<SkinPart> pressed = <SkinPart>[];
    final PenchantTheme theme = PenchantTheme(
      id: 'counting',
      name: 'Counting',
      blurb: '',
      dark: PenchantTheme.paper.dark,
      skin: _Counting(pressed),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.dark, theme),
        builder: (BuildContext context, Widget? child) =>
            SkinHost(child: child!),
        home: Scaffold(
          body: Center(
            child: TrainCard(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  const SizedBox(height: 80, child: Text('body')),
                  TrainButton(label: 'Start', onPressed: () {}),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Start'));
    expect(pressed, <SkinPart>[SkinPart.trainFilled]);
    pressed.clear();
    await tester.tap(find.text('body'));
    expect(pressed, <SkinPart>[SkinPart.card]);
    pressed.clear();
    await tester.drag(find.text('body'), const Offset(0, 60));
    expect(pressed, isEmpty);

    // A touch on a button that moves off at once is a scroll: no press.
    await tester.drag(find.text('Start'), const Offset(0, 60));
    await tester.pump(const Duration(milliseconds: 200));
    expect(pressed, isEmpty);

    // Held a moment it is a press; dragged off after that, what it threw
    // is taken back.
    final SkinHostState host = tester.state<SkinHostState>(
      find.byType(SkinHost),
    );
    final int before = host.liveParticles;
    pressed.clear();
    final TestGesture finger = await tester.startGesture(
      tester.getCenter(find.text('Start')),
    );
    await tester.pump(const Duration(milliseconds: 150));
    expect(pressed, <SkinPart>[SkinPart.trainFilled]);
    expect(host.liveParticles, before + 1);
    await finger.moveBy(const Offset(0, 40));
    await finger.up();
    for (int i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(host.liveParticles, before);
  });

  testWidgets('a dressed wedge of the fan takes taps exactly as a plain one', (
    WidgetTester tester,
  ) async {
    final List<Vice> vices = <Vice>[
      fakeVice('coffee', name: 'Coffee'),
      fakeVice('tea', name: 'Tea'),
      fakeVice('water', name: 'Water'),
    ];
    final Map<String, HabitMark> marks = habitMarks(vices);
    final List<String> logged = <String>[];
    int food = 0;
    final PenchantTheme theme = PenchantTheme(
      id: 'fan',
      name: 'Fan',
      blurb: '',
      dark: PenchantTheme.paper.dark,
      skin: const _FanDressed(),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.dark, theme),
        builder: (BuildContext context, Widget? child) =>
            SkinHost(child: child!),
        home: Scaffold(
          body: Align(
            alignment: const Alignment(0, 0.8),
            child: LogButton(
              habits: <FanHabit>[
                for (final Vice v in vices) (vice: v, mark: marks[v.id]!),
              ],
              onLog: (Vice v, _) => logged.add(v.name),
              onRecord: (_) {},
              onFood: () => food++,
              onSay: () {},
            ),
          ),
        ),
      ),
    );
    for (final String name in <String>['Coffee', 'Tea', 'Water']) {
      await tester.tap(find.byType(LogButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
      expect(logged.last, name);
      expect(find.text(name), findsNothing, reason: 'the fan closes');
    }
    expect(logged, <String>['Coffee', 'Tea', 'Water']);
    await tester.tap(find.byType(LogButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    expect(food, 1);
  });

  testWidgets("under Terminal the fan's hub takes taps only inside itself", (
    WidgetTester tester,
  ) async {
    final List<Vice> vices = <Vice>[
      fakeVice('coffee', name: 'Coffee'),
      fakeVice('tea', name: 'Tea'),
      fakeVice('water', name: 'Water'),
    ];
    final Map<String, HabitMark> marks = habitMarks(vices);
    final List<String> chosen = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.dark, PenchantTheme.byId('terminal')),
        builder: (BuildContext context, Widget? child) =>
            SkinHost(child: child!),
        home: Scaffold(
          body: Align(
            alignment: const Alignment(0, 0.8),
            child: LogButton(
              habits: <FanHabit>[
                for (final Vice v in vices) (vice: v, mark: marks[v.id]!),
              ],
              onLog: (Vice v, _) => chosen.add(v.name),
              onRecord: (_) {},
              onFood: () => chosen.add('food'),
              onWorkout: () => chosen.add('workout'),
              onWeight: () => chosen.add('weight'),
              onSay: () => chosen.add('say'),
            ),
          ),
        ),
      ),
    );
    const int n = 6;
    Future<void> tapFan(double angle, double radius) async {
      await tester.tap(find.byType(LogButton));
      for (int i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final Finder hub = find.byKey(const ValueKey<String>('fan-say-it'));
      final double scale = tester.getSize(hub).width / 2 / FanGeometry.inner;
      await tester.tapAt(
        tester.getCenter(hub) + Offset(cos(angle), sin(angle)) * radius * scale,
      );
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await tapFan(0, 0);
    expect(chosen, <String>['say']);
    // Just past the hub's side, each wedge's own.
    final List<String> wedges = <String>[
      'Coffee',
      'Tea',
      'Water',
      'workout',
      'weight',
      'food',
    ];
    for (int k = 0; k < n; k++) {
      chosen.clear();
      await tapFan(wedgeMiddle(k, n), FanGeometry.inner + 3);
      expect(chosen, <String>[wedges[k]], reason: 'wedge $k');
    }
    // Between a wedge's straight inner edge and the arc it replaced: the
    // middle of the edge sits at inner * cos(pi / n), inside the arc.
    for (int k = 0; k < n; k++) {
      chosen.clear();
      await tapFan(wedgeMiddle(k, n), FanGeometry.inner * cos(pi / n) + 2);
      expect(chosen, <String>[wedges[k]], reason: 'strip of wedge $k');
    }
    // Where a square hub's corners reached over the wedges.
    for (int k = 0; k < 4; k++) {
      final double angle = pi / 4 + k * pi / 2;
      chosen.clear();
      await tapFan(angle, FanGeometry.inner * 1.15);
      final int slot = wedgeAt(Offset(cos(angle), sin(angle)) * 60, n)!;
      expect(chosen, <String>[wedges[slot]], reason: 'corner $k');
    }
  });

  testWidgets('the clock stops while every animated layer rests', (
    WidgetTester tester,
  ) async {
    const PenchantTheme theme = PenchantTheme(
      id: 'resting',
      name: 'Resting',
      blurb: '',
      dark: DialPalette.dark,
      skin: _Resting(),
    );
    await tester.pumpWidget(_app(theme));
    await tester.pump(const Duration(milliseconds: 100));
    // Its veil moves for the first second of every ten.
    expect(_host(tester).ticking, isTrue);
    await _run(tester, 2);
    expect(_host(tester).ticking, isFalse);
    expect(_scheduled(), 0);
    // The clock is a timer now and runs on through a long pump, so stop
    // just inside the next burst.
    await tester.pump(const Duration(seconds: 8));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_host(tester).ticking, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a long press steps slowly after its knock, and ends with a '
      'page coming over the control', (WidgetTester tester) async {
    final List<double> seen = <double>[];
    final PenchantTheme theme = PenchantTheme(
      id: 'pressing',
      name: 'Pressing',
      blurb: '',
      dark: PenchantTheme.paper.dark,
      skin: _Pressing(seen),
    );
    await tester.pumpWidget(_app(theme));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Start'));
    seen.clear();
    for (int i = 0; i < 60; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    // A second: 0.4 s at the display's rate, then 10 a second.
    expect(seen.where((double t) => t <= 0.4).length, greaterThan(18));
    expect(
      seen.where((double t) => t > 0.4 && t.isFinite).length,
      inInclusiveRange(4, 8),
    );
    await _run(tester, 3);
    expect(seen.last, double.infinity);
    expect(_scheduled(), 0);

    // Cut off inside the knock, it does not pick up again on the way back.
    await tester.tap(find.text('Start'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(_app(theme, shown: false));
    await _run(tester, 4);
    seen.clear();
    await tester.pumpWidget(_app(theme));
    await _run(tester, 1);
    expect(seen.where((double t) => t.isFinite), isEmpty);
    expect(_scheduled(), 0);
  });

  testWidgets('a part plays in once when it appears, then is still', (
    WidgetTester tester,
  ) async {
    final List<double> seen = <double>[];
    final PenchantTheme theme = PenchantTheme(
      id: 'appearing',
      name: 'Appearing',
      blurb: '',
      dark: PenchantTheme.paper.dark,
      skin: _Appearing(seen),
    );
    await tester.pumpWidget(_app(theme));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(seen.where((double t) => t.isFinite), isNotEmpty);
    await tester.pumpAndSettle();
    expect(seen.last, double.infinity);
    expect(_scheduled(), 0);
  });
}

class _Counting extends Skin {
  const _Counting(this.pressed);

  final List<SkinPart> pressed;

  @override
  bool skins(SkinPart part) =>
      part == SkinPart.card || part == SkinPart.trainFilled;

  @override
  void onPress(SkinPress press, SkinFx fx) {
    pressed.add(press.part);
    fx.emit(at: press.touch, life: 30, gravity: 0);
  }
}

class _FanDressed extends Skin {
  const _FanDressed();

  @override
  bool skins(SkinPart part) => part == SkinPart.fanTile;
}

class _Resting extends Skin {
  const _Resting();

  @override
  SkinLayer get veil => const _Burst();
}

class _Burst extends SkinLayer {
  const _Burst();

  @override
  bool get animated => true;

  @override
  Duration? nextActiveIn(double time) {
    final double at = time % 10;
    return at < 1
        ? Duration.zero
        : Duration(microseconds: ((10 - at) * 1e6).round());
  }

  @override
  void paint(Canvas canvas, Size size, SkinLayerState state) {}
}

class _Probe extends StatelessWidget {
  const _Probe();

  @override
  Widget build(BuildContext context) =>
      Text('probe', style: DialTypeScale.body);
}

class _MonoFaced extends Skin {
  const _MonoFaced();

  @override
  SkinType get type => const SkinType(text: DialFonts.paperMono);
}

class _Pressing extends Skin {
  const _Pressing(this.seen);

  final List<double> seen;

  @override
  bool skins(SkinPart part) => part == SkinPart.trainFilled;

  @override
  Duration get pressSpan => const Duration(seconds: 3);

  @override
  int ambientFps(SkinPart part) => 10;

  @override
  void paintOver(Canvas canvas, SkinSurface s) => seen.add(s.sincePress);
}

class _Appearing extends Skin {
  const _Appearing(this.seen);

  final List<double> seen;

  @override
  bool skins(SkinPart part) => part == SkinPart.trainFilled;

  @override
  Duration appearSpan(SkinPart part) => const Duration(milliseconds: 300);

  @override
  void paintOver(Canvas canvas, SkinSurface s) => seen.add(s.sinceShown);
}
