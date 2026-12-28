'use strict';

// The coach's action tools by area, the journal's, food's and training's, and the check every proposal
// passes before it reaches a reply. Each action's schema is the phone's own (contract/actions.schema.json); the plan
// and its sessions also pass the frozen coachTalk's checks of the same name, against the menu, kit and loads.

const fs = require('node:fs');
const path = require('node:path');
const coachTalk = require('../coach_talk.js');
const { checkNutrients } = require('../coach/food.js');
const catalogue = require('./catalogue.js');
const { localNow } = require('./clock.js');

const contract = (name) => JSON.parse(fs.readFileSync(path.join(__dirname, 'contract', name), 'utf8'));
const MENU = contract('menu.json');
const MOODS = contract('moods.json');
const INTAKE = contract('intake.json');

const FROZEN = new Map(coachTalk.TOOLS6.map((t) => [t.name, t]));
const FROZEN_CAPS = ['train2', 'train3', 'train4', 'train5', 'train6'];
// The cap of a phone that applies every action of its catalogue from a talk reply.
const ACTS_CAP = 'acts1';

const WHEN = 'yyyy-MM-ddTHH:mm on their clock, left out for now';

// [action id, the model's name for it, what it is for]. A frozen name is kept where the frozen checks read it.
const ENTRY = ['entry.log', 'entry_log', `Log something they had or did now or earlier: habitId, quantity in the habit's unit, at (${WHEN}).`];
const MEAL = ['meal.log', 'log_meal', 'Log a meal or a drink they had: day, time (HH:mm) when they say, text their words, items. Each item\'s nutrients are your estimate for its whole amount: kcal, proteinG, carbG, fatG and fibreG, and alcoholG (grams) or caffeineMg when it has any. A saved food goes by its exact name in parts.foods, with unit serving and amount 1 unless they say a size or a count, and no nutrients: the app has them. counts on an item logs it on the habits that count it as well.'];
const JOURNAL = [
  ['habit.create', 'habit_create', 'Make a habit to count. unit item (with unitLabel plural and unitSingular, "coffees", "coffee"), time, puff, drink, minute or hour; category; costPerUnit with currency when they say what one costs.'],
  ['habit.edit', 'habit_edit', 'Change a habit: only the fields that change. Renaming is name. aliases replaces its other names. What they say of the habit itself is set here: "my coffee is 95 mg a cup", "a glass is 175 ml at 13%" (strength: caffeineMg in unit mg; abv and servingMl in unit ukUnit, or the one parts.habits gives it), "it costs me 3.50".'],
  ['habit.setLine', 'habit_set_line', 'Set the line they want to stay under: amount for each period (day or week); amount null takes it away.'],
  ['habit.archive', 'habit_archive', 'Put a habit away: its entries stay.'],
  ['habit.unarchive', 'habit_unarchive', 'Bring an archived habit back.'],
  ENTRY,
  ['entry.edit', 'entry_edit', 'Correct a logged entry by its id in parts.entries: quantity, at (yyyy-MM-ddTHH:mm on their clock), abv or caffeineMg.'],
  ['entry.delete', 'entry_delete', 'Delete a logged entry by its id in parts.entries.'],
  ['entry.setContext', 'entry_context', 'Say what was going on for an entry by its id: note, tags, or urge 1 to 5.'],
  ['day.note', 'day_note', 'Write the note for a day (replaces what it says: look up notes first and keep what still holds).'],
  ['day.markClean', 'day_clean', 'Mark a day as one with none of the habits named, or of any when habitIds is left out.'],
  ['urge.log', 'urge_log', 'Log an urge for a habit they did not act on yet: level 1 to 5.'],
  ['urge.resolve', 'urge_resolve', 'Say how an urge in parts.urges went.'],
  ['urge.edit', 'urge_edit', 'Correct an urge by its id in parts.urges: level 1 to 5, or outcome.'],
  ['urge.delete', 'urge_delete', 'Delete an urge by its id in parts.urges.'],
  ['checkIn.answer', 'check_in_answer', 'Answer the open check-in in parts.checkIns with their urge now, copying its ids and times.'],
  ['mood.log', 'mood_log', `Log how they feel: family, then word when one fits, strength 1 to 5 when they say; at (${WHEN}).`],
  ['mood.edit', 'mood_edit', 'Correct a logged mood by its id in parts.mood.'],
  ['mood.delete', 'mood_delete', 'Delete a logged mood by its id in parts.mood.'],
  ['marker.add', 'mark_date', 'Mark a date they name ("the day I started the new job"): day, name in a few words of theirs, habitId only when they tie it to one habit.'],
  ['marker.remove', 'unmark_date', 'Remove a marked date by its id in parts.markers.'],
  ['callIt.guess', 'call_it', 'Their guess for this week ("about 10 coffees this week"): week is this week\'s Monday, low and high whole numbers, the same for one number.'],
  MEAL,
];
// The coach's own book, at every desk: what it keeps of them, and when it asks after them.
const BOOK = [
  ['coach.remember', 'remember', 'Keep a note about them for every later turn: note, one fact in plain words ("Can\'t stand running", "Works nights Wed to Fri"), and its topic. Never a habit\'s own strength, size, price or limit: that is habit_edit or habit_set_line.'],
  ['coach.forget', 'forget', 'Drop a note that no longer holds, by its id in parts.remembered.'],
  ['reminder.coachCheckIn', 'check_in_later', 'Ask after them later: at (yyyy-MM-ddTHH:mm on their clock, 07:00 to 21:59, at most 14 days ahead, one a day; a bare hour is the next one that suits it, so "at 9" about tonight\'s drinks is 21:00), topic, and text, the one line their lock screen shows: no figure, no link, no habit\'s name.'],
  ['reminder.dropCoachCheckIn', 'cancel_check_in', 'Cancel a check-in of yours: at is its ms in parts.coachBook.checkIns.'],
  ['coach.askQuestion', 'ask_question', 'Ask a question of your own that they can answer now or later under About you, when a gap in what you know limits what you can do: section, kind, text; choices for choice and multi; low and high for scale and number. ' +
    'Two or more questions always go here, one call each, and never in prose: they come up as one card that is answered a page at a time. Each text is one short question that stands alone. ' +
    `About you asks these already, so never ask them again: ${INTAKE.filter((q) => q.page).map((q) => q.id).join(', ')}.`],
];
// The photos they sent, for a phone that keeps them (PHOTOS_CAP).
const ALBUM = [
  ['photo.note', 'note_photo', 'Say what a new photo shows, once for each, so you know it by those words later: kind, and note, 120 characters at most.'],
  ['photo.delete', 'delete_photo', 'Delete a photo they sent, by its id in parts.album, only when they ask for it.'],
];
const PHOTO_TOOLS = ALBUM.map(([, name]) => name);
const WEIGHT = ['weight.log', 'weight_log', `Log a weigh-in they tell you: value in unit (kg or lb), waistCm, neckCm and hipsCm only from a tape, at (${WHEN}).`];
const AREAS_SET = ['areas.set', 'set_area', 'Put the Food tab in their bar or take it out when they ask: area is food, on true or false.'];
const ANSWER = ['intake.answer', 'intake_answer', 'Write down what they told you about themselves under the question it answers: exactly one of text, choices, number or yes, as that question takes.'];

const FOOD = [
  MEAL,
  ['meal.fix', 'fix_meal', 'Correct a logged meal by its id in parts.meals: only what changes; items replaces the whole list. A saved food in it as in log_meal.'],
  ['meal.delete', 'meal_delete', 'Delete a logged meal by its id in parts.meals.'],
  ['meal.countAs', 'meal_count_as', 'Count a logged meal\'s drink or snack as a habit too, or stop with habitId left out.'],
  ['food.save', 'save_food', 'Keep a food with its figures so it can be logged by name.'],
  ['food.edit', 'food_edit', 'Change a saved food, named by its exact name in parts.foods. counts: what one of it is on their habits ("a can is one energy drink"), which then holds however it is logged; [] for nothing.'],
  ['food.delete', 'food_delete', 'Delete a saved food, named by its exact name in parts.foods.'],
  ['mealPlan.editMeal', 'plan_meal', 'Put one dish in one slot of one day of their meal plan: day, slot, and dish: name, servings (how many it feeds), per (one serving\'s kcal, proteinG, carbG, fatG, fibreG), minutes to cook, 1 to 15 ingredients for the whole dish (unit g, ml, item, tsp or tbsp) and 3 to 6 short steps. mealID (parts.kitchen.plans) only to replace a planned meal.'],
  ['mealPlan.had', 'meal_had', 'Mark a planned meal eaten: planID and mealID from parts.kitchen.plans.'],
  ['mealPlan.setCook', 'set_cook', 'Set who cooks a planned meal in a household: planID and mealID from parts.kitchen.plans, cooks the member ids in parts.household.'],
  ['kitchen.add', 'kitchen_add', 'Add food they have: each item\'s name, place, amount with unit, opened and useBy when they say.'],
  ['kitchen.set', 'kitchen_set', 'Replace everything in one place when they list all of it.'],
  ['kitchen.edit', 'kitchen_edit', 'Change one kitchen item by its id; null clears amount, unit or useBy.'],
  ['kitchen.use', 'kitchen_use', 'Take an amount, in the item\'s own unit, out of kitchen items by id.'],
  ['kitchen.remove', 'kitchen_remove', 'Remove kitchen items by id when they are gone.'],
  ['shopping.add', 'shopping_add', 'Put one thing on the shopping list; amount and unit together or neither.'],
  ['shopping.remove', 'shopping_remove', 'Take a line added by hand off the shopping list by its id in parts.shopping.'],
  ['shopping.tick', 'shopping_tick', 'Tick a shopping line as bought: line is its id in parts.shopping.'],
  ['shopping.untick', 'shopping_untick', 'Untick a shopping line: line is its id in parts.shopping.'],
  ['dinner.setTime', 'dinner_time', 'Set when dinner is on the table, in minutes after midnight.'],
  ['spend.log', 'shop_log', `Log what a food shop cost: total, in their own currency, at (${WHEN}). With an id from parts.kitchen.shops, correct that shop.`],
  ['spend.delete', 'shop_delete', 'Delete a logged shop by its id in parts.kitchen.shops.'],
  ['child.draft', 'child_draft', 'Add a child, or change one\'s everyday details by childId from parts.household. dislikes and notes replace what they say: keep what still holds.'],
  ['child.offMeals', 'child_off_meals', 'Take a child off planned meals: planId and meals (each mealID) from parts.kitchen.plans.'],
  ['child.remove', 'child_remove', 'Take a child out of the app by childId from parts.household.'],
  ENTRY, WEIGHT, AREAS_SET, ANSWER, ...BOOK, ...ALBUM,
];

const TRAINING = [
  ['plan.setWeek', 'set_week', null],
  ['plan.setBlock', 'set_block', null],
  ['plan.recordRetest', 'record_retest', null],
  ['session.move', 'move_session', null],
  ['session.skip', 'skip_session', null],
  ['session.swapExercise', 'swap_exercise', null],
  ['session.adjustDose', 'adjust_dose', null],
  ['session.doToday', 'do_today', 'Bring a session of the coming days to today.'],
  ['session.add', 'add_session', 'Add one session on a day beside the plan: activity is a cardio move or a strength exercise from the menu; minutes for cardio.'],
  ['session.logWithoutPlayer', 'log_session', 'Log a workout they did without the app: kind, start (yyyy-MM-ddTHH:mm on their clock), minutes, and distanceM and effort (6 to 20) when they say.'],
  ['session.fixSet', 'fix_set', 'Correct one logged set: logId from parts.logs, step and set from 0.'],
  ['session.deleteLog', 'delete_log', 'Delete a logged session by its id in parts.logs.'],
  ['session.feedback', 'session_feedback', 'Keep how a logged session went, by its id in parts.logs: felt, effort 6 to 20, enjoy 1 to 5, note.'],
  ['session.morningCheck', 'morning_check', 'Keep how they feel the morning after a session, only while parts.trainingNow.morningCheck is there: its logID.'],
  ['training.setProfile', 'set_training', 'Set training up, or change it: weekdays (1 Monday to 7), trainAtMinute after midnight, equipment (replaces the list), cardio, and birthYear, which setting it up needs.'],
  ['training.setLoads', 'set_loads', 'The weights they own, in kg: dumbbells, kettlebells, and pairs true when they have two of each dumbbell.'],
  ['training.setStartWeek', 'set_start_week', 'Start the table programme afresh at one of its weeks, when they ask for the programme rather than your own weeks.'],
  ['coach.setRunsPlan', 'run_my_plan', 'Turn on or off "Let the coach run my plan": on, you write each new week yourself and it applies at once. parts.plan.runsPlan says how it is now.'],
  ['commitment.make', 'commit', 'Hold them to something countable they said they would do by a day: what, in their words without the day; by; measure (sessions of the plan, workouts of any kind, minutes or km); target. The app counts it and settles it.'],
  ['commitment.drop', 'let_off', 'Let them off something still open, by its id in parts.coachBook.commitments.'],
  ['coach.commend', 'commend', 'Praise something hard they did, once a week at most: title, a few words, and text, one or two sentences.'],
  ['coach.weeklyVerdict', 'weekly_verdict', 'Grade a week that is over, once: week is its Monday, grade A to F, text the paragraph they read under the letter.'],
  ['owed.writeOff', 'write_off_owed', 'Let an owed session go: owed is its ref in parts.ledger.'],
  ['workout.credit', 'credit_workout', 'Count a workout done outside the plan, by its id in parts.outsideTraining, as the session it made up for, or on top with session left out.'],
  ['coach.suggestPurchase', 'suggest_purchase', 'Suggest one thing to buy, from a page web_search found in this turn: open the buying guide first.'],
  ['purchase.mark', 'purchase_answer', 'Keep whether they bought something you suggested, by its id in parts.coachBook.purchases, unless it says so there. Bought, it goes into their kit (set_training), and you say in a sentence where it comes into their plan.'],
  ENTRY, WEIGHT, ANSWER, ...BOOK, ...ALBUM,
];

// Every action no desk holds, and why.
const NOT_TALKED = {
  undo: 'needs the token its receipt holds',
  'note.followUp': 'answered on its own card',
  'entry.food': 'picked from the saved foods, on the entry\'s page; what is told in words is meal.log',
  'entry.finish': 'the phone\'s own, giving a tap from the widget or the Watch its usual food',
  'food.countsAs': 'asked of the person after they log a food; told in words it is food.edit',
  'food.usual': 'what goes with every tap of a habit is set on the habit\'s page',
  'coach.shareTaps': 'what the coach may see is the person\'s to set, on What leaves the device',
  'household.setShares': 'changes what another person sees, so only its page does it',
  'child.save': 'a child\'s allergies, milk and checked labels are the parent\'s alone, on the child\'s page; the rest is child.draft',
  'child.setLadder': 'a milk ladder step is set by the parent on a clinician\'s word, on the child\'s page',
  'dinners.save': 'the calendar\'s blocks and each plate in grams, worked out by its page; who cooks is mealPlan.setCook',
  'shopping.setShop': 'which supermarket their list searches is picked from the shops the app can search, on its page',
  'weight.fix': 'a past weigh-in is corrected on its own page, where its weight, tape and time stand together',
  'weight.delete': 'a past weigh-in is deleted on its own page',
  'session.end': 'the player saves the session it ran',
  'session.fillHeart': 'the Watch\'s own figures, added to the log they belong to',
  'training.saveRack': 'handles, plates and dials are set on their own page; a list of weights is training.setLoads',
  'areas.firstChoice': 'the phone\'s own, on first run',
  'household.eveningSpans': 'the phone\'s own, from the calendar',
  'intake.copyOnce': 'the phone\'s own, moving old answers',
  'callIt.takeOver': 'the phone\'s own, bringing over the older app\'s guesses',
  'mood.missed': 'the phone\'s own, for a mood asked and not given',
  'intake.markStale': 'the phone\'s own, when an answer ages',
  'screenTime.keepDay': 'the phone\'s own, from Screen Time',
  'thread.add': 'this conversation, as it is kept',
  'thread.change': 'this conversation, as it is kept',
  'photo.add': 'the phone\'s own, as a message with photos is sent',
  'photo.list': 'the phone\'s own, as a message with photos is sent',
};

// The one action no catalogue lists: the phone's session applies it (App/CoachTraining/BreachTurn.swift).
const DECIDE = { id: 'session.decide', name: 'decide', frozen: 'decide', tool: strip(FROZEN.get('decide')) };

function strip({ name, description, input_schema }) {
  return { name, description, input_schema };
}

// Which entry a drink already is, the phone finds for itself.
const withoutEntry = (s) => {
  const out = structuredClone(s);
  delete out.properties.items.items.properties.counts.items.properties.entry;
  return out;
};
const EXTRA = {
  'meal.log': withoutEntry,
  'meal.fix': withoutEntry,
  'mood.log': (s) => withMoods(s),
  'mood.edit': (s) => withMoods(s),
  'session.add': (s) => withEnum(s, 'activity', MENU.map((m) => m.id)),
  'intake.answer': (s) => ({ ...s, properties: { ...s.properties, id: { anyOf: [{ type: 'string', enum: INTAKE.map((q) => q.id) }, { type: 'string', pattern: '^c[0-9]{1,4}$' }] } } }),
};
const withEnum = (s, key, values) => ({ ...s, properties: { ...s.properties, [key]: { type: 'string', enum: values } } });
const withMoods = (s) => {
  const out = withEnum(s, 'family', MOODS.map((f) => f.id));
  return withEnum(out, 'word', MOODS.flatMap((f) => f.words));
};

function resolve([id, name, words]) {
  const entry = catalogue.entry(id);
  if (entry == null) throw new Error(`${id} is not in the catalogue`);
  const frozen = words == null ? name : null;
  const schema = catalogue.modelSchema(entry.input);
  return {
    id,
    name,
    frozen,
    input: entry.input,
    tool: {
      name,
      description: `${words ?? FROZEN.get(frozen).description}${entry.policy === 'confirm' ? ' They confirm it on a card.' : ''}`,
      input_schema: EXTRA[id] ? EXTRA[id](schema) : schema,
    },
  };
}

const DESKS = {
  general: [...JOURNAL, WEIGHT, AREAS_SET, ...BOOK, ...ALBUM].map(resolve),
  food: FOOD.map(resolve),
  train: TRAINING.map(resolve),
};
// What a message needs most days, from every area: held at once, so the coach answers without fetching a tool.
const EVERYDAY = [
  'habit_create', 'habit_edit', 'habit_set_line', 'entry_log', 'entry_edit', 'entry_delete', 'entry_context', 'urge_log', 'mood_log',
  'log_meal', 'fix_meal', 'meal_delete', 'save_food', 'food_edit', 'kitchen_add', 'kitchen_use', 'shopping_add', 'weight_log',
  'move_session', 'skip_session', 'swap_exercise', 'adjust_dose', 'do_today', 'add_session', 'log_session', 'session_feedback', 'morning_check',
  'remember', 'forget', 'check_in_later', 'cancel_check_in', 'ask_question', 'intake_answer', 'commit', 'note_photo', 'delete_photo',
];
const byName = new Map(Object.values(DESKS).flat().map((t) => [t.name, t]));
const DAILY = EVERYDAY.map((name) => byName.get(name));
const BREACH_ACTIONS = [DECIDE, ...DESKS.train.filter((t) => ['swap_exercise', 'adjust_dose'].includes(t.name))];

// ------------------------------------------------------------- the checks

const DAY = /^\d{4}-\d{2}-\d{2}$/;
const realDay = (s) => {
  if (typeof s !== 'string' || !DAY.test(s)) return null;
  const d = new Date(`${s}T00:00:00Z`);
  return Number.isNaN(d.getTime()) || d.toISOString().slice(0, 10) !== s ? null : d;
};
const addDays = (day, n) => new Date(Date.parse(`${day}T00:00:00Z`) + n * 86400000).toISOString().slice(0, 10);
const mondayOf = (day) => addDays(day, -((realDay(day).getUTCDay() + 6) % 7));

// Planning reaches from today to the end of the week after next.
const PLAN_AHEAD_DAYS = 13;
function planDayRefusal(day, today) {
  if (realDay(day) == null) return 'day: not a real date';
  if (day < today || day > addDays(today, PLAN_AHEAD_DAYS)) return 'day: plan from today to two weeks ahead';
  return null;
}

// Fields that name a record by an id: the phone must have sent it, in this turn's parts or a look_up's result.
const ID_FIELDS = {
  habitId: 'unknown_habit', habitIds: 'unknown_habit', entryId: 'gone', mealId: 'gone', moodId: 'gone', urgeId: 'gone',
  markerId: 'gone', promptId: 'gone', planID: 'gone', mealID: 'gone', itemId: 'no_item', itemIds: 'no_item', logId: 'gone',
  logID: 'gone', planId: 'gone', meals: 'gone', session: 'no_session', food: 'gone', line: 'gone', childId: 'gone',
  noteId: 'gone', commitmentId: 'gone', purchaseId: 'gone', workoutId: 'gone', owed: 'no_owed', photo: 'no_photo',
};
function idRefusal(input, sent) {
  for (const [key, why] of Object.entries(ID_FIELDS)) {
    const v = input[key];
    if (v == null) continue;
    for (const id of Array.isArray(v) ? v : [v]) if (typeof id === 'string' && !sent.has(id)) return why;
  }
  for (const c of Array.isArray(input.counts) ? input.counts : []) if (!sent.has(c?.habitId)) return ID_FIELDS.habitId;
  for (const i of Array.isArray(input.items) ? input.items : []) {
    if (typeof i?.id === 'string' && !sent.has(i.id)) return 'no_item';
    for (const c of Array.isArray(i?.counts) ? i.counts : []) if (!sent.has(c?.habitId)) return ID_FIELDS.habitId;
  }
  return null;
}

// Every string value the phone sent, so an id is known by being one.
function stringsIn(value, out = new Set()) {
  if (typeof value === 'string') out.add(value);
  else if (Array.isArray(value)) for (const v of value) stringsIn(v, out);
  else if (value != null && typeof value === 'object') for (const v of Object.values(value)) stringsIn(v, out);
  return out;
}

// What the checks read: the parts sent and looked up, and what this turn already proposed (a new kit counts for the
// week after it).
function checkView(parts, card, actions) {
  const now = localNow(card.now, card.timeZone);
  const plan = parts.plan ?? {};
  const kit = new Set(actions.filter((a) => a.tool === 'training.setProfile' && a.input.equipment).map((a) => a.input.equipment).at(-1) ??
    plan.kit ?? parts.trainingNow?.equipment ?? []);
  const loads = { ...(plan.loads ?? {}) };
  for (const { input } of actions.filter((a) => a.tool === 'training.setLoads')) {
    if (input.dumbbells) Object.assign(loads, { db: input.dumbbells, db2: input.pairs ? input.dumbbells : [] });
    if (input.kettlebells) loads.kb = input.kettlebells;
  }
  const specs = new Map();
  // A session with the steps of one before it names that one (`sameAs`).
  for (const d of plan.days ?? []) for (const s of d?.sessions ?? []) if (typeof s?.ref === 'string' && (s.spec ?? specs.get(s.sameAs))) specs.set(s.ref, s.spec ?? specs.get(s.sameAs));
  let live = plan.live ?? null;
  if (parts.breach != null) live = { ...(live ?? {}), breach: parts.breach };
  const at = { date: now.day, time: now.time };
  // A drink's entry and the meal of that one thing change together, so a turn changes one of them.
  const twins = (parts.meals?.meals ?? []).filter((m) => m?.items?.length === 1)
    .flatMap((m) => (m.items[0].counts ?? []).map((c) => ({ mealId: m.id, entryId: c.entryId })));
  return {
    now: at,
    twins,
    changing: new Set(actions.filter((a) => /^entry\.(edit|delete)$/.test(a.tool)).map((a) => a.input.entryId)),
    zone: card.timeZone,
    habits: (card.habits ?? []).map((h) => h.name.trim().toLowerCase()),
    strengths: new Map((parts.habits?.habits ?? []).map((h) => [h.id, h.strength])),
    sent: stringsIn(parts),
    setUp: parts.trainingNow?.setUp !== false || actions.some((a) => a.tool === 'training.setProfile'),
    morningCheck: parts.trainingNow?.morningCheck?.logID ?? null,
    book: bookOf(parts, actions),
    asked: parts.intake?.coachQuestions ?? [],
    runsPlan: parts.plan?.runsPlan ?? parts.trainingNow?.runsPlan,
    menu: new Map(MENU.filter((m) => m.needs.every((n) => kit.has(n))).map((m) => [m.id, { ...m, perSide: m.perSide === true }])),
    context: { caps: FROZEN_CAPS, habits: (card.habits ?? []).map((h) => h.name), intake: parts.intake, loads, specs, live, now: at },
  };
}

// The coach's own records as they stand with what this turn already proposed.
function bookOf(parts, actions) {
  const book = parts.coachBook ?? {};
  const did = (id) => actions.filter((a) => a.tool === id).map((a) => a.input);
  return {
    notes: [...(parts.remembered ?? []).map((n) => n.note), ...did('coach.remember').map((n) => n.note)],
    commitments: (book.commitments ?? []).filter((c) => c.status === 'open').length + did('commitment.make').length - did('commitment.drop').length,
    checkIns: [...(book.checkIns ?? []).filter((c) => !c.due).map((c) => c.at), ...did('reminder.coachCheckIn').map((c) => c.at)].map((at) => at.slice(0, 16)),
    known: new Set((book.checkIns ?? []).map((c) => c.ms)),
    grades: (book.grades ?? []).map((g) => g.week),
    praise: (book.praise ?? []).map((c) => c.week),
    purchases: [...(book.purchases ?? []), ...did('coach.suggestPurchase').map((p) => ({ item: p.item, status: 'open', thisWeek: true }))],
  };
}

// "2026-12-22T21:10" on the person's clock as the phone's schema wants a moment: with seconds and the zone's offset.
const LOCAL = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2})?$/;
function zoned(text, timeZone) {
  if (typeof text !== 'string' || !LOCAL.test(text)) return text;
  const asUtc = Date.parse(`${text.slice(0, 16)}:00Z`);
  if (Number.isNaN(asUtc)) return text;
  const offsetAt = (ms) => {
    const l = localNow(ms, timeZone);
    return Date.parse(`${l.day}T${l.time}:00Z`) - Math.floor(ms / 60000) * 60000;
  };
  const offset = offsetAt(asUtc - offsetAt(asUtc)) / 60000;
  const two = (n) => String(n).padStart(2, '0');
  const size = Math.abs(offset);
  return `${text.slice(0, 16)}:00${offset < 0 ? '-' : '+'}${two(Math.floor(size / 60))}:${two(size % 60)}`;
}
const MOMENTS = ['at', 'start'];
const TIMED = new Set(['entry.log', 'entry.edit', 'spend.log', 'urge.log', 'mood.log', 'weight.log', 'session.logWithoutPlayer', 'reminder.coachCheckIn']);
// "Strength A, 30 min": the app shows a session's minutes beside its title.
const MINUTES = /[\s,·(–-]*\b\d{1,3}[\s-]?min(?:ute)?s?\b\)?\s*$/i;
function untimed(v) {
  if (Array.isArray(v)) return v.map(untimed);
  if (v == null || typeof v !== 'object') return v;
  const out = Object.fromEntries(Object.entries(v).map(([k, x]) => [k, untimed(x)]));
  if (typeof v.title === 'string' && Array.isArray(v.groups)) out.title = v.title.replace(MINUTES, '') || v.title;
  return out;
}
// "Knee fine as of 2026-12-24": what is written down for a person to read has its days in words.
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const inWords = (s) => s.replace(/\b(\d{4})-(\d{2})-(\d{2})\b/g, (day, y, m, d) => (realDay(day) && MONTHS[m - 1] ? `${Number(d)} ${MONTHS[m - 1]} ${y}` : day));
const READ = ['text', 'why', 'note', 'what', 'basis'];
const readable = (input) => Object.fromEntries(Object.entries(input).map(([k, v]) => [k, READ.includes(k) && typeof v === 'string' ? inWords(v) : v]));
function readInput(tool, raw, view) {
  const input = raw == null || typeof raw !== 'object' || Array.isArray(raw) ? raw : readable(raw);
  // "For lunch", said at noon: what they had is never later than now.
  if (tool.id === 'meal.log' && input?.day === view.now.date && typeof input.time === 'string' && input.time > view.now.time) return { ...input, time: view.now.time };
  if (tool.id === 'plan.setWeek') return untimed(input);
  // The letter stands above the paragraph, so a paragraph that opens with it again loses it.
  if (tool.id === 'coach.weeklyVerdict' && typeof input?.text === 'string') return { ...input, text: input.text.replace(/^[A-F][+-]?\s*[.:,–—]\s+/, '') };
  if (input == null || typeof input !== 'object' || Array.isArray(input) || !TIMED.has(tool.id)) return input;
  return Object.fromEntries(Object.entries(input).map(([k, v]) => [k, MOMENTS.includes(k) ? zoned(v, view.zone) : v]));
}

// Why [input] cannot be proposed, with how to mend it, or null.
function refusal(tool, input, view) {
  const why = refusalCode(tool, input, view);
  // Named, so that a week of three sessions is not written again to find the one exercise at fault.
  const off = why === 'off_menu' ? [...new Set(exercises(input))].filter((id) => !view.menu.has(id)) : [];
  if (off.length > 0) return `off_menu: ${off.join(', ').slice(0, 200)} not on the menu with the kit they have`;
  return why == null ? null : HINTS[why] ? `${why}: ${HINTS[why]}` : why;
}

// The most of each kind of commitment, and how far ahead (the phone holds the same: CommitmentMake).
const COMMIT_TARGETS = { sessions: [1, 14], workouts: [1, 14], minutes: [10, 1500], km: [1, 500] };
const COMMIT_DAYS = 28;
const LINK = /https?:\/\/|www\.|\b[a-z0-9-]+\.(com|co|org|net|io|uk)\b/i;
const sameText = (a, b) => typeof a === 'string' && typeof b === 'string' && a.trim().toLowerCase() === b.trim().toLowerCase();

// Why a check-in's words may not show on a lock screen: more than a line, a figure, a link or a habit's name.
function offLockScreen(words, habits) {
  if (/[\n\r]/.test(words) || /\p{Nd}/u.test(words) || LINK.test(words)) return true;
  return habits.some((h) => h.length > 1 && new RegExp(`(?<![\\p{L}\\p{N}])${h.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')}(?![\\p{L}\\p{N}])`, 'iu').test(words));
}

function checkInRefusal(input, view) {
  const at = input.at.slice(0, 16);
  if (offLockScreen(input.text, view.habits)) return 'notice_words';
  const minutes = (Date.parse(`${at}:00Z`) - Date.parse(`${view.now.date}T${view.now.time}:00Z`)) / 60000;
  if (minutes < 15) return 'soon';
  if (minutes > 14 * 1440 || at.slice(11) < '07:00' || at.slice(11) >= '22:00') return 'check_in_time';
  if (view.book.checkIns.some((c) => c !== at && c.slice(0, 10) === at.slice(0, 10))) return 'check_in_day';
  return view.book.checkIns.filter((c) => c !== at).length >= 3 ? 'three_waiting' : null;
}

function questionRefusal(input, view) {
  const choosing = input.kind === 'choice' || input.kind === 'multi';
  if (choosing && (input.choices ?? []).length < 2) return 'choices';
  if ((input.kind === 'scale' || input.kind === 'number') && !(input.low < input.high)) return 'range_of';
  if (input.kind === 'scale' && input.high - input.low > 10) return 'range_of';
  if (INTAKE.some((q) => q.page && sameText(q.text, input.text))) return 'on_page';
  return view.asked.some((q) => sameText(q.q, input.text)) ? 'asked' : null;
}

// Every exercise id in a proposal: its steps', their moves', a swap's.
function exercises(v) {
  if (Array.isArray(v)) return v.flatMap(exercises);
  if (v == null || typeof v !== 'object') return [];
  const own = [v.variant, v.to, v.activity, v.seconds != null && v.variant == null ? v.id : null].filter((x) => typeof x === 'string');
  return [...own, ...Object.values(v).flatMap(exercises)];
}

// Why a food's or a meal's figures cannot be right, by the phone's own check (FoodRules, MealRules): refused here, the model
// reads the label again; refused there, the person is told to.
function figuresRefusal(input) {
  const { figures, items } = input;
  const given = [
    ...(figures ? [[Object.fromEntries(Object.entries(figures.nutrients).map(([k, v]) => [k, (v * 100) / figures.basis])), 100]] : []),
    ...(items ?? []).filter((i) => i.nutrients).map((i) => [i.nutrients, i.unit === 'g' || i.unit === 'ml' ? i.amount : null]),
  ];
  for (const [n, weight] of given) {
    const why = checkNutrients(n, { weight });
    if (why) return `figures: ${why[1]}; read the figure, its unit and its column again, and leave out what you cannot read`;
  }
  return null;
}

function refusalCode(tool, input, view) {
  if (input == null || typeof input !== 'object' || Array.isArray(input)) return 'shape';
  if (tool.input) {
    const why = catalogue.check(tool.input, input);
    if (why != null) return why;
  }
  const { id } = tool;
  const today = view.now.date;
  if (id !== 'session.decide') {
    const unknown = idRefusal(input, view.sent);
    if (unknown) return unknown;
  }
  if ((id === 'meal.fix' || id === 'meal.delete') &&
    view.twins.some((t) => t.mealId === input.mealId && view.changing.has(t.entryId))) return 'follows';
  if (tool.frozen) {
    if (!view.setUp && id !== 'session.decide') return 'no_plan';
    const refs = view.context.specs;
    if (typeof input.session === 'string' && !refs.has(input.session) && view.context.live?.ref !== input.session) return 'no_session';
    return coachTalk.checkTurnAction({ ...input, type: tool.frozen }, view.menu, view.now, view.context);
  }
  if (['food.save', 'food.edit', 'meal.log', 'meal.fix'].includes(id)) {
    const wrong = figuresRefusal(input);
    if (wrong) return wrong;
  }
  switch (id) {
    case 'habit.create':
      return view.habits.includes(input.name.trim().toLowerCase()) ? 'same_name' : null;
    case 'habit.edit': {
      if (Object.keys(input).length < 2) return 'shape';
      const said = input.strength;
      if (said == null || said.unit === 'mg') return null;
      const has = view.strengths.get(input.habitId);
      if (said.servingMl == null && has?.servingMl == null) return 'serving';
      return said.unit === 'standardDrink' && said.drinkGrams == null && has?.unit !== 'standardDrink' ? 'grams' : null;
    }
    case 'marker.add':
      return realDay(input.day) == null || input.name.trim() === '' ? 'shape' : null;
    case 'callIt.guess':
      if (realDay(input.week) == null || mondayOf(input.week) !== input.week) return 'week_start';
      if (input.week !== mondayOf(today)) return 'closed';
      return input.low > input.high ? 'range' : null;
    case 'day.markClean':
    case 'day.note':
    case 'meal.log':
      return realDay(input.day) == null ? 'day' : input.day > today ? 'future' : null;
    case 'mealPlan.editMeal':
      return planDayRefusal(input.day, today);
    case 'spend.log':
    case 'spend.delete':
      return input.id == null || view.sent.has(input.id) ? null : 'gone';
    case 'session.morningCheck':
      return input.logID === view.morningCheck ? null : 'no_check';
    case 'session.add':
      return view.menu.has(input.activity) ? null : 'off_menu';
    case 'training.setLoads':
    case 'training.setStartWeek':
      return view.setUp ? null : 'no_plan';
    case 'training.setProfile':
      return view.setUp || input.birthYear != null ? null : 'birth_year';
    case 'coach.setRunsPlan':
      return view.runsPlan === input.on ? 'already_so' : null;
    case 'purchase.mark': {
      const kept = view.book.purchases.find((p) => p.id === input.purchaseId);
      return kept?.status === (input.bought ? 'bought' : 'declined') ? 'already_so' : null;
    }
    case 'coach.remember':
      if (view.book.notes.some((n) => sameText(n, input.note))) return 'noted';
      return view.book.notes.length >= 80 ? 'notes_full' : null;
    case 'coach.commend':
      return view.book.praise.includes(mondayOf(today)) ? 'praised' : null;
    case 'coach.weeklyVerdict':
      if (realDay(input.week) == null || mondayOf(input.week) !== input.week || addDays(input.week, 6) > today) return 'not_over';
      return view.book.grades.includes(input.week) ? 'graded' : null;
    case 'commitment.make': {
      const [least, most] = COMMIT_TARGETS[input.measure];
      if (realDay(input.by) == null || input.by < today || input.by > addDays(today, COMMIT_DAYS)) return 'commit_day';
      if (input.target < least || input.target > most) return `commit_target: ${input.measure} takes ${least} to ${most}`;
      return view.book.commitments >= 5 ? 'five_open' : null;
    }
    case 'reminder.coachCheckIn':
      return checkInRefusal(input, view);
    case 'reminder.dropCoachCheckIn':
      return view.book.known.has(input.at) ? null : 'gone';
    case 'coach.askQuestion':
      return questionRefusal(input, view);
    case 'coach.suggestPurchase':
      if (input.costLow > input.costHigh) return 'cost';
      if (view.book.purchases.some((p) => p.status === 'open' && sameText(p.item, input.item))) return 'suggested';
      if (view.book.purchases.filter((p) => p.thisWeek).length >= 2) return 'two_a_week';
      return view.pages?.has(input.url) ? null : 'page';
    case 'intake.answer': {
      const own = view.asked.find((x) => x.id === input.id);
      const q = own ? { kind: own.kind, choices: own.choices ?? [] } : INTAKE.find((x) => x.id === input.id);
      const given = ['text', 'choices', 'number', 'yes', 'skipped'].filter((k) => input[k] !== undefined);
      const wants = { text: 'text', choice: 'choices', multi: 'choices', number: 'number', scale: 'number', yesNo: 'yes' }[q?.kind];
      if (q == null || given.length !== 1 || (given[0] !== wants && given[0] !== 'skipped')) return 'answer';
      if (wants === 'choices' && input.choices && !input.choices.every((c) => q.choices.includes(c))) return `answer: choices are ${q.choices.join(' | ')}`;
      return null;
    }
    default:
      return null;
  }
}

const HINTS = {
  shape: 'a field is missing, unknown or of the wrong type',
  unknown_habit: 'use a habit\'s id as parts.habits gives it',
  gone: 'use an id or name the phone sent; look_up the part that lists it',
  no_item: 'use an id parts.kitchen lists',
  follows: 'you already change that drink\'s entry, and its food follows',
  no_session: 'use a session\'s ref as parts.plan gives it',
  same_name: 'they already have a habit of that name',
  serving: 'a drink\'s strength needs servingMl, the size of one as the habit counts it: a glass of wine 175, a pint 568, a can 440, a single 25',
  grams: 'a standard drink needs its drinkGrams; in unit ukUnit it needs none',
  future: 'that day is still to come',
  off_menu: 'use an exercise id from the menu whose kit they have',
  week_start: 'weekStart must be one of parts.plan.weekStarts, and call_it is for this week\'s Monday',
  phases: 'the phases\' weeks must add up to the block\'s weeks',
  past: 'that day has passed',
  too_far: 'at most 13 days ahead',
  per_day: 'at most two sessions a day',
  minutes: 'a session lasts 5 to 240 minutes, each strength set counting 40 s (doubled per side) plus its rest',
  load: 'kg goes only on a strength exercise with a load tag, and must be one of parts.plan.loads for that tag',
  moves: '2 to 8 mobility or cardio moves of 10 to 600 s each, on a timed step, adding up to its seconds',
  bounds: 'bounds holds hr (whole % of HRmax, 40 to 110), kg (0 to 500) or reps (whole, 0 to 100), kg and reps on strength steps only, each {low, high} with at least one end',
  dose: 'a strength step has sets and reps and no seconds; any other has seconds and no sets',
  kind: 'swap within one kind of exercise; a session with a strength exercise is kind strength',
  zone: 'rir or rpe on strength, hr or rpe on cardio, rpe on mobility',
  rest_sec: 'rest needs restSec, 15 to 600',
  stop_verdict: 'past hrStop the verdict is rest, ease, skip, cooldown or end',
  breach_turn: 'only decide, and adjust_dose or swap_exercise on the session under way',
  no_check: 'no morning check is open; how a session went is session_feedback',
  no_plan: 'training is not set up: set_training first',
  birth_year: 'setting training up needs the year they were born: ask for it',
  answer: 'give the one field that question takes: text, choices, number or yes',
  already_so: 'it is that way already: say so if they asked for it, and go on',
  noted: 'you have that noted already',
  notes_full: 'you hold eighty notes: forget one that no longer matters first',
  praised: 'you have commended them this week already',
  not_over: 'week is the Monday of a week whose Sunday is today or gone',
  graded: 'that week has its grade',
  commit_day: 'by is a day from today to four weeks ahead',
  five_open: 'they are held to five things already',
  notice_words: 'text is one line with no figure, no link and no habit\'s name',
  soon: 'a check-in is at least 15 minutes away',
  check_in_time: 'a check-in is between 07:00 and 21:59, at most 14 days ahead',
  check_in_day: 'you are checking in that day already',
  three_waiting: 'three check-ins are waiting already',
  choices: 'choice and multi take 2 to 8 choices',
  range_of: 'scale and number take low below high, a scale at most 10 apart',
  asked: 'you have asked that already',
  on_page: 'About you asks that already, so they can answer it there',
  cost: 'costLow is at most costHigh',
  suggested: 'you have suggested that already',
  two_a_week: 'two suggestions a week at most',
  page: 'url must be, exactly, a page your web_search returned in this turn',
  no_photo: 'use a photo\'s id: a new one\'s, or one from parts.album (look_up album)',
  no_owed: 'use a session\'s ref as parts.ledger gives it',
};

module.exports = {
  ACTS_CAP, BREACH_ACTIONS, DAILY, DESKS, INTAKE, MENU, MOODS, NOT_TALKED, PHOTO_TOOLS, addDays, checkView, mondayOf, planDayRefusal, readInput, realDay, refusal, zoned,
};
