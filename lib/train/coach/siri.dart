import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/app_lock/app_lock.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/journal_key/recovery_key_state.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/home/train_place.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/train_notices.dart';
import 'package:tracker/train/train_page.dart' show TrainPage;
import 'package:tracker/train/ui/train_ui.dart' show TrainPlace;
import 'package:tracker/widgets/undo_bar.dart';

// "Tell my coach in Penchant" (TellCoachIntent and CoachWords in
// ios/Runner/AppShortcuts.swift), on the pattern of Ask from Siri
// (lib/ask/ask_from_siri.dart): native keeps the words in memory until Dart
// takes them; the app opens the coach's chat, which sends them as if typed.

class CoachWordsChannel {
  const CoachWordsChannel([
    this._channel = const MethodChannel('com.screendead.penchant/coach_words'),
  ]);

  final MethodChannel _channel;

  /// The words waiting to be sent, once: native forgets them.
  Future<String?> take() async {
    try {
      return await _channel.invokeMethod<String>('take');
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e, stack) {
      reportError(e, stack, context: 'while taking words for the coach');
      return null;
    }
  }

  /// Called when native has new words to [take]; null stops listening.
  void onChanged(void Function()? changed) {
    _channel.setMethodCallHandler(
      changed == null
          ? null
          : (MethodCall call) async {
              if (call.method != 'changed') {
                throw MissingPluginException();
              }
              changed();
            },
    );
  }
}

final coachWordsChannelProvider = Provider<CoachWordsChannel>(
  (ref) => const CoachWordsChannel(),
);

/// Only the iPhone app declares the intent.
final coachWordsSupportedProvider = Provider<bool>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS,
);

/// Words Siri handed over for the coach: in memory only, dropped on sign-out
/// and when another account signs in.
final pendingCoachWordsProvider = NotifierProvider<PendingCoachWords, String?>(
  PendingCoachWords.new,
);

class PendingCoachWords extends Notifier<String?> {
  @override
  String? build() {
    // Not a watch: at a cold launch the words can come before Auth restores
    // the session, and that first uid must not drop them.
    ref.listen<String?>(
      userProvider.select((AsyncValue<User?> user) => user.value?.uid),
      (String? before, String? after) {
        if (before != null && before != after) state = null;
      },
    );
    return null;
  }

  void request(String words) {
    final String w = words.trim();
    if (w.isEmpty || w.length > maxPersonMessage) return;
    final AsyncValue<User?> user = ref.read(userProvider);
    if (user.hasValue && !user.isLoading && user.value == null) return;
    state = w;
  }

  void clear() => state = null;
}

enum CoachWordsOutcome {
  /// Sent from the coach's chat, as if typed.
  send,

  /// Account Settings, to add and verify an email address.
  verifyEmail,

  /// Train, which is not set up: there is no coach to tell.
  setUp,

  /// An emulator build, which has no service to ask.
  noService,
}

typedef CoachWords = ({String words, CoachWordsOutcome outcome});

/// The pending words once someone is signed in, past the lock and the
/// journal key, and whether Claude may be asked is known; null until then.
final coachWordsReadyProvider = Provider<CoachWords?>((Ref ref) {
  final String? words = ref.watch(pendingCoachWordsProvider);
  if (words == null || ref.watch(userProvider).value == null) return null;
  if (ref.watch(appLockProvider).covered) return null;
  if (ref.watch(journalKeyPendingProvider) ||
      ref.watch(journalNeedsRecoveryKeyProvider) ||
      ref.watch(sealerProvider) == null) {
    return null;
  }
  if (!ref.watch(userProfileProvider).hasValue) return null;
  CoachWords to(CoachWordsOutcome outcome) => (words: words, outcome: outcome);
  if (!ref.watch(claudeAllowedProvider)) {
    return to(CoachWordsOutcome.verifyEmail);
  }
  // What CoachTalk.turn reads, so the first turn after a cold launch does
  // not fail for want of it.
  final AsyncValue<TrainingProfile?> profile = ref.watch(
    trainingProfileProvider,
  );
  final AsyncValue<List<SessionLog>> logs = ref.watch(sessionLogsProvider);
  if (!profile.hasValue || profile.isLoading) return null;
  if (profile.value == null) return to(CoachWordsOutcome.setUp);
  if (!logs.hasValue || logs.isLoading) return null;
  if (ref.watch(coachCallProvider) == null) {
    return to(CoachWordsOutcome.noService);
  }
  return to(CoachWordsOutcome.send);
});

/// Takes words the launch came with and hears later ones, for the life of
/// the app; MyApp keeps it alive.
final coachWordsListenerProvider = Provider<void>((ref) {
  if (!ref.watch(coachWordsSupportedProvider)) return;
  final CoachWordsChannel channel = ref.watch(coachWordsChannelProvider);
  bool disposed = false;
  Future<void> take() async {
    final String? words = await channel.take();
    if (words != null && !disposed) {
      ref.read(pendingCoachWordsProvider.notifier).request(words);
    }
  }

  channel.onChanged(() => unawaited(take()));
  ref.onDispose(() {
    disposed = true;
    channel.onChanged(null);
  });
  unawaited(take());
});

const String coachVerifyNotice =
    'To tell your coach from Siri, add and verify an email address first. '
    'Nothing was sent.';
const String coachSetUpNotice =
    'To tell your coach from Siri, set up Train first. Nothing was sent.';
const String coachNoServiceNotice =
    'This build has no coach to tell. Nothing was sent.';

/// MyApp's handling of ready words: the coach's chat brought to the top or
/// opened, where [takeCoachWords] sends them; or the place that says why
/// not, with the words dropped.
void openCoachWords(
  NavigatorState navigator,
  ScaffoldMessengerState? messenger,
  WidgetRef ref,
  CoachWords words,
) {
  if (words.outcome == CoachWordsOutcome.send) {
    bool home = false;
    navigator.popUntil((Route<dynamic> r) {
      home = TrainPage.isHome(r.settings.name);
      return home || r.isFirst;
    });
    if (home) {
      ref.read(trainPlaceProvider.notifier).go(TrainPlace.coach);
    } else {
      navigator.pushNamed(TrainPage.routeOf(TrainPlace.coach));
    }
    return;
  }
  ref.read(pendingCoachWordsProvider.notifier).clear();
  navigator.popUntil((Route<dynamic> r) => r.isFirst);
  final String notice = switch (words.outcome) {
    CoachWordsOutcome.verifyEmail => coachVerifyNotice,
    CoachWordsOutcome.setUp => coachSetUpNotice,
    _ => coachNoServiceNotice,
  };
  switch (words.outcome) {
    case CoachWordsOutcome.verifyEmail:
      navigator.pushNamed('/settings/account');
    case CoachWordsOutcome.setUp:
      navigator.pushNamed(trainRoute);
    case CoachWordsOutcome.noService:
    case CoachWordsOutcome.send:
      break;
  }
  if (messenger != null) showUndoBar(messenger, TextSpan(text: notice));
}

/// For the coach's chat: the words to send now, taken so they send once;
/// null when none are ready.
String? takeCoachWords(WidgetRef ref) {
  final CoachWords? ready = ref.read(coachWordsReadyProvider);
  if (ready == null || ready.outcome != CoachWordsOutcome.send) return null;
  ref.read(pendingCoachWordsProvider.notifier).clear();
  return ready.words;
}
