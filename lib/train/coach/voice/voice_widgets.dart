import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/coach/voice/coach_voice.dart';

/// The composer's microphone: dictation into the field. Hidden in Talk, and
/// where the device cannot listen.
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
      final bool on = voice.dictating;
      return Padding(
        padding: const EdgeInsets.only(right: DialSpace.s),
        child: Semantics(
          button: true,
          toggled: on,
          label: on ? stop : listen,
          excludeSemantics: true,
          onTap: enabled ? voice.toggleDictation : null,
          child: Material(
            color: on ? scheme.primary : scheme.surfaceContainerHighest,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: buttonKey,
              onTap: enabled ? voice.toggleDictation : null,
              child: SizedBox.square(
                dimension: DialSize.minTapTarget,
                child: Center(
                  child: StrokeIcon(
                    on ? DialGlyph.close : DialGlyph.mic,
                    size: 22,
                    color: on ? scheme.onPrimary : scheme.onSurface,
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

/// "Talk" in the chat's header: hands-free, the coach's replies read aloud.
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
      final bool on = voice.talk;
      final Color ink = on ? scheme.onPrimary : scheme.onSurface;
      return Semantics(
        button: true,
        toggled: on,
        label: label,
        hint: on ? onHint : offHint,
        excludeSemantics: true,
        onTap: () => voice.setTalk(!on),
        child: Material(
          color: on ? scheme.primary : scheme.surfaceContainerHighest,
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: buttonKey,
            onTap: () => voice.setTalk(!on),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: DialSize.minTapTarget,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: DialSpace.m),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    StrokeIcon(DialGlyph.mic, size: 18, color: ink),
                    const SizedBox(width: DialSpace.xs),
                    Text(
                      label,
                      style: Theme.of(
                        context,
                      ).textTheme.labelLarge?.copyWith(color: ink),
                    ),
                  ],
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
/// glyph that moves (still under reduce motion) and a line of words.
class CoachVoiceStrip extends StatelessWidget {
  const CoachVoiceStrip({super.key, required this.voice});

  static const String listening = 'Listening. Pause when you’re done.';
  static const String thinking = 'Your coach is thinking…';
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
      final TextTheme type = Theme.of(context).textTheme;
      final VoicePhase phase = voice.phase;
      final String words = switch (phase) {
        VoicePhase.listening => listening,
        VoicePhase.thinking => thinking,
        VoicePhase.speaking => speaking,
        VoicePhase.idle => voice.canListen ? paused : readAloud,
      };
      final String? note = voice.note;
      final Widget? action = switch (phase) {
        VoicePhase.speaking => TextButton(
          onPressed: voice.skip,
          child: const Text(skip),
        ),
        VoicePhase.idle when voice.canListen => TextButton(
          onPressed: voice.resume,
          child: const Text(listenAgain),
        ),
        _ => null,
      };
      return Padding(
        padding: const EdgeInsets.fromLTRB(
          DialSpace.gutter,
          DialSpace.s,
          DialSpace.gutter,
          0,
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(DialSpace.s),
            child: Row(
              children: <Widget>[
                VoiceGlyph(phase: phase),
                const SizedBox(width: DialSpace.m),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          words,
                          style: type.bodyLarge?.copyWith(
                            color: scheme.onSurface,
                          ),
                        ),
                        if (note != null)
                          Text(
                            note,
                            style: type.bodySmall?.copyWith(
                              color: scheme.error,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                ?action,
              ],
            ),
          ),
        ),
      );
    },
  );
}

/// Listening: the mic in a ring that breathes. Thinking: the ring dims and
/// slows. Speaking: three bars that rise and fall. All still under reduce
/// motion, where the phase shows in the glyph and colour alone.
class VoiceGlyph extends StatefulWidget {
  const VoiceGlyph({super.key, required this.phase});

  final VoicePhase phase;

  @override
  State<VoiceGlyph> createState() => _VoiceGlyphState();
}

class _VoiceGlyphState extends State<VoiceGlyph>
    with SingleTickerProviderStateMixin {
  late final AnimationController _beat = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(VoiceGlyph old) {
    super.didUpdateWidget(old);
    _run();
  }

  void _run() {
    final bool moves =
        !MediaQuery.disableAnimationsOf(context) &&
        widget.phase != VoicePhase.idle;
    _beat.duration = Duration(
      milliseconds: widget.phase == VoicePhase.thinking ? 2000 : 1200,
    );
    if (moves && !_beat.isAnimating) {
      _beat.repeat();
    } else if (!moves) {
      _beat
        ..stop()
        ..value = 0.5;
    }
  }

  @override
  void dispose() {
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final VoicePhase phase = widget.phase;
    final Color ring = switch (phase) {
      VoicePhase.listening => scheme.primary,
      VoicePhase.speaking => scheme.tertiary,
      VoicePhase.thinking => scheme.secondary,
      VoicePhase.idle => scheme.outline,
    };
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: 48,
        child: AnimatedBuilder(
          animation: _beat,
          builder: (BuildContext context, Widget? child) => CustomPaint(
            painter: _GlyphPainter(
              phase: phase,
              t: _beat.value,
              ring: ring,
              fill: scheme.surface,
            ),
            child: child,
          ),
          child: phase == VoicePhase.speaking
              ? null
              : Center(
                  child: StrokeIcon(DialGlyph.mic, size: 22, color: ring),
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
