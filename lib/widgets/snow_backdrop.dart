import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/themes.dart';

/// The theme's snow behind Today (ThemeDecor.snow), drifting down slowly.
/// Under reduce motion the flakes hold still. It paints nothing and wakes
/// nothing in a theme without snow.
class SnowBackdrop extends StatefulWidget {
  const SnowBackdrop({super.key});

  // Frames per second: slow flakes move under a point a frame at this rate,
  // and half the display's rate halves what the snow costs.
  static const int fps = 30;

  @override
  State<SnowBackdrop> createState() => _SnowBackdropState();
}

class _SnowBackdropState extends State<SnowBackdrop>
    with WidgetsBindingObserver {
  final ValueNotifier<double> _seconds = ValueNotifier<double>(0);
  final Stopwatch _watch = clock.stopwatch();
  Timer? _timer;
  bool _resumed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final AppLifecycleState? state = WidgetsBinding.instance.lifecycleState;
    _resumed = state == null || state == AppLifecycleState.resumed;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  // Runs only while snow falls, motion is allowed, the app is in front and
  // Today is the place shown (a hidden place's TickerMode is off).
  void _sync() {
    final bool run =
        ThemeDecor.of(context).snow > 0 &&
        !MediaQuery.disableAnimationsOf(context) &&
        TickerMode.valuesOf(context).enabled &&
        _resumed;
    if (run && _timer == null) {
      _watch.start();
      _timer = Timer.periodic(
        const Duration(microseconds: 1000000 ~/ SnowBackdrop.fps),
        (_) => _seconds.value = _watch.elapsedMicroseconds / 1e6,
      );
    } else if (!run && _timer != null) {
      _timer!.cancel();
      _timer = null;
      _watch.stop();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeDecor decor = ThemeDecor.of(context);
    if (decor.snow <= 0) return const SizedBox.expand();
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            painter: SnowPainter(
              seconds: _seconds,
              amount: decor.snow,
              flake: decor.flake,
              halo: decor.halo,
            ),
          ),
        ),
      ),
    );
  }
}

class _Flake {
  const _Flake(this.x, this.y, this.radius, this.speed, this.sway, this.phase);

  // Where it starts, as fractions of the area.
  final double x;
  final double y;
  final double radius;
  // Points a second down, and points either side.
  final double speed;
  final double sway;
  final double phase;
}

class SnowPainter extends CustomPainter {
  SnowPainter({
    required this.seconds,
    required this.amount,
    required this.flake,
    required this.halo,
  }) : super(repaint: seconds);

  final ValueListenable<double> seconds;
  final double amount;
  final Color flake;
  final Color halo;

  // One flake for each 6500 square points: about 50 on a phone.
  static const double areaPerFlake = 6500;
  static const int maxFlakes = 140;

  // The same field every time, so a still frame is the same each launch.
  static final List<_Flake> _field = () {
    final math.Random r = math.Random(1214);
    return <_Flake>[
      for (int i = 0; i < maxFlakes; i++)
        () {
          // Nearer flakes are larger, faster and brighter.
          final double depth = r.nextDouble();
          return _Flake(
            r.nextDouble(),
            r.nextDouble(),
            1.1 + 2.2 * depth,
            9 + 22 * depth,
            4 + 10 * r.nextDouble(),
            r.nextDouble() * math.pi * 2,
          );
        }(),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final double t = seconds.value;
    final int count = math.min(
      maxFlakes,
      (size.width * size.height / areaPerFlake).round(),
    );
    final double fall = size.height + 12;
    final Paint core = Paint();
    final Paint glow = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6);
    for (int i = 0; i < count; i++) {
      final _Flake f = _field[i];
      final double y = (f.y * fall + f.speed * t) % fall - 6;
      final double x = f.x * size.width + f.sway * math.sin(t * 0.35 + f.phase);
      final double near = 0.45 + 0.55 * (f.radius - 1.1) / 2.2;
      final Offset at = Offset(x, y);
      glow.color = halo.withValues(alpha: halo.a * amount * near);
      canvas.drawCircle(at, f.radius + 1.2, glow);
      core.color = flake.withValues(alpha: flake.a * amount * near);
      canvas.drawCircle(at, f.radius, core);
    }
  }

  @override
  bool shouldRepaint(SnowPainter old) =>
      old.amount != amount ||
      old.flake != flake ||
      old.halo != halo ||
      old.seconds != seconds;
}
