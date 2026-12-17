import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/firebase_options.dart';
import 'package:tracker/widget_bridge/widget_bridge.dart';

const bool useFirebaseEmulators = bool.fromEnvironment(
  'USE_FIREBASE_EMULATORS',
);

// A demo-* project has no live resources, so a call that misses the emulators
// fails instead of reaching production. tools/e2e.sh and tools/run-emulated.sh
// start the emulators under this id.
const String emulatorProjectId = 'demo-tracker';
const String emulatorHost = 'localhost';
const int authEmulatorPort = 9099;
const int firestoreEmulatorPort = 8080;
const int functionsEmulatorPort = 5001;

// With the emulator define, the Claude features stay off unless this one is
// set too: a functions emulator then answers them (`tools/uat-functions.sh`).
const bool useFunctionsEmulator = bool.fromEnvironment(
  'USE_FUNCTIONS_EMULATOR',
);

/// True in an emulator build with no functions emulator to answer Claude.
const bool claudeUnreachable = useFirebaseEmulators && !useFunctionsEmulator;

// The emulators accept any API key, but the native FirebaseInstallations,
// which firebase_core's Swift package links, aborts the app at configure
// unless the key is 39 URL-safe characters starting with A. FIROptions rejects
// a malformed app id.
const FirebaseOptions emulatorOptions = FirebaseOptions(
  apiKey: 'A-demo-key-for-the-local-emulators-only',
  appId: '1:000000000000:ios:0000000000000000',
  messagingSenderId: '000000000000',
  projectId: emulatorProjectId,
  iosBundleId: 'com.screendead.penchant',
);

// Offline logging rests on the disk cache: it keeps queued writes across app
// restarts and answers reads with no signal. Settings apply only before
// Firestore's first use.
void _configureFirestoreCache({required bool onDisk}) {
  FirebaseFirestore.instance.settings = onDisk
      ? const Settings(
          persistenceEnabled: true,
          cacheSizeBytes: _firestoreCacheBytes,
        )
      : const Settings(persistenceEnabled: false);
}

// The SDK's own default, chosen on purpose: a journal's documents are a few
// hundred bytes, so this holds well over a hundred thousand entries before the
// SDK evicts any that no listener uses.
const int _firestoreCacheBytes = 100 * 1024 * 1024;

// Not awaited, and a failure is only reported: Bootstrap shows its retry
// screen when initializeFirebase throws, so a crash reporter that failed or
// hung would keep the user out of the app on every launch.
void _setCrashlyticsCollection(bool enabled) {
  unawaited(
    FirebaseCrashlytics.instance
        .setCrashlyticsCollectionEnabled(enabled)
        .catchError((Object e, StackTrace stack) {
          reportError(
            e,
            stack,
            context: 'while setting Crashlytics collection',
          );
        }),
  );
}

typedef RecordError =
    Future<void> Function(
      dynamic exception,
      StackTrace? stack, {
      dynamic reason,
      bool? printDetails,
      bool fatal,
    });

// Sends the exception, stack and literal context only. FlutterErrorDetails'
// informationCollector is left out: its diagnostics can describe widgets,
// and a Text widget's description carries its string, a habit name.
// recordFlutterError is avoided as it prints the error a second time. A
// failed upload is dropped: reporting it would come back here.
@visibleForTesting
ErrorForwarder crashlyticsForwarder(RecordError record) =>
    (FlutterErrorDetails details, {required bool fatal}) {
      record(
        details.exception,
        details.stack,
        reason: details.context?.toDescription(),
        printDetails: false,
        fatal: fatal,
      ).ignore();
    };

// DeviceCheck is fixed on the Mac: the fallback takes App Attest wherever the
// system says it is supported, and a Mac build carries no App Attest
// entitlement, so a macOS that began to say so would lose its tokens. On the
// iPhone the fallback covers only a device without App Attest, not an App
// Attest that fails.
AppleAppCheckProvider get _appCheckProvider =>
    defaultTargetPlatform == TargetPlatform.macOS
    ? const AppleDeviceCheckProvider()
    : const AppleAppAttestWithDeviceCheckFallbackProvider();

// One line in the device log per launch, saying whether this device would pass
// App Check. Not reportError: Crashlytics would get a report from every launch
// until the app is registered. PenchantSync shares the app's keychain group
// and so its cached token, which says nothing about its own bundle ID:
// [ownExchange] asks for a limited-use token, which is never cached.
Future<void> _logAppCheck({required bool ownExchange}) async {
  final Stopwatch watch = Stopwatch()..start();
  String outcome;
  try {
    if (ownExchange) {
      await FirebaseAppCheck.instance.getLimitedUseToken();
      outcome = 'token issued to this process';
    } else {
      final DateTime? expires =
          (await FirebaseAppCheck.instance.getTokenResult())?.expirationTime;
      outcome = expires == null
          ? 'no token'
          : 'token valid for '
                '${expires.difference(DateTime.now()).inMinutes} min';
    }
  } on FirebaseException catch (e) {
    outcome = 'failed, ${appCheckFailure(e.code, e.message)}';
  } on Object catch (e) {
    outcome = 'failed, ${e.runtimeType}';
  }
  final String line =
      'App Check (${_appCheckProvider.type}): $outcome, '
      'after ${watch.elapsedMilliseconds} ms';
  debugPrint(line);
  if (defaultTargetPlatform == TargetPlatform.macOS) {
    await logToMacConsole(line);
  }
}

/// Done once this launch's App Check line is written; null before Firebase
/// starts and on the emulators. Nothing of the user's may wait on it.
Future<void>? appCheckLogged;

/// The codes in a failed App Check request's [message], and nothing else of
/// it: the rest can hold the app's ID, request URLs and attestation hashes.
@visibleForTesting
String appCheckFailure(String code, String? message) => <String>[
  code,
  ...RegExp(
    r'HTTP status code: \d+|DCError\w*(?:\(\d+\))?|\b[A-Z]+(?:_[A-Z]+)+\b',
  ).allMatches(message ?? '').map((RegExpMatch m) => m[0]!).toSet(),
].join(', ');

// integration_test/all_test.dart runs every integration file, each of which
// starts Firebase, in one process; the settings and emulator calls must run
// once. A failure clears it so Bootstrap's retry starts again.
Future<void>? _started;

/// [diskCache] false keeps Firestore's cache in memory, for a process whose
/// container sign-out cannot reach (the Mac's PenchantSync).
Future<void> initializeFirebase({bool diskCache = true}) =>
    _started ??= _initializeFirebase(diskCache: diskCache).catchError((
      Object e,
      StackTrace s,
    ) {
      _started = null;
      Error.throwWithStackTrace(e, s);
    });

Future<void> _initializeFirebase({required bool diskCache}) async {
  if (!useFirebaseEmulators) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    errorForwarder = crashlyticsForwarder(
      FirebaseCrashlytics.instance.recordError,
    );
    // Set on every launch: the override persists, and an emulator build of
    // the same bundle ID on this device turned it off.
    _setCrashlyticsCollection(true);
    // Sets the provider and returns; no request is made or awaited here.
    await FirebaseAppCheck.instance.activate(providerApple: _appCheckProvider);
    appCheckLogged = _logAppCheck(ownExchange: !diskCache);
    _configureFirestoreCache(onDisk: diskCache);
    return;
  }

  final FirebaseApp app = await Firebase.initializeApp(
    options: emulatorOptions,
  );

  // initializeApp returns an already-configured native default app when the
  // API keys match, whatever project it points at.
  if (!app.options.projectId.startsWith('demo-')) {
    throw StateError(
      'USE_FIREBASE_EMULATORS is set but the default Firebase app points at '
      '"${app.options.projectId}". Refusing to start.',
    );
  }

  // Crashlytics has no emulator. The override persists across launches and
  // takes effect from the next one; the emulator build's Info.plist
  // (tools/strip-firebase-plist.sh) covers this launch.
  _setCrashlyticsCollection(false);

  // No App Check: the emulators check no App Check token.

  // The emulators lose their data on shutdown; an on-device cache would
  // outlive it.
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: false,
  );
  FirebaseFirestore.instance.useFirestoreEmulator(
    emulatorHost,
    firestoreEmulatorPort,
  );
  await FirebaseAuth.instance.useAuthEmulator(emulatorHost, authEmulatorPort);
  // Every callable goes through this region's instance; pointed at the
  // emulator even without the functions define, so none can reach production.
  FirebaseFunctions.instanceFor(
    region: functionsRegion,
  ).useFunctionsEmulator(emulatorHost, functionsEmulatorPort);
}
