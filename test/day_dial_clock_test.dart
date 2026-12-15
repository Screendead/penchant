// The Day Dial's hand and hub show the minute: what wakes the dial, counted
// over simulated minutes, on screen and hidden, across a sleep and across
// midnight.
import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/widgets/day_dial.dart';

import 'fakes.dart';

// The test's fake time, from [from], plus any jump made while timers slept.
class _Rig {
  _Rig(this.tester, this.from) : _origin = tester.binding.clock.now();

  final WidgetTester tester;
  final DateTime from;
  final DateTime _origin;
  Duration jump = Duration.zero;

  Clock get clock => Clock(
    () => from.add(tester.binding.clock.now().difference(_origin)).add(jump),
  );

  // Every listener on the hand's repaint notifier, counted.
  int repaints = 0;
  int frames = 0;

  CustomPainter hand() => tester
      .widgetList<CustomPaint>(
        find.descendant(
          of: find.byType(DayDial, skipOffstage: false),
          matching: find.byType(CustomPaint, skipOffstage: false),
        ),
      )
      .map((CustomPaint c) => c.painter)
      .whereType<CustomPainter>()
      .firstWhere((CustomPainter p) => '${p.runtimeType}' == '_HandPainter');

  void listen() => hand().addListener(() => repaints++);

  // [seconds] pass one at a time; a second that asked for a frame counts.
  Future<void> seconds(int seconds) async {
    for (int i = 0; i < seconds; i++) {
      await tester.binding.delayed(const Duration(seconds: 1));
      if (tester.binding.hasScheduledFrame) frames++;
      await tester.pump();
    }
  }

  // Lets what the last pump set going finish, then counts from zero.
  Future<void> settle() async {
    await tester.pumpAndSettle();
    repaints = 0;
    frames = 0;
  }
}

Widget _app(Widget dial, {bool shown = true}) => ProviderScope(
  child: MaterialApp(
    theme: appTheme(Brightness.light),
    home: Scaffold(
      body: Offstage(
        offstage: !shown,
        child: TickerMode(
          enabled: shown,
          child: Center(child: SizedBox.square(dimension: 320, child: dial)),
        ),
      ),
    ),
  ),
);

// The day change sweeps only a day with something on it.
Widget _today(DateTime day, {bool withEntry = false}) => DayDial(
  day: day,
  today: day,
  entries: <DialEntry>[
    if (withEntry)
      DialEntry(
        id: 'coffee-$day',
        vice: fakeVice('coffee', name: 'Coffee'),
        mark: const HabitMark(0),
        quantity: 1,
        at: day.add(const Duration(hours: 8)),
      ),
  ],
  semanticsLabel: 'Today',
  // The hub then keeps to the time rather than a clear day's words.
  habitless: true,
);

void main() {
  testWidgets('on screen, the hand and hub move once a minute', (
    WidgetTester tester,
  ) async {
    final _Rig rig = _Rig(tester, DateTime(2026, 12, 14, 10, 0, 20));
    await withClock(rig.clock, () async {
      await tester.pumpWidget(_app(_today(DateTime(2026, 12, 14))));
      rig.listen();
      expect(find.text('10:00'), findsOneWidget);
      await rig.settle();
      await rig.seconds(179);
      // 10:01, 10:02 and 10:03 turn at 40, 100 and 160 seconds in.
      debugPrint('on screen: ${rig.repaints} repaints, ${rig.frames} frames');
      expect(find.text('10:03'), findsOneWidget);
      expect((rig.repaints, rig.frames), (3, 3));
    });
  });

  testWidgets('hidden, the dial asks for nothing, and shows the time the '
      'moment it is back', (WidgetTester tester) async {
    final _Rig rig = _Rig(tester, DateTime(2026, 12, 14, 10, 0, 20));
    await withClock(rig.clock, () async {
      final DateTime day = DateTime(2026, 12, 14);
      await tester.pumpWidget(_app(_today(day)));
      rig.listen();
      await tester.pumpWidget(_app(_today(day), shown: false));
      await rig.settle();
      await rig.seconds(179);
      debugPrint('hidden: ${rig.repaints} repaints, ${rig.frames} frames');
      expect((rig.repaints, rig.frames), (0, 0));

      await tester.pumpWidget(_app(_today(day)));
      expect(find.text('10:03'), findsOneWidget);
      await rig.settle();
      await rig.seconds(60);
      expect(find.text('10:04'), findsOneWidget);
      expect((rig.repaints, rig.frames), (1, 1));
    });
  });

  testWidgets('back from the background, the hand reads the clock at once, '
      'though its timer slept', (WidgetTester tester) async {
    final _Rig rig = _Rig(tester, DateTime(2026, 12, 14, 10, 0, 20));
    await withClock(rig.clock, () async {
      await tester.pumpWidget(_app(_today(DateTime(2026, 12, 14))));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      rig.jump = const Duration(minutes: 25);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text('10:25'), findsOneWidget);
    });
  });

  testWidgets('at midnight the hand turns to 00:00 and the day changes with '
      'its sweep', (WidgetTester tester) async {
    final _Rig rig = _Rig(tester, DateTime(2026, 12, 14, 23, 59, 30));
    await withClock(rig.clock, () async {
      await tester.pumpWidget(
        _app(
          Consumer(
            builder: (BuildContext context, WidgetRef ref, _) =>
                _today(ref.watch(todayProvider), withEntry: true),
          ),
        ),
      );
      expect(find.text('23:59'), findsOneWidget);
      await rig.seconds(29);
      expect(find.text('23:59'), findsOneWidget);

      await tester.binding.delayed(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('00:00'), findsOneWidget);
      final DayDial dial = tester.widget<DayDial>(find.byType(DayDial));
      expect(dial.day, startOfDay(DateTime(2026, 12, 15)));
      bool swept = false;
      for (int i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 33));
        swept |= (rig.hand() as dynamic).sweep != null;
      }
      expect(swept, isTrue);
      await tester.pumpAndSettle();
      expect(find.text('00:00'), findsOneWidget);
    });
  });
}
