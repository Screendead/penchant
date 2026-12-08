// The intake's questions (docs/fitness/coach-contract.md, "Intake"). Ids are
// stable: answers and their history are keyed by them, so a reworded
// question keeps its id and a changed meaning gets a new one.

import 'package:tracker/train/coach/intake.dart';

const String _easy = 'Go easy';
const String _hard = 'Break me';

const List<IntakeQuestion> intakeBank = <IntakeQuestion>[
  // goals
  IntakeQuestion(
    id: 'goals.main',
    section: IntakeSection.goals,
    kind: IntakeKind.text,
    text:
        'What do you want training to get you? Say it the way you would to a '
        'friend, not a form.',
  ),
  IntakeQuestion(
    id: 'goals.look',
    section: IntakeSection.goals,
    kind: IntakeKind.multi,
    text: 'Which of these do you want?',
    choices: <String>[
      'Lose fat',
      'Build muscle',
      'Get stronger',
      'Go further or faster',
      'More energy',
      'Look better in clothes',
      'Stay able as I age',
      'A clearer head',
    ],
  ),
  IntakeQuestion(
    id: 'goals.first',
    section: IntakeSection.goals,
    kind: IntakeKind.choice,
    text: 'When those pull against each other, which wins?',
    choices: <String>[
      'How I look',
      'What I can do',
      'How I feel day to day',
      'Long-term health',
    ],
  ),
  IntakeQuestion(
    id: 'goals.number',
    section: IntakeSection.goals,
    kind: IntakeKind.text,
    text:
        'One number you want to hit, and by when: a weight, a 5 km time, a '
        'lift, a waist size.',
  ),
  IntakeQuestion(
    id: 'goals.date',
    section: IntakeSection.goals,
    kind: IntakeKind.text,
    text:
        'Is there a date that matters? A holiday, an event, a race, a '
        'birthday. Say what and when.',
  ),
  IntakeQuestion(
    id: 'goals.win',
    section: IntakeSection.goals,
    kind: IntakeKind.text,
    text: 'What would make the next four weeks count as a win?',
  ),

  // history
  IntakeQuestion(
    id: 'history.peak',
    section: IntakeSection.history,
    kind: IntakeKind.text,
    text:
        'When were you fittest, and what were you doing then? Training, '
        'sport, work, anything.',
  ),
  IntakeQuestion(
    id: 'history.sports',
    section: IntakeSection.history,
    kind: IntakeKind.multi,
    text: 'What have you done seriously at some point?',
    choices: <String>[
      'Running',
      'Cycling',
      'Swimming',
      'Gym or weights',
      'A team sport',
      'Martial arts or boxing',
      'Climbing or hiking',
      'Yoga or Pilates',
    ],
  ),
  IntakeQuestion(
    id: 'history.yearsOff',
    section: IntakeSection.history,
    kind: IntakeKind.number,
    text:
        'How many years since you last trained most weeks for three months '
        'or more?',
    low: 0,
    high: 60,
    unit: 'years',
  ),
  IntakeQuestion(
    id: 'history.longest',
    section: IntakeSection.history,
    kind: IntakeKind.choice,
    text: 'The longest you have ever kept training without stopping?',
    choices: <String>[
      'Under a month',
      'One to three months',
      'Three to six months',
      'Six months to a year',
      'Over a year',
    ],
  ),
  IntakeQuestion(
    id: 'history.tried',
    section: IntakeSection.history,
    kind: IntakeKind.text,
    text:
        'Which programmes, apps, classes or coaches have you tried, and what '
        'happened with each?',
  ),
  IntakeQuestion(
    id: 'history.liked',
    section: IntakeSection.history,
    kind: IntakeKind.text,
    text: 'What exercise have you actually enjoyed, even once?',
  ),

  // health
  IntakeQuestion(
    id: 'health.conditions',
    section: IntakeSection.health,
    kind: IntakeKind.text,
    text:
        'Any conditions the coach should plan around? Heart, blood pressure, '
        'asthma, diabetes, joints, anything. Share what you choose to.',
  ),
  IntakeQuestion(
    id: 'health.injuries',
    section: IntakeSection.health,
    kind: IntakeKind.text,
    text: 'Injuries, past or current: where, when, and what still bothers you.',
  ),
  IntakeQuestion(
    id: 'health.pain',
    section: IntakeSection.health,
    kind: IntakeKind.multi,
    text: 'Where do you ache or hurt these days?',
    choices: <String>[
      'Lower back',
      'Knees',
      'Shoulders',
      'Neck',
      'Hips',
      'Ankles or feet',
      'Wrists or elbows',
      'Nowhere',
    ],
  ),
  IntakeQuestion(
    id: 'health.painMoves',
    section: IntakeSection.health,
    kind: IntakeKind.text,
    text: 'Which movements make it worse, and which feel fine?',
  ),
  IntakeQuestion(
    id: 'health.meds',
    section: IntakeSection.health,
    kind: IntakeKind.text,
    text:
        'Medication or supplements that touch training, heart rate or '
        'appetite?',
  ),
  IntakeQuestion(
    id: 'health.stairs',
    section: IntakeSection.health,
    kind: IntakeKind.choice,
    text: 'Three flights of stairs at a normal pace leave you…',
    choices: <String>[
      'Fine',
      'A bit out of breath',
      'Needing a moment at the top',
      'Stopping on the way up',
    ],
  ),
  IntakeQuestion(
    id: 'health.restingHr',
    section: IntakeSection.health,
    kind: IntakeKind.number,
    text:
        'Your resting heart rate, if you know it: first thing, before you get up.',
    low: 30,
    high: 120,
    unit: 'bpm',
  ),
  IntakeQuestion(
    id: 'health.energy',
    section: IntakeSection.health,
    kind: IntakeKind.scale,
    text: 'Your energy on most days?',
    low: 1,
    high: 10,
    lowWord: 'Running on empty',
    highWord: 'Plenty to spare',
    reask: true,
  ),
  IntakeQuestion(
    id: 'health.mood',
    section: IntakeSection.health,
    kind: IntakeKind.scale,
    text: 'Your mood over the last month?',
    low: 1,
    high: 10,
    lowWord: 'Low',
    highWord: 'Good',
    reask: true,
  ),
  IntakeQuestion(
    id: 'health.other',
    section: IntakeSection.health,
    kind: IntakeKind.text,
    text: 'Anything else about your health the coach should know?',
  ),

  // body
  IntakeQuestion(
    id: 'body.weight',
    section: IntakeSection.body,
    kind: IntakeKind.number,
    text: 'What do you weigh?',
    low: 30,
    high: 300,
    unit: 'kg',
    reask: true,
  ),
  IntakeQuestion(
    id: 'body.height',
    section: IntakeSection.body,
    kind: IntakeKind.number,
    text: 'How tall are you?',
    low: 120,
    high: 230,
    unit: 'cm',
  ),
  IntakeQuestion(
    id: 'body.waist',
    section: IntakeSection.body,
    kind: IntakeKind.number,
    text: 'Your waist at the navel, relaxed, not sucked in.',
    low: 50,
    high: 200,
    unit: 'cm',
    reask: true,
  ),
  IntakeQuestion(
    id: 'body.goalWeight',
    section: IntakeSection.body,
    kind: IntakeKind.number,
    text: 'The weight you would like to be, if you have a number.',
    low: 30,
    high: 300,
    unit: 'kg',
  ),
  IntakeQuestion(
    id: 'body.feel',
    section: IntakeSection.body,
    kind: IntakeKind.choice,
    text: 'How do you feel about your body right now?',
    choices: <String>[
      'Happy with it',
      'Mostly fine',
      'Want to change it',
      'Can’t stand it',
    ],
    reask: true,
  ),

  // activity
  IntakeQuestion(
    id: 'activity.now',
    section: IntakeSection.activity,
    kind: IntakeKind.text,
    text:
        'What exercise do you do in a normal week now? Be honest: none is an '
        'answer.',
    reask: true,
  ),
  IntakeQuestion(
    id: 'activity.steps',
    section: IntakeSection.activity,
    kind: IntakeKind.choice,
    text: 'On a normal day, how much do you walk?',
    choices: <String>[
      'Under 3,000 steps',
      '3,000 to 6,000',
      '6,000 to 10,000',
      'Over 10,000',
      'No idea',
    ],
  ),
  IntakeQuestion(
    id: 'activity.job',
    section: IntakeSection.activity,
    kind: IntakeKind.choice,
    text: 'Your work keeps you…',
    choices: <String>[
      'Sitting',
      'Standing',
      'On my feet and moving',
      'Doing heavy physical work',
      'Not working right now',
    ],
  ),
  IntakeQuestion(
    id: 'activity.sitting',
    section: IntakeSection.activity,
    kind: IntakeKind.number,
    text: 'Hours sitting on a normal day, all in: desk, car, sofa.',
    low: 0,
    high: 20,
    unit: 'hours',
    reask: true,
  ),
  IntakeQuestion(
    id: 'activity.around',
    section: IntakeSection.activity,
    kind: IntakeKind.choice,
    text: 'How do you get around, mostly?',
    choices: <String>[
      'Car',
      'Public transport',
      'On foot',
      'By bike',
      'I work from home',
    ],
  ),
  IntakeQuestion(
    id: 'activity.weekend',
    section: IntakeSection.activity,
    kind: IntakeKind.text,
    text: 'What does a normal weekend look like, for moving about?',
  ),
  IntakeQuestion(
    id: 'activity.best',
    section: IntakeSection.activity,
    kind: IntakeKind.text,
    text:
        'Your best recent walk, run or ride: distance and time, e.g. 5 km in '
        '31 minutes.',
    reask: true,
  ),

  // strength
  IntakeQuestion(
    id: 'strength.pushUps',
    section: IntakeSection.strength,
    kind: IntakeKind.number,
    text:
        'Most full push-ups in one go, chest to a fist off the floor. Zero is '
        'an answer.',
    low: 0,
    high: 200,
    unit: 'reps',
    reask: true,
  ),
  IntakeQuestion(
    id: 'strength.squats',
    section: IntakeSection.strength,
    kind: IntakeKind.number,
    text: 'Most bodyweight squats in a row, thighs to level, without stopping.',
    low: 0,
    high: 500,
    unit: 'reps',
    reask: true,
  ),
  IntakeQuestion(
    id: 'strength.plank',
    section: IntakeSection.strength,
    kind: IntakeKind.number,
    text: 'Longest plank on your forearms.',
    low: 0,
    high: 900,
    unit: 'seconds',
    reask: true,
  ),
  IntakeQuestion(
    id: 'strength.pullUps',
    section: IntakeSection.strength,
    kind: IntakeKind.number,
    text: 'Pull-ups from a dead hang, if you have a bar. Zero is an answer.',
    low: 0,
    high: 100,
    unit: 'reps',
    reask: true,
  ),
  IntakeQuestion(
    id: 'strength.lifts',
    section: IntakeSection.strength,
    kind: IntakeKind.text,
    text:
        'Any recent bests with weights? Lift, weight and reps, e.g. squat '
        '80 kg × 5.',
    reask: true,
  ),
  IntakeQuestion(
    id: 'strength.weak',
    section: IntakeSection.strength,
    kind: IntakeKind.multi,
    text: 'Where are you weakest?',
    choices: <String>[
      'Pushing',
      'Pulling',
      'Legs',
      'Core',
      'Grip',
      'Balance',
      'Flexibility',
      'Stamina',
    ],
  ),

  // diet
  IntakeQuestion(
    id: 'diet.yesterday',
    section: IntakeSection.diet,
    kind: IntakeKind.text,
    text:
        'Walk the coach through yesterday’s food and drink, first thing to '
        'bed, with rough amounts.',
  ),
  IntakeQuestion(
    id: 'diet.meals',
    section: IntakeSection.diet,
    kind: IntakeKind.number,
    text: 'Meals a day, usually?',
    low: 1,
    high: 8,
    unit: 'meals',
  ),
  IntakeQuestion(
    id: 'diet.protein',
    section: IntakeSection.diet,
    kind: IntakeKind.choice,
    text: 'Protein: meat, fish, eggs, dairy, tofu, beans. How often?',
    choices: <String>[
      'At every meal',
      'Once a day',
      'Now and then',
      'Rarely',
      'No idea',
    ],
  ),
  IntakeQuestion(
    id: 'diet.cook',
    section: IntakeSection.diet,
    kind: IntakeKind.scale,
    text: 'How much of your food do you cook yourself?',
    low: 1,
    high: 5,
    lowWord: 'None',
    highWord: 'Nearly all',
  ),
  IntakeQuestion(
    id: 'diet.wrong',
    section: IntakeSection.diet,
    kind: IntakeKind.multi,
    text: 'Where does your eating go wrong?',
    choices: <String>[
      'Late at night',
      'Weekends',
      'When stressed',
      'When bored',
      'Takeaways',
      'Portions',
      'Sugary drinks',
      'Skipping meals',
    ],
  ),
  IntakeQuestion(
    id: 'diet.alcohol',
    section: IntakeSection.diet,
    kind: IntakeKind.number,
    text: 'Alcoholic drinks in a normal week.',
    low: 0,
    high: 150,
    unit: 'drinks',
    reask: true,
  ),
  IntakeQuestion(
    id: 'diet.caffeine',
    section: IntakeSection.diet,
    kind: IntakeKind.number,
    text: 'Coffees, strong teas or energy drinks a day.',
    low: 0,
    high: 20,
    unit: 'a day',
  ),
  IntakeQuestion(
    id: 'diet.water',
    section: IntakeSection.diet,
    kind: IntakeKind.choice,
    text: 'Water a day, roughly?',
    choices: <String>[
      'Under a litre',
      'One to two litres',
      'Over two litres',
      'No idea',
    ],
  ),
  IntakeQuestion(
    id: 'diet.way',
    section: IntakeSection.diet,
    kind: IntakeKind.choice,
    text: 'Do you eat a particular way?',
    choices: <String>[
      'Anything',
      'Vegetarian',
      'Vegan',
      'Pescatarian',
      'Halal',
      'Kosher',
      'Low-carb',
      'Something else',
    ],
  ),
  IntakeQuestion(
    id: 'diet.avoid',
    section: IntakeSection.diet,
    kind: IntakeKind.text,
    text: 'Foods you won’t eat, can’t eat or are allergic to.',
  ),
  IntakeQuestion(
    id: 'diet.change',
    section: IntakeSection.diet,
    kind: IntakeKind.choice,
    text: 'How far will you change how you eat?',
    choices: <String>[
      'Not yet',
      'Small tweaks',
      'A proper overhaul',
      'Whatever it takes',
    ],
  ),

  // sleep
  IntakeQuestion(
    id: 'sleep.hours',
    section: IntakeSection.sleep,
    kind: IntakeKind.number,
    text: 'Hours of actual sleep on a work night.',
    low: 2,
    high: 14,
    unit: 'hours',
    reask: true,
  ),
  IntakeQuestion(
    id: 'sleep.quality',
    section: IntakeSection.sleep,
    kind: IntakeKind.scale,
    text: 'How well do you sleep?',
    low: 1,
    high: 10,
    lowWord: 'Wrecked',
    highWord: 'Wake up fresh',
    reask: true,
  ),
  IntakeQuestion(
    id: 'sleep.times',
    section: IntakeSection.sleep,
    kind: IntakeKind.text,
    text: 'When do you usually go to bed and get up, weekdays and weekends?',
  ),
  IntakeQuestion(
    id: 'sleep.wake',
    section: IntakeSection.sleep,
    kind: IntakeKind.choice,
    text: 'Most mornings you wake…',
    choices: <String>[
      'Before the alarm',
      'With the alarm',
      'After a few snoozes',
      'Dragged out of bed',
    ],
  ),
  IntakeQuestion(
    id: 'sleep.wreckers',
    section: IntakeSection.sleep,
    kind: IntakeKind.multi,
    text: 'What gets in the way of sleep?',
    choices: <String>[
      'Phone or screens',
      'Working late',
      'Children',
      'Noise or a partner',
      'Alcohol',
      'Caffeine',
      'A racing mind',
      'Shifts',
    ],
  ),

  // habits
  IntakeQuestion(
    id: 'habits.share',
    section: IntakeSection.habits,
    kind: IntakeKind.yesNo,
    text:
        'Let the coach see your habits? It gets each habit’s name and daily '
        'totals for 28 days, and what Insights found about how they go with '
        'your sleep, heart and sessions. Never notes, tags, times or urges.',
  ),
  IntakeQuestion(
    id: 'habits.worst',
    section: IntakeSection.habits,
    kind: IntakeKind.text,
    text: 'Which habit hurts your training most, and how?',
  ),
  IntakeQuestion(
    id: 'habits.smoke',
    section: IntakeSection.habits,
    kind: IntakeKind.choice,
    text: 'Smoking or vaping?',
    choices: <String>['Never', 'Used to', 'Sometimes', 'Every day'],
  ),
  IntakeQuestion(
    id: 'habits.screens',
    section: IntakeSection.habits,
    kind: IntakeKind.number,
    text: 'Hours on a phone or screen outside work, a day.',
    low: 0,
    high: 18,
    unit: 'hours',
  ),
  IntakeQuestion(
    id: 'habits.cut',
    section: IntakeSection.habits,
    kind: IntakeKind.text,
    text: 'What would you cut back on if the coach told you to?',
  ),
  IntakeQuestion(
    id: 'habits.keep',
    section: IntakeSection.habits,
    kind: IntakeKind.text,
    text: 'What won’t you give up, whatever the coach says?',
  ),

  // schedule
  IntakeQuestion(
    id: 'schedule.days',
    section: IntakeSection.schedule,
    kind: IntakeKind.multi,
    text: 'Which days can you train?',
    choices: weekdayChoices,
  ),
  IntakeQuestion(
    id: 'schedule.time',
    section: IntakeSection.schedule,
    kind: IntakeKind.choice,
    text: 'When in the day?',
    choices: <String>[
      'Early, before 8 am',
      'Morning, 8 to 11',
      'Around lunch',
      'Afternoon, 2 to 5',
      'Evening, 5 to 8',
      'Late, after 8 pm',
      'It changes',
    ],
  ),
  IntakeQuestion(
    id: 'schedule.minutes',
    section: IntakeSection.schedule,
    kind: IntakeKind.number,
    text: 'Minutes you can give a session, start to finish.',
    low: 10,
    high: 180,
    unit: 'minutes',
  ),
  IntakeQuestion(
    id: 'schedule.sessions',
    section: IntakeSection.schedule,
    kind: IntakeKind.number,
    text: 'Sessions a week you will actually do, not would like to.',
    low: 1,
    high: 14,
    unit: 'a week',
  ),
  IntakeQuestion(
    id: 'schedule.busy',
    section: IntakeSection.schedule,
    kind: IntakeKind.text,
    text: 'When is life busiest: days, weeks of the month, seasons?',
  ),
  IntakeQuestion(
    id: 'schedule.away',
    section: IntakeSection.schedule,
    kind: IntakeKind.choice,
    text: 'How often are you away from home overnight?',
    choices: <String>[
      'Rarely',
      'A night or two a month',
      'Most weeks',
      'More than I’m home',
    ],
  ),

  // kit
  IntakeQuestion(
    id: 'kit.have',
    section: IntakeSection.kit,
    kind: IntakeKind.multi,
    text: 'What kit do you have at home?',
    choices: <String>[
      kitPullUpBar,
      kitDumbbells,
      kitKettlebell,
      kitBand,
      kitBench,
      'Barbell and rack',
      'Bike, treadmill or rower',
      kitNone,
    ],
  ),
  IntakeQuestion(
    id: 'kit.gym',
    section: IntakeSection.kit,
    kind: IntakeKind.yesNo,
    text: 'Do you have a gym you can use?',
  ),
  IntakeQuestion(
    id: 'kit.gymKind',
    section: IntakeSection.kit,
    kind: IntakeKind.choice,
    text: 'What kind of gym is it, or would it be?',
    choices: <String>[
      'Full: racks, barbells, machines',
      'Basic: machines and dumbbells',
      'Hotel or work gym',
      'Classes only',
      'I’d rather never go to one',
    ],
  ),
  IntakeQuestion(
    id: 'kit.space',
    section: IntakeSection.kit,
    kind: IntakeKind.choice,
    text: 'Room to train at home?',
    choices: <String>[
      'Room to lie down and jump',
      'A small corner',
      'Hardly any',
      'A garden or yard',
    ],
  ),
  IntakeQuestion(
    id: 'kit.outside',
    section: IntakeSection.kit,
    kind: IntakeKind.choice,
    text: 'Where can you walk, run or ride from your door?',
    choices: <String>[
      'Roads only',
      'Parks or paths',
      'Hills or trails',
      'Nowhere I’d want to',
    ],
  ),
  IntakeQuestion(
    id: 'kit.budget',
    section: IntakeSection.kit,
    kind: IntakeKind.choice,
    text: 'If the coach made the case, what would you spend?',
    choices: <String>[
      'Nothing',
      'A little: a band or a mat',
      'Some: dumbbells or a bar',
      'A gym membership',
      'Real money: a home setup',
    ],
  ),

  // push
  IntakeQuestion(
    id: 'push.overall',
    section: IntakeSection.push,
    kind: IntakeKind.scale,
    text: 'Overall, how hard should the coach push you?',
    low: 1,
    high: 10,
    lowWord: _easy,
    highWord: _hard,
    reask: true,
  ),
  IntakeQuestion(
    id: 'push.cardio',
    section: IntakeSection.push,
    kind: IntakeKind.scale,
    text: 'On cardio: walking, running, intervals.',
    low: 1,
    high: 10,
    lowWord: _easy,
    highWord: _hard,
    reask: true,
  ),
  IntakeQuestion(
    id: 'push.strength',
    section: IntakeSection.push,
    kind: IntakeKind.scale,
    text: 'On strength work.',
    low: 1,
    high: 10,
    lowWord: _easy,
    highWord: _hard,
    reask: true,
  ),
  IntakeQuestion(
    id: 'push.food',
    section: IntakeSection.push,
    kind: IntakeKind.scale,
    text: 'On food and drink.',
    low: 1,
    high: 10,
    lowWord: 'Leave it',
    highWord: _hard,
    reask: true,
  ),
  IntakeQuestion(
    id: 'push.sleep',
    section: IntakeSection.push,
    kind: IntakeKind.scale,
    text: 'On sleep.',
    low: 1,
    high: 10,
    lowWord: 'Leave it',
    highWord: _hard,
    reask: true,
  ),
  IntakeQuestion(
    id: 'push.habits',
    section: IntakeSection.push,
    kind: IntakeKind.scale,
    text: 'On your habits.',
    low: 1,
    high: 10,
    lowWord: 'Leave it',
    highWord: _hard,
    reask: true,
  ),
  IntakeQuestion(
    id: 'push.noExcuses',
    section: IntakeSection.push,
    kind: IntakeKind.yesNo,
    text:
        'Should the coach refuse excuses outright, unless you are ill or '
        'injured?',
  ),

  // style
  IntakeQuestion(
    id: 'style.tone',
    section: IntakeSection.style,
    kind: IntakeKind.choice,
    text: 'How should the coach talk to you?',
    choices: <String>[
      'Blunt: tell it straight',
      'Drill sergeant: loud and relentless',
      'Dry: deadpan, a bit of wit',
      'Plain: calm and matter-of-fact',
    ],
  ),
  IntakeQuestion(
    id: 'style.swearing',
    section: IntakeSection.style,
    kind: IntakeKind.yesNo,
    text: 'Can the coach swear?',
  ),
  IntakeQuestion(
    id: 'style.length',
    section: IntakeSection.style,
    kind: IntakeKind.choice,
    text: 'How long should its messages be?',
    choices: <String>[
      'A line or two',
      'A short paragraph',
      'As long as it takes',
    ],
  ),
  IntakeQuestion(
    id: 'style.skip',
    section: IntakeSection.style,
    kind: IntakeKind.choice,
    text: 'You skip a session for no good reason. The coach should…',
    choices: <String>[
      'Call it out and move on',
      'Make me owe it',
      'Ask what happened first',
      'Let it go once, never twice',
    ],
  ),
  IntakeQuestion(
    id: 'style.excuses',
    section: IntakeSection.style,
    kind: IntakeKind.choice,
    text: 'When you make an excuse, the coach should…',
    choices: <String>[
      'Tell me it’s an excuse',
      'Ask whether it’s real',
      'Take my word for it',
    ],
  ),
  IntakeQuestion(
    id: 'style.praise',
    section: IntakeSection.style,
    kind: IntakeKind.choice,
    text: 'Praise?',
    choices: <String>[
      'Only when it’s earned',
      'Now and then keeps me going',
      'Never, I don’t need it',
    ],
  ),
  IntakeQuestion(
    id: 'style.quiet',
    section: IntakeSection.style,
    kind: IntakeKind.choice,
    text: 'When you go quiet, the coach should chase you…',
    choices: <String>[
      'The same day',
      'After a couple of days',
      'After a week',
      'Only after a missed session',
    ],
  ),

  // motivation
  IntakeQuestion(
    id: 'motivation.why',
    section: IntakeSection.motivation,
    kind: IntakeKind.text,
    text: 'Why now? What has changed that makes this time different?',
  ),
  IntakeQuestion(
    id: 'motivation.quit',
    section: IntakeSection.motivation,
    kind: IntakeKind.text,
    text:
        'The last time you stopped training, what made you stop? Be '
        'specific.',
  ),
  IntakeQuestion(
    id: 'motivation.kept',
    section: IntakeSection.motivation,
    kind: IntakeKind.text,
    text: 'When you did stick at something, what kept you going?',
  ),
  IntakeQuestion(
    id: 'motivation.stakes',
    section: IntakeSection.motivation,
    kind: IntakeKind.text,
    text: 'What happens if you don’t do this? What does it cost you?',
  ),
  IntakeQuestion(
    id: 'motivation.fuel',
    section: IntakeSection.motivation,
    kind: IntakeKind.multi,
    text: 'What keeps you coming back?',
    choices: <String>[
      'Numbers going up',
      'Streaks',
      'Medals and records',
      'Being told I did well',
      'Not letting the coach down',
      'How I feel after',
      'How I look',
      'Beating someone',
    ],
  ),
  IntakeQuestion(
    id: 'motivation.variety',
    section: IntakeSection.motivation,
    kind: IntakeKind.choice,
    text: 'Variety or routine?',
    choices: <String>[
      'The same sessions: I like knowing',
      'Mostly routine, a little change',
      'Mix it up a lot',
      'Surprise me',
    ],
  ),
  IntakeQuestion(
    id: 'motivation.told',
    section: IntakeSection.motivation,
    kind: IntakeKind.choice,
    text: 'Who knows you are doing this?',
    choices: <String>['Nobody', 'A partner or family', 'Friends', 'Everyone'],
  ),

  // now
  IntakeQuestion(
    id: 'now.feel',
    section: IntakeSection.now,
    kind: IntakeKind.scale,
    text: 'How do you feel about your fitness right now?',
    low: 1,
    high: 10,
    lowWord: 'Worst it’s been',
    highWord: 'Best it’s been',
    reask: true,
  ),
  IntakeQuestion(
    id: 'now.stress',
    section: IntakeSection.now,
    kind: IntakeKind.scale,
    text: 'Stress over the last two weeks.',
    low: 1,
    high: 10,
    lowWord: 'Calm',
    highWord: 'At the limit',
    reask: true,
  ),
  IntakeQuestion(
    id: 'now.work',
    section: IntakeSection.now,
    kind: IntakeKind.choice,
    text: 'Work right now is…',
    choices: <String>['Quiet', 'Normal', 'Busy', 'Overwhelming', 'Not working'],
    reask: true,
  ),
  IntakeQuestion(
    id: 'now.week',
    section: IntakeSection.now,
    kind: IntakeKind.text,
    text: 'How has the last week gone: training, food, sleep, the rest?',
    reask: true,
  ),
  IntakeQuestion(
    id: 'now.barrier',
    section: IntakeSection.now,
    kind: IntakeKind.text,
    text: 'What is the biggest thing in your way right now?',
    reask: true,
  ),
  IntakeQuestion(
    id: 'now.ready',
    section: IntakeSection.now,
    kind: IntakeKind.scale,
    text: 'How ready are you to be pushed?',
    low: 1,
    high: 10,
    lowWord: 'Not at all',
    highWord: 'Bring it',
    reask: true,
  ),
];

/// Text questions that get a roomy box; the rest take a line or two.
const Set<String> intakeLongAnswers = <String>{
  'goals.main',
  'history.peak',
  'history.tried',
  'health.conditions',
  'health.injuries',
  'diet.yesterday',
  'motivation.why',
  'motivation.quit',
  'now.week',
};

const String kitPullUpBar = 'Pull-up bar';
const String kitDumbbells = 'Dumbbells';
const String kitKettlebell = 'Kettlebell';
const String kitBand = 'Resistance band';
const String kitBench = 'Bench';
const String kitNone = 'None of these';

/// ISO weekday order: index 0 is Monday.
const List<String> weekdayChoices = <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

final Map<String, IntakeQuestion> _byId = <String, IntakeQuestion>{
  for (final IntakeQuestion q in intakeBank) q.id: q,
};

/// The bank's question, or the coach's from [state], with this id.
IntakeQuestion? intakeQuestion(String id, [IntakeState? state]) =>
    _byId[id] ??
    state?.coachQuestions.where((IntakeQuestion q) => q.id == id).firstOrNull;

String intakeSectionTitle(IntakeSection s) => switch (s) {
  IntakeSection.goals => 'Goals',
  IntakeSection.history => 'Your history',
  IntakeSection.health => 'Health',
  IntakeSection.body => 'Body',
  IntakeSection.activity => 'Day to day',
  IntakeSection.strength => 'Strength',
  IntakeSection.diet => 'Food and drink',
  IntakeSection.sleep => 'Sleep',
  IntakeSection.habits => 'Habits',
  IntakeSection.schedule => 'Time',
  IntakeSection.kit => 'Kit and gym',
  IntakeSection.push => 'How hard',
  IntakeSection.style => 'How it talks',
  IntakeSection.motivation => 'What drives you',
  IntakeSection.now => 'Where you are now',
};

String intakeSectionLead(IntakeSection s) => switch (s) {
  IntakeSection.goals => 'What you are training for. Be specific.',
  IntakeSection.history => 'What you have done before, and how it ended.',
  IntakeSection.health =>
    'What the plan has to work around. Share what you choose to.',
  IntakeSection.body =>
    'Numbers to measure from. Weigh in the morning if you can.',
  IntakeSection.activity => 'How much you move outside training.',
  IntakeSection.strength =>
    'Do the tests if you can, today. Guesses make a worse plan.',
  IntakeSection.diet =>
    'Food, honestly. The coach can’t fix what it can’t see.',
  IntakeSection.sleep => 'Recovery starts here.',
  IntakeSection.habits => 'What else is pulling on you.',
  IntakeSection.schedule => 'Real time, not hopeful time.',
  IntakeSection.kit => 'What you can train with, and what you’d buy.',
  IntakeSection.push =>
    'One dial per area. The coach holds you to the number you pick.',
  IntakeSection.style => 'How it talks to you, and what it does when you slip.',
  IntakeSection.motivation => 'What gets you going and what has stopped you.',
  IntakeSection.now => 'Asked again every eight weeks, to see what has moved.',
};
