import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/rewards/ledger_engine.dart' show CommitmentView;
import 'package:tracker/widgets/settings_card.dart';

/// What a commitment counts, in words: "2 of 3 sessions".
String commitmentProgressWords(Commitment c, int have) {
  final String unit = switch (c.measure) {
    CommitMeasure.sessions => c.target == 1 ? 'session' : 'sessions',
    CommitMeasure.workouts => c.target == 1 ? 'workout' : 'workouts',
    CommitMeasure.minutes => 'min',
    CommitMeasure.km => 'km',
  };
  return '${have.clamp(0, 100000)} of ${c.target} $unit';
}

/// When a commitment is due, in words: "by today", "by Sunday", "by 3 Jan".
String commitmentByWords(DateTime by, DateTime today) {
  final int ahead = daysBetween(today, by);
  if (ahead == 0) return 'by today';
  if (ahead == 1) return 'by tomorrow';
  if (ahead > 1 && ahead < 7) return 'by ${dayWord(by, today)}';
  return 'by ${formatShortDay(by)}';
}

/// What the person told the coach they would do and has not done yet, with
/// how far along each is. Train shows it while any is open.
class CommitmentsCard extends StatelessWidget {
  const CommitmentsCard({super.key, required this.open, required this.today});

  final List<CommitmentView> open;
  final DateTime today;

  static const String title = 'You said you would';
  static const String line =
      'Your coach holds you to these. Kept earns standing; broken costs it, '
      'and stays on your record.';

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final TextStyle quiet = theme.textTheme.bodySmall!.copyWith(
      color: colors.muted,
    );
    return DialCard(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(
                  title,
                  style: type.displayM.copyWith(fontSize: 20, height: 1.2),
                ),
              ),
              const SizedBox(height: DialSpace.xxs),
              Text(line, style: quiet),
            ],
          ),
        ),
        for (final CommitmentView v in open) ...<Widget>[
          Divider(height: 1, indent: 18, color: colors.line),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  v.commitment.what,
                  style: theme.textTheme.bodyLarge!.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: DialSpace.xxs),
                Text(
                  '${commitmentProgressWords(v.commitment, v.have)} · '
                  '${commitmentByWords(v.commitment.by, today)}',
                  style: quiet,
                ),
                const SizedBox(height: DialSpace.xs),
                ClipRRect(
                  borderRadius: BorderRadius.circular(DialRadius.pill),
                  child: LinearProgressIndicator(
                    value: (v.have / v.commitment.target).clamp(0, 1),
                    minHeight: 4,
                    backgroundColor: colors.line,
                    semanticsLabel: commitmentProgressWords(
                      v.commitment,
                      v.have,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: DialSpace.xs),
      ],
    );
  }
}
