// Train's home asks its quick questions here, each a TrainSheet: how a
// session logged without the player went, where the plan starts, the Health
// wording to agree to again, and where a session moves to.

import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/widgets/choices.dart';
import 'package:tracker/train/widgets/placement.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// Shows [sheet] (a [TrainSheet]) from the bottom, clear of the keyboard and
/// no taller than the screen allows.
Future<T?> showTrainSheet<T>(BuildContext context, Widget sheet) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      // The sheet inside draws its own frame; this clear host has none.
      shape: const RoundedRectangleBorder(),
      elevation: 0,
      builder: (BuildContext context) => Padding(
        padding: EdgeInsets.only(
          top: MediaQuery.paddingOf(context).top + DialSpace.xl,
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: sheet,
          ),
        ),
      ),
    );

TextStyle _body(BuildContext context) => DialTypeScale.body.copyWith(
  color: Theme.of(context).colorScheme.onSurfaceVariant,
);

/// How a session done away from the player went. Returns the outcome.
class LogOutcomeSheet extends StatefulWidget {
  const LogOutcomeSheet({super.key, required this.sessionTitle});

  final String sessionTitle;

  static const String title = 'Log this session';
  static const String save = 'Log it';
  static const List<(SessionOutcome, String)> options =
      <(SessionOutcome, String)>[
        (SessionOutcome.done, 'All of it'),
        (SessionOutcome.partial, 'Part of it'),
        (SessionOutcome.skipped, 'Skipped it'),
      ];

  static Future<SessionOutcome?> show(
    BuildContext context, {
    required String sessionTitle,
  }) => showTrainSheet<SessionOutcome>(
    context,
    LogOutcomeSheet(sessionTitle: sessionTitle),
  );

  @override
  State<LogOutcomeSheet> createState() => _LogOutcomeSheetState();
}

class _LogOutcomeSheetState extends State<LogOutcomeSheet> {
  SessionOutcome _outcome = SessionOutcome.done;

  @override
  Widget build(BuildContext context) => TrainSheet(
    title: LogOutcomeSheet.title,
    children: <Widget>[
      Text(
        'How much of ${widget.sessionTitle} did you do?',
        style: _body(context),
      ),
      const SizedBox(height: DialSpace.l),
      TrainChoiceChips<SessionOutcome>(
        options: LogOutcomeSheet.options,
        selected: <SessionOutcome>{_outcome},
        even: true,
        onTap: (SessionOutcome o) => setState(() => _outcome = o),
      ),
      const SizedBox(height: DialSpace.s),
      Text(
        _outcome == SessionOutcome.skipped
            ? 'It stays owed until you make it up or tell your coach why.'
            : 'Next, a few taps on how it went.',
        style: DialTypeScale.bodyS.copyWith(
          color: DialColors.of(context).muted,
        ),
      ),
      const SizedBox(height: DialSpace.l),
      TrainButton(
        label: LogOutcomeSheet.save,
        onPressed: () => Navigator.of(context).pop(_outcome),
      ),
    ],
  );
}

/// The first-run question for a plan saved before it was asked: the week
/// the plan starts at. Returns the week.
class PlacementSheet extends StatefulWidget {
  const PlacementSheet({super.key});

  static const String action = 'Start here';

  static Future<int?> show(BuildContext context) =>
      showTrainSheet<int>(context, const PlacementSheet());

  @override
  State<PlacementSheet> createState() => _PlacementSheetState();
}

class _PlacementSheetState extends State<PlacementSheet> {
  int? _week;

  @override
  Widget build(BuildContext context) {
    final DialColors dial = DialColors.of(context);
    return TrainSheet(
      title: placementQuestion,
      children: <Widget>[
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final Choice<int> c in placementChoices) ...<Widget>[
                  _Option(
                    label: c.label,
                    detail: c.detail,
                    on: _week == c.value,
                    onTap: () => setState(() => _week = c.value),
                  ),
                  const SizedBox(height: DialSpace.xs),
                ],
                const SizedBox(height: DialSpace.xs),
                Text(
                  placementFoot,
                  style: DialTypeScale.bodyS.copyWith(color: dial.muted),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: DialSpace.l),
        TrainButton(
          label: PlacementSheet.action,
          onPressed: _week == null
              ? null
              : () => Navigator.of(context).pop(_week),
        ),
      ],
    );
  }
}

// One answer of a short list, with a line under it: a tile that fills with
// ink when chosen.
class _Option extends StatelessWidget {
  const _Option({
    required this.label,
    required this.on,
    required this.onTap,
    this.detail,
  });

  final String label;
  final String? detail;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors dial = DialColors.of(context);
    final Color ink = on ? scheme.onPrimary : scheme.onSurface;
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? scheme.primary : dial.surface2,
        borderRadius: skinRadius(context, DialRadius.tile),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: AnimatedDefaultTextStyle(
            duration: trainDuration(context, TrainMotion.chipSelect),
            style: DialTypeScale.label.copyWith(color: ink),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(label),
                  if (detail != null)
                    Text(
                      detail!,
                      style: DialTypeScale.bodyS.copyWith(
                        color: on
                            ? scheme.onPrimary.withValues(alpha: 0.8)
                            : dial.muted,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The Health wording to agree to again, after what the coach reads grew.
/// Returns true to share what the words now say, false to stop sharing
/// Health, null when closed unanswered.
class HealthAgainSheet extends StatelessWidget {
  const HealthAgainSheet({super.key, required this.disclosure});

  /// What the coach reads from Health and where it goes, in full.
  final String disclosure;

  static const String title = 'Share more with your coach?';
  static const String lead =
      'What your coach can read from Health has grown. Until you choose, it '
      'gets what you agreed to before.';
  static const String agree = 'Share this';
  static const String stop = 'Stop sharing Health';

  static Future<bool?> show(
    BuildContext context, {
    required String disclosure,
  }) => showTrainSheet<bool>(context, HealthAgainSheet(disclosure: disclosure));

  @override
  Widget build(BuildContext context) => TrainSheet(
    title: title,
    children: <Widget>[
      Flexible(
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(lead, style: _body(context)),
              const SizedBox(height: DialSpace.s),
              Text(
                disclosure,
                style: DialTypeScale.bodyS.copyWith(
                  color: DialColors.of(context).muted,
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: DialSpace.l),
      TrainButton(
        label: agree,
        onPressed: () => Navigator.of(context).pop(true),
      ),
      const SizedBox(height: DialSpace.xs),
      TrainButton(
        label: stop,
        kind: TrainButtonKind.quiet,
        onPressed: () => Navigator.of(context).pop(false),
      ),
    ],
  );
}

/// Which session moves, and to which day. Returns both.
class MoveSessionSheet extends StatefulWidget {
  const MoveSessionSheet({
    super.key,
    required this.sessions,
    required this.days,
    required this.today,
    this.initial,
  });

  /// The sessions still to do, soonest first.
  final List<ScheduledSession> sessions;

  /// The days a session may move to, with how many sessions each holds.
  final Map<DateTime, int> days;
  final DateTime today;
  final ScheduledSession? initial;

  static const String title = 'Move a session';
  static const String action = 'Move it';

  /// A day holds two sessions at most, as the coach's own moves are held.
  static const int mostPerDay = 2;

  static Future<({ScheduledSession session, DateTime to})?> show(
    BuildContext context, {
    required List<ScheduledSession> sessions,
    required Map<DateTime, int> days,
    required DateTime today,
    ScheduledSession? initial,
  }) => showTrainSheet<({ScheduledSession session, DateTime to})>(
    context,
    MoveSessionSheet(
      sessions: sessions,
      days: days,
      today: today,
      initial: initial,
    ),
  );

  @override
  State<MoveSessionSheet> createState() => _MoveSessionSheetState();
}

class _MoveSessionSheetState extends State<MoveSessionSheet> {
  late ScheduledSession _session = widget.initial ?? widget.sessions.first;
  DateTime? _to;

  String _day(DateTime day) =>
      day == widget.today ? 'Today' : '${formatWeekdayShort(day)} ${day.day}';

  @override
  Widget build(BuildContext context) {
    final DateTime from = startOfDay(_session.at);
    final List<DateTime> free = <DateTime>[
      for (final MapEntry<DateTime, int> d in widget.days.entries)
        if (d.key != from && d.value < MoveSessionSheet.mostPerDay) d.key,
    ];
    return TrainSheet(
      title: MoveSessionSheet.title,
      children: <Widget>[
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (widget.sessions.length > 1) ...<Widget>[
                  const _Eyebrow('Which one'),
                  const SizedBox(height: DialSpace.xs),
                  TrainChoiceChips<ScheduledSession>(
                    options: <(ScheduledSession, String)>[
                      for (final ScheduledSession s in widget.sessions)
                        (s, '${_day(startOfDay(s.at))} · ${s.plan.title}'),
                    ],
                    selected: <ScheduledSession>{_session},
                    onTap: (ScheduledSession s) => setState(() {
                      _session = s;
                      if (_to == startOfDay(s.at)) _to = null;
                    }),
                  ),
                  const SizedBox(height: DialSpace.l),
                ] else ...<Widget>[
                  Text(
                    '${_session.plan.title}, ${_day(from)}',
                    style: DialTypeScale.body.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: DialSpace.l),
                ],
                const _Eyebrow('To'),
                const SizedBox(height: DialSpace.xs),
                TrainChoiceChips<DateTime>(
                  options: <(DateTime, String)>[
                    for (final DateTime d in free) (d, _day(d)),
                  ],
                  selected: <DateTime>{?_to},
                  onTap: (DateTime d) => setState(() => _to = d),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: DialSpace.l),
        TrainButton(
          label: MoveSessionSheet.action,
          onPressed: _to == null
              ? null
              : () => Navigator.of(context).pop((session: _session, to: _to!)),
        ),
      ],
    );
  }
}

// The small capital line over a group of chips.
class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: TrainTypeScale.eyebrow.copyWith(color: DialColors.of(context).muted),
  );
}
