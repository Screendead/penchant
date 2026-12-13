import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/account/account.dart';
import 'package:tracker/account/export.dart';
import 'package:tracker/household/household_lifecycle.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';

import 'kitchen_fixtures.dart';

final DateTime _monday = DateTime.utc(2026, 11, 2, 9, 30);

AccountData _data() => AccountData(
  vices: <StoredDocument>[
    (
      id: 'v1',
      data: <String, dynamic>{
        'name': 'Coffee, "flat white"\nlarge',
        'unit': 'drink',
        'ownerID': 'owner',
        'createdAt': Timestamp.fromDate(_monday),
        'archived': false,
      },
    ),
  ],
  activities: <StoredDocument>[
    (
      id: 'a2',
      data: <String, dynamic>{
        'viceID': 'gone',
        'quantity': 1,
        'amount': 0.5,
        'ownerID': 'owner',
        'createdAt': Timestamp.fromDate(_monday.add(const Duration(hours: 2))),
      },
    ),
    (
      id: 'a1',
      data: <String, dynamic>{
        'viceID': 'v1',
        'quantity': 3,
        'ownerID': 'owner',
        'createdAt': Timestamp.fromDate(_monday),
        'note': 'kept although no field list names it',
        'triggers': <String>['work/meeting', 'Late, "very"'],
      },
    ),
  ],
);

void main() {
  test('the CSV has one row per activity, oldest first, quoted per RFC 4180, '
      'keeps an activity whose vice is gone, leaves a missing amount blank, '
      'and joins triggers, with the later columns at the end', () {
    expect(
      exportCsv(_data()),
      'time,vice,quantity,amount,unit,vice_id,entry_id,triggers,'
      'urge,note,time_zone,written_at,logged_via,'
      'follow_up_question,follow_up_quote,follow_up_answer,'
      'own_abv,own_caffeine_mg,strength_total,strength_unit,'
      'food,food_amount,food_unit,food_kcal,food_is_usual,meal_id\r\n'
      '2026-11-02T09:30:00.000Z,"Coffee, ""flat white""\nlarge",3,,drink,v1,a1,'
      '"work/meeting; Late, ""very""",,kept although no field list names it,'
      ',,,,,,,,,,,,,,,\r\n'
      '2026-11-02T11:30:00.000Z,,1,0.5,,gone,a2,,,,,,,,,,,,,,,,,,,\r\n',
    );
  });

  test('the CSV writes urge, zone, write time and source as stored', () {
    final String csv = exportCsv(
      AccountData(
        vices: const <StoredDocument>[],
        activities: <StoredDocument>[
          (
            id: 'a',
            data: <String, dynamic>{
              'viceID': 'v',
              'quantity': 1,
              'createdAt': Timestamp.fromDate(_monday),
              'urge': 4,
              'zone': 'Europe/London',
              'writtenAt': DateTime.utc(2026, 11, 2, 21).millisecondsSinceEpoch,
              'loggedVia': 'sheet',
            },
          ),
        ],
      ),
    );
    expect(
      csv.split('\r\n')[1],
      endsWith(',4,,Europe/London,2026-11-02T21:00:00.000Z,sheet,,,,,,,,,,,,,'),
    );
  });

  test("the CSV writes an entry's own strength and what it comes to", () {
    final String csv = exportCsv(
      AccountData(
        vices: const <StoredDocument>[
          (
            id: 'beer',
            data: <String, dynamic>{
              'name': 'Beer',
              'unit': 'drink',
              'strengthUnit': 'ukUnit',
              'servingMl': 500,
              'abv': 4,
            },
          ),
        ],
        activities: <StoredDocument>[
          (
            id: 'a',
            data: <String, dynamic>{
              'viceID': 'beer',
              'quantity': 2,
              'amount': 1.5,
              'createdAt': Timestamp.fromDate(_monday),
              'abv': 6,
            },
          ),
        ],
      ),
    );
    // 6 × 500 ÷ 1000 × 1.5
    expect(csv.split('\r\n')[1], endsWith(',6.0,,4.5,ukUnit,,,,,,'));
  });

  test('the JSON holds every stored field, ids, and UTC ISO-8601 times', () {
    final Map<String, dynamic> json =
        jsonDecode(exportJson(_data(), _monday)) as Map<String, dynamic>;
    expect(json['exportedAt'], '2026-11-02T09:30:00.000Z');
    expect(json['vices'], <Object>[
      <String, Object>{
        'id': 'v1',
        'name': 'Coffee, "flat white"\nlarge',
        'unit': 'drink',
        'ownerID': 'owner',
        'createdAt': '2026-11-02T09:30:00.000Z',
        'archived': false,
      },
    ]);
    final List<dynamic> activities = json['activities'] as List<dynamic>;
    expect(activities, hasLength(2));
    expect(
      activities.firstWhere((dynamic a) => a['id'] == 'a1')['note'],
      'kept although no field list names it',
    );
  });

  test('an export is a dated CSV and a dated JSON file', () {
    final List<ExportFile> files = exportFiles(_data(), _monday);
    expect(
      <String>[for (final ExportFile f in files) f.name],
      <String>[
        'penchant-entries-2026-11-02.csv',
        'penchant-export-2026-11-02.json',
      ],
    );
    expect(
      <String>[for (final ExportFile f in files) f.mimeType],
      <String>['text/csv', 'application/json'],
    );
  });

  test('each photo sent to the coach is a JPEG of its own, left out of the '
      'JSON', () {
    final Uint8List jpeg = Uint8List.fromList(<int>[0xFF, 0xD8, 0xFF, 1]);
    final AccountData data = AccountData(
      vices: const <StoredDocument>[],
      activities: const <StoredDocument>[],
      coachPhotos: <StoredDocument>[
        (
          id: 'p1',
          data: <String, dynamic>{
            'ownerID': 'owner',
            'createdAt': Timestamp.fromDate(_monday),
            'jpeg': Blob(jpeg),
          },
        ),
      ],
    );
    final ExportFile photo = exportFiles(data, _monday).last;
    expect(photo.name, 'penchant-photo-2026-11-02-p1.jpg');
    expect(photo.mimeType, 'image/jpeg');
    expect(photo.bytes, jpeg);
    final Map<String, dynamic> json =
        jsonDecode(exportJson(data, _monday)) as Map<String, dynamic>;
    expect((json['coachPhotos'] as List<dynamic>).single, <String, Object?>{
      'id': 'p1',
      'ownerID': 'owner',
      'createdAt': '2026-11-02T09:30:00.000Z',
    });
  });

  test('an entry says what food it was, and a food what it counted as', () {
    final Timestamp at = Timestamp.fromDate(_monday);
    final AccountData data = AccountData(
      vices: <StoredDocument>[
        (id: 'v1', data: <String, dynamic>{'name': 'Energy drinks'}),
      ],
      activities: <StoredDocument>[
        for (final String id in <String>['a1', 'a2'])
          (
            id: id,
            data: <String, dynamic>{
              'viceID': 'v1',
              'quantity': 1,
              'createdAt': at,
            },
          ),
      ],
      meals: <StoredDocument>[
        (
          id: 'a1',
          data: <String, dynamic>{
            'createdAt': at,
            'v': 1,
            'day': '2026-11-02',
            'time': '09:30',
            'text': 'Energy drink',
            'via': 'tap',
            'at': _monday.millisecondsSinceEpoch,
            'items': <Object?>[
              <String, Object?>{
                'name': 'Energy drink',
                'food': true,
                'amount': 1,
                'unit': 'pack',
                'est': false,
                'nutrients': <String, Object?>{'kcal': 235},
                'guess': true,
                'counts': <Object?>[
                  <String, Object?>{'habit': 'v1', 'amount': 1, 'entry': 'a1'},
                  <String, Object?>{
                    'habit': 'gone',
                    'amount': 0.5,
                    'entry': 'a9',
                  },
                ],
              },
            ],
          },
        ),
      ],
    );
    final List<String> rows = exportCsv(data).split('\r\n');
    expect(rows[1], endsWith(',Energy drink,1,pack,235,true,a1'));
    expect(rows[2], endsWith(',,,,,,'));
    final String food = exportFoodCsv(data).split('\r\n')[1];
    expect(
      food,
      startsWith(
        '2026-11-02,09:30,Energy drink,Energy drink,1,pack,false,true,'
        '1 Energy drinks; 0.5 gone,a1; a9,tap,2026-11-02T09:30:00.000Z,a1,235,',
      ),
    );
    final Map<String, dynamic> json =
        jsonDecode(exportJson(data, _monday)) as Map<String, dynamic>;
    final List<dynamic> activities = json['activities'] as List<dynamic>;
    expect((activities.first as Map<String, dynamic>)['food'], <String, Object>{
      'meal': 'a1',
      'name': 'Energy drink',
      'amount': 1,
      'unit': 'pack',
      'guess': true,
    });
    expect((activities.last as Map<String, dynamic>)['food'], isNull);
    expect(<String>[
      for (final ExportFile f in exportFiles(data, _monday)) f.name,
    ], contains('penchant-food-2026-11-02.csv'));
  });

  group('a household', () {
    AccountData withHousehold(HouseholdExport h) => AccountData(
      vices: const <StoredDocument>[],
      activities: const <StoredDocument>[],
      household: h,
    );

    test('its kitchen and plans are CSVs beside the journal\'s, and the '
        'member\'s own summary its JSON', () {
      final List<ExportFile> files = exportFiles(
        withHousehold(
          HouseholdExport(
            kitchen: kitchenItems(),
            plans: kitchenPlans(),
            summary: const <String, Object?>{'name': 'Al'},
          ),
        ),
        _monday,
      );
      final Map<String, ExportFile> byName = <String, ExportFile>{
        for (final ExportFile f in files) f.name: f,
      };
      expect(byName.keys, <String>[
        'penchant-entries-2026-11-02.csv',
        'penchant-export-2026-11-02.json',
        'penchant-household-kitchen-2026-11-02.csv',
        'penchant-household-meal-plans-2026-11-02.csv',
        'penchant-household-summary-2026-11-02.json',
      ]);
      final List<String> kitchen =
          byName['penchant-household-kitchen-2026-11-02.csv']!.contents
              .trim()
              .split('\r\n');
      expect(kitchen.first, kitchenCsvHeader.join(','));
      expect(kitchen, hasLength(kitchenItems().length + 1));
      expect(kitchen.any((String row) => row.contains('Eggs')), isTrue);

      final List<String> plans =
          byName['penchant-household-meal-plans-2026-11-02.csv']!.contents
              .trim()
              .split('\r\n');
      expect(plans.first, mealPlansCsvHeader.join(','));
      final int meals = <int>[
        for (final LoggedMealPlan p in kitchenPlans())
          for (final PlanDay d in p.plan.days) d.meals.length,
      ].fold(0, (int a, int b) => a + b);
      expect(plans, hasLength(meals + 1));
      expect(plans[1], startsWith('2026-12-07,2026-12-07,'));
      expect(
        jsonDecode(
          byName['penchant-household-summary-2026-11-02.json']!.contents,
        ),
        <String, Object?>{'name': 'Al'},
      );
    });

    test('a leftover row names its day and takes its source\'s figures', () {
      final String csv = mealPlansCsv(kitchenPlans(next: false));
      final List<String> leftovers = <String>[
        for (final String row in csv.trim().split('\r\n').skip(1))
          if (row.split(',')[12].isNotEmpty) row,
      ];
      expect(leftovers, isNotEmpty);
      for (final String row in leftovers) {
        expect(row.split(',')[6], isNotEmpty, reason: row);
      }
    });

    test('an empty household adds no files', () {
      expect(
        exportFiles(
          withHousehold(
            const HouseholdExport(
              kitchen: <LoggedKitchenItem>[],
              plans: <LoggedMealPlan>[],
            ),
          ),
          _monday,
        ),
        hasLength(2),
      );
    });
  });
}
