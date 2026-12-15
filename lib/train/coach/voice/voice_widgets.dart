import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/skin_art/terminal/terminal_art.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/coach/voice/coach_voice.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// The composer's microphone: dictation into the field, the accent's fill
/// while it listens. Hidden in Talk, and where the device cannot listen.
class CoachMicButton extends StatelessWidget {
  const CoachMicButton({super.key, required this.voice, this.enabled = true});

  static const Key buttonKey = ValueKey<String>('coach-mic');
  static const String listen = 'Speak instead of typing';
  static const String stop = 'Stop listening';

  final CoachVoice voice;
  final bool enabled;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: voice,
    builder: (BuildContext context, _) {
      if (!voice.canListen || voice.talk) return const SizedBox.shrink();
      final ColorScheme scheme = Theme.of(context).colorScheme;
      final DialColors dial = DialColors.of(context);
      final TrainColors train = TrainColors.of(context);
      final bool on = voice.dictating;
      if (skinSquare(context)) {
        // A command line's mic: `[mic]`, lit while it listens.
        final TermColors c = TermColors.of(context);
        return Semantics(
          button: true,
          toggled: on,
          label: on ? stop : listen,
          excludeSemantics: true,
          onTap: enabled ? voice.toggleDictation : null,
          child: InkWell(
            key: buttonKey,
            onTap: enabled ? voice.toggleDictation : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
              child: Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
                child: Text(
                  on ? '[stop]' : '[mic]',
                  style: termSessionStyle(context).copyWith(
                    color: !enabled
                        ? c.dim
                        : on
                        ? c.onInverse
                        : c.link,
                    backgroundColor: on ? c.fail : null,
                    fontWeight: FontWeight.w700,
                    fontFeatures: termLiteral,
                  ),
                ),
              ),
            ),
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Semantics(
          button: true,
          toggled: on,
          label: on ? stop : listen,
          excludeSemantics: true,
          onTap: enabled ? voice.toggleDictation : null,
          child: AnimatedContainer(
            duration: trainDuration(context, TrainMotion.chipSelect),
            curve: DialMotion.enter,
            decoration: ShapeDecoration(
              color: on ? train.accent.fill : scheme.surfaceContainerLow,
              shape: CircleBorder(
                side: on ? BorderSide.none : BorderSide(color: dial.line),
              ),
            ),
            child: Material(
              type: MaterialType.transparency,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: buttonKey,
                onTap: enabled ? voice.toggleDictation : null,
                child: SizedBox.square(
                  dimension: 46,
                  child: Center(
                    child: StrokeIcon(
                      on ? DialGlyph.close : DialGlyph.mic,
                      size: 22,
                      color: on
                          ? train.onFill
                          : enabled
                          ? scheme.onSurface
                          : dial.muted,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// "Talk" beside the quick replies: hands-free, the coach's replies read
/// aloud. Fills with the accent while on (`TrainMotion.chipSelect`).
class CoachTalkToggle extends StatelessWidget {
  const CoachTalkToggle({super.key, required this.voice});

  static const Key buttonKey = ValueKey<String>('coach-talk');
  static const String label = 'Talk';
  static const String onHint = 'Talking: tap to stop';
  static const String offHint = 'Talk to your coach hands-free';

  final CoachVoice voice;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: voice,
    builder: (BuildContext context, _) {
      if (voice.speech == null) return const SizedBox.shrink();
      final ColorScheme scheme = Theme.of(context).colorScheme;
      final TrainColors train = TrainColors.of(context);
      final bool on = voice.talk;
      final Color ink = on ? train.onFill : scheme.onSurface;
      if (skinSquare(context)) {
        // `[talk]`, in inverse video while it is on.
        final TermColors c = TermColors.of(context);
        return Semantics(
          button: true,
          toggled: on,
          label: label,
          hint: on ? onHint : offHint,
          excludeSemantics: true,
          onTap: () => voice.setTalk(!on),
          child: InkWell(
            key: buttonKey,
            onTap: () => voice.setTalk(!on),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
              child: Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 4),
                child: Text(
                  '[talk]',
                  style: termSessionStyle(context).copyWith(
                    color: on ? c.onInverse : c.coach,
                    backgroundColor: on ? c.coach : null,
                    fontWeight: FontWeight.w700,
                    fontFeatures: termLiteral,
                  ),
                ),
              ),
            ),
          ),
        );
      }
      return Semantics(
        button: true,
        toggled: on,
        label: label,
        hint: on ? onHint : offHint,
        excludeSemantics: true,
        onTap: () => voice.setTalk(!on),
        child: AnimatedContainer(
          duration: trainDuration(context, TrainMotion.chipSelect),
          curve: DialMotion.enter,
          decoration: ShapeDecoration(
            color: on ? train.accent.fill : scheme.surfaceContainerLow,
            shape: Skin.of(context).pill(
              BorderSide(
                color: on ? train.accent.fill : scheme.outline,
                width: 1.5,
              ),
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            shape: Skin.of(context).pill(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: buttonKey,
              onTap: () => voice.setTalk(!on),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      StrokeIcon(DialGlyph.mic, size: 16, color: ink),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: DialTypeScale.label.copyWith(
                          color: ink,
                          fontSize: 13,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

/// Above the composer while Talk is on: what the coach is doing now, as a
/// glyph that moves (still under reduce motion) and a line of words, on the
/// accent's wash while it listens or speaks.
class CoachVoiceStrip extends StatelessWidget {
  const CoachVoiceStrip({super.key, required this.voice});

  static const String listening = 'Listening. Pause when you’re done.';
  static const String thinking = 'Sent. Your coach is answering…';
  static const String speaking = 'Speaking. Talk over it to interrupt.';
  static const String paused = 'Tap Listen when you want to talk.';
  static const String readAloud = 'Your coach’s replies are read aloud.';
  static const String listenAgain = 'Listen';
  static const String skip = 'Skip';

  final CoachVoice voice;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: voice,
    builder: (BuildContext context, _) {
      if (!voice.talk) return const SizedBox.shrink();
      final ColorScheme scheme = Theme.of(context).colorScheme;
      final DialColors dial = DialColors.of(context);
      final TrainColors train = TrainColors.of(context);
      final VoicePhase phase = voice.phase;
      final String words = switch (phase) {
        VoicePhase.listening => listening,
        VoicePhase.thinking => thinking,
        VoicePhase.speaking => speaking,
        VoicePhase.idle => voice.canListen ? paused : readAloud,
      };
      final String? note = voice.note;
      final (String, VoidCallback)? action = switch (phase) {
        VoicePhase.speaking => (skip, voice.skip),
        VoicePhase.idle when voice.canListen => (listenAgain, voice.resume),
        _ => null,
      };
      final bool live =
          phase == VoicePhase.listening || phase == VoicePhase.speaking;
      if (skinSquare(context)) {
        // A terminal's status line: what the voice is doing, tagged.
        final TermColors c = TermColors.of(context);
        final (String tag, Color ink) = switch (phase) {
          VoicePhase.listening => ('rec', c.fail),
          VoicePhase.thinking => ('...', c.dim),
          VoicePhase.speaking => ('say', c.coach),
          VoicePhase.idle => ('mic', c.dim),
        };
        return Padding(
          padding: const EdgeInsets.only(bottom: DialSpace.xs),
          child: Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text.rich(
                  TextSpan(
                    style: termSessionStyle(context),
                    children: <InlineSpan>[
                      TextSpan(
                        text: '[$tag] ',
                        semanticsLabel: '',
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w700,
                          fontFeatures: termLiteral,
                        ),
                      ),
                      TextSpan(text: words),
                    ],
                  ),
                ),
                if (note != null) TermNote(note, color: c.fail),
                if (action case (final String label, final VoidCallback tap))
                  TermAction(label: label, onTap: tap),
              ],
            ),
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.only(bottom: DialSpace.xs),
        child: AnimatedContainer(
          duration: trainDuration(context, TrainMotion.chipSelect),
          decoration: BoxDecoration(
            color: live ? train.accent.wash : dial.surface2,
            borderRadius: skinRadius(context, DialRadius.tile),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
            child: Row(
              children: <Widget>[
                VoiceGlyph(phase: phase),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          words,
                          style: DialTypeScale.label.copyWith(
                            fontSize: 14,
                            color: scheme.onSurface,
                          ),
                        ),
                        if (note != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              note,
                              style: DialTypeScale.bodyS.copyWith(
                                color: scheme.error,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (action case (final String label, final VoidCallback tap))
                  TrainButton(
                    label: label,
                    kind: TrainButtonKind.quiet,
                    expand: false,
                    onPressed: tap,
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Listening: the mic in a ring that breathes. Thinking: the live dot.
/// Speaking: three bars that rise and fall. Each holds still under reduce
/// motion, where the words beside it say the phase.
class VoiceGlyph extends StatelessWidget {
  const VoiceGlyph({super.key, required this.phase});

  final VoicePhase phase;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    if (phase == VoicePhase.thinking) {
      return ExcludeSemantics(
        child: SizedBox.square(
          dimension: 44,
          child: Center(child: TrainLiveDot(hue: train.accent, size: 12)),
        ),
      );
    }
    final Color ring = phase == VoicePhase.idle
        ? dial.muted
        : train.accent.fill;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: 44,
        child: TrainLoop(
          period: TrainMotion.liveDot,
          rest: 0.25,
          t: phase == VoicePhase.idle ? 0.25 : null,
          child: phase == VoicePhase.speaking
              ? null
              : Center(
                  child: StrokeIcon(
                    DialGlyph.mic,
                    size: 20,
                    color: phase == VoicePhase.idle
                        ? dial.muted
                        : train.accent.ink,
                  ),
                ),
          builder: (BuildContext context, double t, Widget? child) =>
              CustomPaint(
                painter: _GlyphPainter(
                  phase: phase,
                  t: t,
                  ring: ring,
                  fill: theme.colorScheme.surfaceContainerLow,
                ),
                child: child,
              ),
        ),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter({
    required this.phase,
    required this.t,
    required this.ring,
    required this.fill,
  });

  final VoicePhase phase;
  final double t;
  final Color ring;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = size.center(Offset.zero);
    final double r = size.shortestSide / 2;
    final double wave = (math.sin(t * 2 * math.pi) + 1) / 2;
    canvas.drawCircle(c, r - 1, Paint()..color = fill);
    if (phase == VoicePhase.speaking) {
      final Paint bar = Paint()
        ..color = ring
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round;
      for (int i = 0; i < 3; i++) {
        final double h =
            r * (0.35 + 0.45 * ((math.sin((t + i / 3) * 2 * math.pi) + 1) / 2));
        final double x = c.dx + (i - 1) * 9;
        canvas.drawLine(Offset(x, c.dy - h / 2), Offset(x, c.dy + h / 2), bar);
      }
    }
    final double grow = phase == VoicePhase.listening ? wave : 0;
    canvas.drawCircle(
      c,
      r - 3 - 2 * (1 - grow),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 + 2 * grow
        ..color = ring.withValues(
          alpha: phase == VoicePhase.thinking ? 0.35 + 0.5 * wave : 1,
        ),
    );
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.t != t || old.phase != phase || old.ring != ring || old.fill != fill;
}
