import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/widgets/session_ring.dart';
import 'package:tracker/train/widgets/train_words.dart';

/// Today's session, big: when and what, its ring, what the ring's marks
/// mean, why this session, the readiness line when it changed the plan, and
/// the page's main action. With no session it is a rest day.
class SessionHero extends StatelessWidget {
  const SessionHero({
    super.key,
    required this.session,
    required this.now,
    this.readiness = const Readiness.unknown(),
    this.action,
    this.onStart,
  });

  final ScheduledSession? session;
  final DateTime now;

  /// Shown only when it changed the session (`swappedFrom`) or calls rest.
  final Readiness readiness;

  /// The other actions: "Log it", "Preview on Watch".
  final Widget? action;

  /// Opens the session player; its button leads the actions when set.
  final VoidCallback? onStart;

  static const String startLabel = 'Start session';

  static const String restTitle = 'Rest day';
  static const String restLine =
      'Nothing planned. Recovery is where the training lands.';

  static String easedLine(SessionPlan from) =>
      'Eased from ${from.title} for today.';

  static String ringLabel(SessionPlan plan, List<RingSegment> segments) {
    final Map<RingPhase, int?> minutes = ringMinutes(segments);
    final int efforts = segments
        .where((RingSegment s) => s.phase == RingPhase.work)
        .length;
    final List<String> parts = <String>[
      for (final MapEntry<RingPhase, int?> e in minutes.entries)
        if (e.value case final int m)
          '${ringPhaseWord(e.key).toLowerCase()} $m minutes'
        else
          '$efforts ${pluralWord(efforts, one: 'exercise', other: 'exercises')}',
    ];
    return '${plan.title}, ${plan.minutes} minutes: ${parts.join(', ')}';
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final ScheduledSession? session = this.session;
    final TextStyle eyebrow = theme.textTheme.labelMedium!.copyWith(
      color: colors.muted,
    );

    if (session == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Today', style: eyebrow),
          const SizedBox(height: DialSpace.xxs),
          Semantics(header: true, child: const _Title(restTitle)),
          const SizedBox(height: DialSpace.l),
          Center(
            child: SessionRing(
              segments: const <RingSegment>[],
              semanticsLabel: restTitle,
              child: Text(
                'Rest',
                style: type.displayM.copyWith(color: colors.muted),
              ),
            ),
          ),
          const SizedBox(height: DialSpace.l),
          _ReadinessOrWhy(
            readiness: readiness,
            fallback: restLine,
            swappedFrom: null,
          ),
          if (action != null) ...<Widget>[
            const SizedBox(height: DialSpace.l),
            action!,
          ],
        ],
      );
    }

    final SessionPlan plan = session.plan;
    final List<RingSegment> segments = ringSegments(plan);
    final bool h24 = MediaQuery.alwaysUse24HourFormatOf(context);
    final String day = sameDay(session.at, now)
        ? 'Today'
        : '${formatWeekdayShort(session.at)} ${session.at.day}';
    final String time = formatTime(session.at, alwaysUse24HourFormat: h24);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          // A session named for its kind says it once.
          kindWord(plan.kind).toLowerCase() == plan.title.toLowerCase()
              ? '$day · $time'
              : '$day · $time · ${kindWord(plan.kind)}',
          style: eyebrow,
        ),
        const SizedBox(height: DialSpace.xxs),
        Semantics(header: true, child: _Title(plan.title)),
        const SizedBox(height: DialSpace.l),
        Center(
          child: SessionRing(
            segments: segments,
            semanticsLabel: ringLabel(plan, segments),
            child: _Minutes(plan.minutes),
          ),
        ),
        // One phase needs no key.
        if (ringMinutes(segments).length > 1) ...<Widget>[
          const SizedBox(height: DialSpace.m),
          _Legend(segments),
        ],
        if (plan.why != null ||
            session.swappedFrom != null ||
            readiness.level != ReadinessLevel.go) ...<Widget>[
          const SizedBox(height: DialSpace.m),
          _ReadinessOrWhy(
            readiness: readiness,
            fallback: plan.why,
            swappedFrom: session.swappedFrom,
          ),
        ],
        if (onStart != null) ...<Widget>[
          const SizedBox(height: DialSpace.l),
          FilledButton(onPressed: onStart, child: const Text(startLabel)),
        ],
        if (action != null) ...<Widget>[
          SizedBox(height: onStart != null ? DialSpace.xs : DialSpace.l),
          action!,
        ],
      ],
    );
  }
}

// The title is already the largest type on the screen; past half as big
// again a single word no longer fits the line.
class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.5,
    child: Text(text, style: DialType.of(context).displayXL),
  );
}

// The ring's middle: the session's length. The ring is a fixed size, so the
// figure grows only a little with the text size; the title row above and the
// legend below carry the full-size words.
class _Minutes extends StatelessWidget {
  const _Minutes(this.minutes);

  final int minutes;

  @override
  Widget build(BuildContext context) {
    final DialType type = DialType.of(context);
    final DialColors colors = DialColors.of(context);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            '$minutes',
            style: type.monoXL.copyWith(fontSize: 52, height: 1),
          ),
          const SizedBox(height: 2),
          Text(
            'min',
            style: Theme.of(
              context,
            ).textTheme.labelMedium!.copyWith(color: colors.muted),
          ),
        ],
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.segments);

  final List<RingSegment> segments;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final Map<RingPhase, int?> minutes = ringMinutes(segments);
    final int efforts = segments
        .where((RingSegment s) => s.phase == RingPhase.work)
        .length;
    final TextStyle words = theme.textTheme.bodySmall!.copyWith(
      color: colors.muted,
    );
    final TextStyle figure = type.monoM.copyWith(fontSize: 13, height: 18 / 13);

    return ExcludeSemantics(
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: DialSpace.m,
        runSpacing: DialSpace.xxs,
        children: <Widget>[
          for (final MapEntry<RingPhase, int?> e in minutes.entries)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                RingPhaseMark(e.key),
                const SizedBox(width: 6),
                Text.rich(
                  TextSpan(
                    style: words,
                    children: <InlineSpan>[
                      if (e.value case final int m) ...<InlineSpan>[
                        TextSpan(text: '${ringPhaseWord(e.key)} '),
                        TextSpan(text: '$m', style: figure),
                      ] else ...<InlineSpan>[
                        TextSpan(text: '$efforts', style: figure),
                        TextSpan(
                          text:
                              ' ${pluralWord(efforts, one: 'exercise', other: 'exercises')}',
                        ),
                      ],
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

// Why this session; and, set apart, what the night's recovery changed.
class _ReadinessOrWhy extends StatelessWidget {
  const _ReadinessOrWhy({
    required this.readiness,
    required this.fallback,
    required this.swappedFrom,
  });

  final Readiness readiness;
  final String? fallback;
  final SessionPlan? swappedFrom;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    final bool changed =
        swappedFrom != null || readiness.level != ReadinessLevel.go;
    final String? headline = swappedFrom != null
        ? SessionHero.easedLine(swappedFrom!)
        : switch (readiness.level) {
            ReadinessLevel.go => null,
            ReadinessLevel.easy => 'Take today easy.',
            ReadinessLevel.rest => 'Rest today.',
          };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (fallback != null)
          Text(
            fallback!,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium!.copyWith(color: colors.muted),
          ),
        if (changed) ...<Widget>[
          if (fallback != null) const SizedBox(height: DialSpace.s),
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surface2,
              borderRadius: BorderRadius.circular(DialRadius.tile),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(top: 1),
                    child: StrokeIcon(
                      DialGlyph.down,
                      size: 18,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(headline!, style: theme.textTheme.labelLarge),
                        for (final String reason in readiness.reasons)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              reason,
                              style: theme.textTheme.bodySmall!.copyWith(
                                color: colors.muted,
                              ),
                            ),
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
    );
  }
}
