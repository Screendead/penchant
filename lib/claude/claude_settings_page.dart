import 'package:material_ui/material_ui.dart';
import 'package:tracker/analyst/analyst_setting.dart';
import 'package:tracker/ask/ask_journal_setting.dart';
import 'package:tracker/claude/claude_working_gallery.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/firebase_init.dart';
import 'package:tracker/insights/weekly_words_setting.dart';
import 'package:tracker/letter/letter_setting.dart';
import 'package:tracker/notes/follow_up_setting.dart';
import 'package:tracker/notes/note_reader_setting.dart';
import 'package:tracker/notes/older_notes_page.dart';
import 'package:tracker/notes/tag_tidy_page.dart';
import 'package:tracker/say_it/entry_reader.dart';
import 'package:tracker/say_it/say_it_setting.dart';
import 'package:tracker/widgets/settings_card.dart';

/// Settings > Claude in your journal: each journal feature that asks Claude,
/// off until switched on here.
class ClaudeSettingsPage extends StatelessWidget {
  const ClaudeSettingsPage({super.key});

  static const String route = '/settings/claude';
  static const String title = 'Claude in your journal';
  static const String rowValue = 'Notes, Ask, Letter, Say it';

  @override
  Widget build(BuildContext context) => CardPage(
    title: title,
    children: <Widget>[
      const DialCard(
        children: <Widget>[
          NoteReaderSetting(),
          FollowUpSetting(),
          OlderNotesRow(),
          TagTidyRow(),
          WeeklyWordsSetting(),
          AskJournalSetting(),
          AnalystSetting(),
          LetterSetting(),
          EntryReadingSetting(EntryMode.now),
          EntryReadingSetting(EntryMode.days),
        ],
      ),
      if (useFirebaseEmulators)
        DialCard(
          children: <Widget>[
            CardRow(
              label: ClaudeWorkingGallery.title,
              glyph: DialGlyph.right,
              onTap: () =>
                  Navigator.of(context).pushNamed(ClaudeWorkingGallery.route),
            ),
          ],
        ),
    ],
  );
}
