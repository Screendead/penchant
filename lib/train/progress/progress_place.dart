import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/body/weight_page.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/home/train_place.dart';
import 'package:tracker/train/home/train_shell.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/photos/body_photos_page.dart';
import 'package:tracker/train/progress/lift_page.dart';
import 'package:tracker/train/progress/lifts_page.dart';
import 'package:tracker/train/progress/progress_data.dart';
import 'package:tracker/train/progress/session_chart.dart';
import 'package:tracker/train/progress/session_detail_page.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/rewards/medal_glyph.dart';
import 'package:tracker/train/rewards/rewards_page.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/rewards/rewards_widgets.dart';
import 'package:tracker/train/widgets/train_words.dart' show weekWords;
import 'package:tracker/train/session_heart.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/design/skins/skin_shape.dart';

TextStyle _small(BuildContext context) =>
    DialTypeScale.bodyS.copyWith(color: DialColors.of(context).muted);

TextStyle _label(BuildContext context) => DialTypeScale.label.copyWith(
  color: Theme.of(context).colorScheme.onSurface,
);

bool _largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) > 1.3;

String _oneDecimal(double v) => v.toStringAsFixed(1);

/// Training's Progress: standing with its meter, the totals, the trends,
/// the medals, and the history week by week, each session opening its
/// detail.
class ProgressPlace extends ConsumerStatefulWidget {
  const ProgressPlace({super.key, required this.shell});

  final TrainShell shell;

  /// Weeks of history laid out at first, and added each time the end of the
  /// page comes near.
  static const int weeksAtATime = 4;

  @override
  ConsumerState<ProgressPlace> createState() => _ProgressPlaceState();
}

class _ProgressPlaceState extends ConsumerState<ProgressPlace> {
  int _weeks = ProgressPlace.weeksAtATime;
  int _weeksThere = 0;

  void _more() {
    if (_weeks >= _weeksThere) return;
    setState(() => _weeks += ProgressPlace.weeksAtATime);
  }

  bool _scrolled(ScrollNotification n) {
    if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 480) {
      _more();
    }
    return false;
  }

  void _openRecord(DateTime today) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: RewardsPage.route),
      builder: (BuildContext context) => RewardsPage(today: today),
    ),
  );

  void _openLift(String variant, String name) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: LiftPage.route),
      builder: (BuildContext context) => LiftPage(variant: variant, name: name),
    ),
  );

  void _openLifts() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: LiftsPage.route),
      builder: (BuildContext context) => const LiftsPage(),
    ),
  );

  void _openSession(String id) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (BuildContext context) => SessionDetailPage(logId: id),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final TrainShell shell = widget.shell;
    final DateTime today = ref.watch(todayProvider);
    final AsyncValue<List<SessionLog>> logs = ref.watch(
      everySessionLogProvider,
    );
    final AsyncValue<RewardsView?> view = ref.watch(rewardsViewProvider);
    final TrainingProfile? profile = ref.watch(trainingProfileProvider).value;
    final double? km = ref.watch(rewardsInputsProvider).value?.workoutKm;
    final bool offline = ref.watch(offlineProvider).value ?? false;

    final List<SessionLog>? all = logs.value;
    final List<({DateTime week, List<HistoryEntry> entries})> weeks =
        all == null
        ? const <({DateTime week, List<HistoryEntry> entries})>[]
        : historyWeeks(
            all,
            statuses:
                view.value?.report.statuses ??
                const <(LedgerEntry, EntryStatus)>[],
            titleOf: (SessionLog l) =>
                profile == null ? null : planOfLog(l, profile)?.title,
          );
    _weeksThere = weeks.length;
    final ({int sessions, int minutes}) sum = totals(
      all ?? const <SessionLog>[],
    );
    final List<Trend> trends = all == null
        ? const <Trend>[]
        : progressTrends(
            all,
            today,
            pounds: profile?.liftsInPounds ?? false,
            nameOf: (String id) => variantName(id) ?? id,
          );
    final List<LiftRow> lifts = all == null
        ? const <LiftRow>[]
        : liftList(all, nameOf: variantName);

    final Widget history;
    if (all == null) {
      history = logs.hasError
          ? const TrainNotice(
              title: 'Your sessions didn’t load',
              body: 'Check your connection and open Progress again.',
              icon: StrokeIcon(DialGlyph.cloudOff),
            )
          : Semantics(
              label: 'Loading your sessions',
              child: const _Block(height: 220),
            );
    } else if (weeks.isEmpty) {
      history = TrainEmpty(
        art: InkArt.flag,
        hue: TrainColors.of(context).dusk,
        title: 'No sessions yet',
        body:
            'Your first session starts the history here. Trends draw in '
            'once there are two weeks to set side by side.',
      );
    } else {
      history = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (final (int i, w) in weeks.take(_weeks).indexed) ...<Widget>[
            Padding(
              padding: EdgeInsets.fromLTRB(4, i == 0 ? 0 : DialSpace.m, 4, 6),
              child: Text(
                historyWeekWords(w.week, today),
                style: _small(context),
              ),
            ),
            TrainCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: TrainRows(
                inset: 52,
                children: <Widget>[
                  for (final HistoryEntry e in w.entries)
                    _HistoryRow(
                      entry: e,
                      onTap: e.log == null
                          ? null
                          : () => _openSession(e.log!.id),
                    ),
                ],
              ),
            ),
          ],
          if (weeks.length > _weeks) ...<Widget>[
            const SizedBox(height: DialSpace.xs),
            Center(
              child: TrainButton(
                label: 'Earlier weeks',
                kind: TrainButtonKind.quiet,
                expand: false,
                onPressed: _more,
              ),
            ),
          ],
        ],
      );
    }

    final DateTime? started = profile?.startedOn;
    return NotificationListener<ScrollNotification>(
      onNotification: _scrolled,
      child: TrainScaffold(
        place: TrainPlace.training,
        tabs: const TrainingTabs(),
        subtitle: started == null || started.isAfter(today)
            ? null
            : 'Since you started on '
                  '${started.year == today.year ? DateFormat.MMMMd(formatLocale).format(started) : formatDate(started)}',
        onSettings: shell.onSettings,
        children: <Widget>[
          if (offline) ...<Widget>[
            const TrainNotice(
              title: 'You’re offline',
              body:
                  'This is what is saved on this device. Anything logged '
                  'elsewhere shows once you are back online.',
              icon: StrokeIcon(DialGlyph.cloudOff),
            ),
            const SizedBox(height: DialSpace.s),
          ],
          TrainColumns(
            main: <Widget>[
              _Standing(view: view, onTap: () => _openRecord(today)),
              if (sum.sessions > 0) ...<Widget>[
                const SizedBox(height: DialSpace.s),
                TrainStatRow(
                  children: <Widget>[
                    TrainStat(
                      label: sum.sessions == 1 ? 'Session' : 'Sessions',
                      value: sum.sessions.toDouble(),
                      countFrom: 0,
                    ),
                    TrainStat(
                      label: 'Hours',
                      value: sum.minutes / 60,
                      format: _oneDecimal,
                      countFrom: 0,
                    ),
                    if (km != null && km >= 1)
                      TrainStat(
                        label: 'Distance',
                        value: km.roundToDouble(),
                        unit: 'km',
                        countFrom: 0,
                      ),
                  ],
                ),
              ],
              if (trends.isNotEmpty) ...<Widget>[
                const SizedBox(height: DialSpace.xl),
                const TrainSectionLabel('Trends'),
                TrainCard(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  child: TrainRows(
                    inset: 0,
                    children: <Widget>[
                      for (final Trend t in trends)
                        _TrendRow(
                          t,
                          onTap: t.variant == null
                              ? null
                              : () => _openLift(t.variant!, t.name),
                        ),
                    ],
                  ),
                ),
              ],
              // Every lift, whether or not it has a trend: one logged once,
              // or without a load, opens from here alone.
              if (lifts.isNotEmpty) ...<Widget>[
                const SizedBox(height: DialSpace.s),
                TrainCard(
                  padding: EdgeInsets.zero,
                  child: _LiftsRow(lifts: lifts, onTap: _openLifts),
                ),
              ],
              const SizedBox(height: DialSpace.xl),
            ],
            side: <Widget>[
              if (view.hasValue) ...<Widget>[
                _Medals(view: view.value, onTap: () => _openRecord(today)),
                const SizedBox(height: DialSpace.xl),
              ],
              WeightCard(today: today),
              BodyPhotosCard(today: today),
              TrainSectionLabel(
                'History',
                trailing: sum.sessions == 0
                    ? null
                    : Text(
                        '${formatCount(sum.sessions)} '
                        '${pluralWord(sum.sessions, one: 'session', other: 'sessions')}',
                        style: _small(context),
                      ),
              ),
              history,
            ],
          ),
        ],
      ),
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.height});

  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: DialColors.of(context).surface2,
        borderRadius: skinRadius(context, DialRadius.card),
      ),
    ),
  );
}

// Standing: the points counting up, the level, and the meter filling toward
// the next one, once, when the card first shows. The whole card opens the
// record.
class _Standing extends StatefulWidget {
  const _Standing({required this.view, required this.onTap});

  final AsyncValue<RewardsView?> view;
  final VoidCallback onTap;

  @override
  State<_Standing> createState() => _StandingState();
}

class _StandingState extends State<_Standing> {
  // The meter slides only on a change of value, so it is first built empty.
  bool _filled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _filled = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final TrainColors train = TrainColors.of(context);
    final RewardsView? view = widget.view.value;
    final Widget eyebrow = Text(
      'STANDING',
      style: TrainTypeScale.eyebrow.copyWith(color: dial.muted),
    );
    if (view == null) {
      if (widget.view.isLoading) {
        return Semantics(
          label: 'Loading your standing',
          child: const _Block(height: 178),
        );
      }
      return TrainCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            eyebrow,
            const SizedBox(height: DialSpace.xs),
            Text(
              widget.view.hasError
                  ? 'Your standing didn’t load. Check your connection and '
                        'open Progress again.'
                  : RewardsPage.none,
              style: DialTypeScale.body.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
          ],
        ),
      );
    }

    final CoachStats s = view.stats;
    final String? next = s.nextLevelFrom == null
        ? null
        : standingLevels[s.level + 1].name;
    final TextStyle wordsStyle = _small(
      context,
    ).copyWith(color: theme.colorScheme.onSurface);
    // A level name is one word; in a narrow column or a wide face it shrinks
    // rather than breaking mid-word.
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(s.levelName, maxLines: 1, style: wordsStyle),
        ),
        Text(nextLevelWords(s), style: wordsStyle),
      ],
    );
    final Widget points = TrainCountUp(
      value: s.points.toDouble(),
      size: TrainNumeralSize.xl,
    );
    return Semantics(
      button: true,
      label:
          'Standing: ${s.points} points, ${s.levelName}. '
          '${nextLevelWords(s)}. Opens your record',
      excludeSemantics: true,
      child: TrainCard(
        onTap: widget.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: DialSpace.s,
              runSpacing: DialSpace.xs,
              children: <Widget>[
                eyebrow,
                if (s.streak > 0)
                  TrainTag(
                    '${s.streak} '
                    '${pluralWord(s.streak, one: 'week', other: 'weeks')} kept',
                    hue: train.done,
                    icon: const StrokeIcon(DialGlyph.check),
                  ),
              ],
            ),
            if (_largeText(context)) ...<Widget>[
              points,
              words,
              const SizedBox(height: DialSpace.s),
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  points,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: words,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 18),
                    child: StrokeIcon(
                      DialGlyph.right,
                      size: 18,
                      color: dial.muted,
                    ),
                  ),
                ],
              ),
            TrainMeter(
              value: _filled ? s.levelProgress : 0,
              hue: train.done,
              semanticsLabel: next == null ? 'The top level' : 'Toward $next',
            ),
          ],
        ),
      ),
    );
  }
}

class _TrendRow extends StatelessWidget {
  const _TrendRow(this.trend, {this.onTap});

  final Trend trend;

  /// Opens the exercise's page, for a load trend.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final TrainHue hue = switch (trend.kind) {
      TrendKind.sessions => train.leaf,
      TrendKind.minutes => train.tide,
      TrendKind.load => train.flare,
    };
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(trend.name, style: _label(context)),
        Text(trend.change, style: DialTypeScale.bodyS.copyWith(color: hue.ink)),
      ],
    );
    final Widget line = TrendLine(values: trend.values, hue: hue);
    final Widget now = Text(
      trend.now,
      textAlign: TextAlign.right,
      style: _label(context).copyWith(fontWeight: FontWeight.w700),
    );
    final List<Widget> chevron = onTap == null
        ? const <Widget>[]
        : <Widget>[
            const SizedBox(width: 6),
            StrokeIcon(
              DialGlyph.right,
              size: 18,
              color: DialColors.of(context).muted,
            ),
          ];
    final Widget row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: _largeText(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                words,
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    line,
                    const SizedBox(width: 12),
                    Expanded(child: now),
                    ...chevron,
                  ],
                ),
              ],
            )
          : Row(
              children: <Widget>[
                Expanded(child: words),
                const SizedBox(width: 10),
                line,
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 66),
                  child: now,
                ),
                ...chevron,
              ],
            ),
    );
    return Semantics(
      button: onTap != null,
      label:
          '${trend.name}: ${trend.now}, ${trend.change}'
          '${onTap == null ? '' : '. Opens its page'}',
      excludeSemantics: true,
      child: onTap == null ? row : InkWell(onTap: onTap, child: row),
    );
  }
}

// A trend as a small line that draws in from the left once, with a dot on
// its latest value.
/// Opens the list of every lift: how many, and the latest few by name.
class _LiftsRow extends StatelessWidget {
  const _LiftsRow({required this.lifts, required this.onTap});

  final List<LiftRow> lifts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final String title =
        'All ${formatCount(lifts.length)} '
        '${pluralWord(lifts.length, one: 'lift', other: 'lifts')}';
    final String brief = liftsInBrief(lifts);
    return Semantics(
      button: true,
      label: '$title: $brief. Opens the list',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: skinRadius(context, DialRadius.card),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      title,
                      style: _label(
                        context,
                      ).copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(brief, style: _small(context)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StrokeIcon(
                DialGlyph.right,
                size: 18,
                color: DialColors.of(context).muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A trend's line in small, drawn in once.
class TrendLine extends StatelessWidget {
  const TrendLine({super.key, required this.values, required this.hue});

  final List<double> values;
  final TrainHue hue;

  @override
  Widget build(BuildContext context) => TrainOnce(
    duration: TrainMotion.graphDraw,
    curve: DialMotion.travel,
    builder: (BuildContext context, double t, Widget? _) => CustomPaint(
      size: const Size(72, 30),
      painter: _TrendPainter(values: values, color: hue.fill, reveal: t),
    ),
  );
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({
    required this.values,
    required this.color,
    required this.reveal,
  });

  final List<double> values;
  final Color color;
  final double reveal;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    const double pad = 4;
    final double low = values.reduce(math.min);
    final double high = values.reduce(math.max);
    final double span = high - low;
    double x(int i) => values.length < 2
        ? size.width - pad
        : pad + (size.width - pad * 2) * i / (values.length - 1);
    double y(double v) => span == 0
        ? size.height / 2
        : size.height - pad - (v - low) / span * (size.height - pad * 2);
    final Path path = Path()..moveTo(x(0), y(values.first));
    for (int i = 1; i < values.length; i++) {
      path.lineTo(x(i), y(values[i]));
    }
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTRB(
          0,
          0,
          pad + (size.width - pad * 2) * reveal + 1.5,
          size.height,
        ),
      )
      ..drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = color,
      )
      ..restore();
    if (reveal >= 1) {
      canvas.drawCircle(
        Offset(x(values.length - 1), y(values.last)),
        4,
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.reveal != reveal || old.color != color || old.values != values;
}

// The medals in brief: the three latest earned and the nearest still to
// earn, and under them the coach's latest commendation. The card opens the
// record, where the whole cabinet is.
class _Medals extends StatelessWidget {
  const _Medals({required this.view, required this.onTap});

  final RewardsView? view;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final List<({String id, String title, MedalAward? award, MedalRule rule})>
    tiles = cabinet(view?.medals ?? const <MedalAward>[]);
    final List<({String id, String title, MedalAward? award, MedalRule rule})>
    earned = <({String id, String title, MedalAward? award, MedalRule rule})>[
      for (final t in tiles)
        if (t.award != null) t,
    ]..sort((a, b) => b.award!.at.compareTo(a.award!.at));
    final Set<String> near = <String>{
      for (final MedalProgress p
          in view?.stats.nextMedals ?? const <MedalProgress>[])
        p.rule.id,
    };
    final List<({String id, String title, MedalAward? award, MedalRule rule})>
    locked = <({String id, String title, MedalAward? award, MedalRule rule})>[
      for (final t in tiles)
        if (t.award == null && near.contains(t.rule.id)) t,
      for (final t in tiles)
        if (t.award == null && !near.contains(t.rule.id)) t,
    ];
    final List<({String id, String title, MedalAward? award, MedalRule rule})>
    shown = <({String id, String title, MedalAward? award, MedalRule rule})>[
      ...earned.take(locked.isEmpty ? 4 : 3),
      ...locked,
    ].take(4).toList();
    final CommendationRecord? commended = view?.commendations.fold(
      null,
      (CommendationRecord? best, CommendationRecord c) =>
          best == null || c.at.isAfter(best.at) ? c : best,
    );
    final bool large = _largeText(context);

    Widget medal(
      ({String id, String title, MedalAward? award, MedalRule rule}) t,
    ) => Column(
      children: <Widget>[
        MedalGlyph.of(t.id, earned: t.award != null, size: 56),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            t.title,
            textAlign: TextAlign.center,
            style: _small(context).copyWith(
              fontSize: 12,
              height: 15 / 12,
              color: t.award != null ? theme.colorScheme.onSurface : dial.muted,
            ),
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TrainSectionLabel(
          'Medals',
          trailing: Text(
            '${earned.length} of ${tiles.length}',
            style: _small(context),
          ),
        ),
        Semantics(
          button: true,
          label:
              '${earned.length} of ${tiles.length} medals earned. '
              '${earned.isEmpty ? '' : 'Latest: ${earned.first.title}. '}'
              'Opens your record',
          excludeSemantics: true,
          child: TrainCard(
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 14),
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (large)
                  LayoutBuilder(
                    builder: (BuildContext context, BoxConstraints box) => Wrap(
                      runSpacing: 12,
                      children: <Widget>[
                        for (final t in shown)
                          SizedBox(width: box.maxWidth / 2, child: medal(t)),
                      ],
                    ),
                  )
                else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (final t in shown) Expanded(child: medal(t)),
                    ],
                  ),
                if (commended != null) ...<Widget>[
                  const SizedBox(height: 12),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: dial.surface2,
                      borderRadius: skinRadius(context, DialRadius.tile),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
                      child: Row(
                        children: <Widget>[
                          MedalGlyph(
                            look: (emblem: MedalEmblem.commendation, tier: 3),
                            size: 36,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  commended.title,
                                  style: _label(
                                    context,
                                  ).copyWith(fontSize: 14, height: 18 / 14),
                                ),
                                Text(
                                  'From your coach · '
                                  '${weekWords(commended.week)}',
                                  style: _small(
                                    context,
                                  ).copyWith(fontSize: 12, height: 15 / 12),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.entry, required this.onTap});

  final HistoryEntry entry;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final DialColors dial = DialColors.of(context);
    final TrainSessionState state = switch (entry.outcome) {
      SessionOutcome.done => TrainSessionState.done,
      SessionOutcome.partial => TrainSessionState.partial,
      _ => entry.owed ? TrainSessionState.owed : TrainSessionState.skipped,
    };
    final Widget row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: <Widget>[
          TrainSessionMark(state),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(entry.title, style: _label(context)),
                Text(entry.detail, style: _small(context)),
                if (entry.spec != null) ...<Widget>[
                  const SizedBox(height: 7),
                  ExcludeSemantics(
                    child: TrainStepStrip(
                      segments: stripOf(entry.spec!),
                      height: 6,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onTap != null) ...<Widget>[
            const SizedBox(width: 8),
            StrokeIcon(DialGlyph.right, size: 18, color: dial.muted),
          ],
        ],
      ),
    );
    return onTap == null
        ? row
        : Semantics(
            button: true,
            child: InkWell(onTap: onTap, child: row),
          );
  }
}
