import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/insights/calendar_source.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/one_event/one_event.dart';
import 'package:tracker/providers/calendar_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart' show IntakeAnswer;
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/ui/event_flow.dart' show saySave;
import 'package:tracker/train/intake/intake_edits.dart';
import 'package:tracker/train/intake/intake_page.dart' show IntakePage;
import 'package:tracker/train/intake/intake_store.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/held_choices.dart';
import 'package:tracker/train/settings/settings_edits.dart';
import 'package:tracker/train/settings/settings_widgets.dart';
import 'package:tracker/train/settings/tap_shares.dart';
import 'package:tracker/train/settings/train_settings_page.dart';
import 'package:tracker/train/ui/train_settings_rows.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// The intake's answers this page shows and opens.
const String coachToneId = 'style.tone';
const String coachPushId = 'push.overall';

/// Whether the coach runs the plan, how it talks and pushes, and what it may
/// see. Turning a share on first shows exactly what goes; off needs no
/// asking. The words are [TrainSettingsPage]'s, unchanged from before.
class TrainCoachSettingsPage extends ConsumerStatefulWidget {
  const TrainCoachSettingsPage({super.key});

  static const String title = 'Coach';
  static const String eyebrow = 'Settings';
  static const String toneLabel = 'How your coach talks';
  static const String pushLabel = 'How hard it pushes';
  static const String notSet = 'Not set';
  static const String answersFoot =
      'Both open your answers to the coach’s questions, where any can be '
      'changed.';
  static const String seesLabel = 'What your coach sees';
  static String pushValue(num n) => '${n.round()} of 10';

  @override
  ConsumerState<TrainCoachSettingsPage> createState() =>
      _TrainCoachSettingsPageState();
}

class _TrainCoachSettingsPageState extends ConsumerState<TrainCoachSettingsPage>
    with HeldChoices<TrainCoachSettingsPage> {
  static const String _health = 'health';
  static const String _runs = 'runsPlan';
  static const String _habits = 'habits';
  static const String _calendar = 'calendar';
  static const String _mood = 'mood';
  static String _tap(String habit) => 'tap:$habit';

  CoachState? get _coach => ref.read(intakeCoachStateProvider).value;

  Future<bool> _agree(String title, String disclosure) async =>
      await showDialog<bool>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          scrollable: true,
          title: Text(title),
          content: Text(disclosure),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text(TrainSettingsPage.notNow),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text(TrainSettingsPage.turnOn),
            ),
          ],
        ),
      ) ==
      true;

  Future<void> _shareHealth(TrainingProfile p, bool on) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool again = on && p.coachSeesHealth;
    if (on &&
        !await _agree(
          again
              ? TrainSettingsPage.healthAgainTitle
              : TrainSettingsPage.healthTitle,
          TrainSettingsPage.healthDisclosure,
        )) {
      return;
    }
    if (!mounted) return;
    await hold(
      _health,
      on,
      () => saveProfileEdit(ref, messenger, withHealth(on)),
      stored: () => ref.read(trainingProfileProvider).value?.coachSeesHealth,
    );
  }

  Future<void> _coachEdit(
    String key,
    bool on,
    CoachEdit edit,
    bool Function(CoachState c) stored,
  ) {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    return hold(
      key,
      on,
      () => saveCoachEdit(ref, messenger, edit),
      stored: () => _coach == null ? null : stored(_coach!),
    );
  }

  Future<void> _runsPlan(bool on) => _coachEdit(
    _runs,
    on,
    runsPlanEdit(on, clock.now()),
    (CoachState c) => c.runsPlan,
  );

  // The intake's habits question and this switch are one answer.
  Future<void> _shareHabits(bool on, {bool again = false}) async {
    if (on &&
        !await _agree(
          again
              ? TrainSettingsPage.habitsAgainTitle
              : TrainSettingsPage.habitsTitle,
          TrainSettingsPage.habitsDisclosure,
        )) {
      return;
    }
    if (!mounted) return;
    await _coachEdit(
      _habits,
      on,
      answerEdit(habitsShareId, IntakeAnswer(at: clock.now(), yes: on)),
      (CoachState c) => c.seesHabits,
    );
  }

  // Turning it on asks for calendar access where it was never answered.
  Future<void> _shareCalendar(CalendarSource? source, bool on) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (on) {
      if (source == null) return;
      if (!await _agree(
        TrainSettingsPage.calendarTitle,
        TrainSettingsPage.calendarDisclosure,
      )) {
        return;
      }
      bool allowed;
      try {
        allowed =
            await source.access() == CalendarAccess.full ||
            await source.requestAccess();
      } catch (_) {
        allowed = false;
      }
      if (!allowed) {
        messenger.showSnackBar(
          const SnackBar(content: Text(TrainSettingsPage.calendarDenied)),
        );
        return;
      }
      if (!mounted) return;
    }
    await _coachEdit(
      _calendar,
      on,
      (CoachState c) => c.copyWith(seesCalendar: on),
      (CoachState c) => c.seesCalendar,
    );
  }

  Future<void> _shareMood(bool on) async {
    if (on &&
        !await _agree(
          TrainSettingsPage.moodTitle,
          TrainSettingsPage.moodDisclosure,
        )) {
      return;
    }
    if (!mounted) return;
    await _coachEdit(
      _mood,
      on,
      (CoachState c) => c.copyWith(
        seesMood: on,
        moodWords: on ? coachMoodWords : c.moodWords,
      ),
      (CoachState c) => c.seesMood,
    );
  }

  Future<void> _shareTaps(Vice habit, bool on) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    await hold(
      _tap(habit.id),
      on,
      () async {
        final IntakeSave saved = await ref
            .read(oneEventProvider)
            .setShared(habit.id, shared: on);
        saySave(messenger, saved);
        return saved == IntakeSave.saved || saved == IntakeSave.offline;
      },
      stored: () =>
          _coach == null ? null : !_coach!.unshared.contains(habit.id),
    );
  }

  // Oldest first, as habits list everywhere: those a food goes with, and any
  // kept back whose food is gone.
  static List<Vice> _tapped(CoachState coach, List<Vice>? all) {
    final Set<String> ids = <String>{
      ...coach.usuals.keys,
      ...coach.unshared,
      for (final Food f in coach.foods)
        for (final HabitAmount h in f.counts?.habits ?? const <HabitAmount>[])
          h.habit,
    };
    final Map<String, HabitMark> marks = habitMarks(all ?? const <Vice>[]);
    return <Vice>[
      for (final Vice v in all ?? const <Vice>[])
        if (ids.contains(v.id) && !v.archived) v,
    ]..sort(
      (Vice a, Vice b) =>
          marks[a.id]!.creationIndex.compareTo(marks[b.id]!.creationIndex),
    );
  }

  Widget _needsEmail(String label) => TrainSwitchRow(
    title: label,
    detail: claudeNeedsEmail,
    value: false,
    onChanged: null,
    onTap: () => Navigator.of(context).pushNamed('/settings/account'),
  );

  @override
  Widget build(BuildContext context) {
    final AsyncValue<TrainingProfile?> loaded = ref.watch(
      trainingProfileProvider,
    );
    ref.listen(trainingProfileProvider, (_, _) => settleHeld());
    ref.listen(intakeCoachStateProvider, (_, _) => settleHeld());
    final TrainingProfile? profile = loaded.value;
    final bool claude = ref.watch(claudeAllowedProvider);
    final CoachState? coach = ref.watch(intakeCoachStateProvider).value;
    final bool coachWritable = coach?.writable ?? false;
    final CalendarSource? calendar = ref.watch(calendarSourceProvider);
    // Mood is a preview: its switch shows where Mood does, and wherever it is
    // on, so it can always be turned off.
    final bool seesMood = shown(_mood, coach?.seesMood ?? false);
    final bool mood = ref.watch(moodPreviewProvider) || seesMood;
    if (profile == null) {
      return TrainRoute(
        eyebrow: TrainCoachSettingsPage.eyebrow,
        title: TrainCoachSettingsPage.title,
        children: <Widget>[
          if (loaded.hasValue)
            const TrainNotice(title: TrainSettingsPage.noProfile)
          else
            const SettingsLoading(),
        ],
      );
    }
    final bool seesCalendar = shown(_calendar, coach?.seesCalendar ?? false);
    final bool healthAgain =
        profile.coachSeesHealth && profile.coachHealthSeen < coachHealthWords;
    final bool habitsAgain =
        coach != null &&
        coach.seesHabits &&
        coach.habitsWords < coachHabitsWords;
    final String? tone = coach == null
        ? null
        : intakeChoice(coach.intake, coachToneId)?.split(':').first;
    final num? push = coach == null
        ? null
        : intakeNumber(coach.intake, coachPushId);
    return TrainRoute(
      eyebrow: TrainCoachSettingsPage.eyebrow,
      title: TrainCoachSettingsPage.title,
      children: <Widget>[
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: !claude
              ? _needsEmail(TrainSettingsPage.runsPlanLabel)
              : TrainSwitchRow(
                  title: TrainSettingsPage.runsPlanLabel,
                  value: shown(_runs, coach?.runsPlan ?? false),
                  onChanged: coachWritable ? _runsPlan : null,
                ),
        ),
        SettingsFoot(
          mood
              ? TrainSettingsPage.runsPlanFootMood
              : TrainSettingsPage.runsPlanFoot,
        ),
        settingsGap,
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: TrainRows(
            children: <Widget>[
              TrainInboxRow(
                icon: const TrainIcon(TrainGlyph.coach),
                title: TrainCoachSettingsPage.toneLabel,
                detail: tone ?? TrainCoachSettingsPage.notSet,
                onTap: () =>
                    Navigator.of(context).pushNamed(IntakePage.answersRoute),
              ),
              TrainInboxRow(
                icon: const TrainIcon(TrainGlyph.bolt),
                title: TrainCoachSettingsPage.pushLabel,
                detail: push == null
                    ? TrainCoachSettingsPage.notSet
                    : TrainCoachSettingsPage.pushValue(push),
                onTap: () =>
                    Navigator.of(context).pushNamed(IntakePage.answersRoute),
              ),
            ],
          ),
        ),
        const SettingsFoot(TrainCoachSettingsPage.answersFoot),
        settingsGap,
        const TrainSectionLabel(TrainCoachSettingsPage.seesLabel),
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: TrainRows(
            inset: 16,
            children: !claude
                ? <Widget>[
                    _needsEmail(TrainSettingsPage.healthLabel),
                    _needsEmail(TrainSettingsPage.habitsLabel),
                    _needsEmail(TrainSettingsPage.calendarLabel),
                    if (mood) _needsEmail(TrainSettingsPage.moodLabel),
                  ]
                : <Widget>[
                    TrainSwitchRow(
                      title: TrainSettingsPage.healthLabel,
                      detail: healthAgain
                          ? TrainSettingsPage.healthAgainSubtitle
                          : TrainSettingsPage.healthSubtitle,
                      value: shown(_health, profile.coachSeesHealth),
                      onChanged: (bool on) => _shareHealth(profile, on),
                      onTap: healthAgain
                          ? () => _shareHealth(profile, true)
                          : null,
                    ),
                    TrainSwitchRow(
                      title: TrainSettingsPage.habitsLabel,
                      detail: habitsAgain
                          ? TrainSettingsPage.habitsAgainSubtitle
                          : TrainSettingsPage.habitsSubtitle,
                      value: shown(_habits, coach?.seesHabits ?? false),
                      onChanged: coachWritable ? _shareHabits : null,
                      onTap: habitsAgain && coachWritable
                          ? () => _shareHabits(true, again: true)
                          : null,
                    ),
                    TrainSwitchRow(
                      title: TrainSettingsPage.calendarLabel,
                      detail: calendar == null
                          ? TrainSettingsPage.calendarMacSubtitle
                          : TrainSettingsPage.calendarSubtitle,
                      value: seesCalendar,
                      // Off works anywhere; on only where a calendar can be
                      // read.
                      onChanged:
                          coachWritable && (calendar != null || seesCalendar)
                          ? (bool on) => _shareCalendar(calendar, on)
                          : null,
                    ),
                    if (mood)
                      TrainSwitchRow(
                        title: TrainSettingsPage.moodLabel,
                        detail: TrainSettingsPage.moodSubtitle,
                        value: seesMood,
                        onChanged: coachWritable ? _shareMood : null,
                      ),
                  ],
          ),
        ),
        const SettingsFoot(TrainSettingsPage.coachFoot),
        if (claude && coach != null)
          if (_tapped(coach, ref.watch(viceListProvider).value)
              case final List<Vice> tapped) ...<Widget>[
            settingsGap,
            TapShares(
              habits: tapped,
              marks: habitMarks(
                ref.watch(viceListProvider).value ?? const <Vice>[],
              ),
              unshared: <String>{
                for (final Vice v in tapped)
                  if (!shown(_tap(v.id), !coach.unshared.contains(v.id))) v.id,
              },
              onChanged: coachWritable ? _shareTaps : null,
            ),
          ],
      ],
    );
  }
}
