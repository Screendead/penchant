import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/ink_art.dart';
import 'package:tracker/design/mood_palette.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/mood/mood_counts.dart';
import 'package:tracker/mood/mood_display.dart';
import 'package:tracker/mood/mood_journal_page.dart';
import 'package:tracker/mood/mood_log_sheet.dart';
import 'package:tracker/mood/mood_marks.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/mood/mood_view_placeholders.dart';
import 'package:tracker/mood/mood_vocabulary.dart';
import 'package:tracker/providers/mood_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/widgets/bead_painter.dart';
import 'package:tracker/widgets/info_box.dart';
import 'package:tracker/widgets/settings_card.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// The last 30 days of feelings: a week strip, where they sat between
/// pleasant and unpleasant and how much energy, what was logged before each
/// habit's entries, and each day's logs to open and change.
class MoodHistoryPage extends ConsumerStatefulWidget {
  const MoodHistoryPage({super.key, this.day});

  /// The day to bring into view, from Today's dial.
  final DateTime? day;

  static const String route = '/mood';
  static const String title = 'Mood';
  static const int days = 30;
  static const int recentDays = 7;

  static const String rowSubtitle = 'How you’ve felt, and around your habits';
  static const String weekLabel = 'This week';
  static const String mapLabel = 'The last 30 days';
  static const String mapFoot =
      'Each feeling where its word sits: pleasant to the right, more energy '
      'higher up. The last 7 days are darker.';
  static const String pleasant = 'Pleasant';
  static const String unpleasant = 'Unpleasant';
  static const String moreEnergy = 'More energy';
  static const String lessEnergy = 'Less energy';
  static const String beforeLabel = 'Before your habits';
  static const String beforeFoot =
      'Feelings logged in the two hours before an entry, or with it, over the '
      'last 30 days. Counted as they are: nothing here says one led to the '
      'other.';
  static const String beforeNone =
      'Nothing logged in the two hours before a habit entry yet.';
  static const String counting = 'Counting your entries';
  static const String entriesFailed = 'Your entries couldn’t be loaded.';
  static const String loadFailed = 'Your feelings couldn’t be loaded.';
  static const String emptyTitle = 'No feelings logged yet';
  static const String emptyBody =
      'What you log on the wheel shows here, day by day.';
  static const String locked = 'These feelings will not open on this device.';
  static const String offTitle = 'Mood is off on this device';
  static const String offBody = 'Turn it on in Settings, under Preview.';
  static const String unsynced = 'Not yet synced';
  static const String journalNone =
      'Add a note to a feeling to read it back here.';
  static const String journalEarlier =
      'Every note you’ve written, newest first';

  static String journalCount(int notes) =>
      '${formatCount(notes)} ${pluralWord(notes, one: 'note', other: 'notes')} '
      'in the last $days days';

  static String beforeEntries(int withFeelings, int entries) =>
      'Before ${formatCount(withFeelings)} of ${formatCount(entries)} '
      '${pluralWord(entries, one: 'entry', other: 'entries')}';

  static String dayLabel(DateTime day, DateTime today) =>
      switch (daysBetween(day, today)) {
        0 => 'Today',
        1 => 'Yesterday',
        _ => '${formatWeekdayShort(day)} ${formatShortDay(day)}',
      };

  static Future<void> open(BuildContext context, {DateTime? day}) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          settings: const RouteSettings(name: route),
          builder: (_) => MoodHistoryPage(day: day),
        ),
      );

  @override
  ConsumerState<MoodHistoryPage> createState() => _MoodHistoryPageState();
}

class _MoodHistoryPageState extends ConsumerState<MoodHistoryPage> {
  final Map<String, GlobalKey> _dayKeys = <String, GlobalKey>{};
  bool _shownDay = false;

  GlobalKey _keyFor(String day) => _dayKeys[day] ??= GlobalKey();

  void _show(String day) {
    final BuildContext? at = _dayKeys[day]?.currentContext;
    if (at != null) {
      Scrollable.ensureVisible(
        at,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : DialMotion.placeSwitch,
        alignment: 0.05,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // Reached by its route with Mood off: nothing is read.
    if (!ref.watch(moodPreviewProvider)) {
      return CardPage(
        title: MoodHistoryPage.title,
        children: <Widget>[
          InkEmpty(
            art: InkArt.bloom,
            wash: MoodColors.of(context).family('love').wash,
            title: MoodHistoryPage.offTitle,
            body: MoodHistoryPage.offBody,
          ),
        ],
      );
    }
    final DateTime today = ref.watch(todayProvider);
    final DateTime first = addDays(today, 1 - MoodHistoryPage.days);
    // A day's "overall" log may be written after its midnight.
    final MoodWindow window = (start: first, end: addDays(today, 2));
    final AsyncValue<List<Mood>> records = ref.watch(
      moodRecordsProvider(window),
    );
    final List<Vice> habits =
        ref.watch(viceListProvider).value ?? const <Vice>[];

    final List<Widget> body;
    switch (records) {
      case AsyncData(value: final List<Mood> all):
        final List<(DateTime, List<Mood>)> byDay = <(DateTime, List<Mood>)>[
          for (int i = 0; i < MoodHistoryPage.days; i++)
            if (addDays(today, -i) case final DateTime day)
              (day, moodsOfDay(all, day)),
        ];
        final List<Mood> logs = <Mood>[
          for (final (_, List<Mood> ms) in byDay) ...ms,
        ];
        final String? focus = widget.day == null ? null : dayKey(widget.day!);
        if (!_shownDay && focus != null && focus != dayKey(today)) {
          _shownDay = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _show(focus);
          });
        }
        body = logs.isEmpty
            ? <Widget>[
                InkEmpty(
                  art: InkArt.bloom,
                  wash: MoodColors.of(context).family('love').wash,
                  title: MoodHistoryPage.emptyTitle,
                  body: MoodHistoryPage.emptyBody,
                ),
                // Notes older than the month stay reachable.
                DialCard(
                  children: <Widget>[
                    CardRow(
                      label: MoodJournalPage.title,
                      subtitle: MoodHistoryPage.journalEarlier,
                      glyph: DialGlyph.right,
                      onTap: () => MoodJournalPage.open(context),
                    ),
                  ],
                ),
                const MoodViewEntries(),
              ]
            : <Widget>[
                CardSectionLabel(MoodHistoryPage.weekLabel),
                DialCard(
                  top: 0,
                  children: <Widget>[
                    _WeekStrip(
                      days: byDay.take(7).toList().reversed.toList(),
                      today: today,
                      focus: focus,
                      onDay: _show,
                    ),
                  ],
                ),
                DialCard(
                  children: <Widget>[
                    CardRow(
                      label: MoodJournalPage.title,
                      subtitle: switch (logs
                          .where((Mood m) => m.log?.note != null)
                          .length) {
                        0 => MoodHistoryPage.journalNone,
                        final int n => MoodHistoryPage.journalCount(n),
                      },
                      glyph: DialGlyph.right,
                      onTap: () => MoodJournalPage.open(context),
                    ),
                  ],
                ),
                const MoodViewEntries(),
                const CardSectionLabel(MoodHistoryPage.mapLabel),
                DialCard(
                  top: 0,
                  children: <Widget>[_MoodMap(logs: logs, today: today)],
                ),
                const CardFoot(MoodHistoryPage.mapFoot),
                const CardSectionLabel(MoodHistoryPage.beforeLabel),
                _BeforeHabits(
                  range: (start: first, end: addDays(today, 1)),
                  habits: habits,
                  logs: logs,
                ),
                const CardFoot(MoodHistoryPage.beforeFoot),
                for (final (DateTime day, List<Mood> ms) in byDay)
                  if (ms.isNotEmpty) ...<Widget>[
                    KeyedSubtree(
                      key: _keyFor(dayKey(day)),
                      child: CardSectionLabel(
                        MoodHistoryPage.dayLabel(day, today),
                      ),
                    ),
                    DialCard(
                      top: 0,
                      children: <Widget>[
                        for (final Mood m in ms) _LogRow(mood: m),
                      ],
                    ),
                  ],
              ];
      case AsyncError():
        body = <Widget>[
          const SizedBox(height: DialSpace.l),
          InfoBox(
            message: MoodHistoryPage.loadFailed,
            isError: true,
            onRetry: () => ref.invalidate(moodsForUserProvider, asReload: true),
          ),
        ];
      default:
        body = const <Widget>[
          Padding(
            padding: EdgeInsets.all(DialSpace.xl),
            child: Center(child: CircularProgressIndicator()),
          ),
        ];
    }
    return CardPage(title: MoodHistoryPage.title, children: body);
  }
}

// Seven days, oldest at the left: each day's feelings as petals, a tap taking
// the list to that day.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({
    required this.days,
    required this.today,
    required this.focus,
    required this.onDay,
  });

  final List<(DateTime, List<Mood>)> days;
  final DateTime today;
  final String? focus;
  final ValueChanged<String> onDay;

  static const int petals = 6;

  @override
  Widget build(BuildContext context) {
    final MoodColors palette = MoodColors.of(context);
    final DialColors colors = DialColors.of(context);
    final TextStyle label = DialTypeScale.bodyS.copyWith(
      color: colors.muted,
      fontSize: 12,
    );
    final TextStyle number = DialType.of(context).monoM.copyWith(fontSize: 14);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.4,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Row(
          children: <Widget>[
            for (final (DateTime day, List<Mood> ms) in days)
              Expanded(
                child: Builder(
                  builder: (BuildContext context) {
                    final List<Color?> fills = <Color?>[
                      for (final Mood m in ms)
                        if (m.log case final MoodLog log)
                          if (log.cantSay || log.feelings.isEmpty)
                            null
                          else
                            for (final MoodFeeling f in log.feelings)
                              palette.family(f.family).fill,
                    ];
                    final bool isFocus =
                        dayKey(day) == (focus ?? dayKey(today));
                    final String spoken = <String>[
                      MoodHistoryPage.dayLabel(day, today),
                      if (ms.isEmpty)
                        'nothing logged'
                      else
                        for (final Mood m in ms)
                          if (m.log case final MoodLog log)
                            describeMoodLog(log),
                    ].join(', ');
                    return Semantics(
                      button: ms.isNotEmpty,
                      label: spoken,
                      excludeSemantics: true,
                      child: InkWell(
                        onTap: ms.isEmpty ? null : () => onDay(dayKey(day)),
                        borderRadius: skinRadius(context, 12),
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          decoration: BoxDecoration(
                            color: isFocus ? colors.surface2 : null,
                            borderRadius: skinRadius(context, 12),
                          ),
                          child: Column(
                            children: <Widget>[
                              Text(
                                formatWeekdayShort(day).characters.first,
                                style: label,
                              ),
                              Text('${day.day}', style: number),
                              const SizedBox(height: 6),
                              SizedBox(
                                height: 52,
                                child: Wrap(
                                  alignment: WrapAlignment.center,
                                  spacing: 2,
                                  runSpacing: 3,
                                  children: <Widget>[
                                    for (final Color? f in fills.take(petals))
                                      MoodPetalMark(fill: f, size: 14),
                                    if (fills.length > petals)
                                      Text(
                                        '+${fills.length - petals}',
                                        style: label,
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

typedef _Dot = ({Offset at, Color fill, bool recent});

// Pleasantness across, energy up, from each word's (or family's) hand-set
// place; a word repeated sits a little apart each time, so a cluster shows
// as many.
class _MoodMap extends StatelessWidget {
  const _MoodMap({required this.logs, required this.today});

  final List<Mood> logs;
  final DateTime today;

  static ({double pleasantness, double energy})? place(MoodFeeling f) {
    if (f.word case final String id) {
      if (moodWord(id) case final MoodWordDef w when w.family == f.family) {
        return (pleasantness: w.pleasantness, energy: w.energy);
      }
    }
    final MoodFamilyDef? family = moodFamily(f.family);
    return family == null
        ? null
        : (pleasantness: family.pleasantness, energy: family.energy);
  }

  @override
  Widget build(BuildContext context) {
    final MoodColors palette = MoodColors.of(context);
    final DialColors colors = DialColors.of(context);
    final DateTime recentFrom = addDays(today, 1 - MoodHistoryPage.recentDays);
    final List<_Dot> dots = <_Dot>[];
    int pleasant = 0, unpleasant = 0, high = 0, low = 0;
    for (final Mood m in logs) {
      final MoodLog? log = m.log;
      if (log == null || log.cantSay) continue;
      for (final (int i, MoodFeeling f) in log.feelings.indexed) {
        final ({double pleasantness, double energy})? p = place(f);
        if (p == null) continue;
        // Steady for a given log, so the map does not shuffle on rebuild.
        final math.Random jitter = math.Random(Object.hash(m.id, i));
        dots.add((
          at: Offset(
            (p.pleasantness + (jitter.nextDouble() - 0.5) * 0.08).clamp(-1, 1),
            (p.energy + (jitter.nextDouble() - 0.5) * 0.08).clamp(-1, 1),
          ),
          fill: palette.family(f.family).fill,
          recent: !m.at.isBefore(recentFrom),
        ));
        p.pleasantness >= 0 ? pleasant++ : unpleasant++;
        p.energy >= 0 ? high++ : low++;
      }
    }
    final TextStyle axis = DialTypeScale.bodyS.copyWith(
      color: colors.muted,
      fontSize: 11.5,
    );
    final String spoken =
        '${MoodHistoryPage.mapLabel}: ${formatCount(dots.length)} '
        '${pluralWord(dots.length, one: 'feeling', other: 'feelings')}, '
        '${formatCount(pleasant)} pleasant and ${formatCount(unpleasant)} '
        'unpleasant, ${formatCount(high)} with more energy and '
        '${formatCount(low)} with less.';
    return Semantics(
      label: spoken,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.all(DialSpace.s),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.3,
          child: Column(
            children: <Widget>[
              Text(MoodHistoryPage.moreEnergy, style: axis),
              const SizedBox(height: 4),
              AspectRatio(
                aspectRatio: 1.25,
                child: CustomPaint(
                  painter: _MapPainter(
                    frame: skinRadius(context, 10),
                    dots: dots,
                    grid: colors.line,
                    axis: colors.muted,
                    ground: Theme.of(context).colorScheme.surfaceContainerLow,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: <Widget>[
                  Text(MoodHistoryPage.unpleasant, style: axis),
                  Expanded(
                    child: Text(
                      MoodHistoryPage.lessEnergy,
                      style: axis,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  Text(MoodHistoryPage.pleasant, style: axis),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  const _MapPainter({
    required this.frame,
    required this.dots,
    required this.grid,
    required this.axis,
    required this.ground,
  });

  final List<_Dot> dots;
  final Color grid;
  final Color axis;
  final Color ground;
  final BorderRadius frame;

  static const double radius = 5;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect area = (Offset.zero & size).deflate(radius + 2);
    Offset at(Offset p) => Offset(
      area.left + (p.dx + 1) / 2 * area.width,
      area.top + (1 - p.dy) / 2 * area.height,
    );
    final Paint line = Paint()
      ..color = grid
      ..strokeWidth = 1;
    canvas
      ..drawRRect(
        frame.toRRect(Offset.zero & size),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = grid,
      )
      ..drawLine(at(const Offset(-1, 0)), at(const Offset(1, 0)), line)
      ..drawLine(at(const Offset(0, -1)), at(const Offset(0, 1)), line);
    // Older first, so the last week's lie on top.
    for (final bool recent in <bool>[false, true]) {
      for (final _Dot d in dots) {
        if (d.recent != recent) continue;
        final Offset c = at(d.at);
        canvas
          ..drawCircle(c, radius + 1.2, Paint()..color = ground)
          ..drawCircle(
            c,
            radius,
            Paint()..color = recent ? d.fill : d.fill.withValues(alpha: 0.38),
          );
      }
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.grid != grid ||
      old.axis != axis ||
      old.ground != ground ||
      old.frame != frame ||
      old.dots.length != dots.length ||
      !Iterable<int>.generate(
        dots.length,
      ).every((int i) => old.dots[i] == dots[i]);
}

// Per habit, the feelings logged in the two hours before its entries.
class _BeforeHabits extends ConsumerWidget {
  const _BeforeHabits({
    required this.range,
    required this.habits,
    required this.logs,
  });

  final ActivityRange range;
  final List<Vice> habits;
  final List<Mood> logs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<ViceActivity>> entries = ref.watch(
      viceActivityRangeProvider(range),
    );
    final MoodColors palette = MoodColors.of(context);
    final Map<String, HabitMark> marks = habitMarks(habits);
    final TextStyle muted = moodMuted(context);
    Widget message(String text) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      child: Text(text, style: muted.copyWith(fontSize: 14)),
    );
    final List<Widget> rows = switch (entries) {
      AsyncData(value: final List<ViceActivity> all) => <Widget>[
        for (final MoodsBeforeHabit h in moodsBeforeHabits(
          <String>[for (final Vice v in habits) v.id],
          all,
          logs,
        ))
          if (habits.where((Vice v) => v.id == h.viceID).firstOrNull
              case final Vice vice)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        if (marks[vice.id]
                            case final HabitMark mark) ...<Widget>[
                          HabitPip(mark: mark, size: 10),
                          const SizedBox(width: DialSpace.xs),
                        ],
                        Expanded(
                          child: Text(
                            vice.name,
                            style: DialTypeScale.body.copyWith(
                              fontWeight: FontWeight.w600,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      MoodHistoryPage.beforeEntries(h.withFeelings, h.entries),
                      style: muted,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: DialSpace.m,
                      runSpacing: 4,
                      children: <Widget>[
                        for (final f in h.feelings)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              MoodPetalMark(
                                fill: palette.family(f.family).fill,
                                size: 12,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  moodFeelingDisplay(
                                    MoodFeeling(family: f.family, word: f.word),
                                    palette,
                                  ).label,
                                  style: DialTypeScale.body.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                formatCount(f.count),
                                style: muted.copyWith(fontSize: 14),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
      ],
      AsyncError() => <Widget>[message(MoodHistoryPage.entriesFailed)],
      _ => <Widget>[message(MoodHistoryPage.counting)],
    };
    return DialCard(
      top: 0,
      children: rows.isEmpty
          ? <Widget>[message(MoodHistoryPage.beforeNone)]
          : rows,
    );
  }
}

// One log: its time, its feelings in words, what it was about; a tap opens it.
class _LogRow extends ConsumerWidget {
  const _LogRow({required this.mood});

  final Mood mood;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool h24 = MediaQuery.alwaysUse24HourFormatOf(context);
    final DialColors colors = DialColors.of(context);
    final MoodLog? log = mood.log;
    final List<Vice> habits =
        ref.watch(viceListProvider).value ?? const <Vice>[];
    final String time = log?.span == MoodSpan.today
        ? 'The day overall'
        : formatTime(mood.at, alwaysUse24HourFormat: h24);
    final String about = log == null ? '' : moodLogDetail(log, habits);
    final String detail = <String>[
      if (about.isNotEmpty) about,
      if (mood.pending) MoodHistoryPage.unsynced,
    ].join(' · ');
    return InkWell(
      onTap: () => MoodLogSheet.show(context, mood),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 12, 10),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      time,
                      style: DialType.of(
                        context,
                      ).monoM.copyWith(fontSize: 13, color: colors.muted),
                    ),
                    const SizedBox(height: 3),
                    if (log == null)
                      Text(
                        MoodHistoryPage.locked,
                        style: DialTypeScale.body.copyWith(color: colors.muted),
                      )
                    else
                      MoodLogWords(log: log),
                    if (detail.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 3),
                      Text(detail, style: moodMuted(context)),
                    ],
                    if (log?.note case final String note) ...<Widget>[
                      const SizedBox(height: 6),
                      Text(
                        note,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: DialTypeScale.bodyS.copyWith(
                          color: Theme.of(context).colorScheme.onSurface,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              // At the largest sizes the words take the room.
              if (MediaQuery.textScalerOf(context).scale(16) <= 16 * 1.5)
                StrokeIcon(DialGlyph.right, size: 16, color: colors.muted),
            ],
          ),
        ),
      ),
    );
  }
}
