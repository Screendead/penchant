// Puts one persona (integration_test/uat/personas.dart) on this device and
// the emulators: registers it in the real app, which makes a journal key in
// the keychain, writes its journal through the app's own write paths so every
// document is sealed with that key, and ends signed in. Not in all_test.dart;
// tools/uat/prepare.sh runs it with --no-uninstall, so the device keeps the
// preferences it sets.
//
//   flutter test integration_test/uat/seed_test.dart -d <udid> --no-uninstall \
//     --dart-define=USE_FIREBASE_EMULATORS=true --dart-define=UAT_PERSONA=maya

import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart' hide Settings;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/account.dart';
import 'package:tracker/body_load/body_load_preview.dart';
import 'package:tracker/call_it/call_it_preview.dart';
import 'package:tracker/chapters/chapters_preview.dart';
import 'package:tracker/data/activity_content.dart';
import 'package:tracker/data/check_in.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/firebase_init.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/main.dart' as app;
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/reminder/check_ins.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/train/food/clock/eating_clock_preview.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/ghost/ghost_preview.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

import '../support.dart';
import 'personas.dart';

const String _personaId = String.fromEnvironment('UAT_PERSONA');

// Writes in flight at once: thousands issued together stall the SDK's queue
// and Today's listeners redraw for each.
const int _chunk = 200;

void main() {
  ensureE2EBinding();

  testWidgets('seed the UAT persona "$_personaId"', (
    WidgetTester tester,
  ) async {
    requireEmulators();
    final UatPersona? persona = uatPersona(_personaId);
    if (persona == null) {
      fail(
        'Pass --dart-define=UAT_PERSONA=<id>, one of '
        '${uatPersonas.map((UatPersona p) => p.id).join(', ')}',
      );
    }
    final Stopwatch watch = Stopwatch()..start();
    void log(String what) =>
        debugPrint('UAT ${persona.id} ${watch.elapsed.inSeconds}s: $what');

    // A persona prepared before still holds an account the erased device has
    // no key for.
    await _forgetPersona(persona.email);
    log('emulator copy forgotten');
    if (!persona.account) return;

    app.startApp();
    await pumpUntil(tester, find.byType(app.MyApp));
    await register(tester, persona.email, password: uatPassword);
    final String uid = FirebaseAuth.instance.currentUser!.uid;
    // Verified as a real user would be, so features gated on a verified
    // email (Claude's) behave normally; the reload and fresh token carry it
    // into this session.
    await _verifyEmail(uid);
    await FirebaseAuth.instance.currentUser!.reload();
    await FirebaseAuth.instance.currentUser!.getIdToken(true);
    expect(FirebaseAuth.instance.currentUser!.emailVerified, isTrue);
    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(Homepage, skipOffstage: false)),
    );
    await pumpUntilTrue(
      tester,
      () => container.read(sealerProvider) != null,
      () => 'the journal key',
    );
    log('registered, key ready');

    for (final UatPreview p in persona.previews) {
      await switch (p) {
        UatPreview.inYourSystem =>
          container.read(bodyLoadPreviewProvider.notifier).set(true),
        UatPreview.chapters =>
          container.read(chaptersPreviewProvider.notifier).set(true),
        UatPreview.callIt =>
          container.read(callItPreviewProvider.notifier).set(true),
        UatPreview.raceLastTime =>
          container.read(ghostPreviewProvider.notifier).set(true),
        UatPreview.whenYouEat =>
          container.read(eatingClockPreviewProvider.notifier).set(true),
        UatPreview.mood =>
          container.read(moodPreviewProvider.notifier).set(true),
      };
    }
    if (persona.checkIns) {
      // CheckIns.turnOn asks for notification permission, an iOS alert a
      // test cannot answer; the saved switch makes the next launch draw and
      // schedule them as turnOn would.
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(CheckIns.enabledKey, true);
    }
    if (persona.dailyReminder) {
      // Saved as Settings › Reminder saves it; like check-ins, the next
      // launch schedules it.
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(DailyNudge.enabledKey, true);
      await prefs.setInt(DailyNudge.minutesKey, 21 * 60);
    }

    final DateTime now = DateTime.now();
    final UatJournal journal = persona.build(now);
    final TrackerWrites writes = container.read(trackerWritesProvider);
    final Map<String, int> issued = <String, int>{};
    final List<Future<void>> pending = <Future<void>>[];
    Future<void> send(SentWrite w) async {
      issued.update(w.collection, (int n) => n + 1, ifAbsent: () => 1);
      pending.add(w.done);
      if (pending.length >= _chunk) await _drain(tester, pending);
    }

    // One at a time: habits list in creation order.
    final Map<String, String> viceIDs = <String, String>{};
    for (final UatHabit h in persona.habits) {
      final SentWrite w = writes.addVice(
        ownerID: uid,
        name: h.name,
        unit: h.unit,
        category: h.category,
        unitAndPrice: (
          unitLabel: h.unitLabel,
          unitSingular: h.unitSingular,
          costPerUnit: null,
          currency: null,
        ),
        strength: h.strength,
      );
      issued.update(w.collection, (int n) => n + 1, ifAbsent: () => 1);
      await w.done.timeout(timeout);
      viceIDs[h.name] = w.id;
    }
    log('${viceIDs.length} habits');

    for (final UatEntry e in journal.entries) {
      // The entry says it was written when it happened, as a live log's does.
      await send(
        withClock(
          Clock.fixed(e.at),
          () => writes.recordActivity(
            writes.newActivityID(),
            ownerID: uid,
            viceID: viceIDs[e.habit]!,
            quantity: e.quantity,
            createdAt: e.at,
            triggers: e.triggers,
            note: e.note,
            loggedVia: e.triggers.isEmpty ? LoggedVia.oneTap : LoggedVia.sheet,
          ),
        ),
      );
    }
    log('${journal.entries.length} entries issued');

    for (final UatDayNote n in journal.dayNotes) {
      await send(
        writes.setDayNote(
          ownerID: uid,
          day: dayKey(n.day),
          text: n.text,
          triggers: n.triggers,
        ),
      );
    }

    for (final UatMood m in journal.moods) {
      await send(
        writes.recordMood(
          writes.newMoodID(),
          ownerID: uid,
          createdAt: m.at,
          log: MoodLog(
            feelings: <MoodFeeling>[
              for (final (String word, int strength) in m.words)
                MoodFeeling(
                  family: uatMoodFamily(word),
                  strength: strength,
                  word: word,
                ),
            ],
            note: m.note,
          ),
        ),
      );
    }

    final Random ids = Random(persona.id.hashCode);
    for (final UatCheckIn c in journal.checkIns) {
      await send(
        writes.recordCheckIn(
          drawCheckInID(ids),
          ownerID: uid,
          createdAt: c.at,
          strength: c.strength,
          promptedAt: c.at.subtract(const Duration(minutes: 3)),
          via: CheckInVia.notification,
        ),
      );
    }

    final MealStore meals = container.read(mealStoreProvider);
    for (final UatMeal m in journal.meals) {
      final DateTime at = m.at;
      await send(
        await meals.write(
          uid,
          MealWrite(
            meals.newId(),
            createdAt: at,
            creates: true,
            entry: MealEntry(
              day: startOfDay(at),
              time:
                  '${at.hour.toString().padLeft(2, '0')}:'
                  '${at.minute.toString().padLeft(2, '0')}',
              text: m.text,
              items: <MealItem>[
                for (final UatMealItem i in m.items)
                  MealItem(
                    name: i.name,
                    amount: 1,
                    unit: AmountUnit.serving,
                    est: true,
                    nutrients: Nutrients(<Nutrient, double>{
                      Nutrient.kcal: i.kcal,
                      Nutrient.proteinG: i.proteinG,
                    }),
                  ),
              ],
              at: at,
              via: MealVia.food,
            ),
          ),
        ),
      );
    }

    await _drain(tester, pending);
    await FirebaseFirestore.instance.waitForPendingWrites().timeout(timeout);
    log('all writes acknowledged: $issued');
    expect(container.read(rejectedWritesProvider), isEmpty);

    // The server holds exactly what was sent.
    for (final MapEntry<String, int> c in issued.entries) {
      final AggregateQuerySnapshot count = await FirebaseFirestore.instance
          .collection(c.key)
          .where('ownerID', isEqualTo: uid)
          .count()
          .get(source: AggregateSource.server);
      expect(count.count, c.value, reason: '${c.key} on the server');
    }
    log('server counts match; signed in as ${persona.email}');
    // No sign-out and no key deletion: the device stays this persona's.
  });
}

Future<void> _drain(WidgetTester tester, List<Future<void>> pending) async {
  final List<Future<void>> batch = List<Future<void>>.of(pending);
  pending.clear();
  await Future.wait(batch).timeout(const Duration(minutes: 2));
  await tester.pump();
}

Future<void> _verifyEmail(String uid) async {
  final HttpClient client = HttpClient();
  try {
    final HttpClientRequest request = await client.postUrl(
      Uri.parse(
        'http://$emulatorHost:$authEmulatorPort/identitytoolkit.googleapis.com/'
        'v1/projects/$emulatorProjectId/accounts:update',
      ),
    );
    request.headers
      ..set(HttpHeaders.authorizationHeader, 'Bearer owner')
      ..contentType = ContentType.json;
    request.write(
      jsonEncode(<String, Object?>{'localId': uid, 'emailVerified': true}),
    );
    final HttpClientResponse response = await request.close();
    final String text = await response.transform(utf8.decoder).join();
    if (response.statusCode != HttpStatus.ok) {
      throw StateError('verifying $uid: ${response.statusCode} $text');
    }
  } finally {
    client.close();
  }
}

// Deletes [email]'s account and every document it owns from the emulators,
// as an administrator (the emulators take `Bearer owner`). Other personas
// are left alone.
Future<void> _forgetPersona(String email) async {
  final HttpClient client = HttpClient();
  Future<Map<String, Object?>> call(
    String method,
    Uri uri, [
    Object? body,
  ]) async {
    final HttpClientRequest request = await client.openUrl(method, uri);
    request.headers
      ..set(HttpHeaders.authorizationHeader, 'Bearer owner')
      ..contentType = ContentType.json;
    if (body != null) request.write(jsonEncode(body));
    final HttpClientResponse response = await request.close();
    final String text = await response.transform(utf8.decoder).join();
    if (response.statusCode >= 300) {
      throw StateError('$method $uri: ${response.statusCode} $text');
    }
    final Object? json = text.isEmpty ? null : jsonDecode(text);
    return json is Map<String, Object?>
        ? json
        : <String, Object?>{'list': json};
  }

  try {
    final String auth =
        'http://$emulatorHost:$authEmulatorPort/identitytoolkit.googleapis.com/'
        'v1/projects/$emulatorProjectId';
    final Map<String, Object?> found = await call(
      'POST',
      Uri.parse('$auth/accounts:lookup'),
      <String, Object?>{
        'email': <String>[email],
      },
    );
    final List<Object?> users = (found['users'] as List<Object?>?) ?? const [];
    final String documents =
        'projects/$emulatorProjectId/databases/(default)/documents';
    final String firestore = 'http://$emulatorHost:$firestoreEmulatorPort/v1';
    for (final Object? user in users) {
      final String uid = (user! as Map<String, Object?>)['localId']! as String;
      // A set: a document keyed on the uid can also carry ownerID, and
      // batchWrite refuses the same document twice.
      final Set<String> names = <String>{
        for (final String c in <String>['keys', 'summaries', 'coachState'])
          '$documents/$c/$uid',
      };
      for (final String collection in Account.ownedCollections) {
        final Map<String, Object?> result = await call(
          'POST',
          Uri.parse('$firestore/$documents:runQuery'),
          <String, Object?>{
            'structuredQuery': <String, Object?>{
              'from': <Object?>[
                <String, Object?>{'collectionId': collection},
              ],
              'where': <String, Object?>{
                'fieldFilter': <String, Object?>{
                  'field': <String, Object?>{'fieldPath': 'ownerID'},
                  'op': 'EQUAL',
                  'value': <String, Object?>{'stringValue': uid},
                },
              },
              'select': <String, Object?>{
                'fields': <Object?>[
                  <String, Object?>{'fieldPath': '__name__'},
                ],
              },
            },
          },
        );
        for (final Object? row in result['list']! as List<Object?>) {
          final Object? doc = (row! as Map<String, Object?>)['document'];
          if (doc is Map<String, Object?>) names.add(doc['name']! as String);
        }
      }
      for (int i = 0; i < names.length; i += 500) {
        await call(
          'POST',
          Uri.parse('$firestore/$documents:batchWrite'),
          <String, Object?>{
            'writes': <Object?>[
              for (final String name in names.skip(i).take(500))
                <String, Object?>{'delete': name},
            ],
          },
        );
      }
      await call('POST', Uri.parse('$auth/accounts:delete'), <String, Object?>{
        'localId': uid,
      });
      debugPrint('UAT forgot $email: ${names.length} documents');
    }
  } finally {
    client.close();
  }
}
