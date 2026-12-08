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
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/reminder_settings.dart' show nudgeTimeLabel;
import 'package:tracker/train/model.dart';
import 'package:tracker/train/train_actions.dart';
import 'package:tracker/train/train_gate.dart';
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

/// The settings the setup form edits; the screening's fields come from the
/// safety questions and are never edited here.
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
  });

  final int birthYear;
  final double? bodyKg;
  final int trainAtMinute;
  final Set<int> weekdays;
  final Set<Equipment> equipment;
  final CardioActivity cardio;
  final bool notify;

  TrainingProfile profile({
    required GateOutcome gate,
    required DateTime screenedAt,
    required DateTime startedOn,
    int? restingHr,
    bool coachSeesHealth = false,
    int? pacingFromMinutes,
    bool pacingSeen = false,
  }) => TrainingProfile(
    gate: gate,
    screenedAt: screenedAt,
    startedOn: startedOn,
    birthYear: birthYear,
    restingHr: restingHr,
    bodyKg: bodyKg,
    trainAtMinute: trainAtMinute,
    weekdays: weekdays,
    equipment: equipment,
    cardio: cardio,
    notify: notify,
    coachSeesHealth: coachSeesHealth,
    pacingFromMinutes: pacingFromMinutes,
    pacingSeen: pacingSeen,
  );
}

String equipmentWord(Equipment e) => switch (e) {
  Equipment.pullUpBar => 'Pull-up bar',
  Equipment.dumbbells => 'Dumbbells',
  Equipment.kettlebell => 'Kettlebell',
  Equipment.band => 'Resistance band',
  Equipment.bench => 'Bench',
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
  });

  final TrainingProfile? initial;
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
      'The first two weeks are a little every day. After that your sessions '
      'fall on these days, and a full week borrows a free one.';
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
    gate: GateOutcome.normal,
    screenedAt: DateTime(0),
    startedOn: DateTime(0),
    birthYear: 0,
  );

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
    ),
  );

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool yearBad = _year.text.trim().isNotEmpty && _birthYear == null;
    final bool ready = _birthYear != null && _weightOk && _weekdays.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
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

/// Train's settings, edited after setup, and the way back to the safety
/// questions.
class TrainSettingsPage extends ConsumerStatefulWidget {
  const TrainSettingsPage({super.key});

  static const String title = 'Your plan';
  static const String safetyLabel = 'Safety';
  static const String rescreenLabel = 'Answer the safety questions again';
  static const String rescreenFoot =
      'Do this whenever your health changes. New answers start the plan '
      'afresh from them.';

  static const String coachLabel = 'Your coach';
  static const String healthLabel = 'Share Health with your coach';
  static const String healthSubtitle =
      'Weekly heart, sleep and VO2max trends go with each request.';
  static const String healthTitle = 'Share Health with your coach?';
  static const String healthDisclosure =
      'Each time you ask your coach, these go with your plan and logs to '
      'Penchant’s server and on to Anthropic’s Claude: your average heart '
      'rate variability, resting heart rate and sleep for the last week and '
      'the week before, and your VO2max over the last four weeks and the four '
      'before. Nothing else from Health is sent, and nothing day by day. '
      'Anthropic does not use it for training and deletes it within 30 days. '
      'Switch this off to stop sending.';
  static const String turnOn = 'Turn on';
  static const String notNow = 'Not now';
  static const String coachFoot =
      'Your coach gets your plan, the last two weeks’ sessions with your '
      'notes and check-ins, the meal guide and your question, only when you '
      'tap. Readiness goes as one word.';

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
      // The screening stays as it was: only new answers may restamp it.
      settings.profile(
        gate: current.gate,
        screenedAt: current.screenedAt,
        startedOn: current.startedOn,
        restingHr: current.restingHr,
        coachSeesHealth: current.coachSeesHealth,
        pacingFromMinutes: current.pacingFromMinutes,
        pacingSeen: current.pacingSeen,
      ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) navigator.pop();
  }

  // Turning it on first says exactly what goes; off needs no asking.
  Future<void> _shareHealth(TrainingProfile p, bool on) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (on) {
      final bool? agreed = await showDialog<bool>(
        context: context,
        builder: (BuildContext context) => AlertDialog(
          title: const Text(TrainSettingsPage.healthTitle),
          content: const Text(TrainSettingsPage.healthDisclosure),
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
      );
      if (agreed != true || !mounted) return;
    }
    await saveTrainingProfile(
      ref,
      messenger,
      TrainingProfile(
        gate: p.gate,
        screenedAt: p.screenedAt,
        startedOn: p.startedOn,
        birthYear: p.birthYear,
        restingHr: p.restingHr,
        bodyKg: p.bodyKg,
        trainAtMinute: p.trainAtMinute,
        weekdays: p.weekdays,
        equipment: p.equipment,
        cardio: p.cardio,
        notify: p.notify,
        coachSeesHealth: on,
        pacingFromMinutes: p.pacingFromMinutes,
        pacingSeen: p.pacingSeen,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final TrainingProfile? profile = ref.watch(trainingProfileProvider).value;
    final bool claude = ref.watch(claudeAllowedProvider);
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
          const CardSectionLabel(TrainSettingsPage.safetyLabel),
          DialCard(
            top: 0,
            children: <Widget>[
              CardRow(
                label: TrainSettingsPage.rescreenLabel,
                glyph: DialGlyph.right,
                onTap: () => TrainGatePage.open(context),
              ),
            ],
          ),
          const CardFoot(TrainSettingsPage.rescreenFoot),
          const CardSectionLabel(TrainSettingsPage.coachLabel),
          DialCard(
            top: 0,
            children: <Widget>[
              if (!claude)
                const ClaudeNeedsEmailRow(label: TrainSettingsPage.healthLabel)
              else
                MergeSemantics(
                  child: CardRow(
                    label: TrainSettingsPage.healthLabel,
                    subtitle: TrainSettingsPage.healthSubtitle,
                    onTap: () =>
                        _shareHealth(profile, !profile.coachSeesHealth),
                    trailing: Switch.adaptive(
                      value: profile.coachSeesHealth,
                      activeTrackColor: Theme.of(context).colorScheme.primary,
                      onChanged: (bool on) => _shareHealth(profile, on),
                    ),
                  ),
                ),
            ],
          ),
          const CardFoot(TrainSettingsPage.coachFoot),
        ],
      ],
    );
  }
}

/// The safety questions answered again by someone who has a plan: the new
/// screening is saved over the old, every setting kept.
class TrainGatePage extends ConsumerStatefulWidget {
  const TrainGatePage({super.key, this.cleared = false});

  /// Opened from "A doctor has cleared me".
  final bool cleared;

  static const String title = 'Safety questions';

  static Future<void> open(BuildContext context, {bool cleared = false}) =>
      Navigator.of(context).push(
        DialPageRoute<void>(builder: (_) => TrainGatePage(cleared: cleared)),
      );

  @override
  ConsumerState<TrainGatePage> createState() => _TrainGatePageState();
}

class _TrainGatePageState extends ConsumerState<TrainGatePage> {
  bool _saving = false;

  Future<void> _done(
    TrainingProfile profile,
    GateResult result, {
    required bool pacingNow,
    required bool returnConfirmed,
  }) async {
    if (_saving) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    setState(() => _saving = true);
    final bool saved = await saveTrainingProfile(
      ref,
      messenger,
      rescreened(
        profile,
        result,
        pacingNow: pacingNow,
        returnConfirmed: returnConfirmed,
        now: clock.now(),
      ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    final TrainingProfile? profile = ref.watch(trainingProfileProvider).value;
    // Pacing that the check-ins chose (feeling worse the day after a
    // session), now or kept by an earlier re-screen, was seen, so a clear set
    // of answers alone does not end it; pacing the answers chose ends with
    // answers that no longer pace.
    final bool pacingNow =
        (profile?.pacingSeen ?? false) ||
        (profile?.gate != GateOutcome.pacing &&
            ref.watch(trainStateProvider).value?.track == Track.pacing);
    return DialPage(
      title: TrainGatePage.title,
      children: <Widget>[
        const SizedBox(height: DialSpace.xl),
        if (profile != null)
          TrainGate(
            cleared: widget.cleared,
            pacingNow: pacingNow,
            onNotCleared: () => Navigator.of(context).pop(),
            onDone: (GateResult result, {required bool returnConfirmed}) =>
                _done(
                  profile,
                  result,
                  pacingNow: pacingNow,
                  returnConfirmed: returnConfirmed,
                ),
          ),
      ],
    );
  }
}
