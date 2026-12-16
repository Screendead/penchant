import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/errors/report_error.dart';

/// Whether When you eat, still being built, shows on this device: off until
/// turned on under Settings › Preview. It reads the food log and stores
/// nothing, so turning it off only hides its row and page.
final eatingClockPreviewProvider = NotifierProvider<EatingClockPreview, bool>(
  EatingClockPreview.new,
);

class EatingClockPreview extends Notifier<bool> {
  /// Kept across sign-out, as the theme is: a choice about this device.
  static const String enabledKey = 'preview.eatingClock';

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
        context: 'while reading the When you eat preview switch',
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
        context: 'while saving the When you eat preview switch',
      );
    }
  }
}
