// The debrief's first part: what was just done. Shown once with its
// celebration (the ring closes, the burst, the figures count up), and after
// that as it landed.

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/debrief/debrief_facts.dart';
import 'package:tracker/train/debrief/debrief_vitals.dart';
import 'package:tracker/train/rewards/ledger_engine.dart' show ruleFor;
import 'package:tracker/train/rewards/medal_glyph.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// Standing after the session, for its card.
class DebriefStanding {
  const DebriefStanding({
    required this.points,
    required this.up,
    required this.progress,
    this.nextLevel,
    this.toNext,
  });

  final int points;

  /// What this session added; 0 or less shows no "up".
  final int up;

  /// How far through the level, 0 to 1.
  final double progress;
  final String? nextLevel;
  final int? toNext;

  String get words => <String>[
    up > 0 ? 'Standing, up $up' : 'Standing',
    if (nextLevel != null && toNext != null) '$toNext to $nextLevel',
  ].join(' · ');
}

String _thousands(double v) {
  final String digits = v.round().toString();
  final StringBuffer out = StringBuffer();
  for (int i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

String _oneDecimal(double v) => v.toStringAsFixed(1);

class DebriefDone extends StatefulWidget {
  const DebriefDone({
    super.key,
    required this.facts,
    required this.eyebrow,
    required this.celebrate,
    required this.primary,
    required this.onPrimary,
    required this.onClose,
    this.onLater,
    this.vitals = const DebriefVitals(),
    this.hrMax,
    this.inPounds = false,
    this.bests = const <SessionBest>[],
    this.medals = const <MedalAward>[],
    this.standing,
    this.onLanded,
  });

  final SessionFacts facts;
  final String eyebrow;

  /// Run the celebration; false shows everything where it lands.
  final bool celebrate;
  final String primary;
  final VoidCallback onPrimary;
  final VoidCallback? onLater;
  final VoidCallback onClose;
  final DebriefVitals vitals;

  /// For the heart tiles' zone colours; without it they are plain.
  final int? hrMax;
  final bool inPounds;
  final List<SessionBest> bests;
  final List<MedalAward> medals;
  final DebriefStanding? standing;

  /// Called once the celebration has landed (at once without one).
  final VoidCallback? onLanded;

  /// Ring, then burst, then the counts.
  static final Duration ringFor = TrainMotion.setDone;
  static const Duration countsFrom = Duration(milliseconds: 1000);
  static final Duration length = ringFor + TrainMotion.complete;

  @override
  State<DebriefDone> createState() => _DebriefDoneState();
}

class _DebriefDoneState extends State<DebriefDone>
    with SingleTickerProviderStateMixin {
  late final AnimationController _run = AnimationController(
    vsync: this,
    duration: DebriefDone.length,
    value: widget.celebrate ? 0 : 1,
  );
  bool _started = false;
  bool _closed = false;
  bool _landed = false;
  late final bool _heartAtStart = widget.vitals.hasHeart;

  @override
  void initState() {
    super.initState();
    _run.addListener(_tick);
  }

  void _tick() {
    if (!_closed && _ms >= DebriefDone.ringFor.inMilliseconds) {
      _closed = true;
      if (widget.celebrate) HapticFeedback.mediumImpact();
    }
    if (!_landed && _run.value >= 1) {
      _landed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onLanded?.call();
      });
    }
  }

  double get _ms => _run.value * DebriefDone.length.inMilliseconds;

  double _span(Duration from, Duration length) =>
      ((_ms - from.inMilliseconds) / length.inMilliseconds).clamp(0.0, 1.0);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!widget.celebrate || trainStill(context)) {
      _run.value = 1;
      _tick();
    } else {
      _run.forward();
    }
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return ColoredBox(
      color: theme.colorScheme.surface,
      child: AnimatedBuilder(
        animation: _run,
        builder: (BuildContext context, Widget? _) {
          final double ring = DialMotion.enter.transform(
            _span(Duration.zero, DebriefDone.ringFor),
          );
          final double counts = DialMotion.enter.transform(
            _span(DebriefDone.countsFrom, TrainMotion.countUp),
          );
          return TrainBurst(
            t: _span(DebriefDone.ringFor, TrainMotion.complete),
            // A session that stopped early gets a smaller throw.
            count: !widget.celebrate
                ? 0
                : widget.facts.early
                ? 18
                : 44,
            origin: const Alignment(0, -0.45),
            child: _page(context, ring: ring, counts: counts),
          );
        },
      ),
    );
  }

  Widget _page(
    BuildContext context, {
    required double ring,
    required double counts,
  }) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final TrainColors train = TrainColors.of(context);
    final DialColors dial = DialColors.of(context);
    final SessionFacts facts = widget.facts;
    final DebriefVitals vitals = widget.vitals;
    final int minutes = facts.minutes ?? facts.plannedMinutes;
    final TextStyle small = DialTypeScale.bodyS.copyWith(color: dial.muted);
    final String? early = facts.earlyLine;
    final DebriefStanding? standing = widget.standing;
    final Set<String> medalled = <String>{
      for (final MedalAward m in widget.medals)
        if (m.id.startsWith('pb-')) m.id.substring(3),
    };
    final List<SessionBest> bests = <SessionBest>[
      for (final SessionBest b in widget.bests)
        if (b.variant == null || !medalled.contains(b.variant)) b,
    ].take(3).toList();

    TrainHue? zone(int? bpm) => bpm == null || widget.hrMax == null
        ? null
        : train.zone(heartZone(bpm, widget.hrMax!));

    final Widget? standingCount = standing == null
        ? null
        : TrainCountUp(
            value: standing.points.toDouble(),
            from: (standing.points - (standing.up > 0 ? standing.up : 0))
                .toDouble(),
            size: TrainNumeralSize.m,
            color: train.done.ink,
            t: counts,
          );

    return TrainRoute(
      ground: scheme.surface.withValues(alpha: 0),
      close: true,
      eyebrow: widget.eyebrow,
      title: facts.headline,
      onBack: widget.onClose,
      pinned: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TrainButton(
            label: widget.primary,
            large: true,
            hue: train.accent,
            onPressed: widget.onPrimary,
          ),
          if (widget.onLater != null)
            Center(
              child: TrainButton(
                label: 'Later',
                kind: TrainButtonKind.quiet,
                expand: false,
                onPressed: widget.onLater,
              ),
            ),
        ],
      ),
      children: <Widget>[
        Center(
          child: TrainRing.sweep(
            value: facts.share * ring,
            hue: train.done,
            size: 208,
            duration: Duration.zero,
            semanticsLabel: facts.early
                ? 'Part of the session done, $minutes minutes'
                : 'Session complete, $minutes minutes',
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (!facts.early)
                  Opacity(
                    opacity: ring < 0.6 ? 0 : (ring - 0.6) / 0.4,
                    child: Transform.scale(
                      scale: 0.6 + 0.4 * ring,
                      child: StrokeIcon(
                        DialGlyph.check,
                        size: 36,
                        color: train.done.ink,
                      ),
                    ),
                  ),
                TrainNumeral('${(minutes * counts).round()}', unit: 'min'),
              ],
            ),
          ),
        ),
        const SizedBox(height: DialSpace.l),
        if (facts.sets > 0 || vitals.km != null)
          TrainStatRow(
            children: <Widget>[
              if (facts.sets > 0)
                TrainStat(
                  label: facts.sets == 1 ? 'Set' : 'Sets',
                  value: facts.sets.toDouble(),
                  countFrom: 0,
                  t: counts,
                ),
              if (facts.moved case final double moved)
                TrainStat(
                  label: widget.inPounds ? 'Lb lifted' : 'Kg lifted',
                  value: moved,
                  countFrom: 0,
                  format: _thousands,
                  t: counts,
                ),
              if (vitals.km case final double km)
                TrainStat(
                  label: 'Kilometres',
                  value: km,
                  countFrom: 0,
                  format: _oneDecimal,
                  t: counts,
                ),
            ],
          ),
        // Health often has the heart rate a little after the session ends:
        // the row opens under the others without moving them.
        AnimatedSize(
          duration: trainDuration(context, TrainMotion.stepChange),
          curve: DialMotion.enter,
          alignment: Alignment.topCenter,
          child: !vitals.hasHeart
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: TrainStatRow(
                    children: <Widget>[
                      TrainStat(
                        label: 'Average',
                        unit: 'bpm',
                        value: vitals.avgBpm!.toDouble(),
                        hue: zone(vitals.avgBpm),
                        countFrom: 60,
                        t: _heartAtStart ? counts : null,
                      ),
                      TrainStat(
                        label: 'Peak',
                        unit: 'bpm',
                        value: vitals.peakBpm!.toDouble(),
                        hue: zone(vitals.peakBpm),
                        countFrom: 60,
                        t: _heartAtStart ? counts : null,
                      ),
                    ],
                  ),
                ),
        ),
        if (early != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
            child: Text(
              early,
              style: DialTypeScale.body.copyWith(color: scheme.onSurface),
            ),
          ),
        for (final MedalAward medal in widget.medals.take(2)) ...<Widget>[
          const SizedBox(height: DialSpace.s),
          _Earned(
            leading: MedalGlyph(look: medalLook(medal.id), size: 60, glow: 0.5),
            overline: 'New medal',
            overlineColor: train.accent.ink,
            title: ruleFor(medal.id).title,
            detail: medal.detail == ruleFor(medal.id).title
                ? ruleFor(medal.id).rule
                : medal.detail ?? ruleFor(medal.id).rule,
          ),
        ],
        if (bests.isNotEmpty) ...<Widget>[
          const SizedBox(height: DialSpace.s),
          _Bests(bests),
        ],
        if (standing != null) ...<Widget>[
          const SizedBox(height: DialSpace.s),
          TrainCard(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (MediaQuery.textScalerOf(context).scale(1) >
                    1.3) ...<Widget>[
                  Align(alignment: Alignment.centerLeft, child: standingCount!),
                  Text(standing.words, style: small),
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      standingCount!,
                      const SizedBox(width: 10),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 5),
                          child: Text(standing.words, style: small),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 8),
                TrainMeter(
                  value: standing.progress.clamp(0.0, 1.0),
                  hue: train.done,
                  semanticsLabel: standing.nextLevel == null
                      ? 'Standing'
                      : 'Toward ${standing.nextLevel}',
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// A medal or a best: its mark, a coloured overline, a title and a line.
class _Earned extends StatelessWidget {
  const _Earned({
    required this.leading,
    required this.overline,
    required this.overlineColor,
    required this.title,
    required this.detail,
  });

  final Widget leading;
  final String overline;
  final Color overlineColor;
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) => TrainCard(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    child: Row(
      children: <Widget>[
        SizedBox(width: 60, child: Center(child: leading)),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                overline.toUpperCase(),
                style: TrainTypeScale.eyebrow.copyWith(color: overlineColor),
              ),
              Text(
                title,
                style: DialTypeScale.displayM.copyWith(
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              if (detail != null)
                Text(
                  detail!,
                  style: DialTypeScale.bodyS.copyWith(
                    color: DialColors.of(context).muted,
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

// The session's bests in one card: an overline, then a row each.
class _Bests extends StatelessWidget {
  const _Bests(this.bests);

  final List<SessionBest> bests;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final TrainColors train = TrainColors.of(context);
    final DialColors dial = DialColors.of(context);
    return TrainCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            (bests.length == 1 ? 'Personal best' : 'Personal bests')
                .toUpperCase(),
            style: TrainTypeScale.eyebrow.copyWith(color: train.done.ink),
          ),
          const SizedBox(height: 2),
          TrainRows(
            inset: 46,
            children: <Widget>[
              for (final SessionBest best in bests)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: <Widget>[
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: train.done.wash,
                          shape: Skin.of(context).disc,
                        ),
                        child: SizedBox.square(
                          dimension: 34,
                          child: Center(
                            child: TrainIcon(
                              TrainGlyph.up,
                              size: 18,
                              color: train.done.ink,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              best.title,
                              style: DialTypeScale.label.copyWith(
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            Text(
                              best.detail,
                              style: DialTypeScale.bodyS.copyWith(
                                color: dial.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
