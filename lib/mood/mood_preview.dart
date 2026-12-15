import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/errors/report_error.dart';

/// Whether Mood, still being built, shows on this device: off until turned
/// on under Settings › Preview. Every mood surface checks it and is absent
/// while it is off. It hides surfaces only: logs already written stay in the
/// journal, its export, backup and deletion whatever it says.
final moodPreviewProvider = NotifierProvider<MoodPreview, bool>(
  MoodPreview.new,
);

class MoodPreview extends Notifier<bool> {
  /// Kept across sign-out, as the theme is: a choice about this device.
  static const String enabledKey = 'preview.mood';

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
      reportError(e, stack, context: 'while reading the Mood preview switch');
    }
  }

  Future<void> set(bool on) async {
    await _loaded;
    state = on;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(enabledKey, on);
    } catch (e, stack) {
      reportError(e, stack, context: 'while saving the Mood preview switch');
    }
  }
}
