import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/widgets/settings_card.dart';

/// Whether this device sends questions to be turned into queries: off until
/// the person turns it on in Settings, kept on this device only.
final askJournalEnabledProvider = NotifierProvider<AskJournalEnabled, bool>(
  AskJournalEnabled.new,
);

class AskJournalEnabled extends Notifier<bool> {
  static const String key = 'askJournal';

  bool _chosen = false;
  @override
  bool build() {
    _load(ref.read(_askJournalReadProvider));
    return false;
  }

  // A failed read leaves it off.
  Future<void> _load(Completer<void> read) async {
    final bool? saved;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      saved = prefs.getBool(key);
    } catch (e, stack) {
      reportError(e, stack, context: 'while reading the ask journal choice');
      if (!read.isCompleted) read.complete();
      return;
    }
    // A choice made while the read was in flight is newer than what it read.
    if (saved != null && !_chosen) {
      state = saved;
    }
    if (!read.isCompleted) read.complete();
  }

  Future<void> choose(bool on) async {
    _chosen = true;
    state = on;
    // A failed save still applies the choice until the app closes.
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, on);
    } catch (e, stack) {
      reportError(e, stack, context: 'while saving the ask journal choice');
    }
  }
}

final _askJournalReadProvider = Provider<Completer<void>>(
  (Ref ref) => Completer<void>(),
);

/// Done once [askJournalEnabledProvider] holds the saved choice (or failed to
/// read it), so that false means off rather than not yet known.
final askJournalChoiceReadProvider = FutureProvider<void>((Ref ref) {
  ref.read(askJournalEnabledProvider);
  return ref.read(_askJournalReadProvider).future;
});

/// The Settings row for [askJournalEnabledProvider]. Turning it on first
/// says what is sent, habit names included, and asks again; turning it off
/// needs no asking.
class AskJournalSetting extends ConsumerWidget {
  const AskJournalSetting({super.key});

  static const String label = 'Ask your journal';
  static const String subtitle =
      'Type a question; this device counts the answer.';
  static const String disclosureTitle = 'Send questions to be read?';
  static const String disclosure =
      'When you ask a question, its text, today’s date and your habits’ names '
      'and units are sent to Penchant’s server and on to Anthropic’s Claude, '
      'which writes a database query for it; a follow-up also sends this '
      'session’s earlier questions and the queries written for them. Habit '
      'names are encrypted everywhere else; here they leave this device. The query runs on this device, over a copy of your '
      'journal kept in memory while the page is open: your entries, amounts, '
      'times, tags, notes and every answer stay here. Anthropic does not use '
      'it for training and deletes it within 30 days. Switch this off to stop sending questions.';
  static const String turnOn = 'Turn on';
  static const String notNow = 'Not now';

  Future<void> _set(BuildContext context, WidgetRef ref, bool on) async {
    final AskJournalEnabled notifier = ref.read(
      askJournalEnabledProvider.notifier,
    );
    if (!on) {
      await notifier.choose(false);
      return;
    }
    final bool? agreed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text(disclosureTitle),
        content: const Text(disclosure),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(notNow),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(turnOn),
          ),
        ],
      ),
    );
    if (agreed ?? false) await notifier.choose(true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(claudeAllowedProvider)) {
      return const ClaudeNeedsEmailRow(label: label);
    }
    final bool on = ref.watch(askJournalEnabledProvider);
    return MergeSemantics(
      child: CardRow(
        label: label,
        subtitle: subtitle,
        onTap: () => _set(context, ref, !on),
        trailing: Switch.adaptive(
          value: on,
          activeTrackColor: Theme.of(context).colorScheme.primary,
          onChanged: (bool value) => _set(context, ref, value),
        ),
      ),
    );
  }
}
