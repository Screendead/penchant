// Every integration file in one app build: flutter test rebuilds and reinstalls
// the app for each file it is given. Each file still runs alone.

import 'package:flutter_test/flutter_test.dart';

import 'account_test.dart' as account_test;
import 'ask_test.dart' as ask_test;
import 'backup_test.dart' as backup_test;
import 'bounded_queries_test.dart' as bounded_queries_test;
import 'category_migration_test.dart' as category_migration_test;
import 'cold_start_test.dart' as cold_start_test;
import 'coach_photos_test.dart' as coach_photos_test;
import 'day_note_test.dart' as day_note_test;
import 'guest_test.dart' as guest_test;
import 'household_test.dart' as household_test;
import 'keyboard_test.dart' as keyboard_test;
import 'kitchen_test.dart' as kitchen_test;
import 'offline_test.dart' as offline_test;
import 'rejected_write_test.dart' as rejected_write_test;
import 'sealed_fields_test.dart' as sealed_fields_test;
import 'sealing_migration_test.dart' as sealing_migration_test;
import 'smoke_test.dart' as smoke_test;
import 'write_flows_test.dart' as write_flows_test;

void main() {
  group('account_test', account_test.main);
  group('ask_test', ask_test.main);
  group('backup_test', backup_test.main);
  group('bounded_queries_test', bounded_queries_test.main);
  group('category_migration_test', category_migration_test.main);
  group('cold_start_test', cold_start_test.main);
  group('coach_photos_test', coach_photos_test.main);
  group('day_note_test', day_note_test.main);
  group('guest_test', guest_test.main);
  group('household_test', household_test.main);
  group('keyboard_test', keyboard_test.main);
  group('kitchen_test', kitchen_test.main);
  group('offline_test', offline_test.main);
  group('rejected_write_test', rejected_write_test.main);
  group('sealed_fields_test', sealed_fields_test.main);
  group('sealing_migration_test', sealing_migration_test.main);
  group('smoke_test', smoke_test.main);
  group('write_flows_test', write_flows_test.main);
}
