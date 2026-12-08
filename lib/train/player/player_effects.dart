import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What the player does outside the screen: a tap and a sound at each change
/// of step and in a countdown's last seconds, since the person is mid-plank
/// rather than looking; and keeping the screen awake while it is open.
class PlayerEffects {
  const PlayerEffects();

  /// For tests: does nothing.
  static const PlayerEffects none = _NoEffects();

  // The channel of ios/Runner/WorkoutChannel.swift; its keep-awake and chime
  // methods work on every iOS the app supports.
  static const MethodChannel _channel = MethodChannel(
    'com.screendead.penchant/workouts',
  );

  // iOS's "Tink", which plays at the ringer volume.
  static const int _tink = 1057;

  bool get _ios => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// A new step began, or the session ended.
  void transition() {
    HapticFeedback.heavyImpact();
    _chime(twice: true);
  }

  /// One of a countdown's last three seconds.
  void countdown() {
    HapticFeedback.selectionClick();
    _chime();
  }

  void keepAwake(bool on) {
    if (!_ios) return;
    _invoke('keepAwake', <String, Object>{'on': on});
  }

  void _chime({bool twice = false}) {
    if (!_ios) {
      SystemSound.play(SystemSoundType.click);
      return;
    }
    _invoke('chime', <String, Object>{'id': _tink, 'twice': twice});
  }

  void _invoke(String method, Map<String, Object> args) {
    _channel.invokeMethod<void>(method, args).catchError((Object _) {});
  }
}

class _NoEffects extends PlayerEffects {
  const _NoEffects();

  @override
  void transition() {}

  @override
  void countdown() {}

  @override
  void keepAwake(bool on) {}
}
