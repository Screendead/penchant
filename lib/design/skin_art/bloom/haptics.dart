import 'package:flutter/services.dart';

// Bloom's touch is light and soft: a tap as a bud opens, the faintest tick
// as a petal lets go, nothing heavy anywhere.
abstract final class BloomHaptics {
  static Future<void> press() => HapticFeedback.lightImpact();
  static Future<void> bloom() => HapticFeedback.selectionClick();
  static Future<void> saved() => HapticFeedback.lightImpact();
  static Future<void> themeSwitched() => HapticFeedback.lightImpact();
  static Future<void> placeSwitched() => HapticFeedback.selectionClick();
}
