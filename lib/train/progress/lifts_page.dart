// Every exercise of sets the person has logged, the one done most recently
// first, each opening its page: its latest best set, how many sessions, and
// its line in small.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart' show variantName;
import 'package:tracker/train/progress/lift_page.dart';
import 'package:tracker/train/progress/progress_data.dart';
import 'package:tracker/train/progress/progress_place.dart' show TrendLine;
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/ui/train_ui.dart';

class LiftsWords {
  static const String title = 'Your lifts';
  static const String noneTitle = 'No lifts yet';
  static const String noneBody =
      'Each exercise you log sets of gets a page here, with its line over '
      'the months.';
  static const String loadFailed = 'Your sessions didn’t load';
  static const String loadFailedBody =
      'Check your connection and open this page again.';
  static const String note =
      'With a weight, the line is the strength estimate; with none, the most '
      'reps in a set; for a hold, the longest hold.';
}

/// [lifts] in short, for the row that opens the list: "Goblet squat, push-up
/// and 4 more".
String liftsInBrief(List<LiftRow> lifts) {
  final List<String> names = <String>[
    for (final (int i, LiftRow r) in lifts.take(2).indexed)
      i == 0 ? r.name : r.name.toLowerCase(),
  ];
  final int more = lifts.length - names.length;
  return switch ((names.length, more)) {
    (1, _) => names.first,
    (2, 0) => '${names[0]} and ${names[1]}',
    _ => '${names.join(', ')} and $more more',
  };
}

/// [lift]'s latest best set and when: "16 kg × 12 · Wed 9 Dec".
String liftLatestWords(LiftRow lift, DateTime today, {bool pounds = false}) {
  final LiftSession last = lift.sessions.last;
  final String day = last.day.year == today.year
      ? '${formatWeekdayShort(last.day)} ${formatShortDay(last.day)}'
      : DateFormat.yMMMd(formatLocale).format(last.day);
  return '${bestWords(last, pounds: pounds)} · $day';
}

class LiftsPage extends ConsumerWidget {
  const LiftsPage({super.key});

  static const String route = '/train/progress/lifts';

  /// Most sessions of a lift its small line covers.
  static const int lineSessions = 12;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime today = ref.watch(todayProvider);
    final bool pounds =
        ref.watch(trainingProfileProvider).value?.liftsInPounds ?? false;
    final AsyncValue<List<SessionLog>> logs = ref.watch(
      everySessionLogProvider,
    );
    final List<SessionLog>? all = logs.value;

    final List<Widget> body;
    if (all == null) {
      body = <Widget>[
        if (logs.hasError)
          const TrainNotice(
            title: LiftsWords.loadFailed,
            body: LiftsWords.loadFailedBody,
            icon: StrokeIcon(DialGlyph.cloudOff),
          )
        else
          const Padding(
            padding: EdgeInsets.symmetric(vertical: DialSpace.xl),
            child: Center(child: CircularProgressIndicator.adaptive()),
          ),
      ];
    } else {
      final List<LiftRow> lifts = liftList(all, nameOf: variantName);
      body = lifts.isEmpty
          ? const <Widget>[
              TrainNotice(
                title: LiftsWords.noneTitle,
                body: LiftsWords.noneBody,
                icon: TrainIcon(TrainGlyph.flag),
              ),
            ]
          : <Widget>[
              TrainSectionLabel(
                '${formatCount(lifts.length)} '
                '${pluralWord(lifts.length, one: 'exercise', other: 'exercises')}',
              ),
              TrainCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: TrainRows(
                  inset: 16,
                  children: <Widget>[
                    for (final LiftRow l in lifts)
                      _LiftRow(
                        lift: l,
                        today: today,
                        pounds: pounds,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            settings: const RouteSettings(name: LiftPage.route),
                            builder: (BuildContext context) =>
                                LiftPage(variant: l.variant, name: l.name),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: DialSpace.s),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  LiftsWords.note,
                  style: DialTypeScale.bodyS.copyWith(
                    color: DialColors.of(context).muted,
                  ),
                ),
              ),
            ];
    }
    return TrainRoute(
      title: LiftsWords.title,
      children: <Widget>[
        ...body,
        const SizedBox(height: DialSpace.xl),
      ],
    );
  }
}

class _LiftRow extends StatelessWidget {
  const _LiftRow({
    required this.lift,
    required this.today,
    required this.pounds,
    required this.onTap,
  });

  final LiftRow lift;
  final DateTime today;
  final bool pounds;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final bool large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final List<LiftSession> sessions = lift.sessions;
    final int count = sessions.length;
    final String latest = liftLatestWords(lift, today, pounds: pounds);
    final String times =
        '${formatCount(count)} '
        '${pluralWord(count, one: 'session', other: 'sessions')}';
    final TextStyle muted = DialTypeScale.bodyS.copyWith(color: dial.muted);
    final Widget? line = count < 2
        ? null
        : TrendLine(
            values: <double>[
              for (final LiftSession s
                  in count > LiftsPage.lineSessions
                      ? sessions.sublist(count - LiftsPage.lineSessions)
                      : sessions)
                s.value,
            ],
            hue: TrainColors.of(context).flare,
          );
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          lift.name,
          style: DialTypeScale.label.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        Text(latest, style: muted),
        Text(times, style: muted),
        if (large && line != null) ...<Widget>[const SizedBox(height: 4), line],
      ],
    );
    return Semantics(
      button: true,
      label: '${lift.name}, latest $latest, $times. Opens its page',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: <Widget>[
              Expanded(child: words),
              if (!large && line != null) ...<Widget>[
                const SizedBox(width: 8),
                line,
              ],
              const SizedBox(width: 8),
              StrokeIcon(DialGlyph.right, size: 18, color: dial.muted),
            ],
          ),
        ),
      ),
    );
  }
}
