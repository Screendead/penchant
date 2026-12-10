import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What the player does outside the screen: a tap and a sound at each change
/// of step, at each move inside one, in a countdown's last seconds and when
/// a bound is broken, since the person is mid-plank rather than looking;
/// and keeping the screen awake while it is open.
class PlayerEffects {
  const PlayerEffects();

  /// For tests: does nothing.
  static const PlayerEffects none = _NoEffects();

  // The channel of ios/Runner/WorkoutChannel.swift; its keep-awake and chime
  // methods work on every iOS the app supports.
  static const MethodChannel _channel = MethodChannel(
    'com.screendead.penchant/workouts',
  );

  // iOS's "Tink", which plays at the ringer volume, and "Tock", its lower
  // sibling.
  static const int _tink = 1057;
  static const int _tock = 1105;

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

  /// The next move of a step that holds several began.
  void move() {
    HapticFeedback.mediumImpact();
    _chime();
  }

  /// A bound was broken and its panel opened.
  void breach() {
    HapticFeedback.heavyImpact();
    _chime(id: _tock, twice: true);
  }

  /// The heart rate came into the step's range.
  void reached() => HapticFeedback.lightImpact();

  void keepAwake(bool on) {
    if (!_ios) return;
    _invoke('keepAwake', <String, Object>{'on': on});
  }

  void _chime({int id = _tink, bool twice = false}) {
    if (!_ios) {
      SystemSound.play(SystemSoundType.click);
      return;
    }
    _invoke('chime', <String, Object>{'id': id, 'twice': twice});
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
  void move() {}

  @override
  void breach() {}

  @override
  void reached() {}

  @override
  void keepAwake(bool on) {}
}
