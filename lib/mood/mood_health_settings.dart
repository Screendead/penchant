import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/mood/state_of_mind.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/widgets/settings_card.dart';

abstract final class MoodHealthCopy {
  static const String label = 'Write moods to Apple Health';
  static const String body =
      'Each mood you log goes to Health as a State of Mind: how pleasant it '
      'was and the nearest of Apple’s words. Written by this iPhone; edits '
      'and Undo follow. They are your Health data: signing out leaves them '
      'there.';
  static const String refused =
      'Health did not allow it. To change that, open Settings › Health › '
      'Data Access & Devices › Penchant.';
  static const String removeTitle = 'Remove from Health too?';
  static const String removeBody =
      'Penchant stops writing your moods to Health. What it already wrote '
      'stays there unless you remove it now.';
  static const String keep = 'Keep';
  static const String remove = 'Remove';
}

/// The State of Mind switch for Settings' Preview card while Mood is on:
/// none on a Mac, before iOS 18, or signed out.
List<Widget> moodHealthRows(WidgetRef ref) {
  final String? uid = ref.watch(
    userProvider.select((AsyncValue<User?> u) => u.value?.uid),
  );
  final bool supported = ref.watch(stateOfMindSupportedProvider).value ?? false;
  return <Widget>[if (uid != null && supported) MoodHealthRow(uid: uid)];
}

class MoodHealthRow extends ConsumerWidget {
  const MoodHealthRow({super.key, required this.uid});

  final String uid;

  static const Key switchKey = ValueKey<String>('mood-health-switch');

  Future<void> _set(
    BuildContext context,
    WidgetRef ref, {
    required bool on,
  }) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final StateOfMindWriter writer = ref.read(stateOfMindWriterProvider);
    final StateOfMindChoice choice = ref.read(
      stateOfMindChoiceProvider(uid).notifier,
    );
    if (on) {
      if (await writer.requestWrite()) {
        await choice.choose(on: true);
      } else {
        messenger.showSnackBar(
          const SnackBar(content: Text(MoodHealthCopy.refused)),
        );
      }
      return;
    }
    final bool remove =
        await showDialog<bool>(
          context: context,
          builder: (BuildContext context) => AlertDialog(
            scrollable: true,
            title: const Text(MoodHealthCopy.removeTitle),
            content: const Text(MoodHealthCopy.removeBody),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text(MoodHealthCopy.keep),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text(MoodHealthCopy.remove),
              ),
            ],
          ),
        ) ??
        false;
    await choice.choose(on: false);
    if (remove) await writer.deleteAll();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool on = ref.watch(stateOfMindChoiceProvider(uid));
    return MergeSemantics(
      child: CardRow(
        label: MoodHealthCopy.label,
        subtitle: MoodHealthCopy.body,
        onTap: () => _set(context, ref, on: !on),
        trailing: Switch.adaptive(
          key: switchKey,
          value: on,
          activeTrackColor: Theme.of(context).colorScheme.primary,
          onChanged: (bool value) => _set(context, ref, on: value),
        ),
      ),
    );
  }
}
