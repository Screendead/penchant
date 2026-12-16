import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/reminder_settings.dart' show nudgeTimeLabel;
import 'package:tracker/train/body/weigh_in_notice.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart' show IntakeAnswer;
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/intake/intake_edits.dart';
import 'package:tracker/train/intake/intake_store.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/held_choices.dart';
import 'package:tracker/train/settings/settings_edits.dart';
import 'package:tracker/train/settings/settings_widgets.dart';
import 'package:tracker/train/train_setup.dart'
    show TrainSetupWords, askToNotifyFor;
import 'package:tracker/train/ui/train_settings_rows.dart';
import 'package:tracker/train/ui/train_ui.dart';

/// The intake's answer the session length is.
const String sessionMinutesId = 'schedule.minutes';

/// Session lengths offered, in minutes, within the intake's 10 to 180.
const List<int> sessionMinutes = <int>[
  10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60, 70, 75, 80, 90, //
  105, 120, 135, 150, 165, 180, //
];

/// Times of day offered: every quarter hour from 05:00 to 23:00, as minutes
/// from midnight, with [current] kept when it falls between them.
List<int> trainTimes(int current) =>
    <int>{for (int m = 5 * 60; m <= 23 * 60; m += 15) m, current}.toList()
      ..sort();

List<int> minutesWith(int? current) =>
    <int>{...sessionMinutes, ?current}.toList()..sort();

/// The days, the time and how long a session can be, with the reminder.
class TrainSchedulePage extends ConsumerStatefulWidget {
  const TrainSchedulePage({super.key});

  static const String title = 'Schedule';
  static const String eyebrow = 'Training';
  static const String timeLabel = 'Time';
  static const String lengthLabel = 'Length';
  static const String lengthUnit = 'min';
  static const String lengthFoot =
      'The longest a session can run, start to finish. Your coach fits '
      'sessions to it.';
  static const String lengthUnset =
      'Not set yet: your coach plans to the programme’s lengths.';
  static const String needDay = 'Keep at least one day.';
  static const String weighLabel = 'Weekly weigh-in';
  static const String weighDay = 'Day';
  static const String weighFoot =
      'A notification on this iPhone to step on the scale and log it. It '
      'never shows a number.';

  @override
  ConsumerState<TrainSchedulePage> createState() => _TrainSchedulePageState();
}

class _TrainSchedulePageState extends ConsumerState<TrainSchedulePage>
    with HeldChoices<TrainSchedulePage> {
  static const String _minutes = 'minutes';

  int? _storedMinutes() {
    final CoachState? coach = ref.read(intakeCoachStateProvider).value;
    return coach == null
        ? null
        : intakeNumber(coach.intake, sessionMinutesId)?.round();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(intakeCoachStateProvider, (_, _) => settleHeld());
    final TrainingProfile? p = ref.watch(trainingProfileProvider).value;
    final CoachState? coach = ref.watch(intakeCoachStateProvider).value;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (p == null) {
      return const TrainRoute(
        eyebrow: TrainSchedulePage.eyebrow,
        title: TrainSchedulePage.title,
        children: <Widget>[SettingsLoading()],
      );
    }
    final List<int> times = trainTimes(p.trainAtMinute);
    final int? minutes = shown(_minutes, _storedMinutes());
    final List<int> lengths = minutesWith(minutes);
    String timeWords(int m) =>
        nudgeTimeLabel(context, TimeOfDay(hour: m ~/ 60, minute: m % 60));
    return TrainRoute(
      eyebrow: TrainSchedulePage.eyebrow,
      title: TrainSchedulePage.title,
      children: <Widget>[
        const TrainSectionLabel(TrainSetupWords.daysLabel),
        TrainDayPicker(
          selected: p.weekdays,
          onToggle: (int day) {
            final Set<int> next = p.weekdays.contains(day)
                ? (<int>{...p.weekdays}..remove(day))
                : <int>{...p.weekdays, day};
            if (next.isEmpty) {
              messenger.showSnackBar(
                const SnackBar(content: Text(TrainSchedulePage.needDay)),
              );
              return;
            }
            saveProfileEdit(ref, messenger, withWeekdays(next));
          },
        ),
        const SettingsFoot(TrainSetupWords.daysFoot),
        settingsGap,
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: TrainRows(
            inset: 16,
            children: <Widget>[
              TrainStepperRow(
                label: TrainSchedulePage.timeLabel,
                values: <String>[for (final int m in times) timeWords(m)],
                index: times.indexOf(p.trainAtMinute),
                width: 196,
                onChanged: (int i) =>
                    saveProfileEdit(ref, messenger, withTrainAt(times[i])),
              ),
              TrainStepperRow(
                label: TrainSchedulePage.lengthLabel,
                detail: minutes == null ? 'Not set' : null,
                values: <String>[for (final int m in lengths) '$m'],
                unit: TrainSchedulePage.lengthUnit,
                index: lengths.indexOf(minutes ?? 45),
                onChanged: coach?.writable ?? true
                    ? (int i) => hold(
                        _minutes,
                        lengths[i],
                        () => saveCoachEdit(
                          ref,
                          messenger,
                          answerEdit(
                            sessionMinutesId,
                            IntakeAnswer(at: clock.now(), number: lengths[i]),
                          ),
                        ),
                        stored: _storedMinutes,
                      )
                    : null,
              ),
            ],
          ),
        ),
        SettingsFoot(
          minutes == null
              ? TrainSchedulePage.lengthUnset
              : TrainSchedulePage.lengthFoot,
        ),
        settingsGap,
        TrainCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: TrainSwitchRow(
            title: TrainSetupWords.notifyLabel,
            value: p.notify,
            onChanged: (bool on) async {
              if (on) await askToNotifyFor(ref, notify: true);
              await saveProfileEdit(ref, messenger, withNotify(on));
            },
          ),
        ),
        const SettingsFoot(TrainSetupWords.notifyFoot),
        if (defaultTargetPlatform == TargetPlatform.iOS) ...<Widget>[
          settingsGap,
          const _WeighInNoticeCard(),
          const SettingsFoot(TrainSchedulePage.weighFoot),
        ],
      ],
    );
  }
}

class _WeighInNoticeCard extends ConsumerWidget {
  const _WeighInNoticeCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final WeighInNoticeSetting? s = ref.watch(weighInNoticeProvider).value;
    if (s == null) return const SettingsLoading();
    final WeighInNotice notice = ref.read(weighInNoticeProvider.notifier);
    final List<int> times = trainTimes(s.minute);
    final DateFormat weekday = DateFormat.EEEE(formatLocale);
    return TrainCard(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: TrainRows(
        inset: 16,
        children: <Widget>[
          TrainSwitchRow(
            title: TrainSchedulePage.weighLabel,
            value: s.on,
            onChanged: (bool on) async {
              if (on) await askToNotifyFor(ref, notify: true);
              await notice.set(s.copyWith(on: on));
            },
          ),
          if (s.on) ...<Widget>[
            TrainStepperRow(
              label: TrainSchedulePage.weighDay,
              values: <String>[
                // 5 January 2026 is a Monday.
                for (int d = 0; d < 7; d++)
                  weekday.format(DateTime(2026, 1, 5 + d)),
              ],
              index: s.weekday - 1,
              width: 196,
              onChanged: (int i) => notice.set(s.copyWith(weekday: i + 1)),
            ),
            TrainStepperRow(
              label: TrainSchedulePage.timeLabel,
              values: <String>[
                for (final int m in times)
                  nudgeTimeLabel(
                    context,
                    TimeOfDay(hour: m ~/ 60, minute: m % 60),
                  ),
              ],
              index: times.indexOf(s.minute),
              width: 196,
              onChanged: (int i) => notice.set(s.copyWith(minute: times[i])),
            ),
          ],
        ],
      ),
    );
  }
}
