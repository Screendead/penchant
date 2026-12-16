import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/widgets/settings_card.dart';

/// Whether Chapters, still being built, shows on this device: off until
/// turned on under Settings › Preview. Off, its menu item is absent; names
/// already kept stay in their sealed file.
final chaptersPreviewProvider = NotifierProvider<ChaptersPreview, bool>(
  ChaptersPreview.new,
);

class ChaptersPreview extends Notifier<bool> {
  /// Kept across sign-out, as the theme is: a choice about this device.
  static const String enabledKey = 'preview.chapters';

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
        context: 'while reading the Chapters preview switch',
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
      reportError(
        e,
        stack,
        context: 'while saving the Chapters preview switch',
      );
    }
  }
}

/// Settings › Preview's row for Chapters.
class ChaptersPreviewRow extends ConsumerWidget {
  const ChaptersPreviewRow({super.key});

  static const String label = 'Chapters';
  static const String body =
      'Your history split into stretches where several things changed '
      'together. Still being built, so it may change.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool on = ref.watch(chaptersPreviewProvider);
    Future<void> set(bool value) =>
        ref.read(chaptersPreviewProvider.notifier).set(value);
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
