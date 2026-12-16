import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/widgets/settings_card.dart';

/// Whether Call it, still being built, shows on this device: off until
/// turned on under Settings › Preview. Off, nothing reads or writes calls;
/// calls already made stay sealed on the device.
final callItPreviewProvider = NotifierProvider<CallItPreview, bool>(
  CallItPreview.new,
);

class CallItPreview extends Notifier<bool> {
  /// Kept across sign-out, as the theme is: a choice about this device.
  static const String enabledKey = 'preview.callIt';

  late Future<void> _loaded;

  @override
  bool build() {
    _loaded = _load();
    return false;
  }

  Future<void> _load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      state = prefs.getBool(enabledKey) ?? false;
    } catch (e, stack) {
      reportError(
        e,
        stack,
        context: 'while reading the Call it preview switch',
      );
    }
  }

  Future<void> set(bool on) async {
    await _loaded;
    state = on;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(enabledKey, on);
    } catch (e, stack) {
      reportError(e, stack, context: 'while saving the Call it preview switch');
    }
  }
}

/// Its row in Settings › Preview.
class CallItPreviewRow extends ConsumerWidget {
  const CallItPreviewRow({super.key});

  static const String label = 'Call it';
  static const String body =
      'Guess your week on Monday; the weekly review scores how it went.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool on = ref.watch(callItPreviewProvider);
    Future<void> set(bool value) =>
        ref.read(callItPreviewProvider.notifier).set(value);
    return MergeSemantics(
      child: CardRow(
        label: label,
        subtitle: body,
        onTap: () => set(!on),
        trailing: Switch.adaptive(
          value: on,
          activeTrackColor: Theme.of(context).colorScheme.primary,
          onChanged: set,
        ),
      ),
    );
  }
}
