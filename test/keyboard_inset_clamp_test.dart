import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/widgets/keyboard_inset_clamp.dart';

void main() {
  test('a real keyboard passes through; a negative or overshot inset is '
      'clamped', () {
    // A portrait iPhone keyboard, and a landscape one with its suggestions.
    expect(KeyboardInsetClamp.clamp(336, 874), 336);
    expect(KeyboardInsetClamp.clamp(240, 402), 240);
    expect(KeyboardInsetClamp.clamp(-120, 874), 0);
    expect(KeyboardInsetClamp.clamp(3000, 874), closeTo(582.67, 0.01));
  });
}
