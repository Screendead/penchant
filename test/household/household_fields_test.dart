// What the household's Dart writes hold against what firestore.rules accepts
// for them, without the emulator: each create's key set is the rules'
// `hasOnly` list, and each update changes only the keys the rules allow.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/household/household_remote.dart';

void main() {
  final String rules = File('firestore.rules').readAsStringSync();

  // The `match` block that starts at [header], up to the next one at the
  // same depth.
  String block(String header) {
    final int start = rules.indexOf(header);
    expect(start, isNot(-1), reason: header);
    int depth = 0;
    for (
      int i = rules.indexOf('{', start + header.length);
      i < rules.length;
      i++
    ) {
      if (rules[i] == '{') depth++;
      if (rules[i] == '}' && --depth == 0) return rules.substring(start, i);
    }
    fail('unclosed $header');
  }

  Set<String> listAfter(String text, String marker) {
    final int at = text.indexOf(marker);
    expect(at, isNot(-1), reason: marker);
    final int open = text.indexOf('[', at);
    final int close = text.indexOf(']', open);
    return <String>{
      for (final RegExpMatch m in RegExp(
        r"'([^']+)'",
      ).allMatches(text.substring(open, close)))
        m.group(1)!,
    };
  }

  Set<String> createKeys(String header) {
    final String b = block(header);
    final String create = b.substring(b.indexOf('allow create'));
    return listAfter(create, 'keys().hasOnly(');
  }

  Set<String> updateKeys(String header) {
    final String b = block(header);
    final String update = b.substring(b.indexOf('allow update'));
    return listAfter(update, 'changedKeys().hasOnly(');
  }

  final Uint8List bytes = Uint8List(61);
  final DateTime at = DateTime(2026, 12, 13);

  test('a new household', () {
    final String household = rules.substring(
      rules.indexOf('match /households/{hid}'),
      rules.indexOf('match /keys/{uid}', rules.indexOf('match /households/')),
    );
    expect(
      householdCreateFields(
        const HouseholdRecord(
          hid: 'h',
          members: <String>['a'],
          createdBy: 'a',
          keyID: 'k',
        ),
      ).keys.toSet(),
      listAfter(
        household.substring(household.indexOf('allow create')),
        'keys().hasOnly(',
      ),
    );
    // A join changes only the members and the invite it used.
    expect(
      householdJoinFields('b', 'i').keys.toSet(),
      listAfter(household, 'changedKeys().hasOnly('),
    );
  });

  test("a member's wrap", () {
    final String household = block('match /households/{hid}');
    final String keys = household.substring(
      household.indexOf('match /keys/{uid}'),
    );
    expect(
      householdWrapFields(bytes).keys.toSet(),
      listAfter(keys, 'keys().hasOnly('),
    );
  });

  test('an invite', () {
    expect(
      householdInviteFields(
        hid: 'h',
        sealedKey: bytes,
        createdBy: 'a',
        expiresAt: at,
      ).keys.toSet(),
      createKeys('match /householdInvites/{inviteID}'),
    );
  });

  for (final String shelf in <String>[
    'match /kitchenItems/{itemID}',
    'match /mealPlans/{weekStart}',
    'match /batches/{batchID}',
    'match /settings/{docID}',
  ]) {
    test('a shelf document: $shelf', () {
      final String household = block('match /households/{hid}');
      final String inner = household.substring(household.indexOf(shelf));
      expect(
        shelfCreateFields(bytes, createdAt: at).keys.toSet(),
        listAfter(
          inner.substring(inner.indexOf('allow create')),
          'keys().hasOnly(',
        ),
      );
      expect(
        shelfUpdateFields(bytes, rev: 2).keys.toSet(),
        listAfter(
          inner.substring(inner.indexOf('allow update')),
          'changedKeys().hasOnly(',
        ),
      );
    });
  }

  test("a household plan's ticks change alone", () {
    final String household = block('match /households/{hid}');
    final String plans = household.substring(
      household.indexOf('match /mealPlans/{weekStart}'),
    );
    final String update = plans.substring(plans.indexOf('allow update'));
    expect(
      planTicksFields(bytes).keys.toSet(),
      listAfter(
        update.substring(update.indexOf('||')),
        'changedKeys().hasOnly(',
      ),
    );
  });

  test("a member's summary", () {
    final String household = block('match /households/{hid}');
    final String inner = household.substring(
      household.indexOf('match /summaries/{uid}'),
    );
    expect(
      summaryCreateFields(bytes).keys.toSet(),
      listAfter(
        inner.substring(inner.indexOf('allow create')),
        'keys().hasOnly(',
      ),
    );
    expect(
      summaryUpdateFields(bytes).keys.toSet(),
      listAfter(
        inner.substring(inner.indexOf('allow update')),
        'changedKeys().hasOnly(',
      ),
    );
  });

  test("a personal kitchen item's change holds no rev, unlike a "
      "household one's", () {
    expect(updateKeys('match /kitchenItems/{itemID}'), <String>{'sealed'});
  });
}
