// A tour of every themed skin on a real device, for a screen recording: run
// alone (tools/theme-tour.sh records it), never in all_test.dart. Each theme
// prints "TOUR <id> <start-ms> <end-ms>" in wall-clock ms so the recording can
// be cut per theme. A step that fails prints TOUR-SKIP and the tour goes on.

import 'package:cloud_firestore/cloud_firestore.dart' hide Settings;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/appearance_settings.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/firebase_init.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/settings.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/ui/train_scaffold.dart';
import 'package:tracker/widgets/log_fan.dart';
import 'package:tracker/writes/tracker_writes.dart';

import 'support.dart';

const List<String> _tour = <String>[
  'paper',
  'midwinter',
  'terminal',
  'deepfreeze',
  'lava',
  'abyss',
  'neon',
  'bloom',
  'blueprint',
];

// Parts a press may land on without leaving the place.
const Set<SkinPart> _pressable = <SkinPart>{
  SkinPart.card,
  SkinPart.tile,
  SkinPart.row,
  SkinPart.pill,
  SkinPart.chip,
  SkinPart.circleButton,
  SkinPart.trainFilled,
  SkinPart.trainOutline,
  SkinPart.trainQuiet,
};

int _now() => DateTime.now().millisecondsSinceEpoch;

// Some skins set labels in capitals.
Finder _textCi(String text) => find.byWidgetPredicate(
  (Widget w) => w is Text && w.data?.toLowerCase() == text.toLowerCase(),
  description: 'text "$text" in any case',
);

Finder _placeButton(TrainPlace place) => find.byWidgetPredicate(
  (Widget w) =>
      w is SkinChrome &&
      w.part == SkinPart.placeButton &&
      w.index == place.index,
  description: 'the ${place.label} place button',
);

Finder _skinned(SkinPart part) => find.byWidgetPredicate(
  (Widget w) => w is SkinChrome && w.part == part,
  description: 'a $part',
);

Finder _themeTile(String id) => find.byWidgetPredicate(
  (Widget w) => w is ThemeTile && w.theme.id == id,
  description: 'the $id tile',
);

void _drain(WidgetTester tester, String id, String step) {
  for (
    Object? e = tester.takeException();
    e != null;
    e = tester.takeException()
  ) {
    debugPrint('TOUR-EXCEPTION $id $step $e');
  }
}

// Each step stands alone: one that fails is reported and the tour goes on.
Future<void> _step(
  WidgetTester tester,
  String id,
  String name,
  Future<void> Function() body,
) async {
  debugPrint('TOUR-STEP $id $name ${_now()}');
  try {
    await body();
  } catch (e) {
    debugPrint('TOUR-SKIP $id $name ${'$e'.split('\n').first}');
    _drain(tester, id, name);
    await _backToToday(tester);
  }
  _drain(tester, id, name);
}

Future<void> _backToToday(WidgetTester tester) async {
  try {
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .popUntil((Route<dynamic> r) => r.isFirst);
    await pumpFor(tester, const Duration(milliseconds: 800));
    if (_placeButton(TrainPlace.today).hitTestable().evaluate().isNotEmpty) {
      await tester.tap(_placeButton(TrainPlace.today).hitTestable().first);
    }
    await pumpFor(tester, const Duration(milliseconds: 800));
  } catch (e) {
    debugPrint('TOUR-RECOVER-FAILED ${'$e'.split('\n').first}');
  }
}

// Holds a press long enough for the skin's press to play, then cancels it, so
// nothing is opened or changed.
Future<bool> _press(WidgetTester tester, Finder finder) async {
  final Finder target = finder.hitTestable();
  if (target.evaluate().isEmpty) return false;
  final TestGesture g = await tester.startGesture(
    tester.getCenter(target.first),
  );
  await pumpFor(tester, const Duration(milliseconds: 450));
  await g.cancel();
  await pumpFor(tester, const Duration(milliseconds: 800));
  return true;
}

Future<void> _pressWhatIsHere(WidgetTester tester, String id) async {
  final List<String> pressed = <String>[];
  for (final (String name, Finder f) in <(String, Finder)>[
    ('filled', find.byType(FilledButton)),
    ('elevated', find.byType(ElevatedButton)),
    ('outlined', find.byType(OutlinedButton)),
    ('text', find.byType(TextButton)),
    for (final SkinPart p in _pressable) (p.name, _skinned(p)),
  ]) {
    if (pressed.length >= 4) break;
    if (await _press(tester, f)) pressed.add(name);
  }
  debugPrint('TOUR-PRESSED $id ${pressed.join(',')}');
}

// Opens the fan and returns where [name]'s label is. Some skins fail the
// label's hit-testable check while the fan is open, so callers hit that point
// directly and check what follows.
Future<Offset> _openFan(WidgetTester tester, String name) async {
  await tester.pump();
  await tap(tester, find.byType(LogButton));
  await pumpUntil(tester, fanWedge(name));
  // Let the wedges finish springing out.
  await pumpFor(tester, const Duration(milliseconds: 1000));
  return tester.getCenter(fanWedge(name).first);
}

Future<void> _logOne(WidgetTester tester, String name) async {
  await tester.tapAt(await _openFan(tester, name));
  await pumpUntil(tester, fanWedge(name), present: false);
  await pumpFor(tester, const Duration(milliseconds: 300));
}

Future<void> _go(WidgetTester tester, TrainPlace place) async {
  await tap(tester, _placeButton(place));
  await pumpFor(tester, const Duration(milliseconds: 1500));
}

Future<void> _pickTheme(WidgetTester tester, String id) async {
  await openSettings(tester);
  await showInSettings(tester, _textCi('Appearance'));
  await tap(tester, _textCi('Appearance'));
  await pumpUntilRouteSettled(tester, find.byType(AppearanceSettings));
  final Finder tile = _themeTile(id);
  await pumpUntil(tester, tile);
  // The page as it opens, its title in view, before it is scrolled.
  await pumpFor(tester, const Duration(milliseconds: 1200));
  await Scrollable.ensureVisible(tester.element(tile), alignment: 0.5);
  await pumpFor(tester, const Duration(milliseconds: 400));
  await tap(tester, tile);
  await pumpUntilTrue(
    tester,
    () => tester.widget<ThemeTile>(tile).selected,
    () => 'the $id tile to be chosen',
    wait: const Duration(seconds: 10),
  );
  await pumpFor(tester, const Duration(seconds: 3));
  // Back to the top, so the title shows in the theme just picked.
  await tester.drag(
    find
        .descendant(
          of: find.byType(AppearanceSettings),
          matching: find.byType(Scrollable),
        )
        .first,
    const Offset(0, 900),
  );
  await pumpFor(tester, const Duration(milliseconds: 1500));
  await closeMenuPage(tester);
}

void main() {
  ensureE2EBinding();
  IntegrationTestWidgetsFlutterBinding.instance.framePolicy =
      LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  setUpAll(() async {
    requireEmulators();
    await initializeFirebase();
    await clearEmulators();
  });

  testWidgets('theme tour', timeout: const Timeout(Duration(minutes: 25)), (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      e2eApp(
        overrides: [
          // The native Health sheet cannot be answered from a test.
          healthAskAgainProvider.overrideWith((Ref ref) async => false),
        ],
      ),
    );
    await register(tester, 'tour@example.com');
    final String uid = FirebaseAuth.instance.currentUser!.uid;
    final TrackerWrites writes = TrackerWrites(
      FirebaseFirestore.instance,
      sealer: e2eSealer,
      uid: () => uid,
    );
    for (final String name in <String>['Coffee', 'Tea', 'Water']) {
      await writes.addVice(ownerID: uid, name: name, unit: Unit.drink).done;
    }
    final DateTime now = DateTime.now();
    await (await writes.saveTrainingProfile(
      TrainingProfile(
        weekSetAt: now,
        startedOn: startOfDay(now),
        birthYear: 1990,
        startWeek: 2,
        bodyKg: 78,
        weekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
        equipment: const <Equipment>{Equipment.dumbbells},
        notify: false,
      ),
    )).done;
    await pumpUntil(tester, find.byType(LogButton));
    final SkinHostState? host = SkinHost.maybeOf(
      tester.element(find.byType(Homepage)),
    );
    debugPrint('TOUR-STILL ${host?.still}');

    // The choice persists on the device, and the tile already chosen plays no
    // switch-over.
    await _step(tester, 'reset', 'pick', () => _pickTheme(tester, 'ink'));
    await pumpFor(tester, const Duration(seconds: 1));

    await logOne(tester, 'Coffee');
    await logOne(tester, 'Tea');

    for (final String id in _tour) {
      final int start = _now();
      debugPrint('TOUR-BEGIN $id $start');
      await _step(tester, id, 'switch', () => _pickTheme(tester, id));
      // The launch occasion, as opening the app in this theme plays it.
      await _step(tester, id, 'launch', () async {
        await _backToToday(tester);
        SkinHost.maybeOf(
          tester.element(find.byType(Homepage)),
        )?.occasion(SkinOccasion.launch);
        await pumpFor(tester, const Duration(seconds: 4));
      });
      await _step(tester, id, 'places', () async {
        for (final TrainPlace place in <TrainPlace>[
          TrainPlace.today,
          TrainPlace.training,
          TrainPlace.food,
          TrainPlace.coach,
        ]) {
          await _go(tester, place);
          await _pressWhatIsHere(tester, '$id/${place.name}');
          if (place == TrainPlace.food) {
            final Finder chips = _skinned(SkinPart.chip).hitTestable();
            if (chips.evaluate().length > 1) {
              await tester.tap(chips.at(1));
              await pumpFor(tester, const Duration(milliseconds: 1200));
              await tester.tap(chips.first);
              await pumpFor(tester, const Duration(milliseconds: 1200));
            }
          }
        }
        await _go(tester, TrainPlace.today);
      });
      await _step(tester, id, 'push', () async {
        await openSettings(tester);
        final Finder list = find
            .descendant(
              of: find.byType(Settings),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.drag(list, const Offset(0, -500));
        await pumpFor(tester, const Duration(milliseconds: 1200));
        await tester.drag(list, const Offset(0, 500));
        await pumpFor(tester, const Duration(milliseconds: 800));
        await showInSettings(tester, _textCi('Reduce motion'));
        await tap(tester, _textCi('Reduce motion'));
        await pumpFor(tester, const Duration(milliseconds: 1500));
        await closeMenuPage(tester);
      });
      await _step(tester, id, 'sheet', () async {
        await openTrends(tester);
        await pumpFor(tester, const Duration(milliseconds: 1200));
        await closeTrends(tester);
        await pumpFor(tester, const Duration(milliseconds: 800));
      });
      // A wedge pressed and let go of without a tap, then the fan closed
      // from its scrim, so nothing is logged.
      await _step(tester, id, 'fan', () async {
        final Offset at = await _openFan(tester, 'Coffee');
        final Finder wedge = fanWedge('Coffee');
        // Shorter than the hold that opens the amount sheet.
        final TestGesture g = await tester.startGesture(at);
        await pumpFor(tester, const Duration(milliseconds: 250));
        await g.cancel();
        await pumpFor(tester, const Duration(milliseconds: 700));
        final Size screen =
            tester.view.physicalSize / tester.view.devicePixelRatio;
        await tester.tapAt(Offset(screen.width / 2, 140));
        await pumpUntil(tester, wedge, present: false);
        await pumpFor(tester, const Duration(milliseconds: 600));
      });
      await _step(tester, id, 'entry', () async {
        await _logOne(tester, 'Water');
        await pumpUntil(
          tester,
          find.textContaining('Logged ', findRichText: true),
        );
        await pumpFor(tester, const Duration(milliseconds: 2200));
      });
      await _step(tester, id, 'press', () async {
        final Finder cards = _skinned(SkinPart.card).hitTestable();
        if (cards.evaluate().isEmpty) throw StateError('no card on Today');
        await tester.tap(cards.first);
        await pumpFor(tester, const Duration(milliseconds: 1500));
        await _backToToday(tester);
        await _go(tester, TrainPlace.food);
        final Finder chips = _skinned(SkinPart.chip).hitTestable();
        if (chips.evaluate().isEmpty) throw StateError('no chip on Food');
        final int i = chips.evaluate().length > 1 ? 1 : 0;
        await tester.tap(chips.at(i));
        await pumpFor(tester, const Duration(milliseconds: 1200));
        if (i == 1) {
          await tester.tap(_skinned(SkinPart.chip).hitTestable().first);
          await pumpFor(tester, const Duration(milliseconds: 800));
        }
        await _go(tester, TrainPlace.today);
      });
      debugPrint('TOUR $id $start ${_now()}');
    }
  });
}
