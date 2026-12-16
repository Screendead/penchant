import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/errors/report_error.dart';

/// Whether the session player lays last time's run of the same session
/// under this one: off until turned on under Settings › Preview. It reads
/// what the log and Health already hold and keeps nothing.
final ghostPreviewProvider = NotifierProvider<GhostPreview, bool>(
  GhostPreview.new,
);

class GhostPreview extends Notifier<bool> {
  /// Kept across sign-out, as the theme is: a choice about this device.
  static const String enabledKey = 'preview.ghost';

  static const String label = 'Race last time';
  static const String body =
      'In a session, your heart rate from the last run of it, step by step.';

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
        context: 'while reading the last-time preview switch',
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
        context: 'while saving the last-time preview switch',
      );
    }
  }
}
