import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';

const Duration undoDuration = DialMotion.undoWindow;
const Duration noticeDuration = Duration(seconds: 3);

typedef BarStep = ({String label, VoidCallback onPressed});

const TextStyle undoBarBold = TextStyle(fontWeight: FontWeight.w600);

// The bar that confirms a change, with Undo for eight seconds when it can be
// undone. A new bar replaces the last rather than queueing behind it: an
// earlier bar's Undo left on screen would undo the wrong change. [detail], a
// quieter line, says what went with the change; [action] and then [steps],
// under it, are further steps on the same change, and each closes the bar.
void showUndoBar(
  ScaffoldMessengerState messenger,
  InlineSpan message, {
  VoidCallback? onUndo,
  String? detail,
  BarStep? action,
  List<BarStep> steps = const <BarStep>[],
}) {
  final List<BarStep> all = <BarStep>[?action, ...steps];
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      persist: false,
      behavior: SnackBarBehavior.floating,
      duration: onUndo == null && all.isEmpty ? noticeDuration : undoDuration,
      padding: EdgeInsets.fromLTRB(18, 6, onUndo == null ? 18 : 6, 6),
      content: _BarContent(
        message: message,
        detail: detail,
        steps: <BarStep>[
          for (final BarStep step in all)
            (
              label: step.label,
              onPressed: () {
                messenger.hideCurrentSnackBar();
                step.onPressed();
              },
            ),
        ],
        onUndo: onUndo == null
            ? null
            : () {
                messenger.hideCurrentSnackBar();
                onUndo();
              },
      ),
    ),
  );
}

// The words, the steps under them and Undo at the end; at large text Undo
// goes under the words too, which would otherwise be left half the width.
class _BarContent extends StatelessWidget {
  const _BarContent({
    required this.message,
    required this.detail,
    required this.steps,
    required this.onUndo,
  });

  final InlineSpan message;
  final String? detail;
  final List<BarStep> steps;
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) {
    final bool plain = detail == null && steps.isEmpty;
    final bool stacked =
        !plain && MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final Widget? undo = onUndo == null
        ? null
        : UndoCountdownButton(window: undoDuration, onPressed: onUndo!);
    final List<Widget> under = <Widget>[
      for (final BarStep step in steps)
        _BarAction(label: step.label, onPressed: step.onPressed),
      if (stacked) ?undo,
    ];
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: DialSize.minTapTarget),
      child: Row(
        children: <Widget>[
          Expanded(
            child: plain
                ? Text.rich(message)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text.rich(message),
                      ),
                      if (detail case final String words)
                        Padding(
                          padding: EdgeInsets.only(
                            top: 2,
                            bottom: under.isEmpty ? 6 : 0,
                          ),
                          child: Text(
                            words,
                            style: DialTypeScale.bodyS.copyWith(
                              color: _barInk(context).withValues(alpha: 0.78),
                            ),
                          ),
                        ),
                      if (under.isNotEmpty) Wrap(spacing: 18, children: under),
                    ],
                  ),
          ),
          if (undo != null && !stacked) ...<Widget>[
            const SizedBox(width: 10),
            undo,
          ],
          if (stacked) const SizedBox(width: 12),
        ],
      ),
    );
  }
}

Color _barInk(BuildContext context) =>
    Theme.of(context).snackBarTheme.actionTextColor ??
    Theme.of(context).colorScheme.onInverseSurface;

// A text button in the snack bar's action colour, as tall as a tap target.
class _BarAction extends StatelessWidget {
  const _BarAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final Color ink = _barInk(context);

    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: ink,
        minimumSize: const Size(DialSize.minTapTarget, DialSize.minTapTarget),
        padding: EdgeInsets.zero,
        alignment: AlignmentDirectional.centerStart,
        textStyle: DialTypeScale.label.copyWith(fontSize: 14),
      ),
      child: Text(label),
    );
  }
}

/// Undo, with a ring that empties over [window]. [ink] defaults to the
/// snack bar's action colour.
class UndoCountdownButton extends StatefulWidget {
  const UndoCountdownButton({
    super.key,
    required this.window,
    required this.onPressed,
    this.ink,
  });

  final Duration window;
  final VoidCallback onPressed;
  final Color? ink;

  @override
  State<UndoCountdownButton> createState() => _UndoCountdownButtonState();
}

class _UndoCountdownButtonState extends State<UndoCountdownButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _countdown = AnimationController(
    vsync: this,
    animationBehavior: AnimationBehavior.preserve,
    duration: widget.window,
  )..forward();

  @override
  void dispose() {
    _countdown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Color ink = widget.ink ?? _barInk(context);

    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: widget.onPressed,
        customBorder: const StadiumBorder(),
        child: Ink(
          height: DialSize.minTapTarget,
          padding: const EdgeInsets.fromLTRB(10, 0, 14, 0),
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            color: ink.withValues(alpha: 0.14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ExcludeSemantics(
                child: SizedBox.square(
                  dimension: 20,
                  child: AnimatedBuilder(
                    animation: _countdown,
                    builder: (BuildContext context, _) =>
                        CircularProgressIndicator(
                          value: 1 - _countdown.value,
                          strokeWidth: 2.2,
                          color: ink,
                          backgroundColor: ink.withValues(alpha: 0.3),
                        ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Undo',
                style: TextStyle(
                  color: ink,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Sits in a Scaffold's floating-action-button slot, so that Scaffold alone
// lays its floating bars [height] higher, re-measured on every layout. It
// takes no taps, so the button it clears stays usable.
class SnackBarLift extends StatelessWidget {
  const SnackBarLift({super.key, required this.height});

  final double Function(BuildContext context, double width) height;

  static const FloatingActionButtonLocation location = _LiftLocation();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints constraints) =>
        IgnorePointer(
          child: SizedBox(
            width: 1,
            height: height(context, constraints.maxWidth),
          ),
        ),
  );
}

class _LiftLocation extends FloatingActionButtonLocation {
  const _LiftLocation();

  // Measured from where an unlifted floating bar would sit, and never above
  // half of it, so a tall keyboard leaves the bar on screen.
  @override
  Offset getOffset(ScaffoldPrelayoutGeometry g) {
    final double base = min(
      g.contentBottom,
      g.scaffoldSize.height - g.minViewPadding.bottom,
    );
    return Offset(0, max(base - g.floatingActionButtonSize.height, base / 2));
  }
}
