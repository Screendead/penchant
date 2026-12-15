import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/rewards/medal_glyph.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// What lands: a medal, or a commendation from the coach.
class AwardMomentData {
  const AwardMomentData({
    required this.look,
    required this.overline,
    required this.title,
    this.detail,
    this.words,
  });

  factory AwardMomentData.medal(MedalAward award) {
    final MedalRule rule = ruleFor(award.id);
    return AwardMomentData(
      look: medalLook(award.id),
      overline: 'Medal earned',
      title: rule.title,
      detail: award.detail == rule.title ? null : award.detail,
      words: rule.rule,
    );
  }

  factory AwardMomentData.commendation(String title, String? words) =>
      AwardMomentData(
        look: (emblem: MedalEmblem.commendation, tier: 3),
        overline: 'From your coach',
        title: title,
        words: words,
      );

  final MedalLook look;
  final String overline;
  final String title;
  final String? detail;
  final String? words;
}

const Duration awardMomentLength = TrainMotion.complete;
const String awardMomentDone = 'Keep going';

/// Shows [data] over a scrim: the medal rises with a burst of rays and a
/// sheen over TrainMotion.complete, then its words. Under reduce motion it
/// fades in whole.
Future<void> showAwardMoment(BuildContext context, AwardMomentData data) {
  final bool still = trainStill(context);
  HapticFeedback.mediumImpact();
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: awardMomentDone,
    barrierColor: DialColors.of(context).scrim,
    transitionDuration: still ? DialMotion.reducedFade : DialMotion.fadeThrough,
    transitionBuilder:
        (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondary,
          Widget child,
        ) => FadeTransition(opacity: animation, child: child),
    pageBuilder:
        (
          BuildContext context,
          Animation<double> animation,
          Animation<double> secondary,
        ) => AwardMoment(data: data),
  );
}

class AwardMoment extends StatefulWidget {
  const AwardMoment({super.key, required this.data});

  final AwardMomentData data;

  @override
  State<AwardMoment> createState() => _AwardMomentState();
}

class _AwardMomentState extends State<AwardMoment>
    with SingleTickerProviderStateMixin {
  late final AnimationController _run = AnimationController(
    vsync: this,
    duration: awardMomentLength,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (trainStill(context)) {
      _run.value = 1;
    } else if (!_run.isAnimating && _run.value == 0) {
      _run.forward();
    }
  }

  @override
  void dispose() {
    _run.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _run,
    builder: (BuildContext context, Widget? _) => AwardMomentFrame(
      data: widget.data,
      t: _run.value,
      onDone: () => Navigator.of(context).maybePop(),
    ),
  );
}

/// One frame of the moment at [t], 0 to 1.
class AwardMomentFrame extends StatelessWidget {
  const AwardMomentFrame({
    super.key,
    required this.data,
    required this.t,
    this.onDone,
  });

  final AwardMomentData data;
  final double t;
  final VoidCallback? onDone;

  static double _span(double t, double from, double to) =>
      ((t - from) / (to - from)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final double rise = Curves.easeOutBack.transform(_span(t, 0, 0.5));
    final double words = Curves.easeOutCubic.transform(_span(t, 0.45, 0.8));
    final double sheen = Curves.easeInOut.transform(_span(t, 0.4, 0.95));
    final double rays = _span(t, 0.05, 0.6);

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(DialSpace.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Material(
            color: theme.colorScheme.surfaceContainerLow,
            borderRadius: skinRadius(context, DialRadius.sheet),
            clipBehavior: Clip.antiAlias,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
              child: TrainBurst(
                t: t,
                count: 30,
                origin: const Alignment(0, -0.5),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    SizedBox(
                      height: 200,
                      child: Stack(
                        alignment: Alignment.center,
                        children: <Widget>[
                          Positioned.fill(
                            child: CustomPaint(
                              painter: _RaysPainter(
                                progress: rays,
                                turn: t * 0.35,
                                color: train.sun.fill,
                              ),
                            ),
                          ),
                          Opacity(
                            opacity: _span(t, 0, 0.15),
                            child: Transform.scale(
                              scale: 0.4 + 0.6 * rise,
                              child: MedalGlyph(
                                look: data.look,
                                size: 136,
                                glow: sheen > 0 && sheen < 1 ? sheen : 0,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Opacity(
                      opacity: words,
                      child: Transform.translate(
                        offset: Offset(0, 12 * (1 - words)),
                        child: Column(
                          children: <Widget>[
                            Text(
                              data.overline.toUpperCase(),
                              style: TrainTypeScale.eyebrow.copyWith(
                                color: train.sun.ink,
                              ),
                            ),
                            const SizedBox(height: DialSpace.xxs),
                            Text(
                              data.title,
                              textAlign: TextAlign.center,
                              style: DialTypeScale.displayL.copyWith(
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            if (data.detail != null) ...<Widget>[
                              const SizedBox(height: DialSpace.xxs),
                              Text(
                                data.detail!,
                                textAlign: TextAlign.center,
                                style: DialTypeScale.label.copyWith(
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                            ],
                            if (data.words != null) ...<Widget>[
                              const SizedBox(height: DialSpace.xs),
                              Text(
                                data.words!,
                                textAlign: TextAlign.center,
                                style: DialTypeScale.body.copyWith(
                                  color: colors.muted,
                                ),
                              ),
                            ],
                            const SizedBox(height: DialSpace.l),
                            TrainButton(
                              label: awardMomentDone,
                              onPressed: onDone,
                            ),
                          ],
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
    );
  }
}

class _RaysPainter extends CustomPainter {
  const _RaysPainter({
    required this.progress,
    required this.turn,
    required this.color,
  });

  final double progress;
  final double turn;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final Offset c = size.center(Offset.zero);
    final double reach = size.shortestSide * 0.5;
    final double out = Curves.easeOutCubic.transform(progress);
    // Bright as they burst, then settling to a faint halo.
    final double alpha =
        0.22 + 0.4 * math.sin(math.pi * math.min(1, progress * 1.4));
    const int count = 16;
    final Paint paint = Paint()..color = color.withValues(alpha: alpha);
    for (int i = 0; i < count; i++) {
      final double a = turn + i * 2 * math.pi / count;
      final double width = i.isEven ? 0.09 : 0.05;
      final double r0 = reach * 0.42;
      final double r1 = reach * (0.55 + 0.45 * out) * (i.isEven ? 1 : 0.8);
      final Path ray = Path()
        ..moveTo(
          c.dx + math.cos(a - width) * r0,
          c.dy + math.sin(a - width) * r0,
        )
        ..lineTo(c.dx + math.cos(a) * r1, c.dy + math.sin(a) * r1)
        ..lineTo(
          c.dx + math.cos(a + width) * r0,
          c.dy + math.sin(a + width) * r0,
        )
        ..close();
      canvas.drawPath(ray, paint);
    }
    canvas.drawCircle(
      c,
      reach * 0.5 * (0.6 + 0.4 * out),
      Paint()..color = color.withValues(alpha: alpha * 0.5),
    );
  }

  @override
  bool shouldRepaint(_RaysPainter old) =>
      old.progress != progress || old.turn != turn || old.color != color;
}
