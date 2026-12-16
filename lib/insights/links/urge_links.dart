// The streams family's urge and check-in comparisons
// (docs/design/mood/stage-2.md, "Urges and check-ins"). Owned by the urges
// and check-ins piece. Urges and check-ins are inputs here, never an
// outcome and never in a total.

import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/urge_before_day.dart';
import 'package:tracker/insights/links/urge_check_in.dart';
import 'package:tracker/insights/links/urge_entry_amount.dart';

const List<LinkTest> urgeLinkTests = <LinkTest>[
  LinkTest(id: urgeBeforeDayId, run: urgeBeforeDay, words: urgeBeforeDayWords),
  LinkTest(
    id: urgeEntryAmountId,
    run: urgeEntryAmount,
    words: urgeEntryAmountWords,
  ),
  LinkTest(
    id: checkInBeforeUseId,
    run: checkInBeforeUse,
    words: checkInBeforeUseWords,
  ),
];
