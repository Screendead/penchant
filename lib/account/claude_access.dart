import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/account/account.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/providers/account_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/widgets/settings_card.dart';

/// Whether this account may use Claude: an email address verified, or Sign
/// in with Apple (Apple verifies every Apple ID), never a guest. The server
/// refuses everyone else (`verifiedCaller`, functions/caller.js), so every
/// Claude provider is null without it.
final claudeAllowedProvider = Provider<bool>((Ref ref) {
  final bool verified = ref.watch(
    userProfileProvider.select(
      (AsyncValue<User?> user) =>
          (user.value?.emailVerified ?? false) || signsInWithApple(user.value),
    ),
  );
  // Linking leaves a User anonymous; Account reads the live one.
  return verified && !ref.read(accountProvider).isGuest;
});

/// Where the callables run (functions/index.js): London.
const String functionsRegion = 'europe-west2';

const String claudeNeedsEmail = 'Add and verify an email address first.';

/// Calls the Cloud Function [name] with [data]. A `permission-denied` answer
/// may come from an ID token minted before the email was verified, whose
/// `email_verified` claim stays false until it refreshes, so the token is
/// refreshed once and the call made again.
///
/// The SDK starts [timeout] only once it has its ID and App Check tokens, and
/// nothing bounds the wait for those, so each call is also bounded here.
Future<Object?> callClaude(
  String name,
  Duration timeout,
  Map<String, Object?> data,
) async {
  final HttpsCallable callable = FirebaseFunctions.instanceFor(
    region: functionsRegion,
  ).httpsCallable(name, options: HttpsCallableOptions(timeout: timeout));
  Future<Object?> call() async =>
      (await callable
              .call<Object?>(data)
              .timeout(timeout + const Duration(seconds: 10)))
          .data;
  final Stopwatch watch = Stopwatch()..start();
  bool retried = false;
  try {
    Object? answer;
    try {
      answer = await call();
    } on FirebaseFunctionsException catch (e) {
      if (e.code != 'permission-denied') rethrow;
      retried = true;
      await FirebaseAuth.instance.currentUser?.getIdToken(true);
      answer = await call();
    }
    diag.event(DiagCode.claudeCall, <String, Object>{
      'fn': DiagReason(name),
      'ms': watch.elapsed,
      'retried': retried,
    });
    return answer;
  } catch (e) {
    diag.event(DiagCode.claudeCallFailed, <String, Object>{
      'fn': DiagReason(name),
      'ms': watch.elapsed,
      'retried': retried,
      'code': DiagReason(switch (e) {
        FirebaseFunctionsException(:final String code) => code,
        TimeoutException() => 'timeout',
        _ => e.runtimeType.toString(),
      }),
    });
    rethrow;
  }
}

/// A Claude switch's row while [claudeAllowedProvider] is false: off, the
/// switch disabled, and a tap opening Account Settings to add and verify an
/// email.
class ClaudeNeedsEmailRow extends StatelessWidget {
  const ClaudeNeedsEmailRow({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: CardRow(
      label: label,
      subtitle: claudeNeedsEmail,
      onTap: () => Navigator.of(context).pushNamed('/settings/account'),
      trailing: const Switch.adaptive(value: false, onChanged: null),
    ),
  );
}
