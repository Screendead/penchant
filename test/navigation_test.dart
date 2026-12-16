import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/account_settings.dart';
import 'package:tracker/errors/not_found.dart';
import 'package:tracker/main.dart';
import 'package:tracker/manage_data.dart';
import 'package:tracker/settings.dart';
import 'package:tracker/train/rewards/rewards_page.dart';
import 'package:tracker/vice_activity_editor_page.dart';
import 'package:tracker/vice_activity_history_page.dart';
import 'package:tracker/vice_form.dart';
import 'package:tracker/deleted_habit_page.dart';
import 'package:tracker/claude/claude_settings_page.dart';


void main() {
  group('routes', () {
    // Every name the app pushes.
    const Map<String, Type> pages = <String, Type>{
      '/manage-data': ManageData,
      '/deleted-habit': DeletedHabitPage,
      '/settings': Settings,
      '/settings/account': AccountSettings,
      '/settings/claude': ClaudeSettingsPage,
      '/vices/add': ViceForm,
      '/vices/v1/edit': EditVice,
      '/vices/v1/activities': ViceActivityHistoryPage,
      '/vices/v1/activities/a1': ViceActivityEditorPage,
      '/train/record': RewardsPage,
    };

    test('each pushed name opens its page', () {
      pages.forEach((String name, Type page) {
        expect(routePage(name).runtimeType, page, reason: name);
      });
      expect(routePage('/vices/v1/delete'), isA<NotFound>());
      expect(routePage('/settings/privacy'), isA<NotFound>());
    });

    test('the edit route passes the vice id through', () {
      expect((routePage('/vices/v1/edit') as EditVice).viceID, 'v1');
    });
  });
}
