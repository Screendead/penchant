// How often the session player rebuilds, counted over simulated seconds:
// a timed step's ring and strip move all the time, a set waiting for Done
// changes only its clock's seconds.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/player/player_frame.dart';
import 'package:tracker/train/player/player_views.dart';
import 'package:tracker/train/player/session_player.dart';

import 'train_player_harness.dart';

// Over [seconds], the player page's rebuilds and every element rebuilt.
Future<({int page, int elements})> _count(
  WidgetTester tester,
  PlayerRig rig,
  int seconds,
) async {
  int page = 0;
  int elements = 0;
  debugOnRebuildDirtyWidget = (Element e, bool builtOnce) {
    elements++;
    if (e.widget is SessionPlayerPage) page++;
  };
  for (int i = 0; i < seconds * 5; i++) {
    rig.t = rig.t.add(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
  }
  debugOnRebuildDirtyWidget = null;
  return (page: page, elements: elements);
}

void main() {
  testWidgets('a timed step rebuilds with its moving ring, a waiting set '
      'only as its clock turns a second', (WidgetTester tester) async {
    final PlayerRig rig = PlayerRig()
      ..live.available = LiveAvailability.noWatch;
    await rig.open(tester);
    await rig.tap(tester, PlayerViews.startLabel);
    await rig.after(tester, 5);
    final ({int page, int elements}) timed = await _count(tester, rig, 10);
    await rig.after(tester, 60);
    final ({int page, int elements}) waiting = await _count(tester, rig, 10);
    debugPrint(
      'over 10 s: timed step ${timed.page} page rebuilds, '
      '${timed.elements} elements; waiting set ${waiting.page} page '
      'rebuilds, ${waiting.elements} elements',
    );
    expect(timed.page, 50);
    expect(waiting.page, 10);
  });

  testWidgets('with a Watch following, the live heart chart moves, so every '
      'tick rebuilds', (WidgetTester tester) async {
    final PlayerRig rig = PlayerRig();
    await rig.open(tester);
    await rig.tap(tester, PlayerViews.startLabel);
    await rig.after(tester, 5);
    final ({int page, int elements}) timed = await _count(tester, rig, 10);
    await rig.after(tester, 60);
    final ({int page, int elements}) waiting = await _count(tester, rig, 10);
    debugPrint(
      'Watch, over 10 s: timed step ${timed.page} page rebuilds, '
      '${timed.elements} elements; waiting set ${waiting.page} page '
      'rebuilds, ${waiting.elements} elements',
    );
    expect((timed.page, waiting.page), (50, 50));
    await tester.tap(find.byTooltip(PlayerFrame.closeTooltip));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await rig.tap(tester, SessionPlayerPage.leaveDiscard);
    await tester.pump(const Duration(seconds: 1));
  });
}
