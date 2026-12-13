import 'package:tracker/train/kitchen/kitchen_item.dart';

KitchenItem eggs(double n) => KitchenItem(
  name: 'Eggs',
  place: KitchenPlace.fridge,
  amount: n,
  unit: KitchenUnit.item,
  at: DateTime(2026, 12, 13, 9),
  via: KitchenVia.person,
);
