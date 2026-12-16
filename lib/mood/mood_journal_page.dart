import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/ink_art.dart';
import 'package:tracker/design/mood_palette.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/mood/mood_display.dart';
import 'package:tracker/mood/mood_log_sheet.dart';
import 'package:tracker/mood/mood_marks.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/providers/mood_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/widgets/info_box.dart';
import 'package:tracker/widgets/settings_card.dart';

/// The notes written on mood logs, newest first, each with its feelings and
/// time, searchable on this device. It reads [stepDays] at a time; "Show
/// earlier" reaches further back.
class MoodJournalPage extends ConsumerStatefulWidget {
  const MoodJournalPage({super.key});

  static const String route = '/mood/journal';
  static const String title = 'Journal';
  static const int stepDays = 90;

  static const String searchHint = 'Search your notes and feelings';
  static const String emptyTitle = 'No notes yet';
  static const String emptyBody =
      'Add a note when you log a feeling, or to one already logged, and read '
      'it back here.';
  static const String loadFailed = 'Your notes couldn’t be loaded.';
  static const String earlier = 'Show earlier';
  static const String clear = 'Clear';
  static const String locked = 'Some logs will not open on this device.';
  static const Key searchKey = ValueKey<String>('mood-journal-search');

  static String reach(int days, int notes, {int? found}) =>
      '${found == null ? '' : '${formatCount(found)} of '}'
      '${formatCount(notes)} ${pluralWord(notes, one: 'note', other: 'notes')} '
      'in the last ${formatCount(days)} days';

  static String nothingFound(String query) => 'Nothing matches “$query”.';

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: route),
      builder: (_) => const MoodJournalPage(),
    ),
  );

  @override
  ConsumerState<MoodJournalPage> createState() => _MoodJournalPageState();
}

/// Whether [mood] matches every word of [query]: its note, its feelings in
/// words and what it was about, without regard to case.
bool moodJournalMatches(Mood mood, String query, List<Vice> habits) {
  final MoodLog? log = mood.log;
  if (log == null) return false;
  final List<String> words = query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .where((String w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return true;
  final String text = <String>[
    log.note ?? '',
    describeMoodLog(log),
    moodLogDetail(log, habits),
  ].join('\n').toLowerCase();
  return words.every(text.contains);
}

class _MoodJournalPageState extends ConsumerState<MoodJournalPage> {
  final TextEditingController _search = TextEditingController();
  int _days = MoodJournalPage.stepDays;
  // What the last window held, shown while a wider one loads so "Show
  // earlier" keeps the page and its scroll.
  ({int days, List<Mood> all})? _last;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(moodPreviewProvider)) {
      return const CardPage(title: MoodJournalPage.title, children: <Widget>[]);
    }
    final DateTime today = ref.watch(todayProvider);
    final MoodWindow window = (
      start: addDays(today, 1 - _days),
      end: addDays(today, 2),
    );
    final AsyncValue<List<Mood>> records = ref.watch(
      moodRecordsProvider(window),
    );
    final List<Vice> habits =
        ref.watch(viceListProvider).value ?? const <Vice>[];
    final MoodColors moodColors = MoodColors.of(context);

    if (records case AsyncData(value: final List<Mood> all)) {
      _last = (days: _days, all: all);
    }
    final ({int days, List<Mood> all})? held = switch (records) {
      AsyncData(value: final List<Mood> all) => (days: _days, all: all),
      AsyncLoading() => _last,
      _ => null,
    };

    final List<Widget> body;
    switch ((held, records)) {
      case ((days: final int days, all: final List<Mood> all), _):
        final List<Mood> noted = <Mood>[
          for (final Mood m in moodLogsOf(all))
            if (m.log?.note != null) m,
        ]..sort(_newestFirst);
        final bool anyLocked = all.any((Mood m) => m.locked);
        final String query = _search.text.trim();
        final List<Mood> shown = <Mood>[
          for (final Mood m in noted)
            if (moodJournalMatches(m, query, habits)) m,
        ];
        final List<(String, List<Mood>)> byDay = <(String, List<Mood>)>[];
        for (final Mood m in shown) {
          final String day = m.dayKeyOf;
          if (byDay.isEmpty || byDay.last.$1 != day) {
            byDay.add((day, <Mood>[]));
          }
          byDay.last.$2.add(m);
        }
        body = <Widget>[
          if (noted.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: DialSpace.l),
              child: _SearchField(
                controller: _search,
                onChanged: () => setState(() {}),
              ),
            ),
          if (noted.isEmpty)
            InkEmpty(
              art: InkArt.bloom,
              wash: moodColors.family('love').wash,
              title: MoodJournalPage.emptyTitle,
              body: MoodJournalPage.emptyBody,
            )
          else if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(6, DialSpace.l, 6, 0),
              child: Text(
                MoodJournalPage.nothingFound(query),
                style: moodMuted(context, size: 15),
              ),
            ),
          for (final (String day, List<Mood> ms) in byDay) ...<Widget>[
            CardSectionLabel(_dayLabel(day, ms.first, today)),
            DialCard(
              top: 0,
              children: <Widget>[for (final Mood m in ms) _Entry(mood: m)],
            ),
          ],
          CardFoot(
            <String>[
              MoodJournalPage.reach(
                days,
                noted.length,
                found: query.isEmpty ? null : shown.length,
              ),
              if (anyLocked) MoodJournalPage.locked,
            ].join('. '),
          ),
          Padding(
            padding: const EdgeInsets.only(top: DialSpace.s),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                style: TextButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  // Its words line up with the foot's.
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                ),
                onPressed: () =>
                    setState(() => _days += MoodJournalPage.stepDays),
                child: const Text(MoodJournalPage.earlier),
              ),
            ),
          ),
        ];
      case (_, AsyncError()):
        body = <Widget>[
          const SizedBox(height: DialSpace.l),
          InfoBox(
            message: MoodJournalPage.loadFailed,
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
    return CardPage(title: MoodJournalPage.title, children: body);
  }

  // By the day each counts on, so a "today overall" written after midnight
  // sits with its day.
  static int _newestFirst(Mood a, Mood b) {
    final int day = b.dayKeyOf.compareTo(a.dayKeyOf);
    return day != 0 ? day : b.at.compareTo(a.at);
  }

  static String _dayLabel(String key, Mood first, DateTime today) {
    final DateTime day = DateTime.tryParse(key) ?? first.at;
    return switch (daysBetween(startOfDay(day), today)) {
      0 => 'Today',
      1 => 'Yesterday',
      // As the mood history names its days, with the year once it differs.
      _ when day.year == today.year =>
        '${formatWeekdayShort(day)} ${formatShortDay(day)}',
      _ => formatDay(day),
    };
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors dial = DialColors.of(context);
    final BorderRadius radius = skinRadius(context, DialRadius.tile);
    final double icon = MediaQuery.textScalerOf(
      context,
    ).clamp(maxScaleFactor: 2).scale(18);
    return TextField(
      key: MoodJournalPage.searchKey,
      controller: controller,
      onChanged: (_) => onChanged(),
      onTapOutside: (_) => FocusScope.of(context).unfocus(),
      textInputAction: TextInputAction.search,
      style: DialTypeScale.body.copyWith(color: theme.colorScheme.onSurface),
      decoration: InputDecoration(
        hintText: MoodJournalPage.searchHint,
        hintStyle: DialTypeScale.body.copyWith(color: dial.muted),
        prefixIcon: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: StrokeIcon(DialGlyph.search, size: icon, color: dial.muted),
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 44),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: MoodJournalPage.clear,
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
                icon: StrokeIcon(
                  DialGlyph.close,
                  size: icon,
                  color: dial.muted,
                ),
              ),
        filled: true,
        fillColor: theme.colorScheme.surfaceContainerLow,
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: dial.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius,
          borderSide: BorderSide(color: theme.colorScheme.onSurface, width: 2),
        ),
      ),
    );
  }
}

// One log with a note: its time, its feelings, what it was about, then the
// note whole. A tap opens it to change.
class _Entry extends ConsumerWidget {
  const _Entry({required this.mood});

  final Mood mood;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool h24 = MediaQuery.alwaysUse24HourFormatOf(context);
    final DialColors colors = DialColors.of(context);
    final MoodLog log = mood.log!;
    final List<Vice> habits =
        ref.watch(viceListProvider).value ?? const <Vice>[];
    final String time = log.span == MoodSpan.today
        ? 'The day overall'
        : formatTime(mood.at, alwaysUse24HourFormat: h24);
    final String detail = moodLogDetail(log, habits);
    return InkWell(
      onTap: () => MoodLogSheet.show(context, mood),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              time,
              style: DialType.of(
                context,
              ).monoM.copyWith(fontSize: 13, color: colors.muted),
            ),
            const SizedBox(height: 4),
            MoodLogWords(log: log),
            if (detail.isNotEmpty) ...<Widget>[
              const SizedBox(height: 3),
              Text(detail, style: moodMuted(context)),
            ],
            const SizedBox(height: DialSpace.s),
            Text(
              log.note!,
              style: DialTypeScale.body.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
