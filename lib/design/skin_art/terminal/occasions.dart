import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skin_art/terminal/crt_veil.dart';
import 'package:tracker/design/skin_art/terminal/terminal_palette.dart';
import 'package:tracker/design/skin_art/terminal/term_text.dart';

double _seg(double p, double a, double b) =>
    ((p - a) / (b - a)).clamp(0.0, 1.0);

/// Launch: a boot log that writes itself (0.8 s), then a bright scan line
/// wipes down and leaves the app behind it. A tap skips to the wipe.
abstract final class TermBoot {
  static const Duration length = Duration(milliseconds: 960);

  // The fraction of [length] where the log ends and the wipe begins.
  static const double wipe = 0.8 / 0.96;

  /// Where a tap at [progress] jumps to.
  static double skip(double progress) => math.max(progress, wipe);

  // Each line: when it starts typing, its text, and its status with when it
  // lands (null: no status). Times are fractions of the log's 0.8 s.
  static const List<(double, String, String?, double)> _lines =
      <(double, String, String?, double)>[
        (0.10, 'penchant os v{v}  tty0', null, 0),
        (0.14, 'mem check ', '{mem}', 0.24),
        (0.24, 'mounting journal', 'ok', 0.36),
        (0.38, 'decrypting', 'ok', 0.56),
        (0.58, 'loading habits ', '{bar}', 0.76),
        (0.78, 'starting today', 'ok', 0.86),
        (0.88, '> ', null, 0),
      ];

  static void paint(
    Canvas canvas,
    Size size,
    double progress,
    TermTextCache text, {
    void Function(Canvas canvas)? app,
    String version = '3.0',
    TermInk ink = TermInk.standard,
    double? top,
  }) {
    final double log = (progress / wipe).clamp(0.0, 1.0);
    final double w = _seg(progress, wipe, 1);
    final double edge = Curves.easeIn.transform(w) * (size.height + 40) - 20;
    if (app != null && w > 0) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, size.width, math.max(0, edge)));
      app(canvas);
      canvas.restore();
    }
    canvas.save();
    canvas.clipRect(
      Rect.fromLTRB(0, math.max(0, edge), size.width, size.height),
    );
    canvas.drawRect(Offset.zero & size, Paint()..color = ink.tube);
    const double fs = 14;
    final TextStyle body = TermType.glow(fs, color: ink.phosphor);
    final TextStyle head = TermType.glow(fs, color: ink.dim, bloom: 0.5);
    final TextStyle ok = TermType.glow(
      fs,
      color: ink.hot,
      weight: FontWeight.w700,
    );
    final TextStyle dim = TermType.glow(fs, color: ink.dim, bloom: 0.5);
    const double lineH = 24;
    const double left = 22;
    final double mark = top ?? (size.height * 0.26).roundToDouble();
    // The wordmark types itself first, a dotted rule drawn out under it.
    const String word = 'PENCHANT';
    final TextStyle markStyle = TermType.glow(
      36,
      color: ink.bright,
      weight: FontWeight.w700,
      tracking: 7,
    );
    final Rect m = text.paintAt(
      canvas,
      word.substring(0, (word.length * _seg(log, 0, 0.1)).ceil()),
      markStyle,
      left,
      mark,
    );
    if (log < 0.1) {
      canvas.drawRect(
        Rect.fromLTWH(m.right + 2, mark - 17, 20, 34),
        Paint()..color = ink.hot,
      );
    }
    termDotted(
      canvas,
      left,
      left + (size.width - 2 * left) * _seg(log, 0.02, 0.16),
      mark + 30,
      2,
      5,
      Paint()..color = ink.phosphor.withValues(alpha: 0.6),
    );
    final double linesTop = mark + 62;
    final double cell = text.painter('M', body).width;
    final int cols = ((size.width - 2 * left) / cell).floor();
    for (int i = 0; i < _lines.length; i++) {
      final (double at, String raw, String? status, double lands) = _lines[i];
      if (log < at) {
        break;
      }
      final double y = linesTop + i * lineH;
      final String line = raw.replaceAll('{v}', version);
      final double typed = _seg(log, at, at + 0.05);
      final String shown = line.substring(0, (line.length * typed).ceil());
      final Rect r = text.paintAt(canvas, shown, i == 0 ? head : body, left, y);
      final bool last = i == _lines.length - 1;
      if (last || (typed < 1)) {
        if (!last || termHashBlink(log)) {
          canvas.drawRect(
            Rect.fromLTWH(r.right + 1, y - 8, cell * 0.9, 16),
            Paint()..color = ink.hot,
          );
        }
        continue;
      }
      if (status == null) {
        continue;
      }
      if (status == '{mem}') {
        final double u = _seg(log, at + 0.03, lands);
        final int kb = (u * 16384).round();
        final String count =
            '0x${kb.toRadixString(16).toUpperCase().padLeft(4, '0')}';
        text.paintAt(
          canvas,
          u < 1 ? count : '$count OK',
          u < 1 ? dim : ok,
          r.right,
          y,
        );
        continue;
      }
      if (status == '{bar}') {
        const int slots = 12;
        final double u = _seg(log, at + 0.03, lands);
        final int done = (u * slots).floor();
        final String bar = '[${'#' * done}${'.' * (slots - done)}]';
        text.paintAt(canvas, bar, u < 1 ? body : ok, r.right, y);
        continue;
      }
      // Dots run out to the status column, then the status lands.
      final int col = cols - status.length - 5;
      final int dots = math.max(2, col - line.length);
      final double u = _seg(log, at + 0.05, lands);
      final String leader = '.' * (dots * u).ceil();
      final Rect lr = text.paintAt(canvas, leader, dim, r.right, y);
      if (u >= 1) {
        final TextPainter tp = text.painter('[ $status ]', ok);
        final double sx = left + (cols - status.length - 4) * cell;
        // Its first two frames land inverted.
        if (log - lands < 0.04) {
          canvas.drawRect(
            Rect.fromLTWH(sx - 2, y - tp.height / 2, tp.width + 4, tp.height),
            Paint()..color = ink.phosphor,
          );
          text.paintAt(
            canvas,
            '[ $status ]',
            TermType.glow(
              13,
              color: ink.tube,
              weight: FontWeight.w700,
              bloom: 0,
            ),
            math.max(sx, lr.right + cell),
            y,
          );
        } else {
          text.paintAt(
            canvas,
            '[ $status ]',
            ok,
            math.max(sx, lr.right + cell),
            y,
          );
        }
      }
    }
    canvas.restore();
    if (w > 0 && edge > 0 && edge < size.height) {
      // The beam at the wipe's edge, with its glow.
      canvas.drawRect(
        Rect.fromLTWH(0, edge - 10, size.width, 20),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[
              ink.phosphor.withValues(alpha: 0),
              ink.phosphor.withValues(alpha: 0.45),
              ink.phosphor.withValues(alpha: 0),
            ],
          ).createShader(Rect.fromLTWH(0, edge - 10, size.width, 20)),
      );
      canvas.drawRect(
        Rect.fromLTWH(0, edge - 1, size.width, 2),
        Paint()..color = ink.hot,
      );
    }
  }

  static bool termHashBlink(double log) => (log * 0.8) % 0.5 < 0.3;
}

/// Theme switched: the old screen collapses to a bright line and a dot, the
/// tube goes dark for a beat, and powers back on in green: the dot, the
/// line, then the picture opening from it, over-bright, settling with a
/// flicker.
abstract final class TermPowerCycle {
  static const Duration length = Duration(milliseconds: 1300);

  static void paint(
    Canvas canvas,
    Size size,
    double progress,
    void Function(Canvas canvas) outgoing,
    void Function(Canvas canvas) incoming, {
    TermInk ink = TermInk.standard,
  }) {
    final Rect all = Offset.zero & size;
    final Offset c = size.center(Offset.zero);
    canvas.drawRect(all, Paint()..color = const Color(0xFF000000));
    final double p = progress.clamp(0.0, 1.0);
    if (p < 0.2) {
      // Collapse: the picture squashes toward the centre line, brightening.
      final double u = Curves.easeInCubic.transform(p / 0.2);
      final double sy = math.max(0.004, 1 - u);
      canvas.save();
      canvas.clipRect(all);
      canvas.translate(c.dx, c.dy);
      canvas.scale(1 + 0.04 * u, sy);
      canvas.translate(-c.dx, -c.dy);
      outgoing(canvas);
      canvas.drawRect(
        all,
        Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: 0.9 * u),
      );
      canvas.restore();
      if (u > 0.7) {
        _line(
          canvas,
          c,
          size.width,
          1,
          const Color(0xFFFFFFFF),
          (u - 0.7) / 0.3,
        );
      }
      return;
    }
    if (p < 0.4) {
      // The line shrinks to a dot that lingers and fades.
      final double u = _seg(p, 0.2, 0.32);
      final double fade = 1 - _seg(p, 0.3, 0.4);
      final double w = size.width * (1 - Curves.easeInQuad.transform(u));
      _line(canvas, c, math.max(4, w), 1, const Color(0xFFFFFFFF), fade);
      _dot(canvas, c, 4 + 6 * u, const Color(0xFFFFFFFF), fade * u);
      return;
    }
    if (p < 0.48) {
      return;
    }
    if (p < 0.6) {
      // Power on: the dot, then the line opening sideways, in green.
      final double u = _seg(p, 0.48, 0.6);
      _dot(canvas, c, 5, ink.hot, 1 - u * 0.5);
      final double w =
          size.width * Curves.easeOutCubic.transform(_seg(u, 0.25, 1));
      _line(canvas, c, math.max(3, w), 1, ink.hot, 1);
      return;
    }
    // The picture opens from the line with a small overshoot and settles.
    final double u = _seg(p, 0.6, 0.78);
    final double sy = math.max(0.006, Curves.easeOutBack.transform(u));
    canvas.save();
    canvas.clipRect(all);
    canvas.translate(c.dx, c.dy);
    canvas.scale(1, sy);
    canvas.translate(-c.dx, -c.dy);
    incoming(canvas);
    final double over = 1 - _seg(p, 0.62, 0.95);
    final int frame = (p * 78).floor();
    final double flick = p > 0.8 && termHash(frame, 5) > 0.7 ? 0.12 : 0;
    canvas.drawRect(
      all,
      Paint()
        ..color = ink.phosphor.withValues(
          alpha: (0.55 * over * over + flick).clamp(0, 1),
        )
        ..blendMode = BlendMode.plus,
    );
    canvas.restore();
    if (u < 1) {
      _line(canvas, c, size.width, 1, ink.hot, 1 - u);
    }
  }

  static void _line(
    Canvas canvas,
    Offset c,
    double width,
    double height,
    Color color,
    double alpha,
  ) {
    if (alpha <= 0) {
      return;
    }
    final Rect r = Rect.fromCenter(center: c, width: width, height: 2 * height);
    canvas.drawRect(
      r.inflate(6),
      Paint()
        ..color = color.withValues(alpha: 0.25 * alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );
    canvas.drawRect(r, Paint()..color = color.withValues(alpha: alpha));
  }

  static void _dot(Canvas canvas, Offset c, double r, Color color, double a) {
    if (a <= 0) {
      return;
    }
    canvas.drawCircle(
      c,
      r * 2.5,
      Paint()
        ..color = color.withValues(alpha: 0.3 * a)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r),
    );
    canvas.drawCircle(c, r * 0.6, Paint()..color = color.withValues(alpha: a));
  }
}

/// Entry saved: `> entry committed 3fa91c0  [ ok ]` types itself in a strip
/// at the bottom, its status lands inverted, it holds, then it scans away.
abstract final class TermCommit {
  static const Duration length = Duration(milliseconds: 1700);

  static void paint(
    Canvas canvas,
    Size size,
    double progress,
    TermTextCache text, {
    double bottom = 100,
    int seed = 0,
    TermInk ink = TermInk.standard,
  }) {
    final double p = progress.clamp(0.0, 1.0);
    if (p <= 0 || p >= 1) {
      return;
    }
    final double out = _seg(p, 0.82, 1);
    final double h = 30 * (1 - Curves.easeInCubic.transform(out));
    if (h < 1) {
      return;
    }
    final double cy = size.height - bottom - 22;
    final Rect strip = Rect.fromCenter(
      center: Offset(size.width / 2, cy),
      width: size.width,
      height: h,
    );
    canvas.save();
    canvas.clipRect(strip);
    canvas.drawRect(strip, Paint()..color = ink.tube.withValues(alpha: 0.92));
    termDotted(
      canvas,
      0,
      size.width,
      strip.top,
      1,
      3,
      Paint()..color = ink.phosphor.withValues(alpha: 0.5),
    );
    final String hash = <String>[
      for (int i = 0; i < 7; i++)
        '0123456789abcdef'[(termHash(seed, i) * 16).floor()],
    ].join();
    final String line = '> entry committed $hash';
    final TextStyle body = TermType.glow(12.5, color: ink.phosphor);
    final TextStyle faded = TermType.glow(12.5, color: ink.dim, bloom: 0.4);
    final double typed = _seg(p, 0.02, 0.26);
    final int chars = (line.length * typed).ceil();
    const double left = 16;
    final int split = line.length - hash.length;
    final Rect a = text.paintAt(
      canvas,
      line.substring(0, math.min(chars, split)),
      body,
      left,
      cy,
    );
    Rect r = a;
    if (chars > split) {
      r = text.paintAt(
        canvas,
        line.substring(split, chars),
        faded,
        a.right,
        cy,
      );
    }
    final double landed = p - 0.32;
    if (landed >= 0) {
      const String ok = '[ ok ]';
      final bool flash = landed < 0.03;
      final TextStyle s = TermType.glow(
        12.5,
        color: flash ? ink.tube : ink.hot,
        weight: FontWeight.w700,
        bloom: flash ? 0 : 1,
      );
      final TextPainter tp = text.painter(ok, s);
      final double x = size.width - left - tp.width;
      if (flash) {
        canvas.drawRect(
          Rect.fromLTWH(x - 3, cy - tp.height / 2, tp.width + 6, tp.height),
          Paint()..color = ink.phosphor,
        );
      }
      tp.paint(canvas, Offset(x, cy - tp.height / 2));
    }
    final bool typing = typed < 1;
    if (typing || (p * 1.7) % 1.06 < 0.53) {
      canvas.drawRect(
        Rect.fromLTWH(r.right + 2, cy - 7, 7, 14),
        Paint()..color = typing ? ink.hot : ink.phosphor,
      );
    }
    canvas.restore();
  }
}

/// Entry saved, as tmux shows a message: written into the status line
/// itself, `> entry committed` left of the Log button and `31a3209 [ ok ]`
/// right of it, over the bar's band. Nothing else on screen is covered.
abstract final class TermStatusMessage {
  static void paint(
    Canvas canvas,
    Rect bar,
    double cy,
    double progress,
    TermTextCache text, {
    double gap = 88,
    double scale = 1,
    int seed = 0,
    TermInk ink = TermInk.standard,
  }) {
    final double p = progress.clamp(0.0, 1.0);
    if (p <= 0 || p >= 1) {
      return;
    }
    final double band = (24 * scale).roundToDouble();
    final double h =
        band * (1 - Curves.easeInCubic.transform(_seg(p, 0.82, 1)));
    if (h < 1) {
      return;
    }
    final Rect left = Rect.fromLTRB(
      bar.left,
      cy - h / 2,
      bar.center.dx - gap / 2,
      cy + h / 2,
    );
    final Rect right = Rect.fromLTRB(
      bar.center.dx + gap / 2,
      cy - h / 2,
      bar.right,
      cy + h / 2,
    );
    final String hash = <String>[
      for (int i = 0; i < 7; i++)
        '0123456789abcdef'[(termHash(seed, i) * 16).floor()],
    ].join();
    final TextStyle body = TermType.glow(11.5 * scale, color: ink.phosphor);
    final TextStyle faded = TermType.glow(
      11.5 * scale,
      color: ink.dim,
      bloom: 0.4,
    );
    const String said = '> entry committed';
    final double typed = _seg(p, 0.02, 0.26);
    final int chars = ((said.length + hash.length) * typed).ceil();
    final Paint ground = Paint()..color = ink.tube;
    final Paint lit = Paint()..color = ink.phosphor.withValues(alpha: 0.16);
    for (final Rect r in <Rect>[left, right]) {
      canvas.save();
      canvas.clipRect(r);
      canvas
        ..drawRect(r, ground)
        ..drawRect(r, lit);
      canvas.restore();
    }
    canvas.save();
    canvas.clipRect(left);
    final Rect a = text.paintAt(
      canvas,
      said.substring(0, math.min(chars, said.length)),
      body,
      left.left + 8,
      cy,
    );
    canvas.restore();
    canvas.save();
    canvas.clipRect(right);
    Rect b = Rect.fromLTWH(right.left + 8, cy, 0, 0);
    if (chars > said.length) {
      b = text.paintAt(
        canvas,
        hash.substring(0, chars - said.length),
        faded,
        right.left + 8,
        cy,
      );
    }
    final double landed = p - 0.32;
    if (landed >= 0) {
      const String ok = '[ ok ]';
      final bool flash = landed < 0.03;
      final TextStyle s = TermType.glow(
        11.5 * scale,
        color: flash ? ink.tube : ink.hot,
        weight: FontWeight.w700,
        bloom: flash ? 0 : 1,
      );
      final TextPainter tp = text.painter(ok, s);
      final double x = right.right - 8 - tp.width;
      if (flash) {
        canvas.drawRect(
          Rect.fromLTWH(x - 3, cy - tp.height / 2, tp.width + 6, tp.height),
          Paint()..color = ink.phosphor,
        );
      }
      tp.paint(canvas, Offset(x, cy - tp.height / 2));
    }
    final bool typing = typed < 1;
    if (typing || (p * 1.7) % 1.06 < 0.53) {
      final Rect at = chars > said.length ? b : a;
      final double ch = 11.5 * scale * 1.1;
      canvas.drawRect(
        Rect.fromLTWH(at.right + 2, cy - ch / 2, ch * 0.55, ch),
        Paint()..color = typing ? ink.hot : ink.phosphor,
      );
    }
    canvas.restore();
  }
}
