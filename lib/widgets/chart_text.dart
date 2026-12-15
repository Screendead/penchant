import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

TextPainter _layOut(
  BuildContext context,
  InlineSpan text, {
  int maxLines = 1,
  double maxWidth = double.infinity,
}) => TextPainter(
  text: TextSpan(style: DefaultTextStyle.of(context).style, children: [text]),
  textDirection: TextDirection.ltr,
  textScaler: MediaQuery.textScalerOf(context),
  maxLines: maxLines,
)..layout(maxWidth: maxWidth);

// fl_chart reserves a fixed extent for axis titles; this measures what a
// label needs at the device's text scale so it is not clipped.
Size chartLabelSize(BuildContext context, String text, TextStyle style) {
  return chartSpanSize(context, TextSpan(text: text, style: style));
}

// The same for a span of several styles.
Size chartSpanSize(BuildContext context, InlineSpan text) {
  final TextPainter painter = _layOut(context, text);
  final Size size = painter.size;
  painter.dispose();
  return size;
}

// An axis step of 1, 2 or 5 times a power of ten, the least not under [raw].
double chartStep(double raw) {
  final double magnitude = math
      .pow(10, (math.log(raw) / math.ln10).floor())
      .toDouble();
  for (final double m in <double>[1, 2, 5, 10]) {
    if (m * magnitude >= raw) return m * magnitude;
  }
  return 10 * magnitude;
}
