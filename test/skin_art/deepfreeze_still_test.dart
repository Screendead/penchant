// Deep Freeze keeps its resting ice as images cut to where each piece
// paints (IceStill). A bound drawn too tight would clip frost or a shadow
// with nothing to show for it but a missing edge on a phone, so each piece
// is drawn both ways here and the two must match.
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/design/skin_art/deepfreeze/deepfreeze.dart';

// As a frame reaches the screen: paint in points, on a layer scaled to the
// screen's pixels.
Future<Uint8List> _draw(
  ui.Size size,
  double ratio,
  void Function(ui.Canvas canvas) paint,
) async {
  final ui.PictureRecorder recorder = ui.PictureRecorder();
  paint(ui.Canvas(recorder));
  final ui.Picture picture = recorder.endRecording();
  final ui.SceneBuilder builder = ui.SceneBuilder()
    ..pushTransform(
      Float64List.fromList(<double>[
        ratio, 0, 0, 0, //
        0, ratio, 0, 0,
        0, 0, 1, 0,
        0, 0, 0, 1,
      ]),
    )
    ..addPicture(ui.Offset.zero, picture)
    ..pop();
  final ui.Scene scene = builder.build();
  final ui.Image image = await scene.toImage(
    (size.width * ratio).ceil(),
    (size.height * ratio).ceil(),
  );
  scene.dispose();
  picture.dispose();
  final ByteData data = (await image.toByteData())!;
  image.dispose();
  return data.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final double ratio =
      ui.PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 3;
  const ui.Size room = ui.Size(390, 420);
  // Pieces sit where layout puts them: not on a whole point, but on a whole
  // pixel of the screen.
  final ui.Offset at = ui.Offset(16 + 1 / ratio, 40 + 2 / ratio);

  ui.RRect slab(double width, double height, double radius) =>
      ui.RRect.fromRectAndRadius(
        at & ui.Size(width, height),
        ui.Radius.circular(radius),
      );

  final Map<String, void Function(ui.Canvas, IceTones)> pieces =
      <String, void Function(ui.Canvas, IceTones)>{
        for (final (IceSlabStyle style, ui.RRect r, double? band)
            in <(IceSlabStyle, ui.RRect, double?)>[
              (IceSlabStyle.card, slab(358, 190, 22), null),
              (IceSlabStyle.card, slab(112, 62, 14), 5),
              (IceSlabStyle.card, slab(300, 44, 22), null),
              (IceSlabStyle.sheet, slab(358, 320, 28), null),
              (IceSlabStyle.bar, slab(358, 68, 26), null),
              (IceSlabStyle.filled, slab(358, 52, 26), null),
              (IceSlabStyle.outlined, slab(200, 48, 24), null),
              (IceSlabStyle.coin, slab(56, 56, 28), null),
            ])
          for (final bool dress in <bool>[false, true])
            for (final bool disabled in <bool>[false, true])
              '${style.name} ${r.width.round()}x${r.height.round()}'
                      '${dress ? ' dress' : ''}${disabled ? ' disabled' : ''}':
                  (ui.Canvas c, IceTones t) {
                    final IceControl control = IceControl(
                      r,
                      style: style,
                      seed: 7,
                      band: band,
                    );
                    addTearDown(control.dispose);
                    control.paint(c, t, dress: dress, disabled: disabled);
                  },
        // As the Day Dial paints it: about its own centre, in its own units.
        'the dial rim': (ui.Canvas c, IceTones t) {
          c
            ..translate(195, 200)
            ..scale(0.8125);
          final IceDialRim rim = IceDialRim(
            center: ui.Offset.zero,
            radius: 150,
            width: 13.5,
          );
          addTearDown(rim.dispose);
          rim.paint(c, t);
        },
        'the gem': (ui.Canvas c, IceTones t) {
          final IceLogGem gem = IceLogGem(
            center: at + const ui.Offset(60, 60),
            radius: 30,
          );
          addTearDown(gem.dispose);
          gem.icicles.paint(c, t);
          gem.paintOverlay(c, t);
        },
      };

  for (final MapEntry<String, void Function(ui.Canvas, IceTones)> piece
      in pieces.entries) {
    for (final IceTones tones in <IceTones>[
      IceTones.of(DeepFreezePalette.light),
      IceTones.of(DeepFreezePalette.dark),
    ]) {
      test('${piece.key}, ${tones.dark ? 'dark' : 'light'}', () async {
        addTearDown(() => IceStill.picturesOnly = false);
        IceStill.picturesOnly = true;
        final Uint8List drawn = await _draw(
          room,
          ratio,
          (ui.Canvas c) => piece.value(c, tones),
        );
        IceStill.picturesOnly = false;
        expect(IceStill.held, 0);
        final Uint8List kept = await _draw(
          room,
          ratio,
          (ui.Canvas c) => piece.value(c, tones),
        );
        expect(IceStill.held, greaterThan(0));
        expect(drawn.any((int v) => v != 0), isTrue);
        int worst = 0, apart = 0;
        for (int i = 0; i < drawn.length; i++) {
          final int d = (drawn[i] - kept[i]).abs();
          if (d > worst) worst = d;
          if (d > 8) apart++;
        }
        // A speck or an edge lands a fraction of a pixel differently when
        // it is drawn into an image first (measured: 29 at worst, on 485
        // channel values of the rim's six million). A clipped stroke or
        // shadow is thousands of them, most far further apart.
        expect(worst, lessThanOrEqualTo(40));
        expect(apart, lessThanOrEqualTo(1000));
      });
    }
  }
}
