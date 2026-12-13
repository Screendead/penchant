// The words that refuse a child's meal (lib/train/kitchen/child_food.dart)
// are functions/coach/children.js's: coach_talk_fixture.json's `childFood`
// holds both to them. The fixture's cases run through the device in
// train_coach_apply_test.dart.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/kitchen/child_food.dart';

void main() {
  final Map<String, Object?> f =
      (jsonDecode(File('functions/coach_talk_fixture.json').readAsStringSync())
              as Map<String, Object?>)['childFood']!
          as Map<String, Object?>;
  List<String> words(String key) => <String>[
    for (final Object? w in f[key]! as List<Object?>) w! as String,
  ];

  test('the lists are the server\'s', () {
    expect(milkWords, words('milk'));
    expect(soyaWords, words('soya'));
    expect(eggWords, words('egg'));
    expect(nutWords, words('nut'));
    expect(peanutWords, words('peanut'));
    expect(sesameWords, words('sesame'));
    expect(allergenSynonyms, f['synonyms']);
    expect(plantWords, words('plant'));
    expect(milkAfter, words('after'));
    expect(unverifiedWords, words('unverified'));
    expect(freeFromWords, words('freeFrom'));
    expect(<Object?>[
      for (final ChildFoodRule r in underFiveRules) r.toJson(),
    ], f['underFive']);
    expect(<Object?>[
      for (final ChildFoodRule r in underSixteenRules) r.toJson(),
    ], f['underSixteen']);
  });

  test('plant versions pass by name, and every cow\'s, goat\'s or sheep\'s '
      'milk is refused', () {
    const ChildCheck kid = ChildCheck(
      ref: 'c1',
      ageMonths: 13,
      eats: true,
      allergies: <ChildAllergy>[(name: 'milk', aliases: <String>[])],
      soya: false,
    );
    String? code(String name) => childFoodRefusal(name, kid)?.$1;
    for (final String ok in <String>[
      'Coconut milk',
      'Cocoa butter',
      'Butter beans',
      'Butternut squash',
      'Cream of tartar',
      'Dairy-free cheese',
      'Ground almonds',
      'Lemon juice',
      'Sugar snap peas',
    ]) {
      expect(code(ok), isNull, reason: ok);
    }
    for (final String no in <String>[
      'Lactose-free milk',
      'Goat\'s milk',
      'Buttered toast',
      'Crème fraîche',
      'Parmesan',
      'Soya yoghurt',
    ]) {
      expect(code(no), 'child_allergen', reason: no);
    }
    expect(code('Whole almonds'), 'child_food');
    expect(code('Rice drink'), 'child_food');
    expect(code('Naan'), 'child_unverified');
    for (final String compound in <String>[
      'Cheesecake',
      'Milkshake',
      'Buttercream',
      'Shortbread',
    ]) {
      expect(code(compound), 'child_allergen', reason: compound);
    }
    expect(code('Flatbread'), 'child_unverified');
    String? as(String allergy, String food) => childFoodRefusal(
      food,
      ChildCheck(
        ref: 'c1',
        ageMonths: 72,
        eats: true,
        allergies: <ChildAllergy>[(name: allergy, aliases: const <String>[])],
      ),
    )?.$1;
    expect(as('dairy', 'Butter'), 'child_allergen');
    expect(as('eggs', 'Egg noodles'), 'child_allergen');
    expect(as('soy', 'Tofu'), 'child_allergen');
    expect(as('peanuts', 'Peanut butter'), 'child_allergen');
    expect(as('nuts', 'Ground almonds'), 'child_allergen');
    expect(as('nuts', 'Nutmeg'), isNull);
    expect(milkWordIn('Oat milk'), isNull);
    expect(milkWordIn('Greek yoghurt'), 'yoghurt');
  });
}
