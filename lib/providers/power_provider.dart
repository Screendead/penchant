import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/design/skins/skin.dart';

// PowerChannel in ios/Runner and macos/Runner: Low Power Mode and the
// device's thermal state (0 nominal, 1 fair, 2 serious, 3 critical), read
// once and again whenever either changes. Nothing is stored or sent.
const String powerChannelName = 'com.screendead.penchant/power';

/// What a theme's motion may spend in that state: less in Low Power Mode or
/// on a warm device, nothing ambient on a hot one.
SkinBudget skinBudgetFor(Object? state) {
  if (state is! Map) return SkinBudget.normal;
  final Object? thermal = state['thermal'];
  if (thermal is int && thermal >= 2) return SkinBudget.none;
  return state['lowPower'] == true || thermal == 1
      ? SkinBudget.saving
      : SkinBudget.normal;
}

/// The budget now. Normal where the platform has no channel (tests).
final StreamProvider<SkinBudget> skinBudgetProvider =
    StreamProvider<SkinBudget>((Ref ref) {
      const MethodChannel channel = MethodChannel(powerChannelName);
      final StreamController<SkinBudget> budgets =
          StreamController<SkinBudget>();
      channel.setMethodCallHandler((MethodCall call) async {
        if (call.method == 'changed' && !budgets.isClosed) {
          budgets.add(skinBudgetFor(call.arguments));
        }
      });
      ref.onDispose(() {
        channel.setMethodCallHandler(null);
        budgets.close();
      });
      channel
          .invokeMethod<Object?>('state')
          .then((Object? state) {
            if (!budgets.isClosed) budgets.add(skinBudgetFor(state));
          })
          .catchError(
            (Object _) {},
            test: (Object e) {
              return e is MissingPluginException || e is PlatformException;
            },
          );
      return budgets.stream;
    });
