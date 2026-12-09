import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';

// Reduce motion for Train: every change becomes one short fade and every
// loop holds still (design.md, Train, the motion table).
bool trainStill(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context);

// [normal], or the 150 ms fade under reduce motion.
Duration trainDuration(BuildContext context, Duration normal) =>
    trainStill(context) ? DialMotion.reducedFade : normal;

// Runs 0 to 1 again and again over [period] and hands the value to [builder].
// Under reduce motion, or when [t] is given, it does not run: the builder
// gets [t] ?? [rest]. A loop is never the only sign of a state.
class TrainLoop extends StatefulWidget {
  const TrainLoop({
    super.key,
    required this.period,
    required this.builder,
    this.t,
    this.rest = 0,
    this.child,
  });

  final Duration period;
  final double? t;
  final double rest;
  final Widget? child;
  final Widget Function(BuildContext context, double t, Widget? child) builder;

  @override
  State<TrainLoop> createState() => _TrainLoopState();
}

class _TrainLoopState extends State<TrainLoop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: widget.period,
  );

  @override
  void didUpdateWidget(TrainLoop old) {
    super.didUpdateWidget(old);
    _loop.duration = widget.period;
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool running = widget.t == null && !trainStill(context);
    if (running && !_loop.isAnimating) {
      _loop.repeat();
    } else if (!running && _loop.isAnimating) {
      _loop.stop();
    }
    if (!running) {
      return widget.builder(context, widget.t ?? widget.rest, widget.child);
    }
    return AnimatedBuilder(
      animation: _loop,
      child: widget.child,
      builder: (BuildContext context, Widget? child) =>
          widget.builder(context, _loop.value, child),
    );
  }
}

// Plays 0 to 1 once each time [trigger] changes (and on first build when
// [onMount]), over [duration]; under reduce motion it jumps to 1 and the
// caller's own fade does the rest. With [t] it shows that moment and never
// runs.
class TrainOnce extends StatefulWidget {
  const TrainOnce({
    super.key,
    required this.duration,
    required this.builder,
    this.trigger,
    this.onMount = true,
    this.curve = Curves.linear,
    this.t,
    this.child,
  });

  final Duration duration;
  final Object? trigger;
  final bool onMount;
  final Curve curve;
  final double? t;
  final Widget? child;
  final Widget Function(BuildContext context, double t, Widget? child) builder;

  @override
  State<TrainOnce> createState() => _TrainOnceState();
}

class _TrainOnceState extends State<TrainOnce>
    with SingleTickerProviderStateMixin {
  late final AnimationController _run = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: widget.onMount ? 0 : 1,
  );
  bool _started = false;

  @override
  void didUpdateWidget(TrainOnce old) {
    super.didUpdateWidget(old);
    _run.duration = widget.duration;
    if (old.trigger != widget.trigger) {
      _run.value = 0;
      _started = false;
    }
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.t != null) {
      return widget.builder(context, widget.t!, widget.child);
    }
    if (trainStill(context)) {
      _run.value = 1;
    } else if (!_started && _run.value < 1) {
      _started = true;
      _run.forward();
    }
    return AnimatedBuilder(
      animation: _run,
      child: widget.child,
      builder: (BuildContext context, Widget? child) =>
          widget.builder(context, widget.curve.transform(_run.value), child),
    );
  }
}
