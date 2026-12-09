import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/live/live_heart.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/player_words.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// Where the workout on the Watch stands for the session in the player.
enum WatchLink {
  /// This device never follows a Watch (not an iPhone): nothing is said.
  none,

  /// Start was tapped and the Watch has not answered yet.
  starting,

  /// The Watch runs the session and its readings come here.
  live,
  noWatch,
  noApp,
  unsupported,

  /// The Watch was asked and did not start.
  failed;

  /// The one quiet line for a session whose heart rate is not live; null
  /// while it is, and where no Watch could ever follow.
  String? get words => switch (this) {
    WatchLink.none || WatchLink.live => null,
    WatchLink.starting => 'Starting on your Watch…',
    WatchLink.noWatch => 'No Apple Watch paired, so heart rate isn’t live',
    WatchLink.noApp => 'Penchant isn’t on your Watch, so heart rate isn’t live',
    WatchLink.unsupported => 'Heart rate isn’t live on this iPhone',
    WatchLink.failed => 'Your Watch didn’t start, so heart rate isn’t live',
  };
}

/// The heart rate as the player draws it at one moment.
@immutable
class PlayerPulse {
  const PlayerPulse({
    required this.now,
    required this.readings,
    this.bpm,
    this.zone,
    this.range,
    this.reached = true,
    this.startedAt,
    this.timeline = const <StepMark>[],
    this.phases = const <int, TrainPhase>{},
    this.stopBpm,
  });

  final DateTime now;

  /// Every reading of the session so far, oldest first.
  final List<HeartReading> readings;

  /// The rate now; null when no reading is fresh.
  final int? bpm;

  /// Its zone, 1 to 5; null without a maximum heart rate.
  final int? zone;

  /// The step's range in beats per minute, as held now.
  final Range? range;

  /// False while the Watch cannot be reached.
  final bool reached;

  /// When Start was tapped, which the timeline counts from.
  final DateTime? startedAt;
  final List<StepMark> timeline;

  /// Each spec step's phase, for the graph's shading.
  final Map<int, TrainPhase> phases;
  final int? stopBpm;

  /// -1 below the range, 1 above it, 0 inside it or with nothing to judge.
  int get side {
    final int? b = bpm;
    final Range? r = range;
    if (b == null || r == null) return 0;
    if (r.high != null && b > r.high!) return 1;
    if (r.low != null && b < r.low!) return -1;
    return 0;
  }

  /// Why there is no rate to show, in words; null while there is one.
  String? get quiet {
    if (bpm != null) return null;
    if (!reached) return 'Your Watch is out of reach';
    final HeartReading? last = readings.lastOrNull;
    if (last == null) return 'Waiting for your Watch';
    return 'No reading for ${clockWords(now.difference(last.at))}';
  }

  /// "Range 162–171", "Up to 130", "At least 120"; null with no range.
  String? get rangeWords {
    final Range? r = range;
    if (r == null) return null;
    final int? low = r.low?.round();
    final int? high = r.high?.round();
    if (low != null && high != null) return 'Range $low–$high';
    return high != null ? 'Up to $high' : 'At least $low';
  }

  /// "In range", "Above your range", "Below your range"; null with nothing
  /// to judge.
  String? get sideWords => bpm == null || range == null
      ? null
      : switch (side) {
          1 => PlayerHeartCard.above,
          -1 => PlayerHeartCard.below,
          _ => PlayerHeartCard.inRange,
        };
}

/// The live heart rate docked on the seam between the stage and the body:
/// the dot while readings arrive, the rate, its zone and the session so
/// far. When readings stop it says so in words and the dot goes.
class PlayerPulseBar extends StatelessWidget {
  const PlayerPulseBar({super.key, required this.pulse});

  final PlayerPulse pulse;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final int? bpm = pulse.bpm;
    final int? zone = pulse.zone;
    final TrainHue hue = zone == null ? train.accent : train.zone(zone);
    final String? quiet = pulse.quiet;
    return Semantics(
      container: true,
      label: bpm == null
          ? 'Heart rate. $quiet'
          : <String>[
              'Heart rate $bpm beats a minute',
              if (zone != null) 'zone $zone',
              ?pulse.sideWords,
            ].join(', '),
      child: ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(DialRadius.pill),
            border: Border.all(color: dial.line),
            boxShadow: DialShadows.card(theme.brightness),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(bpm == null ? 16 : 10, 8, 16, 8),
            child: Row(
              children: <Widget>[
                if (bpm != null) ...<Widget>[
                  TrainLiveDot(hue: hue),
                  const SizedBox(width: 4),
                  Flexible(
                    child: TrainNumeral(
                      '$bpm',
                      size: TrainNumeralSize.m,
                      unit: 'bpm',
                    ),
                  ),
                  if (zone != null) ...<Widget>[
                    const SizedBox(width: 10),
                    TrainTag.zone(context, zone),
                  ],
                ] else
                  Expanded(
                    flex: 3,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 36),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          quiet ?? '',
                          style: DialTypeScale.bodyS.copyWith(
                            color: dial.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                if (bpm != null) const Spacer() else const SizedBox(width: 12),
                if (pulse.readings.length > 1)
                  PlayerHeartGraph(
                    pulse: pulse,
                    hue: hue,
                    size: const Size(112, 32),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A cardio step's heart rate opened out: the rate in its zone's ink, the
/// step's range with the side it is on in words, and the session so far.
class PlayerHeartCard extends StatelessWidget {
  const PlayerHeartCard({super.key, required this.pulse});

  final PlayerPulse pulse;

  static const String live = 'Heart rate, live from your Watch';
  static const String inRange = 'In range';
  static const String above = 'Above your range';
  static const String below = 'Below your range';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final int? bpm = pulse.bpm;
    final int? zone = pulse.zone;
    final TrainHue hue = zone == null ? train.accent : train.zone(zone);
    final String? side = pulse.sideWords;
    final String? range = pulse.rangeWords;
    final bool big = MediaQuery.textScalerOf(context).scale(1) > 1.3;

    final Widget? tag = side == null
        ? null
        : Semantics(
            liveRegion: true,
            child: TrainTag(
              side,
              hue: pulse.side == 0 ? train.done : train.sun,
              icon: pulse.side == 0 ? const StrokeIcon(DialGlyph.check) : null,
            ),
          );
    final Widget words = Text(
      bpm == null ? pulse.quiet! : PlayerHeartCard.live,
      style: DialTypeScale.bodyS.copyWith(color: dial.muted),
    );
    final Widget aside = Column(
      crossAxisAlignment: big
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: <Widget>[
        if (zone != null && bpm != null)
          TrainTag.zone(context, zone, filled: true),
        if (range != null) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            '$range bpm',
            style: DialTypeScale.label.copyWith(
              fontSize: 13,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
      ],
    );
    final Widget numeral = TrainNumeral(
      bpm == null ? '––' : '$bpm',
      size: TrainNumeralSize.xl,
      unit: 'bpm',
      color: bpm == null ? dial.muted : hue.ink,
      semanticsLabel: bpm == null ? 'No heart rate' : '$bpm beats a minute',
    );

    return TrainCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (big) ...<Widget>[
            Row(
              children: <Widget>[
                if (bpm != null) ...<Widget>[
                  TrainLiveDot(hue: hue),
                  const SizedBox(width: 4),
                ],
                Expanded(child: words),
              ],
            ),
            if (tag != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: tag,
                ),
              ),
          ] else
            Row(
              children: <Widget>[
                if (bpm != null) ...<Widget>[
                  TrainLiveDot(hue: hue),
                  const SizedBox(width: 4),
                ],
                Expanded(child: words),
                if (tag != null) ...<Widget>[const SizedBox(width: 8), tag],
              ],
            ),
          const SizedBox(height: 6),
          if (big) ...<Widget>[
            Align(alignment: AlignmentDirectional.centerStart, child: numeral),
            aside,
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: <Widget>[
                Flexible(child: numeral),
                const SizedBox(width: 12),
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: aside,
                ),
              ],
            ),
          if (pulse.readings.length > 1) ...<Widget>[
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints box) =>
                  PlayerHeartGraph(
                    pulse: pulse,
                    hue: hue,
                    size: Size(box.maxWidth, 72),
                    shaded: true,
                  ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  'Start',
                  style: DialTypeScale.bodyS.copyWith(color: dial.muted),
                ),
                Text(
                  'now',
                  style: DialTypeScale.bodyS.copyWith(color: dial.muted),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// The session's heart rate so far as a small line: the step's range as a
/// band and, [shaded], each step's span in its phase's wash.
class PlayerHeartGraph extends StatelessWidget {
  const PlayerHeartGraph({
    super.key,
    required this.pulse,
    required this.hue,
    required this.size,
    this.shaded = false,
  });

  final PlayerPulse pulse;
  final TrainHue hue;
  final Size size;
  final bool shaded;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    return CustomPaint(
      size: size,
      painter: _GraphPainter(
        pulse: pulse,
        line: Theme.of(context).colorScheme.onSurface,
        band: hue.fill.withValues(alpha: 0.22),
        dot: hue.fill,
        washes: shaded
            ? <TrainPhase, Color>{
                for (final TrainPhase p in TrainPhase.values)
                  p: train.phase(p).wash,
              }
            : const <TrainPhase, Color>{},
      ),
    );
  }
}

class _GraphPainter extends CustomPainter {
  _GraphPainter({
    required this.pulse,
    required this.line,
    required this.band,
    required this.dot,
    required this.washes,
  });

  final PlayerPulse pulse;
  final Color line;
  final Color band;
  final Color dot;
  final Map<TrainPhase, Color> washes;

  @override
  void paint(Canvas canvas, Size size) {
    final List<HeartReading> readings = pulse.readings;
    if (readings.length < 2) return;
    final DateTime from = pulse.startedAt ?? readings.first.at;
    final DateTime start = readings.first.at.isBefore(from)
        ? readings.first.at
        : from;
    final double span = math.max(
      pulse.now.difference(start).inMilliseconds.toDouble(),
      1,
    );
    final num? low = pulse.range?.low;
    final num? high = pulse.range?.high;
    double floor = readings.first.bpm.toDouble();
    double ceiling = floor;
    for (final HeartReading r in readings) {
      floor = math.min(floor, r.bpm.toDouble());
      ceiling = math.max(ceiling, r.bpm.toDouble());
    }
    floor = math.min(floor, (low ?? high ?? floor).toDouble()) - 4;
    ceiling = math.max(ceiling, (high ?? low ?? ceiling).toDouble()) + 4;
    final double right = size.width - 4;
    double x(DateTime at) =>
        (right * at.difference(start).inMilliseconds / span).clamp(0, right);
    double y(num v) =>
        size.height - (v - floor) / (ceiling - floor) * size.height;

    if (washes.isNotEmpty && pulse.startedAt != null) {
      final List<StepMark> marks = pulse.timeline;
      for (int i = 0; i < marks.length; i++) {
        final StepMark m = marks[i];
        final TrainPhase phase = m.rest
            ? TrainPhase.rest
            : pulse.phases[m.step] ?? TrainPhase.work;
        final double l = x(pulse.startedAt!.add(Duration(seconds: m.atSec)));
        final double r = i + 1 < marks.length
            ? x(pulse.startedAt!.add(Duration(seconds: marks[i + 1].atSec)))
            : size.width;
        if (r <= l) continue;
        canvas.drawRect(
          Rect.fromLTRB(l, 0, r, size.height),
          Paint()..color = washes[phase]!,
        );
      }
    }
    if (low != null || high != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(
            0,
            high == null ? 0 : y(high),
            size.width,
            low == null ? size.height : y(low),
          ),
          const Radius.circular(4),
        ),
        Paint()..color = band,
      );
    }
    final Path path = Path();
    for (final (int i, HeartReading r) in readings.indexed) {
      i == 0 ? path.moveTo(x(r.at), y(r.bpm)) : path.lineTo(x(r.at), y(r.bpm));
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = line,
    );
    if (pulse.bpm != null) {
      canvas.drawCircle(
        Offset(x(readings.last.at), y(readings.last.bpm)),
        4,
        Paint()..color = dot,
      );
    }
  }

  @override
  bool shouldRepaint(_GraphPainter old) => true;
}
