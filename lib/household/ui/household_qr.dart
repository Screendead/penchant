import 'package:barcode/barcode.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// [data] as a QR code: dark modules on a light field with a four-module
/// quiet zone, in dark mode too, since scanners expect dark on light.
class HouseholdQr extends StatelessWidget {
  const HouseholdQr({
    super.key,
    required this.data,
    required this.size,
    required this.label,
  });

  final String data;
  final double size;
  final String label;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool onSurfaceDark =
        scheme.onSurface.computeLuminance() < scheme.surface.computeLuminance();
    final Color ink = onSurfaceDark ? scheme.onSurface : scheme.surface;
    final Color field = onSurfaceDark ? scheme.surface : scheme.onSurface;
    return Semantics(
      label: label,
      image: true,
      child: ClipRRect(
        borderRadius: skinRadius(context, 16),
        child: CustomPaint(
          size: Size.square(size),
          painter: _QrPainter(data, ink: ink, field: field),
        ),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.data, {required this.ink, required this.field});

  final String data;
  final Color ink;
  final Color field;

  static final Barcode _qr = Barcode.qrCode(
    errorCorrectLevel: BarcodeQRCorrectionLevel.medium,
  );

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = field);
    // Each bar is one row of modules tall, so a unit-square make gives the
    // code's size in modules.
    final int modules = (1 / _qr.make(data, width: 1, height: 1).first.height)
        .round();
    const int quiet = 4;
    final double cell = size.width / (modules + 2 * quiet);
    final double side = cell * modules;
    final double origin = cell * quiet;
    final Paint paint = Paint()
      ..color = ink
      ..isAntiAlias = false;
    for (final BarcodeElement e in _qr.make(data, width: side, height: side)) {
      if (e is BarcodeBar && e.black) {
        canvas.drawRect(
          Rect.fromLTWH(origin + e.left, origin + e.top, e.width, e.height),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) =>
      old.data != data || old.ink != ink || old.field != field;
}
