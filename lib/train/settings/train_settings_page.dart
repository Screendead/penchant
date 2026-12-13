import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/design/page_transitions.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/reminder_settings.dart' show nudgeTimeLabel;
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/intake/intake_store.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart' show programmeWeeks;
import 'package:tracker/train/settings/coach_settings_page.dart';
import 'package:tracker/train/settings/kit_page.dart';
import 'package:tracker/train/settings/more_pages.dart';
import 'package:tracker/train/settings/schedule_page.dart';
import 'package:tracker/train/settings/session_cues.dart';
import 'package:tracker/train/settings/settings_edits.dart';
import 'package:tracker/train/settings/settings_widgets.dart';
import 'package:tracker/train/train_actions.dart' show movedToWeek;
import 'package:tracker/train/train_watch.dart';
import 'package:tracker/train/ui/train_settings_rows.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/widgets/placement.dart';

/// Train's settings, behind the gear: kit and loads, schedule, the coach,
/// units, the Watch, the person and the programme. Each row opens a page
/// that saves as it is changed.
class TrainSettingsPage extends ConsumerWidget {
  const TrainSettingsPage({super.key});

  static const String title = 'Settings';
  static const String eyebrow = 'Train';
  static const String kitTitle = 'Kit and loads';
  static const String scheduleTitle = 'Schedule';
  static const String coachTitle = 'Coach';
  static const String unitsTitle = 'Units';
  static const String watchTitle = 'Watch';
  static const String aboutTitle = 'About you';
  static const String programmeTitle = 'Programme';
  static const String restartLabel = 'Start the programme again';
  static const String restartTitle = 'Start the programme again?';
  static const String restartBody =
      'Your logs stay. The plan starts over from the line closest to you.';
  static const String restartAction = 'Start again';
  static const String noProfile = 'Train is not set up yet.';
  static const String loadFailed = 'Your settings could not be read.';

  static const String weekLabel = 'Programme week';
  static String weekOf(int week) => 'Week $week of ${programmeWeeks()}';
  static const String weekFoot =
      'Move to any week. Your logs stay; the plan carries on from the week '
      'you pick.';

  static const String runsPlanLabel = 'Let the coach run my plan';
  static const String runsPlanFoot =
      'On, your coach writes your weeks, moves sessions, chases you when you '
      'go quiet and grades each week without waiting to be asked. Each time, '
      'with no tap from you, it sends Penchant’s server and Anthropic’s '
      'Claude your age, weight, training days and kit, your intake answers, '
      'its notes on you, your plan for the next two weeks, the last four '
      'weeks’ sessions with your notes, your meals for the last week with the '
      'food and drink your taps log and the time of each (unless you switch '
      'its habit off below), the foods you’ve saved, your last 20 messages, '
      'what it noted of your photos and any it asks to see again, and Health, '
      'habits and calendar busy times if they are on below. Off, nothing goes '
      'until you message it.';
  static const String tapsLabel = 'Each tap your coach sees';
  static const String tapsFoot =
      'Food or drink you log with a tap, or pick yourself, goes to your coach '
      'with its time the next time you talk, or it acts on its own: what it '
      'was and its energy, protein, caffeine and alcohol, never the habit. '
      'Switch one off and your Food page still adds it up. Your coach is only '
      'told that the day’s total leaves something out.';
  static const String tapsNone =
      'A habit is listed here once a food counts as it, on from the start.';
  static const String healthLabel = 'Share Health with your coach';
  static const String healthSubtitle =
      'Heart, sleep, VO2max and weight trends, 14 days of steps and workout '
      'minutes, each workout, your heart rate during a session when it '
      'leaves the range your coach set, and a scale’s latest body fat.';
  static const String healthAgainSubtitle =
      'Your coach can also see daily steps and workout minutes, each '
      'workout’s type, length, distance and heart rate, each session’s heart '
      'rate against its target, your weekly weight, your heart rate '
      'during a session when it leaves the range your coach set, and the '
      'latest body fat a scale wrote to Health. Tap to choose; until then it '
      'gets what you agreed to before.';
  static const String healthTitle = 'Share Health with your coach?';
  static const String healthAgainTitle = 'Share more with your coach?';
  static const String healthDisclosure =
      'Each time you ask your coach, or it acts on its own, these go to '
      'Penchant’s server and on to Anthropic’s Claude: your average heart '
      'rate variability, resting heart rate and sleep for the last week and '
      'the week before; your VO2max over the last four weeks and the four '
      'before; your steps and workout minutes for each of the last 14 days; '
      'each workout of the last 14 days: its type, when it started, how '
      'long it took, its distance and your average heart rate; for each '
      'session of the last 28 days, its workout’s average and peak heart '
      'rate and the minutes it spent below, in and above its target; '
      'your average weight for each of the last 12 weeks; and your heart '
      'rate during a session when it leaves the range your coach set, or '
      'when you ask your coach mid-session: what it is then, its average '
      'over the last half minute, its peak so far, the maximum your ranges '
      'are worked out from, and the last ten minutes of it; and the latest '
      'body fat a scale wrote to Health, with its date. While you also '
      'share habits, what Insights found about how they go with your sleep '
      'and heart goes too. Your total distance for medals is worked out on '
      'this device. Nothing else from Health is sent. Anthropic does not use '
      'it for training and '
      'deletes it within 30 days. Switch this off to stop sending.';
  static const String habitsLabel = 'Share habits with your coach';
  static const String habitsSubtitle =
      'Each habit’s daily totals for the last 28 days, and what Insights '
      'found about them.';
  static const String habitsAgainSubtitle =
      'Your coach can now also see what Insights found about your habits. '
      'Tap to choose; until then it gets the daily totals alone.';
  static const String habitsTitle = 'Share habits with your coach?';
  static const String habitsAgainTitle = 'Share what Insights found too?';
  static const String habitsDisclosure =
      'Each time you message your coach, or it acts on its own, this goes to '
      'Penchant’s server and on to Anthropic’s Claude: the name and unit of '
      'each habit you track, and its total for each of the last 28 days; and '
      'what Insights last found on this device about how each habit goes '
      'with your sleep, heart rate variability, resting heart rate and '
      'skipped or cut-short Train sessions: the size of the effect, how sure '
      'it is, and Insights’ sentence for it. Findings on sleep and heart go '
      'only while you share Health too. No times, notes, tags, triggers, '
      'urges or check-ins, and never in a notification. Food and drink your '
      'taps log goes with your meals, whatever you choose here, and has its '
      'own switches. Anthropic does not use this for training and deletes it '
      'within 30 days. Switch this off to stop sending.';
  static const String calendarLabel =
      'Share calendar busy times with your coach';
  static const String calendarSubtitle =
      'When you’re busy over the next two weeks, so sessions go around it.';
  static const String calendarMacSubtitle =
      'Turn it on on your iPhone, where Penchant can read your calendar.';
  static const String calendarTitle = 'Share calendar busy times?';
  static const String calendarDisclosure =
      'Each time you message your coach, or it acts on its own, this goes to '
      'Penchant’s server and on to Anthropic’s Claude: the start and end of '
      'each busy stretch in your calendars over the next 14 days, with '
      'overlapping events joined into one. Never a title, place, note, '
      'attendee or which calendar it is in, and never in a notification. '
      'Anthropic does not use it for training and deletes it within 30 days. '
      'Switch this off to stop sending.';
  static const String calendarDenied =
      'Penchant can’t read your calendar. Allow it in Settings, Privacy & '
      'Security, Calendars.';
  static const String turnOn = 'Turn on';
  static const String notNow = 'Not now';
  static const String coachFoot =
      'When you message your coach, the same goes with your words. Never your '
      'name, email, urges, check-ins or day notes.';

  /// Pushes the settings page.
  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(DialPageRoute<void>(builder: (_) => const TrainSettingsPage()));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<TrainingProfile?> profile = ref.watch(
      trainingProfileProvider,
    );
    return TrainRoute(
      eyebrow: eyebrow,
      title: title,
      children: switch (profile) {
        AsyncData<TrainingProfile?>(value: final TrainingProfile p) => <Widget>[
          _Rows(profile: p),
        ],
        AsyncData<TrainingProfile?>() => const <Widget>[
          TrainNotice(title: noProfile),
        ],
        AsyncError<TrainingProfile?>() => const <Widget>[
          TrainNotice(title: loadFailed, danger: true),
        ],
        _ => const <Widget>[SettingsLoading()],
      },
    );
  }
}

String _join(List<String> words) => switch (words.length) {
  0 => '',
  1 => words.first,
  _ => '${words.sublist(0, words.length - 1).join(', ')} and ${words.last}',
};

/// What the person has, in a line: "Dumbbells, a bench and a gym".
String kitSummary(TrainingProfile p) {
  final List<String> words = <String>[
    for (final Equipment e in Equipment.values)
      if (p.equipment.contains(e))
        switch (e) {
          Equipment.dumbbells => 'dumbbells',
          Equipment.kettlebell => 'kettlebells',
          Equipment.band => 'a band',
          Equipment.bench => 'a bench',
          Equipment.pullUpBar => 'a pull-up bar',
          Equipment.gym => 'a gym',
        },
  ];
  if (words.isEmpty) return 'Bodyweight only';
  final String all = _join(words);
  return '${all[0].toUpperCase()}${all.substring(1)}';
}

/// The days, Monday first: "Mon, Wed and Fri".
String daysSummary(Set<int> days) {
  if (days.length == 7) return 'Every day';
  return _join(<String>[
    for (int d = 1; d <= 7; d++)
      if (days.contains(d))
        DateFormat.E(formatLocale).format(DateTime(2024, 1, d)),
  ]);
}

class _Rows extends ConsumerWidget {
  const _Rows({required this.profile});

  final TrainingProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TrainingProfile p = profile;
    final bool claude = ref.watch(claudeAllowedProvider);
    final CoachState? coach = ref.watch(intakeCoachStateProvider).value;
    final int? week = p.startWeek == null
        ? null
        : ref.watch(trainStateProvider).value?.week;
    final num? minutes = coach == null
        ? null
        : intakeNumber(coach.intake, sessionMinutesId);
    final String schedule = <String>[
      daysSummary(p.weekdays),
      nudgeTimeLabel(
        context,
        TimeOfDay(hour: p.trainAtMinute ~/ 60, minute: p.trainAtMinute % 60),
      ),
      if (minutes != null) '${minutes.round()} min',
    ].join(' · ');
    final String coachLine = !claude
        ? claudeNeedsEmail
        : <String>[
            if (coach?.runsPlan ?? false)
              'Runs your plan'
            else
              'Answers when asked',
            if (p.coachSeesHealth) 'sees Health',
          ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: TrainRows(
            children: <Widget>[
              TrainInboxRow(
                icon: const TrainIcon(TrainGlyph.dumbbell),
                title: TrainSettingsPage.kitTitle,
                detail: kitSummary(p),
                onTap: () => pushSettings<void>(context, const TrainKitPage()),
              ),
              TrainInboxRow(
                icon: const TrainIcon(TrainGlyph.plan),
                title: TrainSettingsPage.scheduleTitle,
                detail: schedule,
                onTap: () =>
                    pushSettings<void>(context, const TrainSchedulePage()),
              ),
              TrainInboxRow(
                icon: const TrainIcon(TrainGlyph.coach),
                title: TrainSettingsPage.coachTitle,
                detail: coachLine,
                onTap: () =>
                    pushSettings<void>(context, const TrainCoachSettingsPage()),
              ),
              TrainInboxRow(
                icon: const TrainIcon(TrainGlyph.swap),
                title: TrainSettingsPage.unitsTitle,
                detail: p.liftsInPounds ? 'Pounds' : 'Kilograms',
                onTap: () =>
                    pushSettings<void>(context, const TrainUnitsPage()),
              ),
              TrainInboxRow(
                icon: const TrainIcon(TrainGlyph.watch),
                title: TrainSettingsPage.watchTitle,
                detail: watchSummary(
                  ref.watch(liveAvailabilityProvider).value,
                  ref.watch(trainWatchProvider),
                  ref.watch(liveWorkoutProvider) != null,
                ),
                onTap: () =>
                    pushSettings<void>(context, const TrainWatchPage()),
              ),
              TrainInboxRow(
                icon: const TrainIcon(TrainGlyph.play),
                title: TrainSessionCuesPage.title,
                detail: sessionCuesSummary(ref.watch(sessionCuesProvider)),
                onTap: () =>
                    pushSettings<void>(context, const TrainSessionCuesPage()),
              ),
              TrainInboxRow(
                icon: const TrainIcon(TrainGlyph.heart),
                title: TrainSettingsPage.aboutTitle,
                detail: <String>[
                  'Born ${p.birthYear}',
                  if (ref.watch(bodyKgProvider) case final double kg)
                    bodyWeightWords(kg, pounds: p.liftsInPounds),
                ].join(' · '),
                onTap: () =>
                    pushSettings<void>(context, const TrainAboutPage()),
              ),
              if (week != null)
                TrainInboxRow(
                  icon: const TrainIcon(TrainGlyph.flag),
                  title: TrainSettingsPage.programmeTitle,
                  detail: TrainSettingsPage.weekOf(week),
                  onTap: () =>
                      pushSettings<void>(context, const TrainProgrammePage()),
                ),
            ],
          ),
        ),
        if (p.startWeek != null) ...<Widget>[
          const SizedBox(height: DialSpace.xl),
          Center(
            child: TrainButton(
              label: TrainSettingsPage.restartLabel,
              kind: TrainButtonKind.quiet,
              expand: false,
              onPressed: () => _restart(context, ref),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _restart(BuildContext context, WidgetRef ref) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final int? week = await showDialog<int>(
      context: context,
      builder: (BuildContext context) => const _RestartDialog(),
    );
    if (week == null) return;
    await saveProfileEdit(
      ref,
      messenger,
      (TrainingProfile p) => movedToWeek(p, week, clock.now()),
    );
  }
}

// Confirms a fresh start and asks where from, with the placement's lines.
class _RestartDialog extends StatefulWidget {
  const _RestartDialog();

  @override
  State<_RestartDialog> createState() => _RestartDialogState();
}

class _RestartDialogState extends State<_RestartDialog> {
  int? _week;

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text(TrainSettingsPage.restartTitle),
    contentPadding: const EdgeInsets.fromLTRB(8, 16, 8, 0),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            TrainSettingsPage.restartBody,
            style: DialTypeScale.bodyS.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
        for (final placement in placementChoices)
          TrainPickRow(
            title: placement.label,
            detail: placement.detail,
            exclusive: true,
            picked: _week == placement.value,
            onTap: () => setState(() => _week = placement.value),
          ),
      ],
    ),
    actions: <Widget>[
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(TrainSettingsPage.notNow),
      ),
      TextButton(
        onPressed: _week == null
            ? null
            : () => Navigator.of(context).pop(_week),
        child: const Text(TrainSettingsPage.restartAction),
      ),
    ],
  );
}
