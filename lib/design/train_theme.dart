import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';

// The four parts of a session. Each has one hue everywhere it is drawn.
enum TrainPhase { warmUp, work, rest, coolDown }

// Train's hues, for Train's screens only (lib/train/). Phases and heart-rate
// zones read their colour here, so a ring, a strip and a graph always agree.
@immutable
class TrainColors extends ThemeExtension<TrainColors> {
  const TrainColors({
    required this.dusk,
    required this.tide,
    required this.leaf,
    required this.sun,
    required this.flare,
    required this.onFill,
  });

  factory TrainColors.fromPalette(TrainPalette p) => TrainColors(
    dusk: p.dusk,
    tide: p.tide,
    leaf: p.leaf,
    sun: p.sun,
    flare: p.flare,
    onFill: p.onFill,
  );

  static final TrainColors light = TrainColors.fromPalette(TrainPalette.light);
  static final TrainColors dark = TrainColors.fromPalette(TrainPalette.dark);

  // A theme built elsewhere (a test's bare ThemeData) has no extension; it
  // gets the tokens for its brightness.
  static TrainColors of(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return theme.extension<TrainColors>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  final TrainHue dusk;
  final TrainHue tide;
  final TrainHue leaf;
  final TrainHue sun;
  final TrainHue flare;
  final Color onFill;

  // Start, what is live, what is selected.
  TrainHue get accent => flare;

  // Done, kept, on target.
  TrainHue get done => leaf;

  TrainHue phase(TrainPhase phase) => switch (phase) {
    TrainPhase.warmUp => sun,
    TrainPhase.work => flare,
    TrainPhase.rest => tide,
    TrainPhase.coolDown => dusk,
  };

  // Zones 1 to 5, cool to hot; anything outside is held to the nearest.
  TrainHue zone(int zone) =>
      <TrainHue>[dusk, tide, leaf, sun, flare][zone.clamp(1, 5) - 1];

  @override
  TrainColors copyWith({
    TrainHue? dusk,
    TrainHue? tide,
    TrainHue? leaf,
    TrainHue? sun,
    TrainHue? flare,
    Color? onFill,
  }) => TrainColors(
    dusk: dusk ?? this.dusk,
    tide: tide ?? this.tide,
    leaf: leaf ?? this.leaf,
    sun: sun ?? this.sun,
    flare: flare ?? this.flare,
    onFill: onFill ?? this.onFill,
  );

  @override
  TrainColors lerp(TrainColors? other, double t) {
    if (other == null) {
      return this;
    }
    return TrainColors(
      dusk: TrainHue.lerp(dusk, other.dusk, t),
      tide: TrainHue.lerp(tide, other.tide, t),
      leaf: TrainHue.lerp(leaf, other.leaf, t),
      sun: TrainHue.lerp(sun, other.sun, t),
      flare: TrainHue.lerp(flare, other.flare, t),
      onFill: Color.lerp(onFill, other.onFill, t)!,
    );
  }
}

// The zone a heart rate falls in, as a fraction of the person's maximum
// (docs/fitness/evidence.md: 50-60, 60-70, 70-80, 80-90, 90-100 %).
int trainZoneOf(double fractionOfMax) => fractionOfMax < 0.6
    ? 1
    : fractionOfMax < 0.7
    ? 2
    : fractionOfMax < 0.8
    ? 3
    : fractionOfMax < 0.9
    ? 4
    : 5;
