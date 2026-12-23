import Store

/// A question the coach may answer for the person, or ask in the moment it matters: what no page asks. Ids and choices are
/// the frozen app's, whose readers (`missCostFor`, the household's summary, the meal plan) go by them.
struct CoachQuestion {
    let id: String
    let kind: CoachState.IntakeKind
    let text: String
    var choices: [String] = []
    var low: Int64? = nil
    var high: Int64? = nil

    /// The About you page's own, then the coach's.
    static let all: [CoachQuestion] =
        IntakeItem.all.map { CoachQuestion(id: $0.id, kind: $0.kind, text: $0.text, choices: $0.choices, low: $0.low, high: $0.high) } + asked

    private static let asked: [CoachQuestion] = [
        CoachQuestion(id: "goals.main", kind: .text, text: "What do you want training to get you?"),
        CoachQuestion(id: "goals.more", kind: .multi, text: "Any of these as well?", choices: ["An event or a race", "Moving without pain", "Better health overall", "Getting back to it after a baby", "Something else"]),
        CoachQuestion(id: "goals.sport", kind: .multi, text: "Is there a sport you want to get better at?", choices: ["Running", "Cycling", "Swimming", "Walking or hiking", "A team sport", "A racket sport", "Something else", "None of these"]),
        CoachQuestion(id: "goals.number", kind: .text, text: "One number you want to hit, and by when."),
        CoachQuestion(id: "goals.date", kind: .text, text: "Is there a date that matters: a race, an event, a holiday? What and when, and for a race how far."),
        CoachQuestion(id: "health.conditions", kind: .text, text: "Any conditions the plan should fit around?"),
        CoachQuestion(id: "health.injuries", kind: .text, text: "Injuries, past or current: where, when, and what still bothers you."),
        CoachQuestion(id: "health.meds", kind: .text, text: "Medication or supplements that touch training, heart rate or appetite?"),
        CoachQuestion(id: "health.restingHr", kind: .number, text: "Your resting heart rate, if you know it: first thing, before you get up.", low: 30, high: 120),
        CoachQuestion(id: "body.cycle", kind: .choice, text: "Your periods, these days?", choices: ["Regular", "Irregular", "No periods", "On hormonal contraception"]),
        CoachQuestion(id: "body.goalWeight", kind: .number, text: "The weight you would like to be, if you have a number.", low: 30, high: 300),
        CoachQuestion(id: "diet.pattern", kind: .choice, text: "Do you eat to a pattern?", choices: ["No set pattern", "Regular meal times", "Within a time window, e.g. 16:8", "Fasting days, e.g. 5:2", "Little and often through the day"]),
        CoachQuestion(id: "diet.skill", kind: .choice, text: "How well do you cook?", choices: ["Barely: toast and ready meals", "Simple things from a recipe", "Most recipes, given time", "Confident without a recipe"]),
        CoachQuestion(id: "diet.weekday", kind: .choice, text: "Time to cook on a weekday?", choices: ["Under 15 minutes", "15 to 30 minutes", "30 to 45 minutes", "Up to an hour", "Over an hour"]),
        CoachQuestion(id: "diet.weekend", kind: .choice, text: "Time to cook on a weekend day?", choices: ["Under 15 minutes", "15 to 30 minutes", "30 to 45 minutes", "Up to an hour", "Over an hour"]),
        CoachQuestion(id: "diet.kit", kind: .multi, text: "What can you cook with?", choices: ["Oven", "Hob", "Microwave", "Air fryer", "Slow or pressure cooker", "Blender", "Food processor", "Grill"]),
        CoachQuestion(id: "diet.cookFor", kind: .choice, text: "Who do you usually cook for?", choices: ["Just me", "Me and one other", "Three or four of us", "Five or more"]),
        CoachQuestion(id: "diet.leftovers", kind: .choice, text: "The same dish twice in a week?", choices: ["Happy to: cook once, eat twice", "Now and then", "Something different each time"]),
        CoachQuestion(id: "diet.budget", kind: .choice, text: "How tight is your food budget?", choices: ["Tight", "Middling", "Not a concern"]),
        CoachQuestion(id: "schedule.days", kind: .multi, text: "Which days can you train?", choices: ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]),
        CoachQuestion(id: "schedule.time", kind: .choice, text: "When in the day?", choices: ["Early, before 8 am", "Morning, 8 to 11", "Around lunch", "Afternoon, 2 to 5", "Evening, 5 to 8", "Late, after 8 pm", "It changes"]),
        CoachQuestion(id: "schedule.minutes", kind: .number, text: "Minutes you can give a session, start to finish.", low: 10, high: 180),
        CoachQuestion(id: "schedule.sessions", kind: .number, text: "Sessions a week you will actually do, not would like to.", low: 1, high: 14),
        CoachQuestion(id: "kit.have", kind: .multi, text: "What kit do you have at home?", choices: ["Pull-up bar", "Dumbbells", "Kettlebell", "Resistance band", "Bench", "Barbell and rack", "Bike, treadmill or rower", "None of these"]),
        CoachQuestion(id: "kit.more", kind: .multi, text: "Anything else you can use?", choices: ["A step or sturdy box", "A mat", "A swimming pool", "A bike to ride outside", "A track, field or court", "None of these"]),
        CoachQuestion(id: "kit.gym", kind: .yesNo, text: "Do you have a gym you can use?"),
        CoachQuestion(id: "kit.gymKind", kind: .choice, text: "What kind of gym is it, or would it be?", choices: ["Full: racks, barbells, machines", "Basic: machines and dumbbells", "Hotel or work gym", "Classes only", "I’d rather never go to one"]),
        CoachQuestion(id: "kit.budget", kind: .choice, text: "If the coach made the case, what would you spend?", choices: ["Nothing", "A little: a band or a mat", "Some: dumbbells or a bar", "A gym membership", "Real money: a home setup"]),
        CoachQuestion(id: "push.overall", kind: .scale, text: "Overall, how hard should the coach push you?", low: 1, high: 10),
        CoachQuestion(id: "push.cardio", kind: .scale, text: "On cardio: walking, running, intervals.", low: 1, high: 10),
        CoachQuestion(id: "push.strength", kind: .scale, text: "On strength work.", low: 1, high: 10),
        CoachQuestion(id: "push.food", kind: .scale, text: "On food and drink.", low: 1, high: 10),
        CoachQuestion(id: "push.sleep", kind: .scale, text: "On sleep.", low: 1, high: 10),
        CoachQuestion(id: "push.habits", kind: .scale, text: "On your habits.", low: 1, high: 10),
        CoachQuestion(id: "push.noExcuses", kind: .yesNo, text: "Should the coach refuse excuses outright, unless you are ill or injured?"),
        CoachQuestion(id: "style.tone", kind: .choice, text: "How should the coach talk to you?", choices: ["Warm: encouraging and kind", "Plain: calm and matter-of-fact", "Dry: deadpan, a bit of wit", "Blunt: tell it straight", "Drill sergeant: loud and relentless"]),
        CoachQuestion(id: "style.swearing", kind: .yesNo, text: "Can the coach swear?"),
        CoachQuestion(id: "style.length", kind: .choice, text: "How long should its messages be?", choices: ["A line or two", "A short paragraph", "As long as it takes"]),
        CoachQuestion(id: "style.excuses", kind: .choice, text: "When you make an excuse, the coach should…", choices: ["Take my word for it", "Ask whether it’s real", "Tell me it’s an excuse"]),
        CoachQuestion(id: "style.praise", kind: .choice, text: "Praise?", choices: ["Often: it helps me", "Now and then keeps me going", "Only when it’s earned", "Never, I don’t need it"]),
    ]
}
