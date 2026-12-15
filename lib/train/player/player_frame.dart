import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// One moment of the player, as its frame lays it out.
@immutable
class PlayerView {
  const PlayerView({
    required this.id,
    required this.ringId,
    required this.hue,
    required this.ring,
    required this.body,
    required this.actions,
    this.compact = false,
  });

  /// Changes when what the body is about changes (a step, a move), which
  /// fades the old body through to the new.
  final Object id;

  /// Changes when the ring becomes a different ring.
  final Object ringId;

  /// Whose wash fills the stage: the phase's, or leaf once done.
  final TrainHue hue;
  final Widget ring;
  final List<Widget> body;
  final Widget actions;

  /// The ring holds no clock and the body holds controls, so at large text
  /// on a phone the ring shrinks to keep them on the screen.
  final bool compact;
}

/// The player's frame: a stage in the phase's wash (the header, the
/// session's strip, the ring) with the heart rate docked on its lower edge,
/// the step's detail on paper below, and the actions pinned. From
/// [trainWideFrom] the stage and the detail sit side by side.
class PlayerFrame extends StatelessWidget {
  const PlayerFrame({
    super.key,
    required this.view,
    required this.title,
    required this.clock,
    required this.strip,
    required this.onClose,
    this.pulse,
    this.quiet,
    this.onCoach,
    this.onPause,
    this.paused = false,
  });

  final PlayerView view;
  final String title;

  /// Under the title: the time so far, or the session's length before
  /// Start.
  final String clock;
  final Widget strip;

  /// The heart rate bar on the stage's lower edge; none when null.
  final Widget? pulse;

  /// One quiet line under the ring (why heart rate is not live).
  final String? quiet;
  final VoidCallback? onClose;

  /// Opens the coach; no button when null.
  final VoidCallback? onCoach;

  /// Pauses, or resumes when [paused]; no button when null.
  final VoidCallback? onPause;
  final bool paused;

  static const String closeTooltip = 'Close';
  static const String coachTooltip = 'Talk to your coach';
  static const String pauseTooltip = 'Pause';
  static const String resumeTooltip = 'Resume';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainHue hue = view.hue;
    final bool wide = trainIsWide(context);
    final Duration change = trainDuration(context, TrainMotion.stepChange);

    final Widget header = Row(
      children: <Widget>[
        TrainRoundButton(
          icon: const StrokeIcon(DialGlyph.close),
          tooltip: closeTooltip,
          onPressed: onClose,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DialTypeScale.displayM.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ),
              Text(
                clock,
                style: DialTypeScale.monoM.copyWith(
                  color: hue.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        if (onCoach != null)
          TrainRoundButton(
            icon: const StrokeIcon(DialGlyph.mic),
            tooltip: coachTooltip,
            onPressed: onCoach,
          ),
        if (onPause != null) ...<Widget>[
          const SizedBox(width: 8),
          TrainRoundButton(
            icon: paused
                ? const TrainIcon(TrainGlyph.play)
                : const StrokeIcon(DialGlyph.pause),
            tooltip: paused ? resumeTooltip : pauseTooltip,
            onPressed: onPause,
          ),
        ],
      ],
    );

    final Widget ring = AnimatedSwitcher(
      duration: change,
      switchInCurve: DialMotion.travel,
      switchOutCurve: DialMotion.travel,
      child: KeyedSubtree(key: ValueKey<Object>(view.ringId), child: view.ring),
    );

    final Widget? line = quiet == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                TrainIcon(TrainGlyph.watch, size: 16, color: hue.ink),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    quiet!,
                    textAlign: TextAlign.center,
                    style: DialTypeScale.bodyS.copyWith(color: hue.ink),
                  ),
                ),
              ],
            ),
          );

    final BorderRadius corners = wide
        ? skinRadius(context, DialRadius.sheet)
        : BorderRadius.vertical(
            bottom: Radius.circular(skinCorner(context, DialRadius.sheet)),
          );
    final Widget stage = TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: hue.wash),
      duration: change,
      curve: DialMotion.travel,
      builder: (BuildContext context, Color? wash, Widget? child) =>
          DecoratedBox(
            decoration: BoxDecoration(color: wash, borderRadius: corners),
            child: child,
          ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 10, 16, pulse == null ? 20 : 40),
        child: Column(
          mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min,
          children: <Widget>[
            header,
            const SizedBox(height: 12),
            strip,
            if (wide)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(36),
                  child: FittedBox(child: ring),
                ),
              )
            else ...<Widget>[
              const SizedBox(height: 12),
              if (view.compact &&
                  MediaQuery.textScalerOf(context).scale(1) > 1.3)
                SizedBox.square(dimension: 156, child: FittedBox(child: ring))
              else
                ring,
            ],
            ?line,
          ],
        ),
      ),
    );

    final Widget stageAndPulse = Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Padding(
          padding: EdgeInsets.only(bottom: pulse == null ? 0 : 26),
          child: stage,
        ),
        if (pulse != null)
          Positioned(left: 20, right: 20, bottom: 0, child: pulse!),
      ],
    );

    final Widget details = AnimatedSwitcher(
      duration: change,
      switchInCurve: DialMotion.travel,
      switchOutCurve: DialMotion.travel,
      layoutBuilder: (Widget? current, List<Widget> previous) => Stack(
        alignment: Alignment.topCenter,
        children: <Widget>[...previous, ?current],
      ),
      child: Column(
        key: ValueKey<Object>(view.id),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: view.body,
      ),
    );

    if (wide) {
      return Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Expanded(flex: 5, child: stageAndPulse),
                const SizedBox(width: 28),
                Expanded(
                  flex: 4,
                  child: Column(
                    children: <Widget>[
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.only(top: 24),
                          child: details,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: view.actions,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: <Widget>[
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    stageAndPulse,
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                      child: details,
                    ),
                  ],
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(top: BorderSide(color: dial.line)),
              ),
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.only(bottom: 16),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: view.actions,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The words every step opens with: the phase and place in capitals in the
/// phase's ink, the name, the dose. A screen reader hears it when it
/// changes.
class PlayerStepHead extends StatelessWidget {
  const PlayerStepHead({
    super.key,
    required this.hue,
    required this.eyebrow,
    required this.name,
    this.dose,
    this.announce = true,
  });

  final TrainHue hue;
  final String eyebrow;
  final String name;
  final String? dose;
  final bool announce;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Semantics(
      container: true,
      liveRegion: announce,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            eyebrow.toUpperCase(),
            style: TrainTypeScale.eyebrow.copyWith(color: hue.ink),
          ),
          const SizedBox(height: 2),
          Semantics(
            header: true,
            child: Text(
              name,
              style: DialTypeScale.displayL.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
          if (dose != null)
            Text(
              dose!,
              style: DialTypeScale.body.copyWith(
                color: DialColors.of(context).muted,
              ),
            ),
        ],
      ),
    );
  }
}

/// The pinned row: back a step, the main action (with a second beside it),
/// skip a step. Without [onBack] and [onSkip] the main action stands alone.
class PlayerActions extends StatelessWidget {
  const PlayerActions({
    super.key,
    required this.main,
    this.second,
    this.onBack,
    this.onSkip,
    this.arrows = true,
  });

  final Widget main;
  final Widget? second;
  final VoidCallback? onBack;
  final VoidCallback? onSkip;

  /// False before Start and once finished: no arrows at all.
  final bool arrows;

  static const String backTooltip = 'Back a step';
  static const String skipTooltip = 'Skip this step';

  @override
  Widget build(BuildContext context) {
    // At large text two buttons do not fit between the arrows.
    final bool stacked =
        second != null && MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final Widget row = Row(
      children: <Widget>[
        if (arrows) ...<Widget>[
          TrainRoundButton(
            icon: const StrokeIcon(DialGlyph.left),
            tooltip: backTooltip,
            size: 48,
            onPressed: onBack,
          ),
          const SizedBox(width: 12),
        ],
        if (second != null && !stacked) ...<Widget>[
          second!,
          const SizedBox(width: 10),
        ],
        Expanded(child: main),
        if (arrows) ...<Widget>[
          const SizedBox(width: 12),
          TrainRoundButton(
            icon: const StrokeIcon(DialGlyph.right),
            tooltip: skipTooltip,
            size: 48,
            onPressed: onSkip,
          ),
        ],
      ],
    );
    if (!stacked) return row;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[second!, const SizedBox(height: 8), row],
    );
  }
}
