import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/errors/report_error.dart';

/// Whether Today draws what is still in you, still being built: off until
/// turned on under Settings › Preview. It reads entries already in the
/// journal and stores nothing of its own.
final bodyLoadPreviewProvider = NotifierProvider<BodyLoadPreview, bool>(
  BodyLoadPreview.new,
);

class BodyLoadPreview extends Notifier<bool> {
  /// Kept across sign-out, as the theme is: a choice about this device.
  static const String enabledKey = 'preview.inYourSystem';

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
      reportError(e, stack, context: 'while reading a preview switch');
    }
  }

  Future<void> set(bool on) async {
    await _loaded;
    state = on;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(enabledKey, on);
    } catch (e, stack) {
      reportError(e, stack, context: 'while saving a preview switch');
    }
  }
}

/// When the person usually goes to bed, in minutes after midnight: where
/// the readout gives its second figure. A device preference, not journal
/// content.
final bodyLoadBedProvider = NotifierProvider<BodyLoadBed, int>(BodyLoadBed.new);

class BodyLoadBed extends Notifier<int> {
  static const String key = 'preview.inYourSystem.bed';
  static const int usual = 23 * 60;

  late Future<void> _loaded;

  @override
  int build() {
    _loaded = _load();
    return usual;
  }

  Future<void> _load() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final int? stored = prefs.getInt(key);
      if (stored != null && stored >= 0 && stored < 24 * 60) state = stored;
    } catch (e, stack) {
      reportError(e, stack, context: 'while reading the bedtime');
    }
  }

  Future<void> set(int minute) async {
    await _loaded;
    state = minute;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setInt(key, minute);
    } catch (e, stack) {
      reportError(e, stack, context: 'while saving the bedtime');
    }
  }
}
