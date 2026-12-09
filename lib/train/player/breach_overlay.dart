import 'package:flutter/widgets.dart';
import 'package:tracker/train/player/breach_flow.dart';

/// The full-screen panel over the held player while a bound is broken: what
/// was measured against which range, the coach being asked, the decision
/// with its reason, and the rest or the end it leads to.
class BreachOverlay extends StatelessWidget {
  const BreachOverlay({super.key, required this.flow, required this.onEnd});

  /// The breach under way (`SessionEngine.breach`).
  final BreachFlow flow;

  /// "End session", offered at every stage (`SessionEngine.endEarly`).
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
