import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/reminder_settings.dart' show nudgeTimeLabel;
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart' show IntakeAnswer;
import 'package:tracker/train/intake/intake_edits.dart';
import 'package:tracker/train/intake/intake_store.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/loads_draft.dart';
import 'package:tracker/train/settings/loads_editor_page.dart';
import 'package:tracker/train/settings/more_pages.dart' show birthYearIn;
import 'package:tracker/train/settings/schedule_page.dart';
import 'package:tracker/train/settings/settings_edits.dart';
import 'package:tracker/train/settings/settings_widgets.dart';
import 'package:tracker/train/settings/train_settings_page.dart';
import 'package:tracker/train/ui/train_settings_rows.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/widgets/placement.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/settle_write.dart';
import 'package:tracker/writes/tracker_writes.dart';

export 'package:tracker/train/settings/train_settings_page.dart'
    show TrainSettingsPage;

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
    this.kit,
    this.liftsInPounds = false,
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

  /// First run only: the loads set up then. Settings save the kit's loads
  /// on their own, so [applyTo] keeps the profile's.
  final KitLoads? kit;

  /// First run only, as [kit].
  final bool liftsInPounds;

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
    liftsInPounds: liftsInPounds,
    kit: kit == null || kit!.isEmpty ? null : kit,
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
    buying: base.buying,
    foodBudget: base.foodBudget,
    supermarket: base.supermarket,
    householdName: base.householdName,
    householdShares: base.householdShares,
    householdShareSeen: base.householdShareSeen,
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

/// What the settings and first run say about each setting.
abstract final class TrainSetupWords {
  static const String yearLabel = 'Year of birth';
  static const String weightLabel = 'Weight';
  static const String aboutFoot =
      'Your year of birth sets your heart-rate targets. Your weight sets the '
      'protein guide, and can be left out. Both are sealed in your journal.';
  static const String daysLabel = 'Training days';
  static const String daysFoot =
      'Your sessions fall on these days, and a full week borrows a free one. '
      'The two gentlest starting weeks are a little every day instead.';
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
}

/// Asks for notification permission when [settings] wants notifications:
/// nothing else in Train does.
Future<void> askToNotify(WidgetRef ref, TrainSettings settings) =>
    askToNotifyFor(ref, notify: settings.notify);

/// As [askToNotify], for a switch turned on in settings.
Future<void> askToNotifyFor(WidgetRef ref, {required bool notify}) async {
  if (!notify) return;
  try {
    await ref.read(nudgeSchedulerProvider).requestPermission();
  } catch (e, stack) {
    reportError(e, stack, context: 'while asking to notify for Train');
  }
}

enum _Step { born, kit, loads, cardio, days, when, start, coach }

/// Train for someone new: a question a screen (year of birth, where and with
/// what, the loads, cardio, days, time and length, the starting point, and
/// whether the coach runs the plan), then one save. The profile's arrival
/// is what moves Train on to Today; [onDone] is told too. Every answer but
/// the year has a default, so only the year holds a step: the heart-rate
/// targets need it.
class TrainFirstRun extends ConsumerStatefulWidget {
  const TrainFirstRun({super.key, this.onDone});

  final VoidCallback? onDone;

  static const String eyebrow = 'Set up Train';
  static String stepOf(int step, int of) => 'Step $step of $of';
  static const String next = 'Continue';
  static const String start = 'Start training';
  static const String later = 'I’ll set this later';

  static const String bornTitle = 'What year were you born?';
  static const String bornFoot =
      'It sets your heart-rate targets, and is sealed in your journal like '
      'everything else here.';

  static const String kitTitle = 'Where do you train, and with what?';
  static const String whereLabel = 'Where';
  static const String home = 'Home';
  static const String gym = 'A gym';
  static const String haveLabel = 'What you have';

  static const String loadsTitle = 'What weights do you have?';
  static const String loadsBody =
      'Set them once and the session player offers only loads you can make, '
      'without typing. Skipped, any load goes.';
  static const String unitLabel = 'Weights in';
  static const String kilograms = 'Kilograms';
  static const String pounds = 'Pounds';
  static const String set = 'Set';
  static const String edit = 'Edit';
  static const String anyLoad = 'Any load';

  static const String cardioTitle = 'What do you do for cardio?';

  static const String daysTitle = 'Which days can you train?';

  static const String whenTitle = 'When, and for how long?';
  static const String timeLabel = 'Time';
  static const String lengthLabel = 'Length';
  static const String lengthNotSet = 'Leave it, or say the most you have';

  static const String startTitle = placementQuestion;

  static const String coachTitle = 'Should your coach run your plan?';
  static const String coachYes = 'Yes, let the coach run it';
  static const String coachYesDetail =
      'It writes your weeks and moves sessions as life happens.';
  static const String coachNo = 'Not now';
  static const String coachNoDetail =
      'Follow the programme. The coach answers when you ask, and can take '
      'over later in settings.';

  @override
  ConsumerState<TrainFirstRun> createState() => _TrainFirstRunState();
}

class _TrainFirstRunState extends ConsumerState<TrainFirstRun> {
  _Step _step = _Step.born;
  int _direction = 1;
  bool _saving = false;

  // Only the model's defaults are read from it.
  static final TrainingProfile _defaults = TrainingProfile(
    weekSetAt: DateTime(0),
    startedOn: DateTime(0),
    birthYear: 0,
  );

  final TextEditingController _year = TextEditingController();
  bool _gym = false;
  Set<Equipment> _kit = <Equipment>{..._defaults.equipment};
  KitLoads _loads = const KitLoads();
  bool _pounds = false;
  CardioActivity _cardio = _defaults.cardio;
  Set<int> _days = <int>{..._defaults.weekdays};
  int _minute = _defaults.trainAtMinute;
  int? _length;
  bool _notify = _defaults.notify;
  int? _startWeek;
  bool _runsPlan = false;

  @override
  void dispose() {
    _year.dispose();
    super.dispose();
  }

  bool get _askCoach {
    final CoachState? coach = ref.watch(intakeCoachStateProvider).value;
    return ref.watch(claudeAllowedProvider) && (coach?.writable ?? true);
  }

  List<_Step> get _steps => <_Step>[
    _Step.born,
    _Step.kit,
    if (_kit.any(takesLoads)) _Step.loads,
    _Step.cardio,
    _Step.days,
    _Step.when,
    _Step.start,
    if (_askCoach) _Step.coach,
  ];

  // Only the year holds a step: the heart-rate targets need it. Days left
  // empty, or no starting point picked, save as the defaults.
  bool get _ready => _step != _Step.born || birthYearIn(_year.text) != null;

  void _go(int by) {
    final List<_Step> steps = _steps;
    final int at = steps.indexOf(_step) + by;
    if (at < 0) {
      Navigator.of(context).maybePop();
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    if (at >= steps.length) {
      _finish();
      return;
    }
    setState(() {
      _direction = by;
      _step = steps[at];
    });
  }

  Future<void> _finish() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final TrainSettings settings = TrainSettings(
      birthYear: birthYearIn(_year.text)!,
      bodyKg: null,
      trainAtMinute: _minute,
      weekdays: _days.isEmpty ? _defaults.weekdays : _days,
      equipment: <Equipment>{..._kit, if (_gym) Equipment.gym},
      cardio: _cardio,
      notify: _notify,
      startWeek: _startWeek,
      kit: _loads,
      liftsInPounds: _pounds,
    );
    // The profile's arrival replaces this page, so nothing after the save
    // may read through its ref.
    final IntakeStore coach = ref.read(intakeStoreProvider);
    final VoidCallback? done = widget.onDone;
    setState(() => _saving = true);
    await askToNotify(ref, settings);
    final bool saved = await saveTrainingProfile(
      ref,
      messenger,
      settings.first(clock.now()),
    );
    if (saved) {
      final DateTime now = clock.now();
      if (_length case final int minutes) {
        await saveCoachEditTo(
          coach,
          messenger,
          answerEdit(sessionMinutesId, IntakeAnswer(at: now, number: minutes)),
        );
      }
      if (_runsPlan) {
        await saveCoachEditTo(coach, messenger, runsPlanEdit(true, now));
      }
      done?.call();
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _editLoads(Equipment kit) => pushSettings<void>(
    context,
    LoadsEditorPage(
      kit: kit,
      initial: rackOf(_loads, kit),
      pounds: _pounds,
      onDone: (Rack? rack) =>
          setState(() => _loads = withRack(_loads, kit, rack)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final List<_Step> steps = _steps;
    final int at = steps.indexOf(_step);
    final bool last = at == steps.length - 1;
    final TrainColors train = TrainColors.of(context);
    final bool still = trainStill(context);
    // Android's back and Escape step back as the arrow does. Past the first
    // step the route will not pop, so iOS's edge swipe is off there.
    return PopScope(
      canPop: at == 0 && !_saving,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop && !_saving) _go(-1);
      },
      child: AnimatedSwitcher(
        duration: trainDuration(context, TrainMotion.stepChange),
        switchInCurve: DialMotion.enter,
        switchOutCurve: DialMotion.exit,
        transitionBuilder: (Widget child, Animation<double> a) {
          if (still) return FadeTransition(opacity: a, child: child);
          final bool entering = child.key == ValueKey<_Step>(_step);
          return FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: Offset((entering ? 0.08 : -0.08) * _direction, 0),
                end: Offset.zero,
              ).animate(a),
              child: child,
            ),
          );
        },
        child: KeyedSubtree(
          key: ValueKey<_Step>(_step),
          child: TrainRoute(
            eyebrow: TrainFirstRun.stepOf(at + 1, steps.length),
            title: _title,
            onBack: _saving ? () {} : () => _go(-1),
            trailing: SizedBox(
              width: 120,
              child: TrainMeter(
                value: (at + 1) / steps.length,
                divisions: steps.length,
                hue: train.accent,
                height: 6,
                semanticsLabel: TrainFirstRun.eyebrow,
              ),
            ),
            pinned: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TrainButton(
                  label: last ? TrainFirstRun.start : TrainFirstRun.next,
                  large: true,
                  hue: last ? train.accent : null,
                  onPressed: _ready && !_saving ? () => _go(1) : null,
                ),
                if (_step == _Step.loads)
                  TrainButton(
                    label: TrainFirstRun.later,
                    kind: TrainButtonKind.quiet,
                    onPressed: () {
                      setState(() => _loads = const KitLoads());
                      _go(1);
                    },
                  ),
              ],
            ),
            children: _body(context, train),
          ),
        ),
      ),
    );
  }

  String get _title => switch (_step) {
    _Step.born => TrainFirstRun.bornTitle,
    _Step.kit => TrainFirstRun.kitTitle,
    _Step.loads => TrainFirstRun.loadsTitle,
    _Step.cardio => TrainFirstRun.cardioTitle,
    _Step.days => TrainFirstRun.daysTitle,
    _Step.when => TrainFirstRun.whenTitle,
    _Step.start => TrainFirstRun.startTitle,
    _Step.coach => TrainFirstRun.coachTitle,
  };

  List<Widget> _body(BuildContext context, TrainColors train) =>
      switch (_step) {
        _Step.born => <Widget>[
          TextField(
            controller: _year,
            autofocus: true,
            keyboardType: TextInputType.number,
            textAlign: TextAlign.center,
            style: TrainTypeScale.numeralL.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(4),
            ],
            decoration: InputDecoration(
              labelText: TrainSetupWords.yearLabel,
              hintText: '1990',
              errorText:
                  _year.text.length == 4 && birthYearIn(_year.text) == null
                  ? TrainSetupWords.yearError
                  : null,
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (_ready) _go(1);
            },
          ),
          const SettingsFoot(TrainFirstRun.bornFoot),
        ],
        _Step.kit => <Widget>[
          const TrainSectionLabel(TrainFirstRun.whereLabel),
          TrainChoiceChips<bool>(
            options: const <(bool, String)>[
              (false, TrainFirstRun.home),
              (true, TrainFirstRun.gym),
            ],
            selected: <bool>{_gym},
            even: true,
            hue: train.accent,
            onTap: (bool gym) => setState(() => _gym = gym),
          ),
          const SizedBox(height: DialSpace.xl),
          const TrainSectionLabel(TrainFirstRun.haveLabel),
          TrainCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TrainRows(
              inset: 16,
              children: <Widget>[
                for (final Equipment e in Equipment.values)
                  if (e != Equipment.gym)
                    TrainPickRow(
                      title: kitWord(e),
                      picked: _kit.contains(e),
                      onTap: () => setState(() {
                        _kit = _kit.contains(e)
                            ? (<Equipment>{..._kit}..remove(e))
                            : <Equipment>{..._kit, e};
                      }),
                    ),
              ],
            ),
          ),
          const SettingsFoot(TrainSetupWords.kitFoot),
        ],
        _Step.loads => <Widget>[
          Text(
            TrainFirstRun.loadsBody,
            style: DialTypeScale.body.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: DialSpace.l),
          const TrainSectionLabel(TrainFirstRun.unitLabel),
          TrainChoiceChips<bool>(
            options: const <(bool, String)>[
              (false, TrainFirstRun.kilograms),
              (true, TrainFirstRun.pounds),
            ],
            selected: <bool>{_pounds},
            even: true,
            hue: train.accent,
            onTap: (bool pounds) => setState(() => _pounds = pounds),
          ),
          const SizedBox(height: DialSpace.xl),
          TrainCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TrainRows(
              children: <Widget>[
                for (final Equipment e in Equipment.values)
                  if (takesLoads(e) && _kit.contains(e))
                    TrainInboxRow(
                      icon: const TrainIcon(TrainGlyph.dumbbell),
                      hue: train.accent,
                      title: kitWord(e),
                      detail:
                          rackSummary(rackOf(_loads, e), e, pounds: _pounds) ??
                          TrainFirstRun.anyLoad,
                      action: rackOf(_loads, e) == null
                          ? TrainFirstRun.set
                          : TrainFirstRun.edit,
                      onTap: () => _editLoads(e),
                    ),
              ],
            ),
          ),
        ],
        _Step.cardio => <Widget>[
          TrainChoiceChips<CardioActivity>(
            options: <(CardioActivity, String)>[
              for (final CardioActivity c in CardioActivity.values)
                (c, cardioWord(c)),
            ],
            selected: <CardioActivity>{_cardio},
            hue: train.accent,
            onTap: (CardioActivity c) => setState(() => _cardio = c),
          ),
          const SettingsFoot(TrainSetupWords.cardioFoot),
        ],
        _Step.days => <Widget>[
          TrainDayPicker(
            selected: _days,
            onToggle: (int day) => setState(() {
              _days = _days.contains(day)
                  ? (<int>{..._days}..remove(day))
                  : <int>{..._days, day};
            }),
          ),
          const SettingsFoot(TrainSetupWords.daysFoot),
        ],
        _Step.when => _when(context),
        _Step.start => <Widget>[
          TrainCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TrainRows(
              inset: 16,
              children: <Widget>[
                for (final placement in placementChoices)
                  TrainPickRow(
                    title: placement.label,
                    detail: placement.detail,
                    exclusive: true,
                    picked: _startWeek == placement.value,
                    onTap: () => setState(() => _startWeek = placement.value),
                  ),
              ],
            ),
          ),
          const SettingsFoot(placementFoot),
        ],
        _Step.coach => <Widget>[
          TrainCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: TrainRows(
              inset: 16,
              children: <Widget>[
                TrainPickRow(
                  title: TrainFirstRun.coachYes,
                  detail: TrainFirstRun.coachYesDetail,
                  exclusive: true,
                  picked: _runsPlan,
                  onTap: () => setState(() => _runsPlan = true),
                ),
                TrainPickRow(
                  title: TrainFirstRun.coachNo,
                  detail: TrainFirstRun.coachNoDetail,
                  exclusive: true,
                  picked: !_runsPlan,
                  onTap: () => setState(() => _runsPlan = false),
                ),
              ],
            ),
          ),
          const SettingsFoot(TrainSettingsPage.runsPlanFoot),
        ],
      };

  List<Widget> _when(BuildContext context) {
    final List<int> times = trainTimes(_minute);
    final List<int> lengths = minutesWith(_length);
    return <Widget>[
      TrainCard(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: TrainRows(
          inset: 16,
          children: <Widget>[
            TrainStepperRow(
              label: TrainFirstRun.timeLabel,
              values: <String>[
                for (final int m in times)
                  nudgeTimeLabel(
                    context,
                    TimeOfDay(hour: m ~/ 60, minute: m % 60),
                  ),
              ],
              index: times.indexOf(_minute),
              width: 196,
              onChanged: (int i) => setState(() => _minute = times[i]),
            ),
            TrainStepperRow(
              label: TrainFirstRun.lengthLabel,
              detail: _length == null ? TrainFirstRun.lengthNotSet : null,
              values: <String>[for (final int m in lengths) '$m'],
              unit: TrainSchedulePage.lengthUnit,
              index: lengths.indexOf(_length ?? 45),
              onChanged: (int i) => setState(() => _length = lengths[i]),
            ),
          ],
        ),
      ),
      const SettingsFoot(TrainSchedulePage.lengthFoot),
      const SizedBox(height: DialSpace.xl),
      TrainCard(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: TrainSwitchRow(
          title: TrainSetupWords.notifyLabel,
          value: _notify,
          onChanged: (bool on) => setState(() => _notify = on),
        ),
      ),
      const SettingsFoot(TrainSetupWords.notifyFoot),
    ];
  }
}
