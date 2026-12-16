import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/ink_art.dart';
import 'package:tracker/design/mood_palette.dart';
import 'package:tracker/mood/mood_journal_page.dart';
import 'package:tracker/widgets/settings_card.dart';

/// A mood view decided on but not built yet: its name and what it will show.
enum MoodViewPlaceholder {
  calendar(
    title: 'Calendar',
    summary: 'Two months at a glance',
    body:
        'Every day of the last two months, coloured by how that day felt. '
        'Tap a day to read what you logged.',
  ),
  beforeAfter(
    title: 'Before and after',
    summary: 'What comes before each feeling, and what follows each habit',
    body:
        'For each feeling, what you did in the hours before it, set against '
        'how often that happens anyway. And for each habit, the feelings '
        'that followed it.',
  ),
  notes(
    title: 'Your notes',
    summary: 'Notes read back by feeling and by tag',
    body:
        'Your notes grouped by feeling and by tag, with the words that set '
        'each feeling apart from the others.',
  ),
  month(
    title: 'Month in review',
    summary: 'A page for each finished month',
    body:
        'Once a month ends, one page on how it went: the feelings you '
        'logged most, the best and hardest days, and what changed from the '
        'month before.',
  );

  const MoodViewPlaceholder({
    required this.title,
    required this.summary,
    required this.body,
  });

  final String title;
  final String summary;
  final String body;

  static const String comingLater = 'Coming in a later build';
  static const String viewsLabel = 'More views';
  static const String openJournal = 'Search your notes in the Journal';

  Future<void> open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      settings: RouteSettings(name: '/mood/$name'),
      builder: (_) => MoodViewPlaceholderPage(view: this),
    ),
  );
}

/// The four entry points under the mood history's Journal row.
class MoodViewEntries extends StatelessWidget {
  const MoodViewEntries({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const CardSectionLabel(MoodViewPlaceholder.viewsLabel),
        DialCard(
          top: 0,
          children: <Widget>[
            for (final MoodViewPlaceholder v in MoodViewPlaceholder.values)
              CardRow(
                label: v.title,
                subtitle: v.summary,
                glyph: DialGlyph.right,
                onTap: () => v.open(context),
              ),
          ],
        ),
      ],
    );
  }
}

class MoodViewPlaceholderPage extends StatelessWidget {
  const MoodViewPlaceholderPage({super.key, required this.view});

  final MoodViewPlaceholder view;

  @override
  Widget build(BuildContext context) {
    return CardPage(
      title: view.title,
      children: <Widget>[
        InkEmpty(
          art: InkArt.bloom,
          wash: MoodColors.of(context).family('love').wash,
          title: MoodViewPlaceholder.comingLater,
          body: view.body,
        ),
        if (view == MoodViewPlaceholder.notes)
          DialCard(
            children: <Widget>[
              CardRow(
                label: MoodJournalPage.title,
                subtitle: MoodViewPlaceholder.openJournal,
                glyph: DialGlyph.right,
                onTap: () => MoodJournalPage.open(context),
              ),
            ],
          ),
      ],
    );
  }
}
