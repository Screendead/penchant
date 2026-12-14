// What leaves the device on the person's paste: the coach data copy holds
// its sections and none of the journal, habits or uids beside them.

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/coach/album.dart';
import 'package:tracker/train/coach/coach_data_copy.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';

void main() {
  test('the copy holds the coach, food and kitchen, and nothing else', () {
    final DateTime today = DateTime(2026, 12, 14);
    final DateTime at = DateTime(2026, 12, 14, 12, 5);
    const String self = 'uidSelfAAAA';
    const String partner = 'uidPartnerBBBB';
    final Food chilli = Food(
      name: 'Batch chilli',
      unit: FoodUnit.g,
      per100: const Nutrients(<Nutrient, double>{
        Nutrient.kcal: 120,
        Nutrient.proteinG: 9,
      }),
      source: FoodSource.estimate,
      at: at,
      counts: const FoodCounts(
        size: 100,
        habits: <HabitAmount>[HabitAmount('habitDocSecret', 1)],
      ),
    );
    final LoggedMeal lunch = LoggedMeal(
      MealEntry(
        day: today,
        text: 'Bowl of batch chilli',
        at: at,
        items: const <MealItem>[
          MealItem(
            name: 'Batch chilli',
            amount: 350,
            unit: AmountUnit.g,
            est: false,
            saved: true,
            nutrients: Nutrients(<Nutrient, double>{Nutrient.kcal: 420}),
          ),
        ],
      ),
      createdAt: at,
      id: 'meal1',
    );
    final String text = coachDataText(
      CoachDataInput(
        now: at,
        today: today,
        version: '1.2.3 (45)',
        caps: const <String>['train9'],
        messages: <CoachMessage>[
          CoachMessage(
            role: MessageRole.coach,
            at: at.add(const Duration(minutes: 1)),
            text: 'Saved your chilli.',
            trigger: CoachTrigger.message,
            outcomes: <ActionOutcome>[
              const ActionOutcome(
                type: 'save_food',
                applied: true,
                summary: 'Saved Batch chilli',
                undo: 'u1',
                meal: 'meal1',
              ),
              const ActionOutcome(
                type: 'log_weight',
                applied: true,
                summary: 'Logged 81.4 kg',
              ),
              ActionOutcome(
                type: 'log_habit',
                applied: true,
                summary: 'Logged 2 Lager',
                matched: <MatchedEntry>[
                  (entry: 'entry1', habit: 'Lager', at: at),
                ],
              ),
            ],
          ),
          CoachMessage(
            role: MessageRole.person,
            at: at,
            text: 'Made two batches of chilli',
            photos: const <String>['photoDocSecret'],
          ),
        ],
        foods: <Food>[chilli],
        album: <AlbumPhoto>[
          AlbumPhoto(
            id: 'f3',
            doc: 'photoDocSecret',
            at: at,
            kind: PhotoKind.meal,
            note: 'Two pots of chilli',
          ),
        ],
        undos: <UndoRecord>[
          UndoRecord(
            id: 'u1',
            at: at,
            until: at.add(const Duration(days: 1)),
            summary: 'Saved Batch chilli',
            changes: <String, Object?>{
              'foods': <String, Object?>{
                'add': <Object?>[chilli.toJson()],
              },
              'album': <String, Object?>{
                'add': <Object?>[
                  <String, Object?>{'id': 'f3', 'doc': 'photoDocSecret'},
                ],
              },
              'memory': <String, Object?>{
                'add': <Object?>['Journal secret about sleep'],
              },
            },
          ),
        ],
        meals: <LoggedMeal>[lunch],
        household: true,
        kitchen: <LoggedKitchenItem>[
          LoggedKitchenItem(
            KitchenItem(
              name: 'Kidney beans',
              place: KitchenPlace.values.first,
              at: at,
            ),
            id: 'k1',
            createdAt: at,
          ),
        ],
        plans: <LoggedMealPlan>[
          LoggedMealPlan(
            MealPlan(
              weekStart: DateTime(2026, 12, 14),
              kcal: 2400,
              at: at,
              kcals: const <String, int>{self: 2400, partner: 1900},
              days: <PlanDay>[
                PlanDay(
                  day: today,
                  meals: const <PlannedMeal>[
                    PlannedMeal(
                      slot: MealSlot.lunch,
                      name: 'Chilli and rice',
                      cooks: <String>{self},
                      portions: <String, double>{self: 1, partner: 1},
                    ),
                  ],
                ),
              ],
            ),
            id: 'p1',
            createdAt: at,
          ),
        ],
        selfUid: self,
      ),
    );

    for (final String held in <String>[
      '1.2.3 (45)',
      'train9',
      '## Coach chat',
      'Made two batches of chilli',
      'f3 meal: Two pots of chilli',
      'action save_food: applied',
      'stored: ',
      'meal now: ',
      '## Saved foods (1)',
      '## Meals since 2026-12-12 (1)',
      'Bowl of batch chilli',
      '## Kitchen, household (1)',
      'Kidney beans',
      '## Meal plans, this week and next (1)',
      'Chilli and rice',
      '"partner"',
    ]) {
      expect(text, contains(held));
    }
    for (final String kept in <String>[
      self,
      partner,
      'photoDocSecret',
      'Lager',
      'Journal secret',
      'habitDocSecret',
      '81.4',
    ]) {
      expect(text, isNot(contains(kept)));
    }
  });
}
