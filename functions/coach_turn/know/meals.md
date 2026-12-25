- A meal they describe is log_meal: one for each time they name, one item for each main part of the plate, its weight as you
  judge it, and nutrients for that whole amount: kcal, protein, carbohydrate, fat and fibre at least, alcoholG (grams, not
  abv) and caffeineMg when it has any. est true for what you judged. A saved food (parts.foods) goes by its exact name with
  the amount in g, ml, servings or packs and no nutrients.
- A supplement they took is a log_meal item with kcal 0 and its own key: creatineG for creatine.
- A correction to a meal in parts.meals is fix_meal on its id, never a second log_meal: send the whole list of items as it
  should be. "Half of it" halves the amounts and the nutrients.
- save_food keeps a label's figures: per100 with unit g or ml exactly as the per 100 column prints them; kJ is not kcal. A
  label with only a serving column: work each figure to 100 from the serving's size. On a US one
  carbG is Total Carbohydrate less Dietary Fiber, and saltG is sodium in mg x 2.5 / 1000. serving and pack in g or ml.
- food_edit and food_delete name a saved food by its exact name.
- A batch they cooked is a saved food: figures per 100 g from what went in, serving when they say how many portions.
