import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/live/live_heart.dart' show heartZone;
import 'package:tracker/train/player/breach_flow.dart';
import 'package:tracker/train/ui/train_ui.dart';

// The parts of the breach panel (BreachOverlay): the reading (what was
// measured against which range), the rest counting down, and a card for each
// stage. Each draws one BreachPanel snapshot and keeps no state.

/// "61", "17.5", "16.25": a measured number as the panel writes it.
String breachNumber(num v) {
  if (v == v.roundToDouble()) return '${v.round()}';
  String s = v.toStringAsFixed(2);
  while (s.endsWith('0')) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}

/// The panel's unit for [value]: "rep" for one rep, else [BreachPanel.unit].
String breachUnit(BreachPanel panel) =>
    panel.unit == 'reps' && panel.value == 1 ? 'rep' : panel.unit;

/// "152 bpm", "61 kg", "1 rep".
String breachValueWords(BreachPanel panel) =>
    '${breachNumber(panel.value)} ${breachUnit(panel)}';

/// "40 seconds", "3 minutes".
String breachSpan(Duration d) {
  final int s = d.inSeconds;
  if (s < 120) return s == 1 ? '1 second' : '$s seconds';
  return '${(s / 60).round()} minutes';
}

/// "1:42": a countdown, rounded up to the second so it reaches 0:00 only
/// as it ends.
String breachClock(Duration left) {
  final int s = (left.inMilliseconds / 1000).ceil();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// The small capitals over the number: what happened and, for a heart
/// rate, for how long.
String breachEyebrow(BreachPanel panel) {
  final Duration? outside = panel.outside;
  final String? where = switch (panel.kind) {
    BreachKind.hrHigh => 'Above your range',
    BreachKind.hrLow => 'Below your range',
    BreachKind.hrStop => 'Over your limit',
    _ => null,
  };
  if (where == null) return panel.headline;
  return outside == null || outside == Duration.zero
      ? where
      : '$where for ${breachSpan(outside)}';
}

/// The range in a sentence, for the screen reader and the fixing card.
String breachRangeSentence(BreachPanel panel) => switch (panel.kind) {
  BreachKind.hrStop => 'Your limit is ${breachNumber(panel.high ?? 0)} bpm.',
  BreachKind.hrHigh || BreachKind.hrLow => 'Your range is ${panel.rangeWords}.',
  _ => 'This set expected ${panel.rangeWords}.',
};

/// The headline of a decision: the verdict in words, or for a rest how
/// long, or for an end that it is over.
String breachDecisionWords(BreachPanel panel) {
  final BreachVerdict? verdict = panel.verdict;
  if (verdict == BreachVerdict.rest) {
    final int s = panel.of?.inSeconds ?? deviceRestSec;
    if (s < 120) return s == 60 ? 'Rest for a minute' : 'Rest for $s seconds';
    if (s % 60 == 0) return 'Rest for ${s ~/ 60} minutes';
    return 'Rest for ${breachClock(Duration(seconds: s))}';
  }
  if (verdict == BreachVerdict.end) return 'That’s the session';
  return panel.verdictWords ?? '';
}

/// Who decided, in the eyebrow's words.
String breachByWords(BreachPanel panel) =>
    panel.by == BreachBy.coach ? 'Your coach says' : 'The app’s call';

/// What a cool-down verdict means from here.
String breachCoolWords(CoolNext next) => switch (next) {
  CoolNext.cooldown =>
    'What’s left of the main part is dropped; the session goes on to its '
        'cool-down.',
  CoolNext.carryOn => 'You’re in the cool-down already, so it carries on.',
  CoolNext.end => 'This session has no cool-down, so it ends here.',
};

/// What a screen reader hears as the panel opens ([opening]) or reaches a
/// new stage.
String breachSpoken(BreachPanel panel, {required bool opening}) {
  final String reading = opening
      ? 'Session paused. ${panel.headline}: ${breachValueWords(panel)}. '
            '${breachRangeSentence(panel)} '
      : '';
  final String stage = switch (panel.stage) {
    BreachStage.fixing =>
      'If ${breachValueWords(panel)} was a slip, fix it now.',
    BreachStage.asking => '${BreachFlow.askingLine}.',
    BreachStage.verdict || BreachStage.resting || BreachStage.ended =>
      '${breachByWords(panel)}: ${breachDecisionWords(panel)}. '
          '${panel.why ?? ''}',
  };
  final String ended = panel.stage == BreachStage.ended
      ? ' The session has ended.'
      : '';
  return '$reading$stage$ended'.trim();
}

/// The panel's colours for one snapshot: its ground, the ink of its
/// eyebrow and number, and the hue of the range's band.
class BreachLook {
  const BreachLook._({
    required this.ground,
    required this.strong,
    required this.numeral,
    required this.band,
    required this.hue,
  });

  factory BreachLook.of(BuildContext context, BreachPanel panel) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final TrainColors train = TrainColors.of(context);
    final DialColors dial = DialColors.of(context);
    final bool stop = panel.kind == BreachKind.hrStop;
    final int? zone = panel.zone;
    // A heart rate is in the hue of its zone (hot or cool without one); a
    // set is in the hue of work.
    final TrainHue hue = !panel.kind.heart
        ? train.phase(TrainPhase.work)
        : zone != null
        ? train.zone(zone)
        : panel.kind == BreachKind.hrLow
        ? train.dusk
        : train.flare;
    final Color ground = switch (panel.stage) {
      // A few seconds to correct a number: paper, not yet an alarm.
      BreachStage.fixing => scheme.surface,
      BreachStage.resting => train.phase(TrainPhase.rest).wash,
      BreachStage.ended when stop => Color.alphaBlend(
        scheme.error.withValues(alpha: 0.14),
        scheme.surface,
      ),
      _ => hue.wash,
    };
    final int? hrMax = panel.hrMax;
    final num? mid = switch ((panel.low, panel.high)) {
      (final num l, final num h) => (l + h) / 2,
      (final num l, null) => l,
      (null, final num h) => h,
      (null, null) => null,
    };
    final TrainHue band = stop
        // Over the ceiling there is no range to draw, only the line.
        ? TrainHue(fill: dial.surface2, ink: dial.muted, wash: dial.surface2)
        : !panel.kind.heart
        ? train.done
        : hrMax != null && mid != null
        ? train.zone(heartZone(mid.round(), hrMax))
        : train.done;
    return BreachLook._(
      ground: ground,
      strong: stop ? scheme.error : hue.ink,
      numeral: stop ? scheme.error : null,
      band: band,
      hue: hue,
    );
  }

  final Color ground;

  /// The eyebrow's ink.
  final Color strong;

  /// The number's ink, when not the text colour.
  final Color? numeral;
  final TrainHue band;

  /// The hue of what was measured.
  final TrainHue hue;
}

/// What was measured: the eyebrow, the number with its unit (and its zone),
/// and the bar of the range it left, read as one sentence.
class BreachReading extends StatelessWidget {
  const BreachReading({super.key, required this.panel, required this.look});

  final BreachPanel panel;
  final BreachLook look;

  @override
  Widget build(BuildContext context) {
    final bool stop = panel.kind == BreachKind.hrStop;
    final int? zone = panel.zone;
    final num? stopLine = stop
        ? panel.high
        : panel.kind.heart
        ? panel.stopBpm
        : null;
    final List<double> points = <double>[
      panel.value.toDouble(),
      if (panel.low != null) panel.low!.toDouble(),
      if (panel.high != null) panel.high!.toDouble(),
      if (stopLine != null) stopLine.toDouble(),
    ];
    final double lo = points.reduce(math.min);
    final double hi = points.reduce(math.max);
    final double least = switch (panel.unit) {
      'bpm' => 24,
      'lb' => 10,
      'kg' => 5,
      _ => 4,
    };
    final double pad = math.max(hi - lo, least) * 0.2;
    // Over the ceiling: most of the bar is the safe side of the line.
    final double from = stop ? hi - 3 * math.max(hi - lo, least) : lo - pad;
    return Semantics(
      container: true,
      label:
          '${panel.headline}: ${breachValueWords(panel)}. '
          '${breachRangeSentence(panel)}',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              breachEyebrow(panel).toUpperCase(),
              style: TrainTypeScale.eyebrow.copyWith(color: look.strong),
            ),
            const SizedBox(height: 2),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Flexible(
                  child: TrainNumeral(
                    breachNumber(panel.value),
                    size: TrainNumeralSize.xl,
                    unit: breachUnit(panel),
                    color: look.numeral,
                  ),
                ),
                if (zone != null && !stop) ...<Widget>[
                  const SizedBox(width: 12),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: TrainTag.zone(context, zone, filled: true),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            TrainRangeBar(
              min: math.max(0, from),
              max: stop ? hi + least * 0.4 : hi + pad,
              value: panel.value.toDouble(),
              low: stop ? null : panel.low?.toDouble(),
              high: stop ? null : panel.high?.toDouble(),
              stop: stopLine?.toDouble(),
              hue: look.band,
              format: breachNumber,
            ),
          ],
        ),
      ),
    );
  }
}

/// The rest a verdict gave, counting down: the ring sweeping what is left
/// round a breathing disc, the clock in it.
class BreachRest extends StatelessWidget {
  const BreachRest({super.key, required this.panel, this.size = 216});

  final BreachPanel panel;
  final double size;

  @override
  Widget build(BuildContext context) {
    final TrainHue hue = TrainColors.of(context).phase(TrainPhase.rest);
    final Duration left = panel.left ?? Duration.zero;
    final int of = math.max(1, panel.of?.inMilliseconds ?? 1);
    final int s = (left.inMilliseconds / 1000).ceil();
    return Center(
      child: TrainBreath(
        hue: hue,
        size: size,
        child: TrainRing.sweep(
          value: (left.inMilliseconds / of).clamp(0, 1).toDouble(),
          hue: hue,
          size: size,
          semanticsLabel:
              'Rest, ${s ~/ 60 > 0 ? '${s ~/ 60} min ' : ''}'
              '${s % 60} s left',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                'REST',
                style: TrainTypeScale.eyebrow.copyWith(color: hue.ink),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: TrainNumeral(
                  breachClock(left),
                  size: TrainNumeralSize.xl,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

TextStyle _body(BuildContext context) => DialTypeScale.bodyL.copyWith(
  fontWeight: FontWeight.w400,
  color: Theme.of(context).colorScheme.onSurface,
);

TextStyle _small(BuildContext context) =>
    DialTypeScale.bodyS.copyWith(color: DialColors.of(context).muted);

TextStyle _title(BuildContext context) => DialTypeScale.displayM.copyWith(
  color: Theme.of(context).colorScheme.onSurface,
);

/// A load or a rep count, before anything is asked: what was logged
/// against what was expected, and the seconds left to call it a slip.
class BreachFixingCard extends StatelessWidget {
  const BreachFixingCard({super.key, required this.panel});

  final BreachPanel panel;

  @override
  Widget build(BuildContext context) {
    final DialColors dial = DialColors.of(context);
    final Duration left = panel.left ?? Duration.zero;
    final int of = math.max(1, panel.of?.inMilliseconds ?? 1);
    final int s = (left.inMilliseconds / 1000).ceil();
    return TrainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Is ${breachValueWords(panel)} right?', style: _title(context)),
          const SizedBox(height: 6),
          Text(
            '${breachRangeSentence(panel)} If the number was a slip, fix '
            'it. If it’s right, your coach is asked what to do next.',
            style: _body(context),
          ),
          const SizedBox(height: 14),
          ExcludeSemantics(
            child: TrainMeter(
              value: left.inMilliseconds / of,
              hue: TrainHue(
                fill: dial.muted,
                ink: dial.muted,
                wash: dial.surface2,
              ),
              height: 6,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            s == 1
                ? 'Going to your coach in 1 second'
                : 'Going to your coach in $s seconds',
            style: _small(context),
          ),
        ],
      ),
    );
  }
}

/// Waiting on the coach: the live dot, what it was sent, and the seconds
/// it has to answer running down.
class BreachAskingCard extends StatelessWidget {
  const BreachAskingCard({super.key, required this.panel});

  final BreachPanel panel;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final Duration left = panel.left ?? Duration.zero;
    final int of = math.max(1, panel.of?.inMilliseconds ?? 1);
    final int whole = panel.of?.inSeconds ?? 30;
    return TrainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              TrainLiveDot(hue: train.accent, size: 12),
              const SizedBox(width: 10),
              Expanded(
                child: Text(BreachFlow.askingLine, style: _title(context)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            panel.kind.heart
                ? 'It has your heart rate, today’s plan and how the session '
                      'has gone. Keep moving gently while you wait.'
                : 'It has this set, today’s plan and how the session has '
                      'gone.',
            style: _body(context),
          ),
          const SizedBox(height: 14),
          ExcludeSemantics(
            child: TrainMeter(
              value: left.inMilliseconds / of,
              hue: train.accent,
              height: 6,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'No answer in $whole seconds and the app decides for itself.',
            style: _small(context),
          ),
        ],
      ),
    );
  }
}

/// The decision: who made it, what it is, why, the coach's message, what
/// it changed ahead or means from here, and why the app answered when it
/// did.
class BreachDecisionCard extends StatelessWidget {
  const BreachDecisionCard({super.key, required this.panel});

  final BreachPanel panel;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final DialColors dial = DialColors.of(context);
    final bool coach = panel.by == BreachBy.coach;
    final Color by = coach ? train.accent.ink : dial.muted;
    final String? why = panel.why;
    final String? message = panel.message;
    final NoCoach? noCoach = panel.noCoach;
    final List<String> notes = <String>[
      if (panel.stage == BreachStage.verdict &&
          panel.verdict == BreachVerdict.cooldown)
        breachCoolWords(panel.coolNext),
      if (panel.stage == BreachStage.ended && panel.kind.heart)
        'Keep moving gently while your heart rate comes down.',
      if (!coach && noCoach != null) '${noCoach.words}.',
    ];
    return TrainCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (coach) ...<Widget>[
                TrainIcon(TrainGlyph.coach, size: 18, color: by),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  breachByWords(panel).toUpperCase(),
                  style: TrainTypeScale.eyebrow.copyWith(color: by),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Semantics(
            header: true,
            child: Text(
              breachDecisionWords(panel),
              style: DialTypeScale.displayL.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          if (why != null && why.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(why, style: _body(context)),
          ],
          if (message != null && message.isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(message, style: _body(context)),
          ],
          if (panel.edited) ...<Widget>[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: TrainIcon(
                    TrainGlyph.swap,
                    size: 18,
                    color: train.accent.ink,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Your coach changed the steps ahead to match.',
                    style: DialTypeScale.label.copyWith(
                      color: train.accent.ink,
                    ),
                  ),
                ),
              ],
            ),
          ],
          for (final String note in notes) ...<Widget>[
            const SizedBox(height: 8),
            Text(note, style: _small(context)),
          ],
        ],
      ),
    );
  }
}
