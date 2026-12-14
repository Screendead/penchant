import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skin_art/lava/lava_palette.dart';
import 'package:tracker/design/skin_art/lava/lava_skin.dart';
import 'package:tracker/design/skins/skin.dart';

// A resting control is shown from images (LavaBake). They must hold all of
// what a live paint draws, with no seam where the strips meet: compared
// here with the same control painted live in the last instant of a press.

const double _ratio = 3;
const Size _canvas = Size(240, 140);

Future<Uint8List> _pixels(void Function(Canvas canvas) paint) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  final Canvas canvas = Canvas(recorder)..scale(_ratio);
  canvas.drawRect(
    Offset.zero & _canvas,
    Paint()..color = const Color(0xFF14100E),
  );
  paint(canvas);
  final ui.Picture picture = recorder.endRecording();
  final ui.Image image = picture.toImageSync(
    (_canvas.width * _ratio).round(),
    (_canvas.height * _ratio).round(),
  );
  picture.dispose();
  final ByteData data = (await image.toByteData())!;
  image.dispose();
  return data.buffer.asUint8List();
}

void main() {
  const LavaSkin skin = LavaSkin();
  const List<(SkinPart, Rect, double, bool)> cases =
      <(SkinPart, Rect, double, bool)>[
        (SkinPart.card, Rect.fromLTWH(20, 20, 200, 100), 20, false),
        (SkinPart.tile, Rect.fromLTWH(20.5, 20.25, 163.4, 58.7), 16, false),
        (SkinPart.circleButton, Rect.fromLTWH(20, 20, 44, 44), 22, false),
        (SkinPart.trainOutline, Rect.fromLTWH(20, 20, 180, 48), 24, false),
        (SkinPart.filledButton, Rect.fromLTWH(20, 20, 180, 48), 24, true),
        (SkinPart.outlinedButton, Rect.fromLTWH(20, 20, 180, 48), 24, true),
      ];

  for (final (SkinPart part, Rect rect, double radius, bool body) in cases) {
    testWidgets('Lava: a resting ${part.name} from images is its live paint', (
      WidgetTester tester,
    ) async {
      tester.view.devicePixelRatio = _ratio;
      addTearDown(tester.view.reset);
      SkinSurface surface(double sincePress) => SkinSurface(
        part: part,
        rect: rect,
        radius: radius,
        palette: LavaPalette.dark,
        seed: 7,
        sincePress: sincePress,
      );
      void paint(Canvas canvas, SkinSurface s) =>
          body ? skin.paintBody(canvas, s) : skin.paintOver(canvas, s);
      late Uint8List baked, live;
      await tester.runAsync(() async {
        baked = await _pixels((Canvas c) => paint(c, surface(double.infinity)));
        // The press has all but played out: painted live, and a hair from
        // rest.
        live = await _pixels((Canvas c) => paint(c, surface(0.9999)));
      });
      int worst = 0, off = 0;
      for (int i = 0; i < baked.length; i++) {
        final int d = (baked[i] - live[i]).abs();
        if (d > worst) worst = d;
        if (d > 12) off++;
      }
      // An image redrawn off the pixel grid is resampled, which softens an
      // edge by a few levels; a clipped glow or a seam is far more.
      expect(worst, lessThan(32), reason: 'worst channel difference');
      expect(off / baked.length, lessThan(0.0005), reason: 'share over 12');
    });
  }
}
