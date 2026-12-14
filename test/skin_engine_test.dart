import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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
}) => MaterialApp(
  // One ThemeData a theme, or rebuilding the app would cross-fade to an
  // equal one and schedule frames of its own.
  theme: _data.putIfAbsent(theme.id, () => appTheme(Brightness.dark, theme)),
  builder: (BuildContext context, Widget? child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(disableAnimations: still),
    // The route off screen takes its backdrop with it.
    child: SkinHost(
      launch: true,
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
    await tester.pump(const Duration(seconds: 9));
    await tester.pump(const Duration(milliseconds: 100));
    expect(_host(tester).ticking, isTrue);
    await tester.pumpWidget(const SizedBox());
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
