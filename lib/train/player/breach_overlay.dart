import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/bounds.dart' show BreachVerdict;
import 'package:tracker/train/player/breach_cards.dart';
import 'package:tracker/train/player/breach_flow.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// The full-screen panel over the held player while a bound is broken: what
/// was measured against which range, the coach being asked, the decision
/// with its reason, and the rest or the end it leads to.
///
/// It draws [BreachFlow.panel] afresh on every build and on its own ticker
/// while a countdown runs, so a stage reached from the Watch, the engine's
/// tick or the coach's answer shows as soon as the player rebuilds. Once
/// the flow is over it fades out and lets touches through, until the
/// player takes it away.
class BreachOverlay extends StatefulWidget {
  const BreachOverlay({
    super.key,
    required this.flow,
    required this.onEnd,
    this.title,
    this.elapsed,
  });

  /// The breach under way (`SessionEngine.breach`).
  final BreachFlow flow;

  /// "End session", offered at every stage (`SessionEngine.endEarly`).
  final VoidCallback onEnd;

  /// The session's name, at the head of the panel as in the player.
  final String? title;

  /// The session's clock, held while the panel is up.
  final Duration? elapsed;

  @override
  State<BreachOverlay> createState() => _BreachOverlayState();
}

class _BreachOverlayState extends State<BreachOverlay>
    with SingleTickerProviderStateMixin {
  // A redraw a frame while something counts down, for the ring and meters'
  // linear sweep; under reduce motion one a second.
  late final Ticker _frames = createTicker((_) => setState(() {}));
  Timer? _seconds;

  // The flow and stage last told to a screen reader.
  (BreachFlow, BreachStage)? _heard;

  // Focus moves into the panel as it opens, whatever held it in the player
  // (a set's fields as the set was confirmed), and stays inside it.
  final FocusScopeNode _scope = FocusScopeNode(debugLabel: 'Breach panel');

  @override
  void initState() {
    super.initState();
    _takeFocus();
  }

  @override
  void didUpdateWidget(BreachOverlay old) {
    super.didUpdateWidget(old);
    if (old.flow != widget.flow) _takeFocus();
  }

  void _takeFocus() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && !widget.flow.over) _scope.requestFocus();
  });

  @override
  void dispose() {
    _scope.dispose();
    _frames.dispose();
    _seconds?.cancel();
    super.dispose();
  }

  void _keepTime(bool counting, bool still) {
    if (counting && !still) {
      _seconds?.cancel();
      _seconds = null;
      if (!_frames.isActive) unawaited(_frames.start());
    } else if (counting) {
      if (_frames.isActive) _frames.stop();
      _seconds ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => setState(() {}),
      );
    } else {
      if (_frames.isActive) _frames.stop();
      _seconds?.cancel();
      _seconds = null;
    }
  }

  void _announce(BreachPanel panel) {
    final (BreachFlow, BreachStage) now = (widget.flow, panel.stage);
    if (widget.flow.over || _heard == now) return;
    final bool opening = _heard?.$1 != widget.flow;
    _heard = now;
    final String words = breachSpoken(panel, opening: opening);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          words,
          Directionality.of(context),
        ),
      );
    });
  }

  // A button's call, then a redraw: the flow tells the player only of
  // changes it did not make on a call.
  VoidCallback _then(VoidCallback call) => () {
    call();
    setState(() {});
  };

  @override
  Widget build(BuildContext context) {
    final BreachFlow flow = widget.flow;
    final BreachPanel panel = flow.panel;
    final bool over = flow.over;
    final bool still = trainStill(context);
    _keepTime(panel.left != null && !over, still);
    _announce(panel);

    final BreachLook look = BreachLook.of(context, panel);
    final Duration change = trainDuration(context, TrainMotion.stepChange);
    final Object stageKey = (identityHashCode(flow), panel.stage);

    final Widget body = switch (panel.stage) {
      BreachStage.resting => _Column(
        children: <Widget>[
          Text(
            '${panel.headline} · ${breachValueWords(panel)}'.toUpperCase(),
            style: TrainTypeScale.eyebrow.copyWith(color: look.strong),
          ),
          const SizedBox(height: 18),
          BreachRest(panel: panel),
          const SizedBox(height: 22),
          BreachDecisionCard(panel: panel),
        ],
      ),
      _ => _Column(
        children: <Widget>[
          BreachReading(panel: panel, look: look),
          const SizedBox(height: 22),
          switch (panel.stage) {
            BreachStage.fixing => BreachFixingCard(panel: panel),
            BreachStage.asking => BreachAskingCard(panel: panel),
            _ => BreachDecisionCard(panel: panel),
          },
        ],
      ),
    };

    // Closed, it fades out with nothing left to hear, focus or touch.
    return BlockSemantics(
      blocking: !over,
      child: Semantics(
        scopesRoute: true,
        namesRoute: true,
        explicitChildNodes: true,
        label: panel.stage == BreachStage.ended
            ? 'Session ended early'
            : 'Session paused',
        child: FocusScope(
          node: _scope,
          child: ExcludeFocus(
            excluding: over,
            child: ExcludeSemantics(
              excluding: over,
              child: IgnorePointer(
                ignoring: over,
                child: AnimatedOpacity(
                  opacity: over ? 0 : 1,
                  duration: change,
                  curve: DialMotion.exit,
                  child: TrainOnce(
                    duration: change,
                    curve: DialMotion.enter,
                    builder: (BuildContext context, double t, Widget? child) =>
                        Opacity(opacity: t, child: child),
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      child: TweenAnimationBuilder<Color?>(
                        tween: ColorTween(end: look.ground),
                        duration: change,
                        curve: DialMotion.travel,
                        builder:
                            (
                              BuildContext context,
                              Color? ground,
                              Widget? child,
                            ) => Material(color: ground, child: child),
                        child: SafeArea(
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 640),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: <Widget>[
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      20,
                                      14,
                                      20,
                                      0,
                                    ),
                                    child: _Head(
                                      title: widget.title,
                                      elapsed: widget.elapsed,
                                      state: AnimatedSwitcher(
                                        duration: change,
                                        child: TrainTag(
                                          _state(panel.stage),
                                          key: ValueKey<String>(
                                            _state(panel.stage),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: AnimatedSwitcher(
                                      duration: change,
                                      switchInCurve: DialMotion.travel,
                                      switchOutCurve: DialMotion.travel,
                                      child: KeyedSubtree(
                                        key: ValueKey<Object>(stageKey),
                                        child: body,
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      20,
                                      8,
                                      20,
                                      12,
                                    ),
                                    child: AnimatedSwitcher(
                                      duration: change,
                                      child: KeyedSubtree(
                                        key: ValueKey<Object>((
                                          stageKey,
                                          panel.button,
                                        )),
                                        child: _actions(context, panel),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _state(BreachStage stage) => switch (stage) {
    BreachStage.resting => 'Resting',
    BreachStage.ended => 'Ended early',
    _ => 'Paused',
  };

  Widget _actions(BuildContext context, BreachPanel panel) {
    final BreachFlow flow = widget.flow;
    final TrainColors train = TrainColors.of(context);
    // Past 1.3 times the text the label needs the button's whole width.
    final bool icons = MediaQuery.textScalerOf(context).scale(1) <= 1.3;
    final Widget end = TrainButton(
      label: BreachFlow.endLabel,
      kind: TrainButtonKind.quiet,
      onPressed: _then(widget.onEnd),
    );
    final List<Widget> buttons = switch (panel.stage) {
      BreachStage.fixing => <Widget>[
        TrainButton(
          label: BreachFlow.fixLabel,
          large: true,
          onPressed: _then(flow.act),
        ),
        const SizedBox(height: 8),
        TrainButton(
          label: BreachFlow.keepLabel,
          kind: TrainButtonKind.outline,
          onPressed: _then(flow.keep),
        ),
        end,
      ],
      BreachStage.asking => <Widget>[end],
      BreachStage.verdict || BreachStage.resting => <Widget>[
        TrainButton(
          label: panel.button ?? BreachFlow.carryOnLabel,
          large: true,
          hue: _hueOf(panel, train),
          icon: icons && panel.button != BreachFlow.endLabel
              ? TrainIcon(
                  panel.verdict == BreachVerdict.skip
                      ? TrainGlyph.skip
                      : TrainGlyph.play,
                )
              : null,
          onPressed: _then(flow.act),
        ),
        // A cool-down with none ahead ends the session on its one button.
        if (panel.button != BreachFlow.endLabel) end,
      ],
      BreachStage.ended => <Widget>[
        TrainButton(
          label: 'See what you did',
          large: true,
          onPressed: _then(flow.act),
        ),
      ],
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: buttons,
    );
  }

  // The hue of what the one button starts: the cool-down's, or Train's
  // start hue for the session going on; ending has none.
  static TrainHue? _hueOf(BreachPanel panel, TrainColors train) {
    if (panel.button == BreachFlow.endLabel) return null;
    if (panel.stage == BreachStage.verdict &&
        panel.verdict == BreachVerdict.cooldown) {
      return train.phase(TrainPhase.coolDown);
    }
    return train.accent;
  }
}

// The stage's content, scrolling when it is taller than the screen and
// otherwise centred in it.
class _Column extends StatelessWidget {
  const _Column({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints box) =>
        SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const SizedBox(height: 12),
                ...children,
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
  );
}

// The panel's head, as the player's: the session's name and its held clock
// when given, and the state tag.
class _Head extends StatelessWidget {
  const _Head({
    required this.title,
    required this.elapsed,
    required this.state,
  });

  final String? title;
  final Duration? elapsed;
  final Widget state;

  @override
  Widget build(BuildContext context) {
    final String? title = this.title;
    final Duration? elapsed = this.elapsed;
    final Widget? name = title == null
        ? null
        : Text(
            title,
            style: DialTypeScale.displayM.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          );
    final List<Widget> end = <Widget>[
      if (elapsed != null) ...<Widget>[
        Text(
          breachClock(elapsed),
          style: DialTypeScale.monoM.copyWith(
            color: DialColors.of(context).muted,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 8),
      ],
      state,
    ];
    // Past 1.3 times the text the name takes its own line.
    if (name != null && MediaQuery.textScalerOf(context).scale(1) > 1.3) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          name,
          const SizedBox(height: 4),
          Row(children: end),
        ],
      );
    }
    return Row(
      children: <Widget>[
        Expanded(child: name ?? const SizedBox.shrink()),
        const SizedBox(width: 8),
        ...end,
      ],
    );
  }
}
