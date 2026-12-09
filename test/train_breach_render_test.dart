// The breach panel as built: a real BreachFlow on a held clock, with a
// scripted coach, drawn by BreachOverlay over a stand-in for the paused
// player, in every stage, light and dark at 390x844, the dense ones at twice
// the text size, and some on a 1280x800 window. Skipped unless a directory is
// given:
//   flutter test test/train_breach_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/player/breach_flow.dart';
import 'package:tracker/train/player/breach_overlay.dart';

import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

class _Clock {
  DateTime t = DateTime(2026, 12, 9, 18);
  DateTime call() => t;
}

class _Doer implements BreachDoer {
  _Doer(this.coolNext);

  @override
  final CoolNext coolNext;

  @override
  void fix(Breach breach) {}
  @override
  void carryOn(Breach breach, {required bool loosen}) {}
  @override
  void skip(Breach breach) {}
  @override
  void cooldown(Breach breach) {}
  @override
  void end(Breach breach) {}
}

const Breach _high = Breach(
  kind: BreachKind.hrHigh,
  step: 2,
  value: 152,
  low: 111,
  high: 130,
  count: 1,
  outside: Duration(seconds: 40),
);

const Breach _highOpen = Breach(
  kind: BreachKind.hrHigh,
  step: 4,
  value: 141,
  high: 130,
  count: 2,
  outside: Duration(seconds: 35),
);

const Breach _low = Breach(
  kind: BreachKind.hrLow,
  step: 3,
  value: 98,
  low: 111,
  high: 130,
  count: 1,
  outside: Duration(seconds: 95),
);

const Breach _stop = Breach(
  kind: BreachKind.hrStop,
  step: 5,
  value: 178,
  high: 176,
  count: 3,
  outside: Duration(seconds: 20),
);

const Breach _heavy = Breach(
  kind: BreachKind.kgHigh,
  step: 1,
  value: 61,
  low: 14.4,
  high: 17.6,
  count: 1,
);

const Breach _light = Breach(
  kind: BreachKind.kgLow,
  step: 1,
  value: 10,
  low: 14.4,
  high: 17.6,
  count: 1,
);

const Breach _few = Breach(
  kind: BreachKind.repsLow,
  step: 6,
  value: 3,
  low: 6,
  high: 14,
  count: 1,
);

CoachAnswer _says(
  BreachVerdict verdict,
  String why, {
  String? message,
  int? restSec,
  bool edited = false,
}) => (
  decide: Decide(verdict: verdict, why: why, restSec: restSec),
  message: message,
  edited: edited,
);

class _Case {
  const _Case(
    this.breach, {
    this.answer,
    this.coach = true,
    this.shared = true,
    this.tooMany = false,
    this.second = false,
    this.inPounds = false,
    this.cool = CoolNext.cooldown,
    this.keep = false,
    this.wait = 0,
    this.large = false,
    this.wide = false,
  });

  final Breach breach;
  // The coach's answer; none leaves it asking.
  final CoachAnswer? answer;
  final bool coach;
  final bool shared;
  // Six breaches already went to the coach.
  final bool tooMany;
  // The device has answered this kind once already.
  final bool second;
  final bool inPounds;
  final CoolNext cool;
  // "It's right" on a load or rep count.
  final bool keep;
  // Seconds on the clock after the flow reached its stage.
  final int wait;
  final bool large;
  final bool wide;

  BreachFlow flow(_Clock clock) {
    final BreachBook book = BreachBook();
    if (tooMany) book.asked = maxBreachAsks;
    if (second) book.answer(breach.kind);
    return BreachFlow(
      breach: breach,
      book: book,
      doer: _Doer(cool),
      now: clock.call,
      ask: !coach
          ? null
          : (Breach _) => answer == null
                ? Completer<CoachAnswer?>().future
                : Future<CoachAnswer?>.value(answer),
      heartShared: shared,
      inPounds: inPounds,
      stopBpm: 176,
      hrMax: 185,
    )..start();
  }
}

final Map<String, _Case> _cases = <String, _Case>{
  // Asking, a heart rate high and low, one-sided, and a set.
  'asking-high': const _Case(_high, wait: 9, large: true, wide: true),
  'asking-low': const _Case(_low, wait: 4),
  'asking-open': const _Case(_highOpen, wait: 21),
  'asking-load': const _Case(_heavy, keep: true, wait: 12),
  // A load or a rep count, before anything is asked.
  'fixing-load': const _Case(_heavy, wait: 3, large: true, wide: true),
  'fixing-load-lb': const _Case(_light, inPounds: true, wait: 5),
  'fixing-reps': const _Case(_few, wait: 2),
  // Every verdict from the coach.
  'coach-carry-on': _Case(
    _low,
    answer: _says(
      BreachVerdict.carryOn,
      'Under the range on a warm-up is fine when you are easing in. It '
      'should come up on its own as the jog starts.',
      message: 'Carry on as you are.',
    ),
  ),
  'coach-rest': _Case(
    _high,
    answer: _says(
      BreachVerdict.rest,
      'Easy days only build your base if they stay easy, and this one has '
      'drifted into zone 4.',
      message: 'Walk it down, then pick the jog back up a little slower.',
      restSec: 120,
    ),
    wait: 27,
    large: true,
    wide: true,
  ),
  'coach-rest-long': _Case(
    _high,
    answer: _says(
      BreachVerdict.rest,
      'A long settle before the last part.',
      restSec: 600,
    ),
    wait: 3,
  ),
  'coach-ease': _Case(
    _high,
    answer: _says(
      BreachVerdict.ease,
      'Your heart rate has stayed high for the pace. The rest of the run '
      'is now slower so it stays easy.',
      message: 'Shorter stride, slower pace.',
      edited: true,
    ),
    large: true,
  ),
  'coach-push': _Case(
    _low,
    answer: _says(
      BreachVerdict.push,
      'You are well under the range and the last sets looked easy. There '
      'is room to work a little harder.',
      message: 'Pick the pace up until talking gets harder.',
    ),
  ),
  'coach-skip': _Case(
    _heavy,
    keep: true,
    answer: _says(
      BreachVerdict.skip,
      'That load is far past this exercise’s plan. Leave the rest of it '
      'for today; the next exercise is unchanged.',
      message: 'Rest well before the next one.',
      edited: true,
    ),
  ),
  'coach-cooldown': _Case(
    _high,
    answer: _says(
      BreachVerdict.cooldown,
      'Above the range twice now, and the main work is mostly done. Ease '
      'out from here.',
      message: 'Good work today.',
    ),
    wide: true,
  ),
  'coach-cooldown-in': _Case(
    _high,
    cool: CoolNext.carryOn,
    answer: _says(
      BreachVerdict.cooldown,
      'You are in the cool-down already. Keep it slow and let the heart '
      'rate come down.',
    ),
  ),
  'coach-cooldown-none': _Case(
    _high,
    cool: CoolNext.end,
    answer: _says(
      BreachVerdict.cooldown,
      'This one has no cool-down planned, so stop here and walk for a few '
      'minutes.',
    ),
  ),
  'coach-end': _Case(
    _stop,
    answer: _says(
      BreachVerdict.end,
      '178 is over the limit set for today, and it held for 20 seconds. '
      'Three bouts done is a good day’s work.',
      message: 'Walk it down slowly.',
    ),
    large: true,
    wide: true,
  ),
  'coach-long': _Case(
    _high,
    answer: _says(
      BreachVerdict.ease,
      'Your heart rate has climbed faster than this pace has given before, '
      'and it stayed in zone 4 for most of the last block. The rest of the '
      'run is now slower and the last stride is gone, so it stays easy for '
      'today.',
      message:
          'Shorten your stride and let your breathing settle. If it still '
          'feels hard in five minutes, walk for one, then pick it back up at '
          'a pace you could chat at.',
      edited: true,
    ),
    large: true,
  ),
  // The app's own answers.
  'app-rest': const _Case(_high, shared: false, wait: 14, large: true),
  'app-cooldown': const _Case(_high, coach: false, second: true),
  'app-stop': const _Case(_stop, coach: false),
  'app-stop-end': const _Case(_stop, coach: false, second: true),
  'app-low': const _Case(_low, tooMany: true),
  'app-load': const _Case(_heavy, coach: false, keep: true, large: true),
  'app-reps': const _Case(_few, coach: false, keep: true),
};

void main() {
  setUpAll(loadRenderFonts);

  for (final MapEntry<String, _Case> c in _cases.entries) {
    for (final (String look, Brightness brightness, double scale, Size size)
        in <(String, Brightness, double, Size)>[
          ('light', Brightness.light, 1, const Size(390, 844)),
          ('dark', Brightness.dark, 1, const Size(390, 844)),
          if (c.value.large)
            ('large', Brightness.light, 2, const Size(390, 844)),
          if (c.value.wide) ('wide', Brightness.dark, 1, const Size(1280, 800)),
        ]) {
      testWidgets('breach panel, ${c.key}, $look', (WidgetTester tester) async {
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = size * 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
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
          final File file = File('$_dir/breach-$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(png!.buffer.asUint8List());
        });

        final _Clock clock = _Clock();
        final BreachFlow flow = c.value.flow(clock);
        if (c.value.keep) flow.keep();
        // The coach's answer arrives.
        await tester.pump();
        clock.t = clock.t.add(Duration(seconds: c.value.wait));

        await tester.pumpWidget(
          RepaintBoundary(
            key: frame,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: appTheme(Brightness.light),
              darkTheme: appTheme(Brightness.dark),
              home: Scaffold(
                body: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    const _PausedPlayer(),
                    BreachOverlay(
                      flow: flow,
                      onEnd: () {},
                      title: switch (c.value.breach.kind) {
                        BreachKind.hrStop => '4 × 4 intervals',
                        BreachKind.hrHigh || BreachKind.hrLow => 'Easy 30',
                        _ => 'Strength B',
                      },
                      elapsed: Duration(
                        seconds: c.value.breach.kind == BreachKind.hrStop
                            ? 1630
                            : 860,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);
        // The large look is for what the text does, so it is the whole page.
        if (scale == 1) await shoot('${c.key}-$look');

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
          await shoot(scale == 1 ? '${c.key}-$look-full' : '${c.key}-$look');
        } else if (scale != 1) {
          await shoot('${c.key}-$look');
        }
        await tester.pumpWidget(const SizedBox.shrink());
      }, skip: _dir.isEmpty);
    }
  }
}

// The player beneath, paused: only something to be covered.
class _PausedPlayer extends StatelessWidget {
  const _PausedPlayer();

  @override
  Widget build(BuildContext context) => const Center(child: Text('The player'));
}
