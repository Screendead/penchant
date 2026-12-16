import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/live/live_heart.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/player_words.dart';
import 'package:tracker/train/ui/train_heart_chart.dart' as chart;
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/design/skins/skin_shape.dart';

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
  failed,

  /// The workout on the Watch stopped while the session went on here.
  lost;

  /// The one quiet line for a session whose heart rate is not live; null
  /// while it is, and where no Watch could ever follow.
  String? get words => switch (this) {
    WatchLink.none || WatchLink.live => null,
    WatchLink.starting => 'Starting on your Watch…',
    WatchLink.noWatch => 'No Apple Watch paired, so heart rate isn’t live',
    WatchLink.noApp => 'Penchant isn’t on your Watch, so heart rate isn’t live',
    WatchLink.unsupported => 'Heart rate isn’t live on this iPhone',
    WatchLink.failed => 'Your Watch didn’t start, so heart rate isn’t live',
    WatchLink.lost => 'Your Watch stopped, so heart rate isn’t live',
  };
}

/// What the player says, in place of [WatchLink.failed]'s line, when it
/// knows why the Watch did not start.
extension LiveStartProblemWords on LiveStartProblem {
  String get words => switch (this) {
    LiveStartProblem.noAnswer =>
      'Your Watch didn’t answer. Unlock it, open Penchant on it, and try '
          'again.',
    LiveStartProblem.notLaunched =>
      'Penchant didn’t open on your Watch. Unlock it, keep it near, and try '
          'again.',
    LiveStartProblem.phoneHealth =>
      'Health didn’t allow workouts. Allow Penchant in the Health app, under '
          'Sharing, Apps.',
    LiveStartProblem.watchHealth =>
      'Allow Health on your Watch: open Penchant on it, then try again.',
    LiveStartProblem.watchFailed =>
      'Your Watch couldn’t begin the workout. Try again; if it keeps '
          'failing, restart your Watch and iPhone.',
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
    this.hrMax,
    this.stopBpm,
    this.ghost = const <chart.HeartReading>[],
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

  /// The maximum the zones are cut from; no graph without it.
  final int? hrMax;
  final int? stopBpm;

  /// Last time's run of this session on this one's clock, step by step.
  final List<chart.HeartReading> ghost;

  double _seconds(DateTime at) {
    final DateTime from = startedAt ?? readings.first.at;
    final double s = at.difference(from).inMilliseconds / 1000;
    return s < 0 ? 0 : s;
  }

  /// Whether there is a line to draw.
  bool get hasGraph => hrMax != null && readings.length > 1;

  /// The session so far as the kit's live chart takes it: [shaded] by step,
  /// the step under way carrying its range as a [band].
  Widget graph({
    required double height,
    bool shaded = false,
    bool band = true,
  }) {
    final double end = _seconds(now);
    final List<chart.HeartSpan> spans = <chart.HeartSpan>[];
    if (shaded) {
      for (final (int i, StepMark m) in timeline.indexed) {
        final double from = m.atSec.toDouble();
        final double to = i + 1 < timeline.length
            ? timeline[i + 1].atSec.toDouble()
            : end;
        if (to <= from) continue;
        final bool last = i + 1 == timeline.length;
        spans.add(
          chart.HeartSpan(
            start: from,
            end: to,
            phase: m.rest ? TrainPhase.rest : phases[m.step] ?? TrainPhase.work,
            low: last && band ? range?.low?.toDouble() : null,
            high: last && band ? range?.high?.toDouble() : null,
          ),
        );
      }
    }
    return chart.TrainHeartChart.live(
      readings: <chart.HeartReading>[
        for (final HeartReading r in readings)
          chart.HeartReading(_seconds(r.at), r.bpm.toDouble()),
      ],
      hrMax: hrMax!,
      spans: spans,
      stopBpm: stopBpm?.toDouble(),
      end: end,
      height: height,
      ghost: ghost,
      ghostGap: 15,
    );
  }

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
            borderRadius: skinRadius(context, DialRadius.pill),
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
                if (pulse.hasGraph)
                  SizedBox(
                    width: 112,
                    child: pulse.graph(height: 32, shaded: true, band: false),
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
      PlayerHeartCard.live,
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
      '${bpm ?? 0}',
      size: TrainNumeralSize.xl,
      unit: 'bpm',
      color: hue.ink,
      semanticsLabel: '$bpm beats a minute',
    );
    // With no reading, the words for why stand where the rate would.
    final Widget quiet = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          liveRegion: true,
          child: Text(
            pulse.quiet ?? '',
            style: DialTypeScale.displayM.copyWith(
              color: theme.colorScheme.onSurface,
            ),
          ),
        ),
        if (range != null) ...<Widget>[
          const SizedBox(height: 4),
          Text(
            '$range bpm',
            style: DialTypeScale.body.copyWith(color: dial.muted),
          ),
        ],
      ],
    );

    return TrainCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (bpm == null)
            quiet
          else if (big) ...<Widget>[
            Row(
              children: <Widget>[
                TrainLiveDot(hue: hue),
                const SizedBox(width: 4),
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
                TrainLiveDot(hue: hue),
                const SizedBox(width: 4),
                Expanded(child: words),
                if (tag != null) ...<Widget>[const SizedBox(width: 8), tag],
              ],
            ),
          const SizedBox(height: 6),
          if (bpm == null)
            const SizedBox.shrink()
          else if (big) ...<Widget>[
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
          if (pulse.hasGraph) ...<Widget>[
            const SizedBox(height: 8),
            pulse.graph(height: 72, shaded: true),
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
