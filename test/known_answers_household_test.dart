// Writes the household known-answer vectors from the real Dart code: the key
// two kitchen items are one by when a member's kitchen is brought in
// (kitchenItemKey), and the `settings/broughtIn` ledger (HouseholdBroughtIn:
// fromJson, toJson, adding at its cap of 16, onlyOf). The ids themselves are
// in 05-key-ids. Skipped unless a directory is given:
//
//   TZ=Europe/London flutter test test/known_answers_household_test.dart \
//     --dart-define=KNOWN_ANSWERS_DIR=<repo>/fixtures/known-answers

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/household/household_bring_in.dart';
import 'package:tracker/household/household_key.dart';
import 'package:tracker/household/household_remote.dart'
    show householdBroughtInDoc;
import 'package:tracker/train/kitchen/kitchen_item.dart';

const String _dir = String.fromEnvironment('KNOWN_ANSWERS_DIR');

typedef _Item = ({String name, KitchenUnit? unit});

const List<_Item> _items = <_Item>[
  (name: 'Eggs', unit: KitchenUnit.item),
  (name: 'egg', unit: KitchenUnit.item),
  (name: '  Baby   Carrots ', unit: KitchenUnit.g),
  (name: 'Glass', unit: null),
  (name: 'Peas', unit: KitchenUnit.g),
  (name: 'Gas', unit: null),
  (name: 'Oats', unit: KitchenUnit.g),
  (name: 'Hummus', unit: KitchenUnit.g),
  (name: 'Lentils', unit: KitchenUnit.ml),
  (name: 'Crème Fraîche', unit: KitchenUnit.ml),
  (name: 'TOMATOES', unit: KitchenUnit.item),
  (name: 'Bus', unit: KitchenUnit.item),
];

Map<String, Object?> _ledger(HouseholdBroughtIn l) => l.toJson();

final Map<String, Map<String, Object?> Function()>
sets = <String, Map<String, Object?> Function()>{
  '39-household-ids': () {
    final DateTime at = DateTime.utc(2026, 1, 5, 12);
    final List<String> many = <String>[
      for (int i = 1; i <= 18; i++) 'uid-${i.toString().padLeft(2, '0')}',
    ];
    final List<Map<String, Object?>> reads = <Map<String, Object?>>[
      for (final Object? json in <Object?>[
        <String, Object?>{
          'v': 1,
          'members': <Object?>['a', 'b'],
        },
        <String, Object?>{
          'v': 1,
          'members': <Object?>['a', '', 7, 'a', 'x' * 129, 'x' * 128],
        },
        <String, Object?>{'v': 1, 'members': many},
        <String, Object?>{'v': 2},
        'not a map',
        null,
      ])
        <String, Object?>{
          'json': json,
          'members': HouseholdBroughtIn.fromJson(json).members.toList(),
        },
    ];
    HouseholdBroughtIn grown = const HouseholdBroughtIn(<String>{});
    final List<Map<String, Object?>> adds = <Map<String, Object?>>[];
    for (final String uid in many) {
      grown = grown.adding(uid);
      adds.add(<String, Object?>{'add': uid, 'stored': _ledger(grown)});
    }
    final HouseholdBroughtIn again = grown.adding('uid-18');
    return <String, Object?>{
      'generator': 'test/known_answers_household_test.dart',
      'pins':
          'kitchenItemKey and HouseholdBroughtIn (lib/household/household_bring_in.dart); the ids are in 05-key-ids',
      'broughtInDoc': householdBroughtInDoc,
      'kept': HouseholdBroughtIn.kept,
      'cases': <Map<String, Object?>>[
        for (final _Item i in _items)
          <String, Object?>{
            'part': 'kitchenItemKey',
            'name': i.name,
            'unit': i.unit?.name,
            'key': kitchenItemKey(
              KitchenItem(
                name: i.name,
                place: KitchenPlace.cupboard,
                at: at,
                amount: i.unit == null ? null : 1,
                unit: i.unit,
              ),
            ),
          },
        for (final Map<String, Object?> r in reads)
          <String, Object?>{'part': 'ledgerRead', ...r},
        for (final Map<String, Object?> a in adds)
          <String, Object?>{'part': 'ledgerAdd', ...a},
        <String, Object?>{
          'part': 'ledgerAddAgain',
          'add': 'uid-18',
          'stored': _ledger(again),
        },
        <String, Object?>{
          'part': 'ledgerOnlyOf',
          'members': <String>['a', 'b', 'c'],
          'of': <String>['b', 'c', 'd'],
          'stored': _ledger(
            const HouseholdBroughtIn(<String>{
              'a',
              'b',
              'c',
            }).onlyOf(<String>['b', 'c', 'd']),
          ),
        },
        for (final (String shelf, String id) in <(String, String)>[
          ('kitchenItems', 'Xk3pL9qQm2Rt7vW1yZ0a'),
          ('mealPlans', '2026-01-05'),
          ('dependents', 'c8Jd0sPq'),
        ])
          <String, Object?>{
            'part': 'copiedId',
            'shelf': shelf,
            'id': id,
            'copied': copiedHouseholdDocId(shelf, id),
          },
        for (final (String shelf, String id) in <(String, String)>[
          ('kitchenItems', 'Xk3pL9qQm2Rt7vW1yZ0a'),
          ('dependents', 'c8Jd0sPq'),
        ])
          <String, Object?>{
            'part': 'broughtInId',
            'uid': 'Hq2mUuJ8bVfT0cXaZ1yW3eRk9sP4',
            'shelf': shelf,
            'sourceId': id,
            'id': broughtInDocId('Hq2mUuJ8bVfT0cXaZ1yW3eRk9sP4', shelf, id),
          },
      ],
    };
  },
};

void main() {
  test('writes the household known-answer vectors', () async {
    expect(
      DateTime(2026, 7, 1).timeZoneName,
      'BST',
      reason: 'Run with TZ=Europe/London',
    );
    for (final MapEntry<String, Map<String, Object?> Function()> e
        in sets.entries) {
      final File file = File('$_dir/${e.key}.json');
      await file.parent.create(recursive: true);
      await file.writeAsString(
        '${const JsonEncoder.withIndent('  ').convert(e.value())}\n',
      );
    }
  }, skip: _dir.isEmpty ? 'Set --dart-define=KNOWN_ANSWERS_DIR' : false);
}
