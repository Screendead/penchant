import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/chapters/chapters_data.dart';
import 'package:tracker/chapters/chapters_math.dart';
import 'package:tracker/chapters/chapters_provider.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/ink_art.dart';
import 'package:tracker/design/page_transitions.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/train_theme.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/widgets/dial_page.dart';
import 'package:tracker/widgets/info_box.dart';

/// The journal split into chapters: stretches of weeks where habits,
/// training and weight held steady, newest first, each told by what moved
/// from the one before. Worked out on the device from reads the app already
/// makes; it says what moved together and when, never why.
class ChaptersPage extends ConsumerStatefulWidget {
  const ChaptersPage({super.key});

  static const String route = '/chapters';
  static const String menuItem = 'Chapters';
  static const String title = 'Chapters';
  static const String subtitle =
      'Your history in stretches that held steady, split where several '
      'things changed together.';
  static const String loading = 'Reading your history';
  static const String failed = 'Your journal couldn’t be loaded.';
  static const String emptyTitle = 'Not enough weeks yet';
  static String emptyBody(int weeks) {
    final int more = chaptersFloorWeeks - weeks;
    return 'Chapters looks for where things changed across about four months '
        'of your journal. ${weeks == 0 ? 'Nothing is logged yet' : 'You have ${ChapterWords.weeks(weeks)}'}, '
        'so come back in ${ChapterWords.weeks(more)}.';
  }

  static const String steady =
      'Nothing changed enough to start a new chapter: your weeks have held '
      'steady.';
  static const String offline =
      'Offline, so this is from what this device has kept, which may not be '
      'all of your journal.';
  static const String foot =
      'Worked out on this device from your journal; nothing is sent. A '
      'dashed line is a change the data only half supports. It shows what '
      'moved together and when, not why.';
  static String soFar(int weeks) => '${ChapterWords.weeks(weeks)} so far';
  static const String openHint = 'Opens this chapter';

  @override
  ConsumerState<ChaptersPage> createState() => _ChaptersPageState();
}

class _ChaptersPageState extends ConsumerState<ChaptersPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _drawIn = AnimationController(vsync: this);
  bool _started = false;

  @override
  void dispose() {
    _drawIn.dispose();
    super.dispose();
  }

  void _start(int count) {
    if (_started) return;
    _started = true;
    final bool reduced = MediaQuery.disableAnimationsOf(context);
    _drawIn.duration = reduced
        ? const Duration(milliseconds: 150)
        : Duration(milliseconds: 520 + 90 * min(count, 6));
    _drawIn.forward();
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<ChapterHistory?> chapters = ref.watch(chaptersProvider);
    final bool offline = ref.watch(offlineProvider).value ?? false;
    final DateTime today = ref.watch(todayProvider);
    final List<Widget> body = switch (chapters) {
      AsyncError() => <Widget>[
        const SizedBox(height: DialSpace.l),
        InfoBox(
          message: ChaptersPage.failed,
          isError: true,
          onRetry: () {
            ref.invalidate(viceActivityRangeForUserProvider);
            ref.invalidate(viceListForUserProvider);
          },
        ),
      ],
      AsyncData(value: final ChapterHistory? h)
          when h == null || h.weekly.weeks < chaptersFloorWeeks =>
        <Widget>[
          InkEmpty(
            art: InkArt.week,
            wash: TrainColors.of(context).dusk.wash,
            title: ChaptersPage.emptyTitle,
            body: ChaptersPage.emptyBody(h?.weekly.weeks ?? 0),
          ),
        ],
      AsyncData(value: final ChapterHistory h) => _timeline(h, today, offline),
      _ => const <Widget>[_Working()],
    };
    return DialPage(
      title: ChaptersPage.title,
      subtitle: chapters.value != null ? ChaptersPage.subtitle : null,
      children: body,
    );
  }

  List<Widget> _timeline(ChapterHistory h, DateTime today, bool offline) {
    final List<Chapter> newestFirst = h.chapters.reversed.toList();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start(newestFirst.length);
    });
    final Map<int, String> names = attachNames(
      h.chapters,
      ref.watch(chapterNamesProvider).value ?? const <DateTime, String>{},
    );
    final Map<String, HabitMark> marks = habitMarks(
      ref.watch(viceListProvider).value ?? const [],
    );
    final bool pounds =
        ref.watch(trainingProfileProvider).value?.liftsInPounds ?? false;
    final bool reduced = MediaQuery.disableAnimationsOf(context);
    final int n = newestFirst.length;
    return <Widget>[
      if (offline) PageFootnote(ChaptersPage.offline),
      const SizedBox(height: DialSpace.l),
      for (int i = 0; i < n; i++)
        _Reveal(
          animation: reduced
              ? _drawIn
              : CurvedAnimation(
                  parent: _drawIn,
                  curve: Interval(
                    min(i, 6) * 0.09,
                    min(1, min(i, 6) * 0.09 + 0.55),
                    curve: Curves.easeOutCubic,
                  ),
                ),
          slide: !reduced,
          child: _Entry(
            history: h,
            chapter: newestFirst[i],
            name: names[newestFirst[i].index],
            marks: marks,
            pounds: pounds,
            today: today,
            last: i == n - 1,
          ),
        ),
      if (h.chapters.length == 1) PageFootnote(ChaptersPage.steady),
      const PageFootnote(ChaptersPage.foot),
    ];
  }
}

class _Reveal extends StatelessWidget {
  const _Reveal({
    required this.animation,
    required this.slide,
    required this.child,
  });

  final Animation<double> animation;
  final bool slide;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (BuildContext context, Widget? child) => Opacity(
      opacity: animation.value,
      child: Transform.translate(
        offset: Offset(0, slide ? 18 * (1 - animation.value) : 0),
        child: child,
      ),
    ),
  );
}

class _Working extends StatelessWidget {
  const _Working();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: DialSpace.xxxl),
    child: Column(
      children: <Widget>[
        const SizedBox.square(
          dimension: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(height: DialSpace.s),
        Text(
          ChaptersPage.loading,
          style: DialTypeScale.body.copyWith(
            color: DialColors.of(context).muted,
          ),
        ),
      ],
    ),
  );
}

/// The colour a series is drawn in: a habit's own, else ink.
Color seriesColor(
  BuildContext context,
  ChapterSeries s,
  Map<String, HabitMark> marks,
) {
  final HabitMark? mark = s.vice == null ? null : marks[s.vice!.id];
  return mark == null
      ? Theme.of(context).colorScheme.onSurface
      : DialColors.of(context).habit(mark);
}

const double _railWidth = 22;

/// One chapter on the timeline: its card, then the change it began with.
class _Entry extends StatelessWidget {
  const _Entry({
    required this.history,
    required this.chapter,
    required this.name,
    required this.marks,
    required this.pounds,
    required this.today,
    required this.last,
  });

  final ChapterHistory history;
  final Chapter chapter;
  final String? name;
  final Map<String, HabitMark> marks;
  final bool pounds;
  final DateTime today;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final Boundary? opening = chapter.opening;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SizedBox(
                width: _railWidth,
                child: CustomPaint(
                  painter: _RailPainter(
                    color: DialColors.of(context).line,
                    dot: Theme.of(context).colorScheme.onSurface,
                    current: chapter.current,
                    fadeOut: last && opening == null,
                  ),
                ),
              ),
              Expanded(
                child: _ChapterCard(
                  history: history,
                  chapter: chapter,
                  name: name,
                  marks: marks,
                  pounds: pounds,
                  today: today,
                ),
              ),
            ],
          ),
        ),
        if (opening != null)
          _BoundaryRow(
            text: ChapterWords.boundary(opening, chapter.start, today),
            sure: opening.sure,
          )
        else
          const SizedBox(height: DialSpace.m),
      ],
    );
  }
}

class _RailPainter extends CustomPainter {
  const _RailPainter({
    required this.color,
    required this.dot,
    required this.current,
    required this.fadeOut,
  });

  final Color color;
  final Color dot;
  final bool current;
  final bool fadeOut;

  @override
  void paint(Canvas canvas, Size size) {
    final double x = 6;
    final Paint line = Paint()
      ..color = color
      ..strokeWidth = 2;
    canvas.drawLine(
      Offset(x, current ? 26 : 0),
      Offset(x, fadeOut ? size.height - 12 : size.height),
      line,
    );
    canvas.drawCircle(Offset(x, 26), current ? 5 : 3.5, Paint()..color = dot);
  }

  @override
  bool shouldRepaint(_RailPainter old) =>
      old.color != color ||
      old.dot != dot ||
      old.current != current ||
      old.fadeOut != fadeOut;
}

class _BoundaryRow extends StatelessWidget {
  const _BoundaryRow({required this.text, required this.sure});

  final String text;
  final bool sure;

  @override
  Widget build(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final Color ink = Theme.of(context).colorScheme.onSurface;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          SizedBox(
            width: _railWidth,
            child: CustomPaint(
              painter: _BoundaryRailPainter(
                line: colors.line,
                ink: ink,
                sure: sure,
              ),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 14, 4, 14),
              child: Text(
                text,
                style: DialTypeScale.label.copyWith(
                  color: sure ? ink : colors.muted,
                  fontStyle: sure ? null : FontStyle.italic,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The rail through a change: solid where it is sure, dashed with a hollow
/// ring where it is a maybe.
class _BoundaryRailPainter extends CustomPainter {
  const _BoundaryRailPainter({
    required this.line,
    required this.ink,
    required this.sure,
  });

  final Color line;
  final Color ink;
  final bool sure;

  @override
  void paint(Canvas canvas, Size size) {
    const double x = 6;
    final Paint p = Paint()
      ..color = sure ? line : ink
      ..strokeWidth = 2;
    if (sure) {
      canvas.drawLine(const Offset(x, 0), Offset(x, size.height), p);
    } else {
      for (double y = 0; y < size.height; y += 7) {
        canvas.drawLine(Offset(x, y), Offset(x, min(size.height, y + 3.5)), p);
      }
    }
    final Offset centre = Offset(x, size.height / 2);
    canvas.drawCircle(centre, 6, Paint()..color = sure ? ink : line);
    if (!sure) {
      canvas.drawCircle(
        centre,
        5,
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
  }

  @override
  bool shouldRepaint(_BoundaryRailPainter old) =>
      old.line != line || old.ink != ink || old.sure != sure;
}

class _ChapterCard extends ConsumerWidget {
  const _ChapterCard({
    required this.history,
    required this.chapter,
    required this.name,
    required this.marks,
    required this.pounds,
    required this.today,
  });

  final ChapterHistory history;
  final Chapter chapter;
  final String? name;
  final Map<String, HabitMark> marks;
  final bool pounds;
  final DateTime today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DialColors colors = DialColors.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String span = ChapterWords.span(chapter, today);
    final String length = chapter.current
        ? ChaptersPage.soFar(chapter.weeks)
        : ChapterWords.weeks(chapter.weeks);
    final String? name = this.name;
    return Semantics(
      onTapHint: ChaptersPage.openHint,
      child: DialCard(
        children: <Widget>[
          InkWell(
            onTap: () => Navigator.of(context).push(
              DialPageRoute<void>(
                builder: (_) => ChapterDetailPage(index: chapter.index),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    name == null ? length : '$span · $length',
                    style: DialTypeScale.label.copyWith(color: colors.muted),
                  ),
                  const SizedBox(height: DialSpace.xxs),
                  Text(
                    name ?? span,
                    style: DialTypeScale.displayM.copyWith(
                      color: scheme.onSurface,
                    ),
                  ),
                  for (final ChapterLine line in chapter.lines) ...<Widget>[
                    const SizedBox(height: DialSpace.s),
                    _Line(
                      history: history,
                      chapter: chapter,
                      line: line,
                      color: seriesColor(
                        context,
                        history.weekly.series[line.series],
                        marks,
                      ),
                      pounds: pounds,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.history,
    required this.chapter,
    required this.line,
    required this.color,
    required this.pounds,
  });

  final ChapterHistory history;
  final Chapter chapter;
  final ChapterLine line;
  final Color color;
  final bool pounds;

  @override
  Widget build(BuildContext context) {
    final ChapterSeries s = history.weekly.series[line.series];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          ChapterWords.line(s, line.mean, line.before, pounds: pounds),
          style: DialTypeScale.body.copyWith(
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 6),
        ExcludeSemantics(
          child: SizedBox(
            height: 30,
            child: CustomPaint(
              painter: StripPainter(
                history: history,
                chapter: chapter,
                series: line.series,
                color: color,
                ink: Theme.of(context).colorScheme.onSurface,
                faint: DialColors.of(context).line,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Weeks shown of each neighbour either side of a chapter on its strips.
const int stripNeighbourWeeks = 3;

/// One series' weekly values across a chapter and a little of each
/// neighbour: bars for counts, dots for weight, the chapter's mean as a
/// line, and each boundary as a tick with its give-or-take whisker.
class StripPainter extends CustomPainter {
  const StripPainter({
    required this.history,
    required this.chapter,
    required this.series,
    required this.color,
    required this.ink,
    required this.faint,
  });

  final ChapterHistory history;
  final Chapter chapter;
  final int series;
  final Color color;
  final Color ink;
  final Color faint;

  @override
  void paint(Canvas canvas, Size size) {
    final ChapterSeries s = history.weekly.series[series];
    final int from = max(0, chapter.startWeek - stripNeighbourWeeks);
    final int to = min(
      history.weekly.weeks,
      chapter.endWeek + stripNeighbourWeeks,
    );
    final int span = to - from;
    if (span <= 0) return;
    final double slot = size.width / span;
    const double whisker = 6;
    final double plot = size.height - whisker - 2;
    final List<double> present = <double>[
      for (int w = from; w < to; w++)
        if (s.weekly[w] case final double v) v,
    ];
    if (present.isEmpty) return;
    final bool dots = s.kind == SeriesKind.weight;
    double low = dots ? present.reduce(min) : 0;
    double high = present.reduce(max);
    if (high - low < 1e-9) {
      high = low + 1;
      if (dots) low -= 1;
    }
    double y(double v) => plot - (v - low) / (high - low) * (plot - 3);

    for (int w = from; w < to; w++) {
      final double? v = s.weekly[w];
      if (v == null) continue;
      final bool inside = w >= chapter.startWeek && w < chapter.endWeek;
      final Paint p = Paint()
        ..color = inside ? color : color.withValues(alpha: 0.32);
      final double cx = (w - from + 0.5) * slot;
      if (dots) {
        canvas.drawCircle(Offset(cx, y(v)), min(2.6, slot / 2.4), p);
      } else {
        final double bar = max(1.5, slot * 0.62);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTRB(
              cx - bar / 2,
              min(y(v), plot - 1),
              cx + bar / 2,
              plot,
            ),
            Radius.circular(min(1.5, bar / 2)),
          ),
          p,
        );
      }
    }

    final double? mean = chapter.means[series];
    if (mean != null) {
      canvas.drawLine(
        Offset((chapter.startWeek - from) * slot, y(mean)),
        Offset((chapter.endWeek - from) * slot, y(mean)),
        Paint()
          ..color = ink
          ..strokeWidth = 1.5,
      );
    }

    canvas.drawLine(
      Offset(0, plot + 0.5),
      Offset(size.width, plot + 0.5),
      Paint()
        ..color = faint
        ..strokeWidth = 1,
    );

    final List<Boundary> edges = <Boundary>[
      ?chapter.opening,
      if (chapter.index + 1 < history.chapters.length)
        ?history.chapters[chapter.index + 1].opening,
    ];
    for (final Boundary b in edges) {
      final double x = (b.week - from) * slot;
      final Paint tick = Paint()
        ..color = ink
        ..strokeWidth = 1.25;
      if (b.sure) {
        canvas.drawLine(Offset(x, 0), Offset(x, plot), tick);
      } else {
        for (double yy = 0; yy < plot; yy += 5) {
          canvas.drawLine(Offset(x, yy), Offset(x, min(plot, yy + 2.5)), tick);
        }
      }
      final double reach = b.giveOrTake * slot;
      final double wy = plot + whisker / 2 + 1;
      canvas.drawLine(Offset(x - reach, wy), Offset(x + reach, wy), tick);
      canvas.drawLine(
        Offset(x - reach, wy - 2.5),
        Offset(x - reach, wy + 2.5),
        tick,
      );
      canvas.drawLine(
        Offset(x + reach, wy - 2.5),
        Offset(x + reach, wy + 2.5),
        tick,
      );
    }
  }

  @override
  bool shouldRepaint(StripPainter old) =>
      old.history != history ||
      old.chapter != chapter ||
      old.series != series ||
      old.color != color ||
      old.ink != ink ||
      old.faint != faint;
}

/// One chapter: every series' level in it beside the chapters either side,
/// and its name.
class ChapterDetailPage extends ConsumerStatefulWidget {
  const ChapterDetailPage({super.key, required this.index});

  final int index;

  static const String nameLabel = 'Name this chapter';
  static const String nameHint = 'A name only you will see';
  static const String noKey =
      'Naming needs your journal key on this device, so the name can be '
      'sealed before it is kept.';
  static const String notKept = 'The name couldn’t be kept on this device.';
  static const String before = 'Before';
  static const String during = 'This chapter';
  static const String after = 'After';
  static const String levels = 'A week, on average';
  static const String foot =
      'A week’s average over the weeks with an entry. Weight is the average '
      'weigh-in. It shows what moved, not why.';

  @override
  ConsumerState<ChapterDetailPage> createState() => _ChapterDetailPageState();
}

class _ChapterDetailPageState extends ConsumerState<ChapterDetailPage> {
  final TextEditingController _name = TextEditingController();
  bool _seeded = false;
  String? _kept;
  bool _failed = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save(Chapter chapter) async {
    final String text = _name.text.trim();
    if (text == (_kept ?? '')) return;
    _kept = text;
    try {
      await ref.read(chapterNamesProvider.notifier).rename(chapter.start, text);
      if (mounted && _failed) setState(() => _failed = false);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ChapterHistory? h = ref.watch(chaptersProvider).value;
    if (h == null || widget.index >= h.chapters.length) {
      return const DialPage(title: '', children: <Widget>[_Working()]);
    }
    final Chapter chapter = h.chapters[widget.index];
    final DateTime today = ref.watch(todayProvider);
    final String? name = attachNames(
      h.chapters,
      ref.watch(chapterNamesProvider).value ?? const <DateTime, String>{},
    )[chapter.index];
    if (!_seeded && ref.watch(chapterNamesProvider).hasValue) {
      _seeded = true;
      _name.text = _kept = name ?? '';
    }
    final bool canName = ref.watch(chapterNameStoreProvider) != null;
    final Map<String, HabitMark> marks = habitMarks(
      ref.watch(viceListProvider).value ?? const [],
    );
    final bool pounds =
        ref.watch(trainingProfileProvider).value?.liftsInPounds ?? false;
    final DialColors colors = DialColors.of(context);
    final Chapter? before = chapter.index > 0
        ? h.chapters[chapter.index - 1]
        : null;
    final Chapter? after = chapter.index + 1 < h.chapters.length
        ? h.chapters[chapter.index + 1]
        : null;
    final String length = chapter.current
        ? ChaptersPage.soFar(chapter.weeks)
        : ChapterWords.weeks(chapter.weeks);

    return PopScope(
      onPopInvokedWithResult: (bool didPop, Object? result) => _save(chapter),
      child: DialPage(
        title: name ?? ChapterWords.span(chapter, today),
        subtitle: name == null
            ? length
            : '${ChapterWords.span(chapter, today)} · $length',
        children: <Widget>[
          const SizedBox(height: DialSpace.l),
          TextField(
            controller: _name,
            enabled: canName,
            maxLength: 60,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(chapter),
            onTapOutside: (_) {
              FocusScope.of(context).unfocus();
              _save(chapter);
            },
            style: DialTypeScale.body.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
            ),
            decoration: InputDecoration(
              labelText: ChapterDetailPage.nameLabel,
              hintText: ChapterDetailPage.nameHint,
              filled: true,
              fillColor: colors.surface2,
              counterText: '',
              helperText: canName ? null : ChapterDetailPage.noKey,
              helperMaxLines: 3,
              errorText: _failed ? ChapterDetailPage.notKept : null,
            ),
          ),
          if (chapter.opening case final Boundary b)
            PageFootnote(ChapterWords.boundary(b, chapter.start, today)),
          if (after?.opening case final Boundary b)
            PageFootnote(ChapterWords.boundary(b, after!.start, today)),
          SectionLabel(ChapterDetailPage.levels),
          DialCard(
            children: <Widget>[
              for (int j = 0; j < h.weekly.series.length; j++) ...<Widget>[
                if (j > 0) const CardDivider(indent: 18),
                _LevelRow(
                  series: h.weekly.series[j],
                  color: seriesColor(context, h.weekly.series[j], marks),
                  before: before?.means[j],
                  during: chapter.means[j],
                  after: after?.means[j],
                  hasBefore: before != null,
                  hasAfter: after != null,
                  pounds: pounds,
                  strip: StripPainter(
                    history: h,
                    chapter: chapter,
                    series: j,
                    color: seriesColor(context, h.weekly.series[j], marks),
                    ink: Theme.of(context).colorScheme.onSurface,
                    faint: colors.line,
                  ),
                ),
              ],
            ],
          ),
          const PageFootnote(ChapterDetailPage.foot),
        ],
      ),
    );
  }
}

class _LevelRow extends StatelessWidget {
  const _LevelRow({
    required this.series,
    required this.color,
    required this.before,
    required this.during,
    required this.after,
    required this.hasBefore,
    required this.hasAfter,
    required this.pounds,
    required this.strip,
  });

  final ChapterSeries series;
  final Color color;
  final double? before;
  final double? during;
  final double? after;
  final bool hasBefore;
  final bool hasAfter;
  final bool pounds;
  final StripPainter strip;

  @override
  Widget build(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final Color ink = Theme.of(context).colorScheme.onSurface;
    Widget level(String label, double? v, {required bool main}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(label, style: DialTypeScale.bodyS.copyWith(color: colors.muted)),
          const SizedBox(height: 2),
          Text(
            ChapterWords.level(series, v, pounds: pounds),
            style: DialTypeScale.monoM.copyWith(
              color: main ? ink : colors.muted,
              fontWeight: main ? FontWeight.w600 : null,
            ),
          ),
        ],
      ),
    );
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: DialSpace.xs),
                Expanded(
                  child: Text(
                    series.name,
                    style: DialTypeScale.bodyL.copyWith(color: ink),
                  ),
                ),
              ],
            ),
            const SizedBox(height: DialSpace.xs),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                if (hasBefore) ...<Widget>[
                  level(ChapterDetailPage.before, before, main: false),
                  const SizedBox(width: DialSpace.xs),
                ],
                level(ChapterDetailPage.during, during, main: true),
                if (hasAfter) ...<Widget>[
                  const SizedBox(width: DialSpace.xs),
                  level(ChapterDetailPage.after, after, main: false),
                ],
              ],
            ),
            const SizedBox(height: DialSpace.xs),
            ExcludeSemantics(
              child: SizedBox(height: 30, child: CustomPaint(painter: strip)),
            ),
          ],
        ),
      ),
    );
  }
}
