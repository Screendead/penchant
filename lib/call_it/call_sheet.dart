import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/call_it/call_it_providers.dart';
import 'package:tracker/call_it/call_scoring.dart';
import 'package:tracker/call_it/calls.dart';
import 'package:tracker/call_it/range_control.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/widgets/amount_sheet_frame.dart';
import 'package:tracker/widgets/bead_painter.dart';

abstract final class CallSheetWords {
  static const String title = 'Your call for this week';
  static const String done = 'Done';
  static const String skip = 'Skip';
  static const String include = 'Include';
  static const String skipped = 'Skipped this week';
  static const String kept = 'Kept sealed on this iPhone.';
  static const String how =
      'Drag the dot to your best guess and the ends to a range you’re fairly '
      'sure of. It starts at your usual week.';
  static const String notSaved =
      'Your call couldn’t be saved. Try again in a moment.';

  static String locks(DateTime week, DateTime today) {
    final DateFormat day = DateFormat.MMMd(formatLocale);
    final String span =
        '${day.format(week)} to ${day.format(addDays(week, 6))}';
    return today == week
        ? '$span. Locks tonight at midnight.'
        : '$span. Locked.';
  }

  static String usual(num mid, String Function(num) label) =>
      'Usually about ${label(mid)} a week';

  static String range(CallRange r, String Function(num) label) =>
      '${formatCount(r.lo)} to ${label(r.hi)}, guess ${formatCount(r.mid)}';
}

Future<void> showCallSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => const CallSheet(),
);

class CallSheet extends ConsumerStatefulWidget {
  const CallSheet({super.key});

  @override
  ConsumerState<CallSheet> createState() => _CallSheetState();
}

class _CallSheetState extends ConsumerState<CallSheet> {
  final Map<String, CallRange> _ranges = <String, CallRange>{};
  // Fixed when the sheet opens, so the track never rescales under a drag.
  final Map<String, ({num max, num step})> _scales =
      <String, ({num max, num step})>{};
  final Set<String> _skipped = <String>{};
  bool _busy = false;
  bool _failed = false;

  static num stepFor(num top) => top <= 30 ? 1 : (top <= 150 ? 5 : 10);

  static ({num max, num step}) scale(List<num> recent, num hi) {
    final num most = recent.fold<num>(hi, max);
    final num raw = max(10, most * 1.6);
    final num step = stepFor(raw);
    final num top = (raw / (step * 5)).ceil() * step * 5;
    return (max: top, step: step);
  }

  Future<void> _done(CallHistory history) async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    final NavigatorState navigator = Navigator.of(context);
    try {
      await ref
          .read(callsProvider.notifier)
          .put(
            WeekCall(
              weekStart: history.week,
              madeAt: clock.now(),
              items: <CallItem>[
                for (final CallSubject s in history.listed)
                  if (!_skipped.contains(s.id))
                    if (_ranges[s.id] case final CallRange r)
                      CallItem(id: s.id, lo: r.lo, mid: r.mid, hi: r.hi),
              ],
            ),
          );
      navigator.pop();
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final CallHistory? history = ref.watch(callHistoryProvider).value;
    final List<WeekCall> calls =
        ref.watch(callsProvider).value ?? const <WeekCall>[];
    if (history == null) return const SizedBox.shrink();
    final WeekCall? existing = calls
        .where((WeekCall c) => c.weekStart == history.week)
        .firstOrNull;
    final bool open = callOpen(history.week, clock.now());
    for (final CallSubject s in history.listed) {
      if (_ranges.containsKey(s.id)) continue;
      final CallItem? was = existing?.item(s.id);
      if (existing != null && was == null) _skipped.add(s.id);
      final List<num> recent = history.recent(s.id);
      final ({num max, num step}) scale = _scales[s.id] = _CallSheetState.scale(
        recent,
        was?.hi ?? 0,
      );
      _ranges[s.id] = was != null
          ? (lo: was.lo, mid: was.mid, hi: was.hi)
          : suggestedCall(recent, step: scale.step);
    }
    final bool any = history.listed.any(
      (CallSubject s) => !_skipped.contains(s.id),
    );
    return AmountSheetFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    CallSheetWords.title,
                    style: DialTypeScale.displayM.copyWith(
                      fontSize: 20,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ),
              SheetCloseButton(
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
          const SizedBox(height: DialSpace.xxs),
          Text(
            CallSheetWords.locks(history.week, startOfDay(clock.now())),
            style: DialTypeScale.bodyS.copyWith(color: colors.muted),
          ),
          const SizedBox(height: DialSpace.xs),
          Text(
            CallSheetWords.how,
            style: DialTypeScale.body.copyWith(color: scheme.onSurface),
          ),
          for (final CallSubject s in history.listed)
            _CallItemEditor(
              key: ValueKey<String>('call-${s.id}'),
              subject: s,
              recent: history.recent(s.id),
              scale: _scales[s.id]!,
              range: _ranges[s.id]!,
              skipped: _skipped.contains(s.id),
              enabled: open && !_busy,
              onChanged: (CallRange r) => setState(() => _ranges[s.id] = r),
              onSkip: (bool skip) => setState(
                () => skip ? _skipped.add(s.id) : _skipped.remove(s.id),
              ),
            ),
          const SizedBox(height: DialSpace.l),
          if (_failed) ...<Widget>[
            Text(
              CallSheetWords.notSaved,
              style: DialTypeScale.body.copyWith(color: scheme.error),
            ),
            const SizedBox(height: DialSpace.xs),
          ],
          FilledButton(
            onPressed: open && any && !_busy ? () => _done(history) : null,
            child: const Text(CallSheetWords.done),
          ),
          const SizedBox(height: DialSpace.s),
          Text(
            CallSheetWords.kept,
            textAlign: TextAlign.center,
            style: DialTypeScale.bodyS.copyWith(color: colors.muted),
          ),
        ],
      ),
    );
  }
}

class _CallItemEditor extends StatelessWidget {
  const _CallItemEditor({
    super.key,
    required this.subject,
    required this.recent,
    required this.scale,
    required this.range,
    required this.skipped,
    required this.enabled,
    required this.onChanged,
    required this.onSkip,
  });

  final CallSubject subject;
  final List<num> recent;
  final ({num max, num step}) scale;
  final CallRange range;
  final bool skipped;
  final bool enabled;
  final ValueChanged<CallRange> onChanged;
  final ValueChanged<bool> onSkip;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final Color colour = subject.mark == null
        ? scheme.onSurface
        : colors.data[subject.mark!.slot];
    final num usual = suggestedCall(recent, step: scale.step).mid;
    return Padding(
      padding: const EdgeInsets.only(top: DialSpace.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              if (subject.mark case final mark?) ...<Widget>[
                HabitPip(mark: mark, size: 12),
                const SizedBox(width: DialSpace.xs),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      subject.name,
                      style: DialTypeScale.bodyL.copyWith(
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurface,
                      ),
                    ),
                    Text(
                      skipped
                          ? CallSheetWords.skipped
                          : CallSheetWords.range(range, subject.label),
                      style: DialTypeScale.bodyS.copyWith(
                        color: colors.muted,
                        fontFeatures: DialFonts.tabular,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(
                    DialSize.minTapTarget,
                    DialSize.minTapTarget,
                  ),
                ),
                onPressed: enabled ? () => onSkip(!skipped) : null,
                child: Text(
                  skipped ? CallSheetWords.include : CallSheetWords.skip,
                ),
              ),
            ],
          ),
          if (!skipped) ...<Widget>[
            RangeControl(
              value: range,
              max: scale.max,
              step: scale.step,
              colour: colour,
              enabled: enabled,
              semanticLabel: subject.name,
              describe: subject.label,
              onChanged: onChanged,
            ),
            ExcludeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: DialSize.minTapTarget / 2 - 6,
                ),
                child: Row(
                  children: <Widget>[
                    Text(
                      '0',
                      style: DialTypeScale.monoS.copyWith(color: colors.muted),
                    ),
                    Expanded(
                      child: Text(
                        CallSheetWords.usual(usual, subject.label),
                        textAlign: TextAlign.center,
                        style: DialTypeScale.bodyS.copyWith(
                          color: colors.muted,
                        ),
                      ),
                    ),
                    Text(
                      formatCount(scale.max),
                      style: DialTypeScale.monoS.copyWith(color: colors.muted),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
