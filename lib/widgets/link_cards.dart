import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/page_transitions.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_copy.dart';
import 'package:tracker/insights/links/link_family.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/widgets/bead_painter.dart';
import 'package:tracker/widgets/not_yet_box.dart';
import 'package:tracker/widgets/settings_card.dart';

/// The comparisons whose words the page looks up; a test gives its own.
final linkTestsProvider = Provider<List<LinkTest>>((ref) => linkTests);

/// One finding of the streams family: the habit, what goes with it, what
/// that rests on, and, where the page's own family measures the same thing,
/// whether it agrees.
class LinkCard extends StatelessWidget {
  const LinkCard({
    super.key,
    required this.words,
    required this.habit,
    required this.mark,
    required this.top,
    this.echo,
  });

  final LinkWords words;
  final String habit;
  final HabitMark mark;
  final double top;
  final String? echo;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    return DialCard(
      top: top,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  HabitPip(mark: mark),
                  const SizedBox(width: DialSpace.xs),
                  Expanded(
                    child: Text(
                      habit,
                      style: DialTypeScale.label.copyWith(color: colors.muted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                words.headline,
                style: DialTypeScale.bodyL.copyWith(color: scheme.onSurface),
              ),
              const SizedBox(height: DialSpace.xs),
              Text(
                echo == null ? words.detail : '${words.detail} $echo',
                style: DialTypeScale.bodyS.copyWith(color: colors.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The streams family as the page reads it: its links for the habits the
/// page knows, each with its test's words. A link whose test this build does
/// not know is left out.
class StreamsView {
  StreamsView(
    this.report,
    List<Vice> vices, {
    required bool hour24,
    List<LinkTest> tests = linkTests,
  }) : streams = report.streams,
       marks = habitMarks(vices) {
    final Map<String, Vice> byId = <String, Vice>{
      for (final Vice v in vices) v.id: v,
    };
    final StreamsReport? streams = this.streams;
    if (streams == null) return;
    for (final Link link in <Link>[
      ...linkCards(streams.links),
      for (final Link l in streams.links)
        if (!l.found) l,
    ]) {
      if (hiddenLinkTests.contains(link.test)) continue;
      final Vice? habit = byId[link.habitId];
      final LinkTest? test = linkTest(link.test, tests: tests);
      if (habit == null || test == null) continue;
      final LinkWords words = test.words(link, (
        habit: habit.name,
        unit: habit.unit,
        locale: formatLocale,
        hour24: hour24,
      ));
      final ShownLink shown = (
        link: link,
        habit: habit.name,
        words: words,
        echo: linkEchoLine(link, test, report),
      );
      (link.found ? found : refused).add(shown);
    }
  }

  final InsightsReport report;
  final StreamsReport? streams;
  final Map<String, HabitMark> marks;

  /// Largest first.
  final List<ShownLink> found = <ShownLink>[];

  /// In the order the tests ran.
  final List<ShownLink> refused = <ShownLink>[];

  List<Unavailable> get unavailable =>
      streams?.unavailable ?? const <Unavailable>[];

  /// The section as the Insights page lists it; empty for a run without the
  /// streams family.
  List<Widget> section(BuildContext context) => streams == null
      ? const <Widget>[]
      : <Widget>[
          const CardSectionLabel(StreamsWords.heading),
          if (found.isEmpty)
            const NotYetBox(
              StreamsWords.emptyTitle,
              body: StreamsWords.emptyBody,
            ),
          for (final (int i, ShownLink l) in found.indexed)
            LinkCard(
              words: l.words,
              habit: l.habit,
              mark: marks[l.link.habitId] ?? const HabitMark(0),
              top: i == 0 ? 0 : DialSpace.xs,
              echo: l.echo,
            ),
          if (refused.isNotEmpty || unavailable.isNotEmpty)
            DialCard(
              top: DialSpace.xs,
              children: <Widget>[
                CardRow(
                  label: StreamsWords.whyNot,
                  value: Text('${refused.length + unavailable.length}'),
                  glyph: DialGlyph.right,
                  onTap: () => Navigator.of(context).push(
                    DialPageRoute<void>(
                      builder: (_) => const InsightsStreamsPage(),
                    ),
                  ),
                ),
              ],
            ),
        ];
}

typedef ShownLink = ({Link link, String habit, LinkWords words, String? echo});

/// The streams family's refusals, one line each, and what a run without
/// Apple Health left out of the rest of Insights.
class InsightsStreamsPage extends ConsumerWidget {
  const InsightsStreamsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final InsightsResult? result = ref.watch(insightsProvider).value?.result;
    final List<Vice>? vices = ref.watch(viceListProvider).value;
    final StreamsView? view = result is InsightsComputed && vices != null
        ? StreamsView(
            result.report,
            vices,
            hour24: MediaQuery.alwaysUse24HourFormatOf(context),
            tests: ref.watch(linkTestsProvider),
          )
        : null;
    return CardPage(
      title: StreamsWords.heading,
      children: <Widget>[
        if (view != null && view.refused.isNotEmpty) ...<Widget>[
          const CardSectionLabel(StreamsWords.refusedHeading),
          DialCard(
            top: 0,
            children: <Widget>[
              for (final ShownLink l in view.refused)
                CardRow(
                  label: l.habit,
                  subtitle: '${l.words.headline}: ${l.words.detail}',
                ),
            ],
          ),
        ],
        if (view != null && view.unavailable.isNotEmpty) ...<Widget>[
          const CardSectionLabel(StreamsWords.unavailableHeading),
          DialCard(
            top: 0,
            children: <Widget>[
              for (final Unavailable u in view.unavailable)
                CardRow(
                  label: unavailableLabel(u),
                  subtitle: unavailableReason(u),
                ),
            ],
          ),
        ],
        const CardFoot(StreamsWords.foot),
      ],
    );
  }
}
