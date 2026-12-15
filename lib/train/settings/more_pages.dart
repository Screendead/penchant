import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/training.dart' show maxBodyKg, minBodyKg;
import 'package:tracker/design/tokens.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_sheet.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/body/weight_page.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart' show programmeWeeks;
import 'package:tracker/train/loads.dart' show weightNumber;
import 'package:tracker/train/settings/settings_edits.dart';
import 'package:tracker/train/settings/settings_widgets.dart';
import 'package:tracker/train/settings/train_settings_page.dart';
import 'package:tracker/train/train_actions.dart' show movedToWeek;
import 'package:tracker/train/train_setup.dart' show TrainSetupWords;
import 'package:tracker/train/train_watch.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/watch_workouts.dart';
import 'package:tracker/widgets/undo_bar.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

const String _eyebrow = 'Training';

/// Kilograms or pounds, for loads and body weight.
class TrainUnitsPage extends ConsumerWidget {
  const TrainUnitsPage({super.key});

  static const String title = 'Units';
  static const String weightsLabel = 'Weights';
  static const String kilograms = 'Kilograms';
  static const String pounds = 'Pounds';
  static const String foot =
      'Loads in the session player and the loads editor, and your weight. '
      'Everything is kept in kilograms, so switching changes nothing '
      'stored.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TrainingProfile? p = ref.watch(trainingProfileProvider).value;
    return TrainRoute(
      eyebrow: _eyebrow,
      title: title,
      children: p == null
          ? const <Widget>[SettingsLoading()]
          : <Widget>[
              const TrainSectionLabel(weightsLabel),
              TrainChoiceChips<bool>(
                options: const <(bool, String)>[
                  (false, kilograms),
                  (true, pounds),
                ],
                selected: <bool>{p.liftsInPounds},
                even: true,
                hue: TrainColors.of(context).accent,
                onTap: (bool on) => saveProfileEdit(
                  ref,
                  ScaffoldMessenger.of(context),
                  withPounds(on),
                ),
              ),
              const SettingsFoot(foot),
            ],
    );
  }
}

/// Whether a Watch workout can be started from here; null off iOS.
final FutureProvider<LiveAvailability?> liveAvailabilityProvider =
    FutureProvider.autoDispose<LiveAvailability?>((Ref ref) async {
      final LiveWorkout? live = ref.watch(liveWorkoutProvider);
      if (live == null) return null;
      try {
        return await live.availability();
      } catch (_) {
        return LiveAvailability.unsupported;
      }
    });

/// The Watch row's line on the settings page.
String watchSummary(
  LiveAvailability? live,
  TrainWatchState workoutApp,
  bool phone,
) {
  if (!phone) return 'Set up on your iPhone';
  return switch (live) {
    LiveAvailability.ready => 'Sessions can run on your Watch',
    LiveAvailability.noWatch => 'No Apple Watch paired',
    LiveAvailability.noApp => 'Penchant is not on your Watch yet',
    LiveAvailability.unsupported || null =>
      workoutApp.allowed
          ? 'Sessions are scheduled for the Workout app'
          : 'Not available',
  };
}

/// Penchant's own Watch app running sessions live, and the older hand-off
/// of each week to Apple's Workout app beside it as the fallback.
class TrainWatchPage extends ConsumerStatefulWidget {
  const TrainWatchPage({super.key});

  static const String title = 'Watch';
  static const String liveLabel = 'Run sessions on your Watch';
  static const String liveReady =
      'Start a session here or on your wrist: the Watch records it to Health '
      'and its heart rate shows here as it happens.';
  static const String liveAllowed =
      'Allowed. Sessions you start can run on your Watch.';
  static const String liveRefused =
      'Health did not allow it. Allow Penchant in the Health app, under '
      'Sharing, Apps.';
  static const String liveNoWatch =
      'No Apple Watch is paired with this iPhone.';
  static const String liveNoApp =
      'Install Penchant on your Watch from the Watch app on this iPhone.';
  static const String liveUnsupported =
      'This needs iOS 17 or later and the Health app.';
  static const String livePhone =
      'On your iPhone, sessions can run on your Apple Watch with live heart '
      'rate.';
  static const String allow = 'Allow';
  static const String checking = 'Checking for your Watch';
  static const String workoutAppLabel = 'Send the week to the Workout app';
  static const String workoutAppBody =
      'The fallback: each week’s sessions appear in Apple’s Workout app with '
      'their heart-rate targets, to start there when Penchant’s Watch app is '
      'not used.';
  static const String workoutAppOn = 'Allowed. Scheduling the coming week.';
  static const String workoutAppRefused =
      'Penchant is not allowed to add workouts. You can allow it in the '
      'Settings app.';
  static const String workoutAppUnavailable = 'This needs iOS 17 or later.';

  /// What the last scheduling of the coming week did, in plain words. It can
  /// say what this iPhone's scheduler holds, never what reached the Watch.
  static String scheduleWords(WatchSchedule schedule) {
    String sessions(int n) => n == 1 ? '1 session' : '$n sessions';
    return switch (schedule.outcome) {
      WatchScheduleOutcome.unsupported => workoutAppUnavailable,
      WatchScheduleOutcome.notAllowed => workoutAppRefused,
      WatchScheduleOutcome.failed =>
        'The coming week could not be scheduled. Penchant tries again when '
            'your plan changes.',
      WatchScheduleOutcome.scheduled when schedule.sent == 0 =>
        'Nothing to schedule in the coming week.',
      WatchScheduleOutcome.scheduled when schedule.complete =>
        'This iPhone has scheduled the coming week’s '
            '${sessions(schedule.sent)}. They appear in the Workout app on '
            'your Watch once it syncs.',
      WatchScheduleOutcome.scheduled => <String>[
        'Only ${schedule.held} of the coming week’s '
            '${sessions(schedule.sent)} are scheduled.',
        if (schedule.sent - schedule.built case final int n when n > 0)
          n == 1
              ? '1 is a kind the Workout app can’t run.'
              : '$n are kinds the Workout app can’t run.',
        if (schedule.wanted < schedule.built)
          'It takes ${schedule.wanted} at most.',
        if (schedule.wanted - schedule.held case final int n when n > 0)
          '${n == 1 ? '1 was' : '$n were'} not taken; Penchant tries again '
              'when your plan changes.',
      ].join(' '),
    };
  }

  @override
  ConsumerState<TrainWatchPage> createState() => _TrainWatchPageState();
}

class _TrainWatchPageState extends ConsumerState<TrainWatchPage> {
  // Null until the person has answered whether workouts may be shared.
  bool? _allowed;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    unawaited(_readAnswer());
  }

  Future<void> _readAnswer() async {
    final LiveWorkout? live = ref.read(liveWorkoutProvider);
    if (live == null) return;
    bool? answer;
    try {
      answer = await live.accessAnswer();
    } catch (_) {
      return;
    }
    if (mounted && _allowed == null && answer != null) {
      setState(() => _allowed = answer);
    }
  }

  Future<void> _allowLive(LiveWorkout live) async {
    setState(() => _asking = true);
    bool allowed;
    try {
      allowed = await live.requestAccess();
    } catch (_) {
      allowed = false;
    }
    if (mounted) {
      setState(() {
        _asking = false;
        _allowed = allowed;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final LiveWorkout? live = ref.watch(liveWorkoutProvider);
    final AsyncValue<LiveAvailability?> availability = ref.watch(
      liveAvailabilityProvider,
    );
    final TrainWatchState workoutApp = ref.watch(trainWatchProvider);
    final TrainColors train = TrainColors.of(context);
    final String liveWords = live == null
        ? TrainWatchPage.livePhone
        : switch (availability.value) {
            _ when availability.isLoading => TrainWatchPage.checking,
            LiveAvailability.ready => switch (_allowed) {
              true => TrainWatchPage.liveAllowed,
              false => TrainWatchPage.liveRefused,
              null => TrainWatchPage.liveReady,
            },
            LiveAvailability.noWatch => TrainWatchPage.liveNoWatch,
            LiveAvailability.noApp => TrainWatchPage.liveNoApp,
            LiveAvailability.unsupported ||
            null => TrainWatchPage.liveUnsupported,
          };
    final bool ready = availability.value == LiveAvailability.ready;
    return TrainRoute(
      eyebrow: _eyebrow,
      title: TrainWatchPage.title,
      children: <Widget>[
        TrainCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  if (ready && _allowed != false) ...<Widget>[
                    TrainLiveDot(hue: train.accent),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text(
                      TrainWatchPage.liveLabel,
                      style: DialTypeScale.label.copyWith(
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(liveWords, style: DialTypeScale.bodyS),
              if (live != null && ready && _allowed != true) ...<Widget>[
                const SizedBox(height: DialSpace.m),
                TrainButton(
                  label: TrainWatchPage.allow,
                  kind: TrainButtonKind.outline,
                  onPressed: _asking ? null : () => _allowLive(live),
                ),
              ],
            ],
          ),
        ),
        if (live != null) ...<Widget>[
          settingsGap,
          TrainCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  TrainWatchPage.workoutAppLabel,
                  style: DialTypeScale.label.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(TrainWatchPage.workoutAppBody, style: DialTypeScale.bodyS),
                const SizedBox(height: DialSpace.s),
                if (!workoutApp.available)
                  const SettingsFoot(TrainWatchPage.workoutAppUnavailable)
                else if (workoutApp.schedule case final WatchSchedule done
                    when workoutApp.allowed)
                  SettingsFoot(TrainWatchPage.scheduleWords(done))
                else if (workoutApp.allowed)
                  const SettingsFoot(TrainWatchPage.workoutAppOn)
                else if (workoutApp.asked)
                  const SettingsFoot(TrainWatchPage.workoutAppRefused)
                else ...<Widget>[
                  const SizedBox(height: DialSpace.s),
                  TrainButton(
                    label: TrainWatchPage.allow,
                    kind: TrainButtonKind.outline,
                    onPressed: () =>
                        ref.read(trainWatchProvider.notifier).ask(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Year of birth and weight, typed; saved together with the pinned button.
/// The weight shown is the latest weigh-in, else the profile's number; a
/// changed one is saved as a new weigh-in, and the profile's number is kept
/// as it was.
class TrainAboutPage extends ConsumerStatefulWidget {
  const TrainAboutPage({super.key});

  static const String title = 'About you';
  static const String save = 'Save';
  static const String weightFoot =
      'Your year of birth sets your heart-rate targets. Your weight is your '
      'latest weigh-in; a new one here is saved as a weigh-in today, and '
      'sets the protein guide. Both are sealed in your journal.';
  static const String allWeighIns = 'Every weigh-in';
  static String weightError(bool pounds) =>
      pounds ? 'Enter your weight in pounds.' : TrainSetupWords.weightError;

  @override
  ConsumerState<TrainAboutPage> createState() => _TrainAboutPageState();
}

class _TrainAboutPageState extends ConsumerState<TrainAboutPage> {
  late final TrainingProfile? _initial = ref
      .read(trainingProfileProvider)
      .value;
  late final bool _pounds = _initial?.liftsInPounds ?? false;
  late final TextEditingController _year = TextEditingController(
    text: _initial == null ? '' : '${_initial.birthYear}',
  );
  double? _shownKg;
  final TextEditingController _weight = TextEditingController();
  bool _typed = false;
  bool _saving = false;

  // The latest weigh-in may arrive after the page opens; it fills the field
  // until something is typed there.
  @override
  void initState() {
    super.initState();
    ref.listenManual<double?>(bodyKgProvider, (_, double? kg) {
      if (_typed) return;
      _shownKg = kg;
      // The controller tells the field; the Save button reads it on build.
      _weight.text = switch (kg) {
        null => '',
        final double kg =>
          _pounds
              ? weightNumber((kg / kgPerPound).roundToDouble())
              : weightNumber(kg),
      };
      if (_listening) setState(() {});
    }, fireImmediately: true);
    _listening = true;
  }

  bool _listening = false;

  @override
  void dispose() {
    _year.dispose();
    _weight.dispose();
    super.dispose();
  }

  int? get _birthYear => birthYearIn(_year.text);

  double? get _bodyKg {
    final double? shown = double.tryParse(
      _weight.text.trim().replaceAll(',', '.'),
    );
    if (shown == null) return null;
    final double kg = _pounds ? shown * kgPerPound : shown;
    return kg >= minBodyKg && kg <= maxBodyKg
        ? (kg * 10).roundToDouble() / 10
        : null;
  }

  bool get _weightOk => _weight.text.trim().isEmpty || _bodyKg != null;

  Future<void> _save() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final NavigatorState navigator = Navigator.of(context);
    setState(() => _saving = true);
    // An unchanged weight is no new weigh-in; the profile's own number is
    // never rewritten.
    final double? kg = _bodyKg;
    final double? shown = _shownKg;
    final bool same =
        kg == null ||
        (shown != null &&
            (_pounds
                ? (shown / kgPerPound).round() == (kg / kgPerPound).round()
                : (shown - kg).abs() < 0.05));
    bool saved = await saveProfileEdit(
      ref,
      messenger,
      withAbout(_birthYear!, _initial?.bodyKg),
    );
    if (saved && !same) saved = await _weighIn(messenger, kg);
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved) navigator.pop();
  }

  Future<bool> _weighIn(ScaffoldMessengerState messenger, double kg) async {
    final String? uid = ref.read(userProvider).value?.uid;
    if (uid == null) return false;
    final WeighInStore store = ref.read(weighInStoreProvider);
    final DateTime now = clock.now();
    final WeighInWrite change = WeighInWrite(
      store.newId(),
      createdAt: now,
      creates: true,
      entry: WeighIn(
        at: DateTime(now.year, now.month, now.day, now.hour, now.minute),
        kg: kg,
        via: WeighInVia.settings,
      ),
    );
    try {
      final SentWrite sent = await store.write(uid, change);
      unawaited(
        settleWeighIn(ref.read(rejectedWritesProvider.notifier), sent, change),
      );
      return true;
    } on CoachStateRefused {
      showUndoBar(messenger, const TextSpan(text: WeighInWords.noKey));
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool yearBad = _year.text.trim().length == 4 && _birthYear == null;
    final bool ready = _birthYear != null && _weightOk && _initial != null;
    return TrainRoute(
      eyebrow: _eyebrow,
      title: TrainAboutPage.title,
      pinned: TrainButton(
        label: TrainAboutPage.save,
        large: true,
        onPressed: ready && !_saving ? _save : null,
      ),
      children: <Widget>[
        TextField(
          controller: _year,
          keyboardType: TextInputType.number,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4),
          ],
          decoration: InputDecoration(
            labelText: TrainSetupWords.yearLabel,
            hintText: '1990',
            errorText: yearBad ? TrainSetupWords.yearError : null,
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: DialSpace.l),
        TextField(
          controller: _weight,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.allow(RegExp('[0-9.,]')),
            LengthLimitingTextInputFormatter(5),
          ],
          decoration: InputDecoration(
            labelText: TrainSetupWords.weightLabel,
            hintText: 'Optional',
            suffixText: _pounds ? 'lb' : 'kg',
            errorText: _weightOk ? null : TrainAboutPage.weightError(_pounds),
          ),
          onChanged: (_) => setState(() => _typed = true),
        ),
        const SettingsFoot(TrainAboutPage.weightFoot),
        const SizedBox(height: DialSpace.s),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TrainButton(
            label: TrainAboutPage.allWeighIns,
            kind: TrainButtonKind.quiet,
            expand: false,
            flush: true,
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                settings: const RouteSettings(name: WeightPage.route),
                builder: (_) => WeightPage(today: ref.read(todayProvider)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A year of birth worth a heart-rate estimate: 13 to 110 years ago.
int? birthYearIn(String text) {
  final int? year = int.tryParse(text.trim());
  final int now = clock.now().year;
  return year != null && year >= now - 110 && year <= now - 13 ? year : null;
}

/// Which week of the programme the plan is on, and moving it.
class TrainProgrammePage extends ConsumerStatefulWidget {
  const TrainProgrammePage({super.key});

  static const String weekLabel = 'Week';
  static String moveTo(int week) => 'Move to week $week';
  static const String here = 'You are on this week';

  @override
  ConsumerState<TrainProgrammePage> createState() => _TrainProgrammePageState();
}

class _TrainProgrammePageState extends ConsumerState<TrainProgrammePage> {
  int? _week;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final int? current = ref.watch(trainStateProvider).value?.week;
    final int weeks = programmeWeeks();
    final int week = (_week ?? current ?? 1).clamp(1, weeks);
    return TrainRoute(
      eyebrow: _eyebrow,
      title: TrainSettingsPage.programmeTitle,
      pinned: TrainButton(
        label: week == current
            ? TrainProgrammePage.here
            : TrainProgrammePage.moveTo(week),
        large: true,
        onPressed: current == null || week == current || _saving
            ? null
            : () async {
                final ScaffoldMessengerState messenger = ScaffoldMessenger.of(
                  context,
                );
                setState(() => _saving = true);
                await saveProfileEdit(
                  ref,
                  messenger,
                  (TrainingProfile p) => movedToWeek(p, week, clock.now()),
                );
                if (mounted) setState(() => _saving = false);
              },
      ),
      children: current == null
          ? const <Widget>[SettingsLoading()]
          : <Widget>[
              const TrainSectionLabel(TrainSettingsPage.weekLabel),
              TrainCard(
                child: TrainSnapStepper(
                  label: TrainProgrammePage.weekLabel,
                  values: <String>[for (int w = 1; w <= weeks; w++) '$w'],
                  index: week - 1,
                  unit: 'of $weeks',
                  onChanged: (int i) => setState(() => _week = i + 1),
                ),
              ),
              const SettingsFoot(TrainSettingsPage.weekFoot),
            ],
    );
  }
}
