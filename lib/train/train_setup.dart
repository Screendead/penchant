import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/data/training.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/page_transitions.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/insights/calendar_source.dart';
import 'package:tracker/providers/calendar_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/reminder_settings.dart' show nudgeTimeLabel;
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart' show IntakeAnswer;
import 'package:tracker/train/intake/intake_edits.dart';
import 'package:tracker/train/intake/intake_page.dart' show IntakePage;
import 'package:tracker/train/intake/intake_store.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/train/train_actions.dart';
import 'package:tracker/train/programme.dart' show programmeWeeks;
import 'package:tracker/train/widgets/choices.dart';
import 'package:tracker/train/widgets/placement.dart';
import 'package:tracker/widgets/dial_page.dart' show DialPage;
import 'package:tracker/widgets/settings_card.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';
import 'package:tracker/writes/settle_write.dart';

/// Saves [profile] and settles the write as every other write is; false when
/// it could not be sent, with the reason shown.
Future<bool> saveTrainingProfile(
  WidgetRef ref,
  ScaffoldMessengerState messenger,
  TrainingProfile profile,
) async {
  final RejectedWrites rejected = ref.read(rejectedWritesProvider.notifier);
  if (!ref.read(trackerWritesProvider).canCreate) {
    messenger.showSnackBar(const SnackBar(content: Text(noJournalKeyMessage)));
    return false;
  }
  try {
    final SentWrite write = await ref
        .read(trackerWritesProvider)
        .saveTrainingProfile(profile);
    if (!await rejected.settle(write, 'Not saved: your training plan')) {
      messenger.showSnackBar(const SnackBar(content: Text(queuedMessage)));
    }
    return true;
  } on FirebaseException catch (e, stack) {
    reportError(e, stack, context: 'while saving the training plan');
    messenger.showSnackBar(
      SnackBar(content: Text('Not saved. ${firestoreErrorMessage(e)}')),
    );
    return false;
  }
}

/// The settings the setup form edits, and on first run where the plan
/// starts.
@immutable
class TrainSettings {
  const TrainSettings({
    required this.birthYear,
    required this.bodyKg,
    required this.trainAtMinute,
    required this.weekdays,
    required this.equipment,
    required this.cardio,
    required this.notify,
    this.startWeek,
  });

  final int birthYear;
  final double? bodyKg;
  final int trainAtMinute;
  final Set<int> weekdays;
  final Set<Equipment> equipment;
  final CardioActivity cardio;
  final bool notify;

  /// Asked on first run only.
  final int? startWeek;

  /// A new profile starting today.
  TrainingProfile first(DateTime now) => TrainingProfile(
    weekSetAt: now,
    startedOn: startOfDay(now),
    birthYear: birthYear,
    startWeek: startWeek ?? 1,
    bodyKg: bodyKg,
    trainAtMinute: trainAtMinute,
    weekdays: weekdays,
    equipment: equipment,
    cardio: cardio,
    notify: notify,
  );

  /// [base] with these settings; where the plan is stays as it was.
  TrainingProfile applyTo(TrainingProfile base) => TrainingProfile(
    weekSetAt: base.weekSetAt,
    startedOn: base.startedOn,
    birthYear: birthYear,
    startWeek: base.startWeek,
    restingHr: base.restingHr,
    bodyKg: bodyKg,
    trainAtMinute: trainAtMinute,
    weekdays: weekdays,
    equipment: equipment,
    cardio: cardio,
    notify: notify,
    coachSeesHealth: base.coachSeesHealth,
    coachHealthSeen: base.coachHealthSeen,
    liftsInPounds: base.liftsInPounds,
    kit: base.kit,
  );
}

String equipmentWord(Equipment e) => switch (e) {
  Equipment.pullUpBar => 'Pull-up bar',
  Equipment.dumbbells => 'Dumbbells',
  Equipment.kettlebell => 'Kettlebell',
  Equipment.band => 'Resistance band',
  Equipment.bench => 'Bench',
  Equipment.gym => 'A gym',
};

String cardioWord(CardioActivity c) => switch (c) {
  CardioActivity.walking => 'Walking',
  CardioActivity.running => 'Running',
  CardioActivity.cycling => 'Cycling',
  CardioActivity.elliptical => 'Elliptical',
  CardioActivity.rowing => 'Rowing',
  CardioActivity.stairs => 'Stairs',
};

/// Year of birth, weight, days, time, kit, cardio and notifications. Holds
/// its own draft; [onSave] gets it once it is valid.
class TrainSetupForm extends StatefulWidget {
  const TrainSetupForm({
    super.key,
    required this.onSave,
    required this.saveLabel,
    this.initial,
    this.saving = false,
    this.askStart = false,
  });

  final TrainingProfile? initial;

  /// First run: ask where the plan starts.
  final bool askStart;
  final ValueChanged<TrainSettings> onSave;
  final String saveLabel;
  final bool saving;

  static const String yearLabel = 'Year of birth';
  static const String weightLabel = 'Weight';
  static const String aboutFoot =
      'Your year of birth sets your heart-rate targets. Your weight sets the '
      'protein guide, and can be left out. Both are sealed in your journal.';
  static const String daysLabel = 'Training days';
  static const String daysFoot =
      'Your sessions fall on these days, and a full week borrows a free one. '
      'The two gentlest starting weeks are a little every day instead.';
  static const String timeLabel = 'Session time';
  static const String kitLabel = 'Kit you have';
  static const String kitFoot =
      'None is fine: every exercise has a version that needs nothing.';
  static const String cardioLabel = 'Cardio';
  static const String cardioFoot =
      'What your walks, easy sessions and intervals run as on your Watch.';
  static const String notifyLabel = 'Notifications';
  static const String notifyFoot =
      'One at your session time, and a check the morning after. They say '
      'what the session is and nothing from Health.';
  static const String yearError = 'Enter the year, like 1990.';
  static const String weightError = 'Enter your weight in kilograms.';

  @override
  State<TrainSetupForm> createState() => _TrainSetupFormState();
}

class _TrainSetupFormState extends State<TrainSetupForm> {
  // Only the model's defaults are read from it.
  static final TrainingProfile _defaults = TrainingProfile(
    weekSetAt: DateTime(0),
    startedOn: DateTime(0),
    birthYear: 0,
  );

  int? _startWeek;

  late final TextEditingController _year = TextEditingController(
    text: widget.initial == null ? '' : '${widget.initial!.birthYear}',
  );
  late final TextEditingController _weight = TextEditingController(
    text: switch (widget.initial?.bodyKg) {
      null => '',
      final double kg => formatAmount(kg),
    },
  );
  late int _minute = (widget.initial ?? _defaults).trainAtMinute;
  late Set<int> _weekdays = <int>{...(widget.initial ?? _defaults).weekdays};
  late Set<Equipment> _equipment = <Equipment>{
    ...(widget.initial ?? _defaults).equipment,
  };
  late CardioActivity _cardio = (widget.initial ?? _defaults).cardio;
  late bool _notify = (widget.initial ?? _defaults).notify;

  @override
  void dispose() {
    _year.dispose();
    _weight.dispose();
    super.dispose();
  }

  // Old enough to have a year of birth worth a heart-rate estimate, young
  // enough to be alive.
  int? get _birthYear {
    final int? year = int.tryParse(_year.text.trim());
    final int now = clock.now().year;
    return year != null && year >= now - 110 && year <= now - 13 ? year : null;
  }

  // Null when empty or unreadable; [_weightOk] tells them apart.
  double? get _bodyKg {
    final double? kg = double.tryParse(
      _weight.text.trim().replaceAll(',', '.'),
    );
    return kg != null && kg >= minBodyKg && kg <= maxBodyKg ? kg : null;
  }

  bool get _weightOk => _weight.text.trim().isEmpty || _bodyKg != null;

  Future<void> _pickTime() async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _minute ~/ 60, minute: _minute % 60),
    );
    if (picked != null && mounted) {
      setState(() => _minute = picked.hour * 60 + picked.minute);
    }
  }

  void _save() => widget.onSave(
    TrainSettings(
      birthYear: _birthYear!,
      bodyKg: _bodyKg,
      trainAtMinute: _minute,
      weekdays: _weekdays,
      equipment: _equipment,
      cardio: _cardio,
      notify: _notify,
      startWeek: _startWeek,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool yearBad = _year.text.trim().isNotEmpty && _birthYear == null;
    final bool ready =
        _birthYear != null &&
        _weightOk &&
        _weekdays.isNotEmpty &&
        (!widget.askStart || _startWeek != null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (widget.askStart) ...<Widget>[
          const SizedBox(height: DialSpace.l),
          const QuestionLabel(placementQuestion),
          ChoiceRows<int>(
            choices: placementChoices,
            selected: _startWeek,
            onChanged: (int w) => setState(() => _startWeek = w),
          ),
          const CardFoot(placementFoot),
        ],
        const SizedBox(height: DialSpace.xl),
        TextField(
          controller: _year,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4),
          ],
          decoration: InputDecoration(
            labelText: TrainSetupForm.yearLabel,
            hintText: '1990',
            // Only once four digits are in: a half-typed year is not wrong.
            errorText: yearBad && _year.text.trim().length == 4
                ? TrainSetupForm.yearError
                : null,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: DialSpace.l),
        TextField(
          controller: _weight,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textAlign: TextAlign.center,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
            LengthLimitingTextInputFormatter(5),
          ],
          decoration: InputDecoration(
            labelText: TrainSetupForm.weightLabel,
            hintText: 'Optional',
            suffixText: 'kg',
            errorText: _weightOk ? null : TrainSetupForm.weightError,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const CardFoot(TrainSetupForm.aboutFoot),
        const CardSectionLabel(TrainSetupForm.daysLabel),
        _Weekdays(
          selected: _weekdays,
          onToggle: (int day) => setState(() {
            _weekdays = _weekdays.contains(day)
                ? (<int>{..._weekdays}..remove(day))
                : <int>{..._weekdays, day};
          }),
        ),
        const CardFoot(TrainSetupForm.daysFoot),
        DialCard(
          children: <Widget>[
            CardRow(
              label: TrainSetupForm.timeLabel,
              value: Text(
                nudgeTimeLabel(
                  context,
                  TimeOfDay(hour: _minute ~/ 60, minute: _minute % 60),
                ),
              ),
              glyph: DialGlyph.right,
              onTap: _pickTime,
            ),
            CardRow(
              label: TrainSetupForm.notifyLabel,
              onTap: () => setState(() => _notify = !_notify),
              trailing: Switch.adaptive(
                value: _notify,
                activeTrackColor: scheme.primary,
                onChanged: (bool on) => setState(() => _notify = on),
              ),
            ),
          ],
        ),
        const CardFoot(TrainSetupForm.notifyFoot),
        const CardSectionLabel(TrainSetupForm.kitLabel),
        DialCard(
          top: 0,
          children: <Widget>[
            for (final Equipment e in Equipment.values)
              _PickRow(
                label: equipmentWord(e),
                picked: _equipment.contains(e),
                exclusive: false,
                onTap: () => setState(() {
                  _equipment = _equipment.contains(e)
                      ? (<Equipment>{..._equipment}..remove(e))
                      : <Equipment>{..._equipment, e};
                }),
              ),
          ],
        ),
        const CardFoot(TrainSetupForm.kitFoot),
        const CardSectionLabel(TrainSetupForm.cardioLabel),
        DialCard(
          top: 0,
          children: <Widget>[
            for (final CardioActivity c in CardioActivity.values)
              _PickRow(
                label: cardioWord(c),
                picked: _cardio == c,
                exclusive: true,
                onTap: () => setState(() => _cardio = c),
              ),
          ],
        ),
        const CardFoot(TrainSetupForm.cardioFoot),
        const SizedBox(height: DialSpace.xl),
        FilledButton(
          onPressed: ready && !widget.saving ? _save : null,
          child: Text(widget.saveLabel),
        ),
      ],
    );
  }
}

// Seven round toggles, Monday first, one letter each; the full name is
// spoken.
class _Weekdays extends StatelessWidget {
  const _Weekdays({required this.selected, required this.onToggle});

  final Set<int> selected;
  final ValueChanged<int> onToggle;

  // 1 January 2024 was a Monday.
  static DateTime _dayOf(int weekday) => DateTime(2024, 1, weekday);

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.4,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          for (int day = 1; day <= 7; day++)
            Semantics(
              label: DateFormat.EEEE(formatLocale).format(_dayOf(day)),
              selected: selected.contains(day),
              button: true,
              excludeSemantics: true,
              child: Material(
                type: MaterialType.transparency,
                child: Ink(
                  width: DialSize.minTapTarget,
                  height: DialSize.minTapTarget,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected.contains(day) ? scheme.primary : null,
                    border: Border.all(
                      color: selected.contains(day)
                          ? scheme.primary
                          : scheme.outline,
                    ),
                  ),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => onToggle(day),
                    child: Center(
                      child: Text(
                        DateFormat.EEEEE(formatLocale).format(_dayOf(day)),
                        style: theme.textTheme.labelLarge!.copyWith(
                          color: selected.contains(day)
                              ? scheme.onPrimary
                              : scheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// A card row that is picked or not, with a tick when it is.
class _PickRow extends StatelessWidget {
  const _PickRow({
    required this.label,
    required this.picked,
    required this.exclusive,
    required this.onTap,
  });

  final String label;
  final bool picked;
  final bool exclusive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: exclusive ? picked : null,
    checked: exclusive ? null : picked,
    inMutuallyExclusiveGroup: exclusive,
    child: CardRow(
      label: label,
      onTap: onTap,
      trailing: Opacity(
        opacity: picked ? 1 : 0,
        child: StrokeIcon(
          DialGlyph.check,
          size: 20,
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
    ),
  );
}

/// Asks for notification permission when [settings] wants notifications:
/// nothing else in Train does.
Future<void> askToNotify(WidgetRef ref, TrainSettings settings) async {
  if (!settings.notify) return;
  try {
    await ref.read(nudgeSchedulerProvider).requestPermission();
  } catch (e, stack) {
    reportError(e, stack, context: 'while asking to notify for Train');
  }
}

/// Train's settings, edited after setup, and the week the plan is on.
class TrainSettingsPage extends ConsumerStatefulWidget {
  const TrainSettingsPage({super.key});

  static const String title = 'Your plan';
  static const String weekLabel = 'Programme week';
  static String weekValue(int week) => 'Week $week';
  static const String weekFoot =
      'Move to any week. Your logs stay; the plan carries on from the week '
      'you pick.';
  static const String weekPickerTitle = 'Move to week';

  static const String coachLabel = 'Your coach';
  static const String runsPlanLabel = 'Let the coach run my plan';
  static const String runsPlanFoot =
      'On, your coach writes your weeks, moves sessions, chases you when you '
      'go quiet and grades each week without waiting to be asked. Each time, '
      'with no tap from you, it sends Penchant’s server and Anthropic’s '
      'Claude your age, weight, training days and kit, your intake answers, '
      'its notes on you, your plan for the next two weeks, the last four '
      'weeks’ sessions with your notes, your meals for the last week and your '
      'last 20 messages, and Health, habits and calendar busy times if they '
      'are on below. Off, nothing goes until you message it.';
  static const String poundsLabel = 'Weights in pounds';
  static const String poundsSubtitle =
      'The session player asks for each set’s load in lb instead of kg.';
  static const String healthLabel = 'Share Health with your coach';
  static const String healthSubtitle =
      'Heart, sleep, VO2max and weight trends, 14 days of steps and workout '
      'minutes, each workout, and your heart rate during a session when it '
      'leaves the range your coach set.';
  static const String healthAgainSubtitle =
      'Your coach can also see daily steps and workout minutes, each '
      'workout’s type, length, distance and heart rate, each session’s heart '
      'rate against its target, your weekly weight, and your heart rate '
      'during a session when it leaves the range your coach set. Tap to '
      'choose; until then it gets what you agreed to before.';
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
      'are worked out from, and the last ten minutes of it. While you also '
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
      'urges or check-ins, and never in a notification. Anthropic does not use it for training and deletes it '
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
      'name, email, urges, check-ins or day notes. The weekly note on Train '
      'sends your plan, the last two weeks’ sessions with your notes, the '
      'meal guide and your question, only when you tap.';

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(DialPageRoute<void>(builder: (_) => const TrainSettingsPage()));

  @override
  ConsumerState<TrainSettingsPage> createState() => _TrainSettingsPageState();
}

class _TrainSettingsPageState extends ConsumerState<TrainSettingsPage> {
  bool _saving = false;

  Future<void> _save(TrainingProfile current, TrainSettings settings) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    setState(() => _saving = true);
    await askToNotify(ref, settings);
    final bool saved = await saveTrainingProfile(
      ref,
      messenger,
      settings.applyTo(current),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) navigator.pop();
  }

  Future<void> _pickWeek(TrainingProfile p, int current) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final int? week = await showDialog<int>(
      context: context,
      builder: (BuildContext context) => SimpleDialog(
        title: const Text(TrainSettingsPage.weekPickerTitle),
        children: <Widget>[
          for (int w = 1; w <= programmeWeeks(); w++)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(w),
              child: Text(
                TrainSettingsPage.weekValue(w),
                style: w == current
                    ? const TextStyle(fontWeight: FontWeight.w600)
                    : null,
              ),
            ),
        ],
      ),
    );
    if (week == null || week == current || !mounted) return;
    await saveTrainingProfile(
      ref,
      messenger,
      movedToWeek(p, week, clock.now()),
    );
  }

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

  // Turning it on first says exactly what goes; off needs no asking.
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
    await saveTrainingProfile(
      ref,
      messenger,
      on
          ? p.copyWith(coachSeesHealth: true, coachHealthSeen: coachHealthWords)
          : p.copyWith(coachSeesHealth: false),
    );
  }

  Future<void> _coachEdit(CoachEdit edit) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final IntakeSave result = await ref.read(intakeStoreProvider).update(edit);
    final String? words = switch (result) {
      IntakeSave.saved => null,
      IntakeSave.offline => IntakePage.offline,
      IntakeSave.readOnly => IntakePage.readOnly,
      IntakeSave.failed => IntakePage.failed,
    };
    if (words != null) {
      messenger.showSnackBar(SnackBar(content: Text(words)));
    }
  }

  Future<void> _runsPlan(bool on) => _coachEdit(runsPlanEdit(on, clock.now()));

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
      answerEdit(habitsShareId, IntakeAnswer(at: clock.now(), yes: on)),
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
    await _coachEdit((CoachState c) => c.copyWith(seesCalendar: on));
  }

  Widget _switchRow({
    required String label,
    required String? subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
    VoidCallback? onTap,
  }) => MergeSemantics(
    child: CardRow(
      label: label,
      subtitle: subtitle,
      onTap: onChanged == null ? null : onTap ?? () => onChanged(!value),
      trailing: Switch.adaptive(
        value: value,
        activeTrackColor: Theme.of(context).colorScheme.primary,
        onChanged: onChanged,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final TrainingProfile? profile = ref.watch(trainingProfileProvider).value;
    final int? week = profile?.startWeek == null
        ? null
        : ref.watch(trainStateProvider).value?.week;
    final bool claude = ref.watch(claudeAllowedProvider);
    final CoachState? coach = ref.watch(intakeCoachStateProvider).value;
    final bool coachWritable = coach?.writable ?? false;
    final bool healthAgain =
        profile != null &&
        profile.coachSeesHealth &&
        profile.coachHealthSeen < coachHealthWords;
    final bool habitsAgain =
        coach != null &&
        coach.seesHabits &&
        coach.habitsWords < coachHabitsWords;
    final CalendarSource? calendar = ref.watch(calendarSourceProvider);
    return DialPage(
      title: TrainSettingsPage.title,
      children: <Widget>[
        if (profile != null) ...<Widget>[
          TrainSetupForm(
            initial: profile,
            saveLabel: 'Save',
            saving: _saving,
            onSave: (TrainSettings s) => _save(profile, s),
          ),
          if (week != null) ...<Widget>[
            const CardSectionLabel(TrainSettingsPage.weekLabel),
            DialCard(
              top: 0,
              children: <Widget>[
                CardRow(
                  label: TrainSettingsPage.weekPickerTitle,
                  value: Text(TrainSettingsPage.weekValue(week)),
                  glyph: DialGlyph.right,
                  onTap: () => _pickWeek(profile, week),
                ),
              ],
            ),
            const CardFoot(TrainSettingsPage.weekFoot),
          ],
          DialCard(
            children: <Widget>[
              _switchRow(
                label: TrainSettingsPage.poundsLabel,
                subtitle: TrainSettingsPage.poundsSubtitle,
                value: profile.liftsInPounds,
                onChanged: (bool on) => saveTrainingProfile(
                  ref,
                  ScaffoldMessenger.of(context),
                  profile.copyWith(liftsInPounds: on),
                ),
              ),
            ],
          ),
          const CardSectionLabel(TrainSettingsPage.coachLabel),
          DialCard(
            top: 0,
            children: <Widget>[
              if (!claude)
                const ClaudeNeedsEmailRow(
                  label: TrainSettingsPage.runsPlanLabel,
                )
              else
                _switchRow(
                  label: TrainSettingsPage.runsPlanLabel,
                  subtitle: null,
                  value: coach?.runsPlan ?? false,
                  onChanged: coachWritable ? _runsPlan : null,
                ),
            ],
          ),
          const CardFoot(TrainSettingsPage.runsPlanFoot),
          DialCard(
            children: <Widget>[
              if (!claude) ...<Widget>[
                const ClaudeNeedsEmailRow(label: TrainSettingsPage.healthLabel),
                const ClaudeNeedsEmailRow(label: TrainSettingsPage.habitsLabel),
                const ClaudeNeedsEmailRow(
                  label: TrainSettingsPage.calendarLabel,
                ),
              ] else ...<Widget>[
                _switchRow(
                  label: TrainSettingsPage.healthLabel,
                  subtitle: healthAgain
                      ? TrainSettingsPage.healthAgainSubtitle
                      : TrainSettingsPage.healthSubtitle,
                  value: profile.coachSeesHealth,
                  onChanged: (bool on) => _shareHealth(profile, on),
                  onTap: healthAgain ? () => _shareHealth(profile, true) : null,
                ),
                _switchRow(
                  label: TrainSettingsPage.habitsLabel,
                  subtitle: habitsAgain
                      ? TrainSettingsPage.habitsAgainSubtitle
                      : TrainSettingsPage.habitsSubtitle,
                  value: coach?.seesHabits ?? false,
                  onChanged: coachWritable ? _shareHabits : null,
                  onTap: habitsAgain && coachWritable
                      ? () => _shareHabits(true, again: true)
                      : null,
                ),
                _switchRow(
                  label: TrainSettingsPage.calendarLabel,
                  subtitle: calendar == null
                      ? TrainSettingsPage.calendarMacSubtitle
                      : TrainSettingsPage.calendarSubtitle,
                  value: coach?.seesCalendar ?? false,
                  // Off works anywhere; on only where a calendar can be read.
                  onChanged:
                      coachWritable &&
                          (calendar != null || (coach?.seesCalendar ?? false))
                      ? (bool on) => _shareCalendar(calendar, on)
                      : null,
                ),
              ],
            ],
          ),
          const CardFoot(TrainSettingsPage.coachFoot),
        ],
      ],
    );
  }
}
