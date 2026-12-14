import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/providers/power_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const MethodChannel channel = MethodChannel(powerChannelName);
  final TestDefaultBinaryMessenger messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  test('Low Power Mode and a warm device save; a hot one spends nothing', () {
    SkinBudget of(bool low, int thermal) =>
        skinBudgetFor(<Object?, Object?>{'lowPower': low, 'thermal': thermal});
    expect(of(false, 0), SkinBudget.normal);
    expect(of(true, 0), SkinBudget.saving);
    expect(of(false, 1), SkinBudget.saving);
    expect(of(false, 2), SkinBudget.none);
    expect(of(true, 3), SkinBudget.none);
    expect(skinBudgetFor(null), SkinBudget.normal);
  });

  test('the budget is read once and follows what the device reports', () async {
    messenger.setMockMethodCallHandler(
      channel,
      (MethodCall call) async => <String, Object>{
        'lowPower': true,
        'thermal': 0,
      },
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);
    final List<SkinBudget?> seen = <SkinBudget?>[];
    container.listen(
      skinBudgetProvider,
      (_, AsyncValue<SkinBudget> next) => seen.add(next.value),
    );
    await pumpEventQueue();
    expect(seen.last, SkinBudget.saving);
    await messenger.handlePlatformMessage(
      powerChannelName,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('changed', <String, Object>{
          'lowPower': false,
          'thermal': 2,
        }),
      ),
      (_) {},
    );
    await pumpEventQueue();
    expect(seen.last, SkinBudget.none);
  });

  test(
    'with no channel the budget stays unset, which reads as normal',
    () async {
      final ProviderContainer container = ProviderContainer();
      addTearDown(container.dispose);
      container.listen(skinBudgetProvider, (_, _) {});
      await pumpEventQueue();
      expect(container.read(skinBudgetProvider).value, isNull);
    },
  );
}
