import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';

/// What a place is doing while the shell switches.
enum PlaceRole { shown, entering, leaving }

/// One place in the shell's stack, faded and moved by [switching] (0 to 1
/// over the switch) for its [role]. The tree is the same in every role, so
/// a place keeps its state across switches.
class PlaceMotion extends StatelessWidget {
  const PlaceMotion({
    super.key,
    required this.switching,
    required this.role,
    required this.reduced,
    required this.child,
  });

  final Animation<double> switching;
  final PlaceRole role;
  final bool reduced;

  final Widget child;

  // The old place is gone by here; the new one starts here.
  static const double _handover = 0.35;
  static const double _rise = 8;

  static final Animatable<double> _fadeOut = Tween<double>(begin: 1, end: 0)
      .chain(
        CurveTween(curve: const Interval(0, _handover, curve: Curves.easeOut)),
      );
  static final Animatable<double> _fadeIn = CurveTween(
    curve: const Interval(_handover, 1, curve: Curves.easeOut),
  );
  static final Animatable<double> _settle = CurveTween(
    curve: const Interval(_handover, 1, curve: DialMotion.enter),
  );

  Animation<double> get _opacity => switch (role) {
    PlaceRole.shown => kAlwaysCompleteAnimation,
    // Under reduce motion the new place fades in over the old, which stays
    // still beneath it until the end.
    PlaceRole.entering when reduced => switching,
    PlaceRole.entering => _fadeIn.animate(switching),
    PlaceRole.leaving when reduced => kAlwaysCompleteAnimation,
    PlaceRole.leaving => _fadeOut.animate(switching),
  };

  Offset _offset(double t) => role == PlaceRole.entering && !reduced
      ? Offset(0, _rise * (1 - _settle.transform(t)))
      : Offset.zero;

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _opacity,
    // At nought the new place still answers VoiceOver from the first frame.
    alwaysIncludeSemantics: true,
    child: AnimatedBuilder(
      animation: switching,
      builder: (BuildContext context, Widget? child) =>
          Transform.translate(offset: _offset(switching.value), child: child),
      // Faded as one layer; the ground lets a place without its own fade
      // over the one under it rather than show through.
      child: RepaintBoundary(
        child: ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: child,
        ),
      ),
    ),
  );
}
