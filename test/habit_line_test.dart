import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/habit_line.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/usage_series.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/trends/trends_chart.dart';
import 'package:tracker/widgets/line_offer.dart';
import 'package:tracker/widgets/rejected_writes_banner.dart';
import 'package:tracker/widgets/tally_row.dart';

import 'fake_writes.dart';
import 'fakes.dart';

Vice _wine({HabitLine? line, bool archived = false}) => Vice(
  id: 'wine',
  name: 'Wine',
  unit: Unit.drink,
  ownerID: ownerID,
  createdAt: Timestamp.fromMillisecondsSinceEpoch(0),
  archived: archived,
  unitLabel: 'glasses',
  unitSingular: 'glass',
  line: line,
);

void main() {
  test('Trends counts the buckets over the line and says so', () {
    const HabitLine line = HabitLine(3, LinePeriod.day);
    final UsageRange range = usageRange(DateTime(2026, 11, 13), 7, 1);
    final List<double> totals = <double>[1, 3, 4, 0, 5, 2, 3];
    expect(TrendsChart.overLine(totals, line), 2);
    expect(
      TrendsChart.summary(
        vice: _wine(line: line),
        range: range,
        totals: totals,
        smoothingWindow: 1,
        line: line,
      ),
      contains('A dashed line marks your line, 3 a day; 2 days over it.'),
    );
  });

  group('Insights offer', () {
    late FakeTrackerWrites writes;
    setUp(() => writes = FakeTrackerWrites());

    Future<void> pumpOffer(WidgetTester tester, Vice vice) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            trackerWritesProvider.overrideWithValue(writes),
            memoryJournal(),
            userProvider.overrideWith((ref) => Stream.value(FakeUser(ownerID))),
            viceListProvider.overrideWithValue(AsyncData<List<Vice>>([vice])),
          ],
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            builder: rejectedWritesBuilder,
            home: const Scaffold(body: LineOffer(habitId: 'wine', cut: 3)),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('with no line, marks the amount a day as the line', (
      tester,
    ) async {
      await pumpOffer(tester, _wine());
      expect(find.text(LineOffer.offerNote('Wine')), findsOneWidget);
      await tester.tap(find.text("Mark 3 a day as Wine's line"));
      await tester.pumpAndSettle();
      expect(writes.writes, [
        const Write('updateVice', 'wine', <String, Object?>{
          'line': HabitLine(3, LinePeriod.day),
        }),
      ]);
      expect(find.text("Wine's line: 3 glasses a day"), findsOneWidget);
    });

    testWidgets('without the journal key it writes nothing', (tester) async {
      writes.canCreate = false;
      await pumpOffer(tester, _wine());
      await tester.tap(find.byType(OutlinedButton));
      await tester.pumpAndSettle();
      expect(writes.writes, isEmpty);
    });
  });
}
