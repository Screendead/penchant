// The heart rate of the session under way, as the readings from the Watch
// add up: what the coach is sent mid-session, the zone a reading falls in,
// and the time spent in each. Pure.

import 'package:tracker/train/player/live_coach.dart'
    show LiveHeart, maxLiveHeartSeries;

/// A reading this far, in beats per minute, from the one before it and
/// within [sensorJumpWithin] of it is sensor error (docs/fitness/evidence.md,
/// "Reading a bound").
const int sensorJumpBpm = 30;
const Duration sensorJumpWithin = Duration(seconds: 5);

/// Readings as a session takes them: in time order, without the jumps a
/// heart cannot make. Readings reach the phone in bursts after the link to
/// the Watch drops, so each is judged by when the Watch took it.
class HeartGate {
  DateTime? _at;
  int? _bpm;

  /// When the last reading taken was read.
  DateTime? get lastAt => _at;

  /// Whether the reading of [bpm] at [at] is taken. One no later than the
  /// last taken is dropped, and so is one more than [sensorJumpBpm] from it
  /// within [sensorJumpWithin]; a level that holds for longer than that is
  /// believed.
  bool takes(int bpm, DateTime at) {
    final DateTime? last = _at;
    if (last != null) {
      if (!at.isAfter(last)) return false;
      if (at.difference(last) <= sensorJumpWithin &&
          (bpm - _bpm!).abs() > sensorJumpBpm) {
        return false;
      }
    }
    _at = at;
    _bpm = bpm;
    return true;
  }
}

/// One reading the session kept.
typedef HeartReading = ({DateTime at, int bpm});

/// The five zones as shares of the maximum, as the Watch colours them
/// (`HeartZone` in ios/PenchantWatch/TrainModel.swift): under 60 percent,
/// then each 10 percent.
int heartZone(int bpm, int hrMax) {
  final double share = bpm / hrMax;
  if (share < 0.6) return 1;
  if (share < 0.7) return 2;
  if (share < 0.8) return 3;
  if (share < 0.9) return 4;
  return 5;
}

/// A reading stands until the next one, but no longer than this: time with
/// no readings belongs to no zone.
const Duration heartReadingStands = Duration(seconds: 10);

/// How old the latest reading may be and still be the heart rate now.
const Duration heartReadingFresh = Duration(seconds: 30);

/// Every reading of the session so far.
class HeartLog {
  HeartLog({this.hrMax});

  /// The maximum the zones and the coach's percentages are of; without it
  /// there are no zones and no summary.
  final int? hrMax;

  final HeartGate _gate = HeartGate();
  final List<HeartReading> _readings = <HeartReading>[];
  final List<int> _zoneMs = List<int>.filled(5, 0);
  int? _peak;

  /// Oldest first: what the player's graph draws.
  List<HeartReading> get readings => List<HeartReading>.unmodifiable(_readings);

  HeartReading? get last => _readings.lastOrNull;

  /// The session's highest reading.
  int? get peak => _peak;

  /// Keeps the reading unless [HeartGate] drops it; true when kept.
  bool add(int bpm, DateTime at) {
    final HeartReading? before = last;
    if (!_gate.takes(bpm, at)) return false;
    if (before != null && hrMax != null) {
      final Duration stood = at.difference(before.at);
      _zoneMs[heartZone(before.bpm, hrMax!) -
          1] += (stood > heartReadingStands ? heartReadingStands : stood)
          .inMilliseconds;
    }
    _readings.add((at: at, bpm: bpm));
    if (_peak == null || bpm > _peak!) _peak = bpm;
    return true;
  }

  /// The heart rate at [now]: the latest reading while it is no older than
  /// [heartReadingFresh].
  int? at(DateTime now) {
    final HeartReading? r = last;
    if (r == null || now.difference(r.at) > heartReadingFresh) return null;
    return r.bpm;
  }

  /// The zone of [bpm], 1 to 5; null without a maximum.
  int? zoneOf(int bpm) => hrMax == null ? null : heartZone(bpm, hrMax!);

  /// Time in zones 1 to 5, in that order. All zero without a maximum.
  List<Duration> get zoneTimes => <Duration>[
    for (final int ms in _zoneMs) Duration(milliseconds: ms),
  ];

  /// What the coach is sent of it at [now]: the latest reading, the mean of
  /// the 30 seconds up to it, the session's peak, and the ten minutes up to
  /// it as one mean per 10 seconds, oldest first (a 10 seconds with no
  /// reading is left out). Null without a maximum or a reading fresh at
  /// [now].
  LiveHeart? summary(DateTime now) {
    final int? max = hrMax;
    final HeartReading? latest = last;
    if (max == null || latest == null || at(now) == null) return null;
    int sum30 = 0;
    int n30 = 0;
    final List<int> sums = List<int>.filled(maxLiveHeartSeries, 0);
    final List<int> counts = List<int>.filled(maxLiveHeartSeries, 0);
    for (final HeartReading r in _readings.reversed) {
      final int ago = latest.at.difference(r.at).inMilliseconds;
      final int bucket = ago ~/ 10000;
      if (bucket >= maxLiveHeartSeries) break;
      if (ago < 30000) {
        sum30 += r.bpm;
        n30++;
      }
      sums[bucket] += r.bpm;
      counts[bucket]++;
    }
    return LiveHeart(
      now: latest.bpm,
      mean30: (sum30 / n30).round(),
      peak: _peak!,
      max: max,
      series: <int>[
        for (int b = maxLiveHeartSeries - 1; b >= 0; b--)
          if (counts[b] > 0) (sums[b] / counts[b]).round(),
      ],
    );
  }
}
