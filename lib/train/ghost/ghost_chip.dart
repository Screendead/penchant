import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart' show formatLocale;
import 'package:tracker/train/ghost/ghost_track.dart';
import 'package:tracker/train/model.dart' show SessionKind;
import 'package:tracker/train/home/home_sheets.dart' show showTrainSheet;
import 'package:tracker/train/progress/session_workout_heart.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/player/player_words.dart' show clockWords;

/// What the player says of last time's run at one moment.
@immutable
class GhostRead {
  const GhostRead({
    required this.now,
    required this.title,
    this.match = GhostMatch.title,
    this.kind = SessionKind.easy,
    this.steps = 0,
    required this.then,
    required this.today,
    this.bpm,
    this.missing,
    this.lead = 0,
  });

  final GhostNow now;

  /// The session's title, "4×4 intervals".
  final String title;

  /// Which rule picked last time's run, and this session's [kind] and
  /// player-step count, which a [GhostMatch.shape] run shares.
  final GhostMatch match;
  final SessionKind kind;
  final int steps;

  /// The day last time was planned for.
  final DateTime then;
  final DateTime today;

  /// This run's rate now; null with none live.
  final int? bpm;

  /// Why last time has no heart rate to compare; null while it has one or
  /// is still being read.
  final HeartMissing? missing;

  /// Seconds of count-in before the step's own time starts.
  final int lead;

  /// "142 now, 151 last time": only with both.
  String? get heartWords {
    final double? ghost = now.bpm;
    if (bpm == null || ghost == null) return null;
    return '$bpm now, ${ghost.round()} last time';
  }

  /// "38 s ahead of last time", "1:12 behind last time".
  String? get paceWords {
    final int? ahead = now.aheadSec;
    if (ahead == null) return null;
    if (ahead.abs() < 2) return 'Level with last time';
    final String by = ahead.abs() < 60
        ? '${ahead.abs()} s'
        : clockWords(Duration(seconds: ahead.abs()));
    return ahead > 0 ? '$by ahead of last time' : '$by behind last time';
  }

  /// "1:20 in", where in the step under way.
  String get intoWords =>
      '${clockWords(Duration(seconds: now.intoSec - lead))} in';

  /// Why there is no line for last time, in one line.
  String? get missingWords => switch (missing) {
    null => null,
    HeartMissing.notOnThisDevice => 'Last time’s heart rate is on your iPhone',
    HeartMissing.healthSilent => 'Health gave no heart rate for last time',
    HeartMissing.noWorkout => 'No heart rate was recorded last time',
    HeartMissing.noReadings => 'Last time’s workout holds no heart rate',
  };

  /// "Tuesday’s 4×4 intervals, 6 days ago".
  String get whichWords {
    final int days = daysBetween(then, today);
    final String ago = switch (days) {
      0 => 'earlier today',
      1 => 'yesterday',
      _ => '$days days ago',
    };
    return '${DateFormat.EEEE(formatLocale).format(then)}’s $title, $ago';
  }

  /// Why this run was picked, in plain words.
  String get ruleWords => switch (match) {
    GhostMatch.title => 'It is the last time you did $title.',
    GhostMatch.shape =>
      'You have not finished $title before, so it is the last '
          '${_kindWords[kind]} session with the same $steps steps.',
  };

  static const Map<SessionKind, String> _kindWords = <SessionKind, String>{
    SessionKind.walk: 'walk',
    SessionKind.easy: 'easy',
    SessionKind.intervals: 'intervals',
    SessionKind.strength: 'strength',
    SessionKind.snack: 'snack',
  };

  /// Whether there is anything to say.
  bool get shows => heartWords != null || paceWords != null;
}

/// The row under the heart card: this run against last time's at this
/// point, and the pace through the plan. A tap says which run it is.
class GhostChip extends StatelessWidget {
  const GhostChip({super.key, required this.read});

  final GhostRead read;

  static const String sheetTitle = 'Last time';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final String? heart = read.heartWords;
    final String? pace = read.paceWords;
    final String? missing = read.missingWords;
    final TextStyle strong = DialTypeScale.label.copyWith(
      fontSize: 15,
      color: theme.colorScheme.onSurface,
    );
    final TextStyle quiet = DialTypeScale.bodyS.copyWith(color: dial.muted);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: trainDuration(context, DialMotion.fadeThrough),
      builder: (BuildContext context, double t, Widget? child) =>
          Opacity(opacity: t, child: child),
      child: Semantics(
        button: true,
        child: TrainCard(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          onTap: () => showTrainSheet<void>(context, GhostSheet(read: read)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (heart != null) ...<Widget>[
                Padding(
                  padding: EdgeInsets.only(
                    top: MediaQuery.textScalerOf(context).scale(10),
                  ),
                  child: ExcludeSemantics(
                    child: CustomPaint(
                      size: const Size(18, 2),
                      painter: _DashGlyph(dial.muted),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (heart != null)
                      Text('${read.intoWords}: $heart', style: strong),
                    if (pace != null)
                      Text(pace, style: heart == null ? strong : quiet),
                    if (heart == null && missing != null)
                      Text(missing, style: quiet),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Which run the player compares with, and how.
class GhostSheet extends StatelessWidget {
  const GhostSheet({super.key, required this.read});

  final GhostRead read;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final String? missing = read.missingWords;
    return TrainSheet(
      title: GhostChip.sheetTitle,
      children: <Widget>[
        Text(
          'Compared with ${read.whichWords}, step by step.',
          style: DialTypeScale.body.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          read.ruleWords,
          style: DialTypeScale.body.copyWith(color: dial.muted),
        ),
        const SizedBox(height: 10),
        Text(
          missing == null
              ? 'The dashed line is your heart rate then. Each step starts '
                    'where this one started, so a step that ran long last '
                    'time does not push later ones out of line.'
              : '$missing, so only the pace is compared: when each step '
                    'began, against when it began then.',
          style: DialTypeScale.body.copyWith(color: dial.muted),
        ),
      ],
    );
  }
}

class _DashGlyph extends CustomPainter {
  const _DashGlyph(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    final double y = size.height / 2;
    for (double x = 0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, y), Offset(x + 4, y), paint);
    }
  }

  @override
  bool shouldRepaint(_DashGlyph old) => old.color != color;
}
