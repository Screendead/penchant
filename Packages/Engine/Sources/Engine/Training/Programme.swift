import Foundation
import Store

// The programme of docs/fitness/evidence.md §3.3 as one table: the session templates, the sixteen weeks that dose
// them, and the strength exercises with the variant each kit allows (§4.2). Port of the frozen app's
// `lib/train/programme.dart`; fixtures/known-answers/14 pins it. Everything a session says comes from here; the
// replay only decides which week and which day.

/// Weeks in the programme before its last four weeks repeat as a cycle.
public func programmeWeeks() -> Int { weeks.count }

/// The main sessions of a week. Snacks are not among them: they are a daily count, `snacksPerDay`.
public func weekSessions(_ week: Int, equipment: Set<Equipment>, cardio: CardioActivity) -> [SessionPlan] {
    let w = max(week, 1)
    let spec = weekSpec(w)
    var plans: [SessionPlan] = []
    for dose in spec.cardio {
        for i in 0..<dose.count { plans.append(cardioPlan(w, spec, dose, i, cardio)) }
    }
    if let strength = spec.strength {
        for s in strength.templates { plans.append(strengthPlan(w, spec, s, strength, equipment)) }
    }
    return plans
}

/// The day's minimum count of two-minute walks.
public func snacksPerDay(_ week: Int) -> Int { weekSpec(max(week, 1)).snacksPerDay }

/// The week's brisk stair climbs, three flights each; nil in weeks without them.
public func stairSnacks(_ week: Int) -> (perDay: Int, days: Int)? {
    let spec = weekSpec(max(week, 1))
    return spec.stairSnacksPerDay == 0 ? nil : (spec.stairSnacksPerDay, spec.stairSnackDays)
}

/// The two-minute walk to break up sitting. It is no session: it asks nothing and closes nothing.
public func snackSession() -> SessionPlan {
    var walk = Block(name: "Easy walk")
    walk.seconds = 120
    walk.target = Target(.rpe, 6, 9)
    walk.cue = "Any pace that feels easy."
    walk.figure = "walk"
    walk.howTo = [
        "Stand up and walk: round the room, the house or the block.", "Any easy pace; swing your arms and loosen your shoulders.",
    ]
    return SessionPlan(
        key: "snack", kind: .snack, title: "Two-minute walk", minutes: 2, groups: [BlockGroup(blocks: [walk])],
        why: "A couple of minutes on your feet breaks up time spent lying or sitting, which is the biggest thing to change.")
}

/// A lighter week (8, 12, 16 and every fourth week after): a checkpoint with less work, which a drop-back repeats
/// rather than leaves (§1.4).
public func isLighterWeek(_ week: Int) -> Bool { weekSpec(max(week, 1)).stage == .lighter }

/// Weeks whose sessions are daily by the evidence (Salman's first two phases) rather than on the chosen days.
public func isDailyWeek(_ week: Int) -> Bool { weekSpec(max(week, 1)).daily }

func programmeStage(_ week: Int) -> Stage { weekSpec(max(week, 1)).stage }

/// The programme week a session key was made for, or nil for a key this table does not make.
public func sessionKeyWeek(_ key: String) -> Int? {
    guard key.hasPrefix("n-w") else { return nil }
    let digits = key.dropFirst(3).prefix { $0.isASCII && $0.isNumber }
    return digits.isEmpty ? nil : Int(digits)
}

// MARK: - The table

enum Stage { case salman1, salman2, salman3, salman4, base, build, lighter }

private enum Role { case warmup, work, recovery, cooldown }

/// One step of a cardio template. Heart-rate targets are fractions of HRmax; `fallback` is the Borg RPE to go by
/// without heart rate (§2), shown in the cue because a block has one target.
private struct Step {
    let role: Role
    let name: String
    let minutes: Int
    let target: Target
    var fallback: Target? = nil
    var cue: String? = nil

    init(_ role: Role, _ name: String, _ minutes: Int, _ target: Target, fallback: Target? = nil, cue: String? = nil) {
        self.role = role
        self.name = name
        self.minutes = minutes
        self.target = target
        self.fallback = fallback
        self.cue = cue
    }
}

private enum Template { case mobility, walkEasy, brisk, continuous, z2, intervalsIntro, fourByFour }

private struct CardioTemplate {
    let abbr: String
    let kind: SessionKind
    let steps: [Step]
    /// Work repeats; recovery always repeats one time fewer, between them.
    var workReps = 1
}

private func rpe(_ l: Double, _ h: Double) -> Target { Target(.rpe, l, h) }
private func hr(_ l: Double, _ h: Double) -> Target { Target(.hrPctMax, l, h) }

private func template(_ t: Template) -> CardioTemplate {
    switch t {
    case .mobility:
        CardioTemplate(abbr: "mob", kind: .walk, steps: [
            Step(.work, "Breathe and stretch", 10, rpe(6, 8), cue: "Slow breaths, then gentle stretches.")
        ])
    case .walkEasy:
        CardioTemplate(abbr: "walk", kind: .walk, steps: [
            Step(.work, "Easy walk", 20, rpe(6, 11), cue: "Easy enough to talk in full sentences.")
        ])
    case .brisk:
        CardioTemplate(
            abbr: "brisk", kind: .walk,
            steps: [
                Step(.warmup, "Warm-up walk", 5, rpe(9, 11)),
                Step(.work, "Brisk walk", 5, rpe(12, 14), cue: "Or stairs. Breathing harder, still able to talk."),
                Step(.recovery, "Easy walk", 3, rpe(6, 11)),
                Step(.cooldown, "Cool-down walk", 5, rpe(6, 10)),
            ], workReps: 2)
    case .continuous:
        CardioTemplate(abbr: "cont", kind: .walk, steps: [
            Step(.warmup, "Warm-up", 5, rpe(9, 11), cue: "Mix in side-steps and changes of direction."),
            Step(.work, "Brisk walk", 15, rpe(12, 14), cue: "Breathing harder, still able to talk."),
            Step(.cooldown, "Cool-down", 5, rpe(6, 10)),
        ])
    case .z2:
        CardioTemplate(abbr: "easy", kind: .easy, steps: [
            Step(.warmup, "Warm-up", 5, hr(0.5, 0.6), fallback: rpe(9, 11)),
            Step(.work, "Steady pace", 20, hr(0.6, 0.7), fallback: rpe(11, 13)),
            Step(.cooldown, "Cool-down", 5, hr(0.5, 0.6), fallback: rpe(7, 10)),
        ])
    case .intervalsIntro:
        CardioTemplate(
            abbr: "int", kind: .intervals,
            steps: [
                Step(.warmup, "Warm-up", 10, hr(0.6, 0.7), fallback: rpe(10, 12), cue: "Build up gradually."),
                Step(.work, "Hard pace", 3, hr(0.8, 0.88), fallback: rpe(14, 16)),
                Step(.recovery, "Easy pace", 3, hr(0.6, 0.7), fallback: rpe(10, 12)),
                Step(.cooldown, "Cool-down", 5, hr(0.5, 0.6), fallback: rpe(7, 10)),
            ], workReps: 4)
    // Helgerud 2007. The source gives recovery as 70–70 %; a one-beat range would make the Watch's heart-rate alert
    // fire all the time, so recovery is 65–75 % around the same 70 % (judgement).
    case .fourByFour:
        CardioTemplate(
            abbr: "int", kind: .intervals,
            steps: [
                Step(.warmup, "Warm-up", 10, hr(0.6, 0.7), fallback: rpe(10, 12), cue: "Build up gradually."),
                Step(.work, "Hard pace", 4, hr(0.9, 0.95), fallback: rpe(16, 18)),
                Step(.recovery, "Easy pace", 3, hr(0.65, 0.75), fallback: rpe(11, 13)),
                Step(.cooldown, "Cool-down", 5, hr(0.5, 0.6), fallback: rpe(7, 10)),
            ], workReps: 4)
    }
}

/// A template's sessions in one week, with that week's overrides.
private struct CardioDose {
    let template: Template
    let count: Int
    /// The whole session's minutes; sets the work block (Z2: minus 10).
    var minutes: Int? = nil
    var minutesBySession: [Int]? = nil
    var workRepsBySession: [Int]? = nil
    var workReps: Int? = nil
    var workTarget: Target? = nil
    /// Record heart-rate recovery after the last work rep (§8).
    var marker = false

    init(
        _ template: Template, _ count: Int, minutes: Int? = nil, minutesBySession: [Int]? = nil,
        workRepsBySession: [Int]? = nil, workReps: Int? = nil, workTarget: Target? = nil, marker: Bool = false
    ) {
        self.template = template
        self.count = count
        self.minutes = minutes
        self.minutesBySession = minutesBySession
        self.workRepsBySession = workRepsBySession
        self.workReps = workReps
        self.workTarget = workTarget
        self.marker = marker
    }
}

enum StrengthTemplate { case a, b, c }

private struct StrengthDose {
    let templates: [StrengthTemplate]
    let legSets: Int
    let upperSets: Int
    let rirLow: Int
    let rirHigh: Int
    /// Use the no-kit variant of every exercise, whatever the kit.
    var bodyweight = false

    init(_ templates: [StrengthTemplate], legSets: Int, upperSets: Int, rirLow: Int, rirHigh: Int, bodyweight: Bool = false) {
        self.templates = templates
        self.legSets = legSets
        self.upperSets = upperSets
        self.rirLow = rirLow
        self.rirHigh = rirHigh
        self.bodyweight = bodyweight
    }
}

private struct Week {
    let stage: Stage
    let cardio: [CardioDose]
    var strength: StrengthDose? = nil
    var snacksPerDay = 6
    var stairSnacksPerDay = 0
    var stairSnackDays = 0
    /// Salman's first phases are daily activity, so these weeks run every day rather than on the chosen days
    /// (judgement).
    var daily = false

    init(
        _ stage: Stage, _ cardio: [CardioDose], strength: StrengthDose? = nil, snacksPerDay: Int = 6,
        stairSnacksPerDay: Int = 0, stairSnackDays: Int = 0, daily: Bool = false
    ) {
        self.stage = stage
        self.cardio = cardio
        self.strength = strength
        self.snacksPerDay = snacksPerDay
        self.stairSnacksPerDay = stairSnacksPerDay
        self.stairSnackDays = stairSnackDays
        self.daily = daily
    }
}

private let ab: [StrengthTemplate] = [.a, .b]
private let abc: [StrengthTemplate] = [.a, .b, .c]

// §3.3's `weeks:`, one entry per week.
private let weeks: [Week] = [
    Week(.salman1, [CardioDose(.mobility, 7)], snacksPerDay: 4, daily: true),
    Week(.salman2, [CardioDose(.walkEasy, 7, minutesBySession: [15, 15, 20, 20, 25, 25, 30])], daily: true),
    Week(
        .salman3, [CardioDose(.brisk, 4, workRepsBySession: [2, 2, 3, 3]), CardioDose(.walkEasy, 2, minutes: 20)],
        strength: StrengthDose(ab, legSets: 1, upperSets: 1, rirLow: 4, rirHigh: 5, bodyweight: true)),
    Week(.salman4, [CardioDose(.continuous, 3)], strength: StrengthDose(ab, legSets: 1, upperSets: 1, rirLow: 4, rirHigh: 4)),
    Week(.base, [CardioDose(.z2, 3, minutes: 30)], strength: StrengthDose(ab, legSets: 2, upperSets: 2, rirLow: 3, rirHigh: 3)),
    Week(.base, [CardioDose(.z2, 3, minutes: 35)], strength: StrengthDose(ab, legSets: 2, upperSets: 2, rirLow: 3, rirHigh: 3)),
    Week(
        .build, [CardioDose(.z2, 2, minutes: 40), CardioDose(.intervalsIntro, 1)],
        strength: StrengthDose(abc, legSets: 3, upperSets: 2, rirLow: 2, rirHigh: 3), stairSnacksPerDay: 3,
        stairSnackDays: 3),
    Week(.lighter, [CardioDose(.z2, 3, minutes: 30)], strength: StrengthDose(ab, legSets: 2, upperSets: 1, rirLow: 3, rirHigh: 4)),
    Week(
        .build, [CardioDose(.z2, 2, minutes: 40), CardioDose(.fourByFour, 1, workTarget: hr(0.85, 0.92))],
        strength: StrengthDose(abc, legSets: 3, upperSets: 2, rirLow: 2, rirHigh: 2), stairSnacksPerDay: 3,
        stairSnackDays: 3),
    Week(
        .build, [CardioDose(.z2, 2, minutes: 45), CardioDose(.fourByFour, 1)],
        strength: StrengthDose(abc, legSets: 3, upperSets: 2, rirLow: 2, rirHigh: 2), stairSnacksPerDay: 3,
        stairSnackDays: 3),
    Week(
        .build, [CardioDose(.z2, 1, minutes: 45), CardioDose(.fourByFour, 2)],
        strength: StrengthDose(abc, legSets: 3, upperSets: 2, rirLow: 1, rirHigh: 2), stairSnacksPerDay: 3,
        stairSnackDays: 3),
    Week(
        .lighter, [CardioDose(.z2, 2, minutes: 35), CardioDose(.fourByFour, 1, workReps: 2)],
        strength: StrengthDose(ab, legSets: 2, upperSets: 1, rirLow: 3, rirHigh: 3)),
    Week(
        .build, [CardioDose(.z2, 2, minutesBySession: [45, 50]), CardioDose(.fourByFour, 2)],
        strength: StrengthDose(abc, legSets: 3, upperSets: 3, rirLow: 1, rirHigh: 2), stairSnacksPerDay: 3,
        stairSnackDays: 3),
    Week(
        .build, [CardioDose(.z2, 2, minutesBySession: [50, 60]), CardioDose(.fourByFour, 2)],
        strength: StrengthDose(abc, legSets: 4, upperSets: 3, rirLow: 1, rirHigh: 2), stairSnacksPerDay: 3,
        stairSnackDays: 3),
    Week(
        .build, [CardioDose(.z2, 2, minutes: 60), CardioDose(.fourByFour, 2)],
        strength: StrengthDose(abc, legSets: 4, upperSets: 3, rirLow: 1, rirHigh: 2), stairSnacksPerDay: 3,
        stairSnackDays: 3),
    Week(
        .lighter, [CardioDose(.z2, 2, minutes: 40), CardioDose(.fourByFour, 1, marker: true)],
        strength: StrengthDose(ab, legSets: 2, upperSets: 2, rirLow: 3, rirHigh: 3)),
]

/// Week 17 on repeats weeks 13 to 16 (§3.3 `ongoing`).
private func weekSpec(_ week: Int) -> Week {
    week <= weeks.count ? weeks[week - 1] : weeks[12 + (week - 17) % 4]
}

// §4.2's exercises. Variants run from most to least kit; the last needs nothing and is what a bodyweight week
// uses.

enum ExerciseGroup { case legs, upper, core }

struct Variant {
    let name: String
    let reps: String
    /// The menu id: stable for good once shipped, since logs and ledger entries name it.
    let id: String
    let load: LoadKind?
    let needs: Set<Equipment>
    /// Overrides the exercise's `perSide` where the substitute differs.
    let perSide: Bool?
    let cue: String?
    let figure: String
    let howTo: [String]
}

private func V(
    _ name: String, _ reps: String, id: String, load: LoadKind? = nil, needs: Set<Equipment> = [], perSide: Bool? = nil,
    cue: String? = nil, figure: String, howTo: [String]
) -> Variant {
    Variant(name: name, reps: reps, id: id, load: load, needs: needs, perSide: perSide, cue: cue, figure: figure, howTo: howTo)
}

struct Exercise {
    let group: ExerciseGroup
    let variants: [Variant]
    /// Rests 2 minutes between sets; the rest rest 1 (§4.2).
    let compound: Bool
    let perSide: Bool
    /// Rough working time of one set (one side), for the session's minutes.
    let setSeconds: Int
}

private func E(
    _ group: ExerciseGroup, _ variants: [Variant], compound: Bool = false, perSide: Bool = false, setSeconds: Int = 40
) -> Exercise {
    Exercise(group: group, variants: variants, compound: compound, perSide: perSide, setSeconds: setSeconds)
}

private let towelRow = V("Towel row", "8–15", id: "towel-row", perSide: false, cue: "Towel round the handle of a shut door that opens away from you; " + "lean back and pull.", figure: "towelRow", howTo: [
            "Loop a towel round the handle of a shut door that opens away from you, an end in each hand.",
            "Feet near the door, lean back on straight arms with your body straight.",
            "Pull your chest to your hands, squeezing your shoulder blades, then lower slowly.",
            "Walk your feet closer to the door to make it harder.",
        ])
private let dumbbellRow = V("One-arm row", "8–12", id: "one-arm-row", load: .db, needs: [.dumbbells], perSide: true, cue: "Hand and knee on the sofa; pull to your hip.", figure: "oneArmRow", howTo: [
            "One hand and the same knee on the sofa, the other foot on the floor, back flat.",
            "Let the dumbbell hang, then pull it to your hip, elbow close to your side.",
            "Squeeze your shoulder blade at the top, then lower slowly to a full stretch.",
            "Breathe out as you pull; finish one side, then switch.",
        ])
private let oneLegDeadlift = V("One-leg deadlift", "10–15", id: "one-leg-deadlift", perSide: true, cue: "Holding nothing; tip forward on one leg, back flat, slowly.", figure: "oneLegDeadlift", howTo: [
            "Stand on one leg, knee soft, arms relaxed.",
            "Tip forward from the hip as the free leg reaches straight back, hips level.",
            "Lower until your body is near level with the floor, then come back up slowly.",
            "A fingertip on a wall helps balance; finish one side, then switch.",
        ])
private let calfRaise = E(.legs, [
        V("Calf raise", "10–25", id: "calf-raise-db", load: .db, needs: [.dumbbells], cue: "One leg on a step edge, a dumbbell in the same hand.", figure: "calfRaiseDb", howTo: [
            "Stand on one foot with its ball on the edge of a step, a dumbbell in the same hand and the other on a wall.",
            "Lower your heel below the step for a full stretch.",
            "Rise as high as you can onto your toes and pause for a second.",
            "Slow and full range; finish one side, then switch.",
        ]),
        V("Calf raise", "10–25", id: "calf-raise", cue: "One leg on a step edge; full stretch at the bottom.", figure: "calfRaise", howTo: [
            "Stand on one foot with its ball on the edge of a step, a hand on the wall for balance.",
            "Lower your heel below the step for a full stretch.",
            "Rise as high as you can onto your toes and pause for a second.",
            "Slow and full range; finish one side, then switch.",
        ]),
    ], perSide: true)
private let exercises: [(StrengthTemplate, [Exercise])] = [
    (.a, [
    E(.legs, [
        V("Goblet squat", "8–15", id: "goblet-squat-db", load: .db, needs: [.dumbbells], cue: "One dumbbell held at your chest; sit down between your heels.", figure: "gobletSquat", howTo: [
            "Feet a little wider than your hips, toes turned slightly out, one dumbbell held upright by its end at your chest.",
            "Sit down between your heels until your thighs are at least level with the floor.",
            "Chest up, heels down, knees pushed out over your toes.",
            "Breathe in on the way down, out as you drive up through your whole foot.",
        ]),
        V("Goblet squat", "8–15", id: "goblet-squat-kb", load: .kb, needs: [.kettlebell], cue: "Kettlebell held at your chest; sit down between your heels.", figure: "gobletSquatKb", howTo: [
            "Feet a little wider than your hips, toes turned slightly out, the kettlebell held by its horns at your chest.",
            "Sit down between your heels until your thighs are at least level with the floor.",
            "Chest up, heels down, knees pushed out over your toes.",
            "Breathe in on the way down, out as you drive up through your whole foot.",
        ]),
        V("Tempo squat", "12–25", id: "tempo-squat", cue: "Three seconds down, then stand.", figure: "squat", howTo: [
            "Feet a little wider than your hips, toes turned slightly out, arms out in front for balance.",
            "Take three seconds to sit down between your heels, pause, then stand up smoothly.",
            "Chest up, heels down, knees pushed out over your toes.",
            "Breathe in on the way down, out as you drive up through your whole foot.",
        ]),
    ], compound: true),
    E(.legs, [
        V("Split squat", "8–12", id: "split-squat-db", load: .db2, needs: [.dumbbells], cue: "Back foot up on the sofa, a dumbbell in each hand.", figure: "splitSquat", howTo: [
            "Stand a long stride in front of the sofa and rest the top of your back foot on it, a dumbbell in each hand.",
            "Lower straight down until your back knee nearly touches the floor.",
            "Front knee over the middle of your foot, body tall, most of your weight on the front leg.",
            "Drive up through the front heel; finish one side, then switch.",
        ]),
        V("Split squat", "8–12", id: "split-squat", cue: "Back foot up on the sofa.", figure: "splitSquatBodyweight", howTo: [
            "Stand a long stride in front of the sofa and rest the top of your back foot on it.",
            "Lower straight down until your back knee nearly touches the floor.",
            "Front knee over the middle of your foot, body tall, most of your weight on the front leg.",
            "Drive up through the front heel; finish one side, then switch.",
        ]),
    ], compound: true, perSide: true),
    E(.legs, [
        V("Leg curl", "8–15", id: "leg-curl", cue: "Heels on a towel on a hard floor; hips up, pull your heels in.", figure: "legCurl", howTo: [
            "Lie on your back on a hard floor, knees bent, heels on a towel.",
            "Lift your hips until you are straight from shoulders to knees.",
            "Slide your heels out until your legs are nearly straight, then pull them back in, hips up the whole time.",
            "You should feel it in the backs of your thighs.",
        ]),
    ]),
    E(.upper, [
        V("Push-up", "6–15", id: "push-up", cue: "Once 15 comes easily, raise your feet.", figure: "pushUp", howTo: [
            "Hands just wider than your shoulders, body straight from head to heels.",
            "Lower your chest to a fist above the floor, elbows about 45° from your sides.",
            "Squeeze your stomach and glutes so your hips stay in line.",
            "Breathe in on the way down, out as you push the floor away.",
        ]),
    ], compound: true),
    E(.upper, [
        V("Pull-up", "5–10", id: "pull-up", needs: [.pullUpBar], cue: "From a full hang; past 10, hold a dumbbell between your feet.", figure: "pullUp", howTo: [
            "Hands just wider than your shoulders, palms facing away; hang with your arms straight.",
            "Draw your shoulder blades down, then pull until your chin clears the bar.",
            "Lower all the way under control, without swinging.",
            "Breathe out as you pull.",
        ]),
        dumbbellRow,
        towelRow,
    ], compound: true),
    calfRaise,
    E(.core, [
        V("Hollow hold", "20–40 s", id: "hollow-hold", cue: "Lower back pressed into the floor.", figure: "hollowHold", howTo: [
            "Lie on your back, arms overhead, legs straight.",
            "Press your lower back into the floor, then lift your shoulders and legs a few inches.",
            "Hold with your lower back down; bend your knees or bring your arms in to make it easier.",
            "Breathe steadily; don’t hold your breath.",
        ]),
    ]),
]),
    (.b, [
    E(.legs, [
        V("Romanian deadlift", "8–12", id: "romanian-deadlift-db", load: .db2, needs: [.dumbbells], cue: "Hinge at the hips, knees soft, back flat.", figure: "romanianDeadlift", howTo: [
            "Stand hip-width apart, the dumbbells in front of your thighs, knees soft.",
            "Push your hips back and slide the weight down your thighs, back flat.",
            "Stop when you feel a strong stretch in the backs of your thighs, usually just below the knee.",
            "Drive your hips forward to stand tall; breathe out at the top.",
        ]),
        V("Romanian deadlift", "8–12", id: "romanian-deadlift-kb", load: .kb, needs: [.kettlebell], cue: "Hinge at the hips, knees soft, back flat.", figure: "romanianDeadliftKb", howTo: [
            "Stand hip-width apart, the kettlebell in front of your thighs, knees soft.",
            "Push your hips back and slide the weight down your thighs, back flat.",
            "Stop when you feel a strong stretch in the backs of your thighs, usually just below the knee.",
            "Drive your hips forward to stand tall; breathe out at the top.",
        ]),
        oneLegDeadlift,
    ], compound: true),
    E(.legs, [
        V("Reverse lunge", "8–12", id: "reverse-lunge-db", load: .db2, needs: [.dumbbells], cue: "A dumbbell in each hand; step back, knee to the floor.", figure: "reverseLungeDb", howTo: [
            "Stand tall, feet hip-width apart, a dumbbell in each hand.",
            "Take a long step back and lower until your back knee nearly touches the floor.",
            "Front knee over your foot, body upright.",
            "Push through the front heel to step back up; finish one side, then switch.",
        ]),
        V("Reverse lunge", "8–12", id: "reverse-lunge", cue: "Step back and lower your knee towards the floor.", figure: "reverseLunge", howTo: [
            "Stand tall, feet hip-width apart.",
            "Take a long step back and lower until your back knee nearly touches the floor.",
            "Front knee over your foot, body upright.",
            "Push through the front heel to step back up; finish one side, then switch.",
        ]),
    ], compound: true, perSide: true),
    E(.upper, [
        dumbbellRow,
        V("Band row", "10–20", id: "band-row", needs: [.band], perSide: false, cue: "Band round something fixed; squeeze your shoulder blades.", figure: "bandRow", howTo: [
            "Loop the band round something solid at chest height and step back until it is taut.",
            "Stand tall, knees soft, arms straight in front of you.",
            "Pull your hands to your lower ribs, squeezing your shoulder blades together.",
            "Return slowly; breathe out as you pull.",
        ]),
        towelRow,
    ], compound: true),
    E(.upper, [
        V("Overhead press", "6–12", id: "overhead-press-db", load: .db2, needs: [.dumbbells], cue: "Standing, ribs down; press straight up.", figure: "overheadPress", howTo: [
            "Stand hip-width apart, dumbbells at your shoulders, palms forward.",
            "Brace your stomach and squeeze your glutes so your ribs stay down.",
            "Press straight up until your arms are straight by your ears, then lower to your shoulders.",
            "Breathe out as you press.",
        ]),
        V("Band press", "8–15", id: "band-press", needs: [.band], cue: "Standing on the band; press straight up.", figure: "bandPress", howTo: [
            "Stand on the middle of the band, an end in each hand at your shoulders.",
            "Brace your stomach and squeeze your glutes so your ribs stay down.",
            "Press straight up until your arms are straight by your ears, then lower slowly.",
            "Breathe out as you press.",
        ]),
        V("Pike push-up", "6–12", id: "pike-push-up", cue: "Hips high, head lowering between your hands.", figure: "pikePushUp", howTo: [
            "From a push-up position, walk your feet in and lift your hips high into an upside-down V.",
            "Bend your elbows to lower the top of your head towards the floor between your hands.",
            "Elbows angled back, not flared; press back up.",
            "Feet up on a step makes it harder.",
        ]),
    ], compound: true),
    E(.legs, [
        V("Hip thrust", "10–20", id: "hip-thrust-db", load: .db, needs: [.dumbbells], cue: "Shoulders on the sofa, one foot down, a dumbbell on that hip.", figure: "hipThrustDb", howTo: [
            "Upper back against the edge of the sofa, one foot flat on the floor, the other leg lifted, a dumbbell held on that hip.",
            "Drive through the heel to lift your hips until you are straight from shoulders to knee.",
            "Squeeze your glutes hard at the top for a second, chin tucked.",
            "Lower under control; finish one side, then switch.",
        ]),
        V("Hip thrust", "10–20", id: "hip-thrust", cue: "Shoulders on the sofa, one foot down; squeeze at the top.", figure: "hipThrust", howTo: [
            "Upper back against the edge of the sofa, one foot flat on the floor, the other leg lifted.",
            "Drive through the heel to lift your hips until you are straight from shoulders to knee.",
            "Squeeze your glutes hard at the top for a second, chin tucked.",
            "Lower under control; finish one side, then switch.",
        ]),
    ], perSide: true),
    E(.core, [
        V("Side plank", "20–45 s", id: "side-plank", cue: "Straight line from head to heels.", figure: "sidePlank", howTo: [
            "Lie on your side, elbow under your shoulder, legs stacked.",
            "Lift your hips until you are straight from head to heels.",
            "Keep your hips from sagging or rolling; knees down makes it easier.",
            "Breathe steadily; hold, then switch sides.",
        ]),
    ], perSide: true, setSeconds: 45),
]),
    (.c, [
    E(.legs, [
        V("Kettlebell swing", "12–20", id: "kettlebell-swing", load: .kb, needs: [.kettlebell], cue: "Snap your hips forward; your arms only guide the bell.", figure: "swing", howTo: [
            "Feet just wider than your hips, the kettlebell a foot in front of you.",
            "Hinge, swing the weight back between your legs, then snap your hips forward to float it to chest height.",
            "Arms stay loose: the power comes from your hips, not your arms or back.",
            "Let it fall back into the hinge; breathe out sharply at the top.",
        ]),
        V("Dumbbell swing", "12–20", id: "dumbbell-swing", load: .db, needs: [.dumbbells], cue: "Hold one end; snap your hips forward.", figure: "swingDb", howTo: [
            "Feet just wider than your hips, one end of a dumbbell held in both hands.",
            "Hinge, swing the weight back between your legs, then snap your hips forward to float it to chest height.",
            "Arms stay loose: the power comes from your hips, not your arms or back.",
            "Let it fall back into the hinge; breathe out sharply at the top.",
        ]),
        oneLegDeadlift,
    ], compound: true),
    E(.legs, [
        V("Step-up", "8–12", id: "step-up-bench-db", load: .db2, needs: [.bench, .dumbbells], cue: "Knee-height bench, a dumbbell in each hand.", figure: "stepUpDb", howTo: [
            "Face a knee-height bench, a dumbbell in each hand.",
            "Put your whole foot on it and drive up through that heel until you stand tall on top.",
            "Don’t push off the back foot; step down slowly.",
            "Finish one side, then switch.",
        ]),
        V("Step-up", "8–12", id: "step-up-bench", needs: [.bench], cue: "Knee-height bench; drive up through the front heel.", figure: "stepUp", howTo: [
            "Face a knee-height bench.",
            "Put your whole foot on it and drive up through that heel until you stand tall on top.",
            "Don’t push off the back foot; step down slowly.",
            "Finish one side, then switch.",
        ]),
        V("Step-up", "8–12", id: "step-up", cue: "A sturdy knee-height step, or two stairs up.", figure: "stepUpStairs", howTo: [
            "Face a sturdy knee-height step, or two stairs up.",
            "Put your whole foot on it and drive up through that heel until you stand tall on top.",
            "Don’t push off the back foot; step down slowly.",
            "Finish one side, then switch.",
        ]),
    ], compound: true, perSide: true),
    E(.upper, [
        V("Chin-up", "5–10", id: "chin-up", needs: [.pullUpBar], cue: "Palms facing you, from a full hang.", figure: "pullUp", howTo: [
            "Hands shoulder-width apart, palms facing you; hang with your arms straight.",
            "Draw your shoulder blades down, then pull until your chin clears the bar.",
            "Lower all the way under control, without swinging.",
            "Breathe out as you pull.",
        ]),
        dumbbellRow,
        towelRow,
    ], compound: true),
    E(.upper, [
        V("Floor press", "6–12", id: "floor-press-db", load: .db2, needs: [.dumbbells], cue: "Lying on the floor; elbows touch down each rep.", figure: "floorPress", howTo: [
            "Lie on your back, knees bent, a dumbbell in each hand above your chest.",
            "Lower until your upper arms touch the floor, elbows about 45° from your sides.",
            "Pause lightly, then press straight up.",
            "Breathe out as you press.",
        ]),
        V("Pike push-up", "6–12", id: "pike-push-up", cue: "Hips high, head lowering between your hands.", figure: "pikePushUp", howTo: [
            "From a push-up position, walk your feet in and lift your hips high into an upside-down V.",
            "Bend your elbows to lower the top of your head towards the floor between your hands.",
            "Elbows angled back, not flared; press back up.",
            "Feet up on a step makes it harder.",
        ]),
    ], compound: true),
    E(.legs, [
        V("Heels-up squat", "12–20", id: "heels-up-squat-db", load: .db, needs: [.dumbbells], cue: "Heels on a book, a dumbbell at your chest.", figure: "heelsUpSquatDb", howTo: [
            "Heels raised on a book, feet hip-width apart, a dumbbell at your chest.",
            "Keep your body upright and sink straight down, knees travelling forward over your toes.",
            "Go as deep as you can with a flat back, then stand.",
            "Breathe in on the way down, out on the way up; you should feel it in the front of your thighs.",
        ]),
        V("Heels-up squat", "12–20", id: "heels-up-squat-kb", load: .kb, needs: [.kettlebell], cue: "Heels on a book, the kettlebell at your chest.", figure: "heelsUpSquatKb", howTo: [
            "Heels raised on a book, feet hip-width apart, the kettlebell at your chest.",
            "Keep your body upright and sink straight down, knees travelling forward over your toes.",
            "Go as deep as you can with a flat back, then stand.",
            "Breathe in on the way down, out on the way up; you should feel it in the front of your thighs.",
        ]),
        V("Heels-up squat", "15–30", id: "heels-up-squat", cue: "Heels on a book; three seconds down.", figure: "heelsUpSquat", howTo: [
            "Heels raised on a book, feet hip-width apart.",
            "Keep your body upright and sink straight down, knees travelling forward over your toes.",
            "Go as deep as you can with a flat back, then stand.",
            "Take three seconds down; you should feel it in the front of your thighs.",
        ]),
    ], compound: true),
    calfRaise,
]),
]

// MARK: - Expanding the table into sessions

private func two(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }

private func cardioPlan(_ week: Int, _ spec: Week, _ dose: CardioDose, _ index: Int, _ cardio: CardioActivity)
    -> SessionPlan
{
    let t = template(dose.template)
    let total = dose.minutesBySession?[index] ?? dose.minutes
    let reps = dose.workRepsBySession?[index] ?? dose.workReps ?? t.workReps

    var warmup: [Block] = []
    var cooldown: [Block] = []
    var work: Block!
    var recovery: Block?
    for s in t.steps {
        var minutes = s.minutes
        var target = s.target
        if s.role == .work {
            if let total { minutes = dose.template == .z2 ? total - 10 : total }
            target = dose.workTarget ?? target
        }
        let figure = cardioFigure(s, dose.template, cardio)
        let block = Block(
            name: s.name, seconds: minutes * 60, target: target, cue: cue(s, dose.template, cardio), figure: figure,
            howTo: cardioHowTo(s, dose.template, cardio),
            variant: dose.template == .mobility ? "mobility" : variantForFigure(figure),
            moves: dose.template == .mobility ? blockMoves(scaled(breatheAndStretch, minutes * 60)) : [])
        switch s.role {
        case .warmup: warmup.append(block)
        case .work: work = block
        case .recovery: recovery = block
        case .cooldown: cooldown.append(block)
        }
    }
    var groups: [BlockGroup] = []
    if let recovery, reps > 1 { groups.append(BlockGroup(blocks: [work, recovery], iterations: reps - 1)) }
    groups.append(BlockGroup(blocks: [work], iterations: recovery == nil ? reps : 1))
    var all = warmup
    for g in groups { for _ in 0..<g.iterations { all += g.blocks } }
    all += cooldown
    let minutes = all.reduce(0) { $0 + $1.seconds! / 60 }

    let suffix = dose.count > 1 ? "-\(index + 1)" : ""
    return SessionPlan(
        key: "n-w\(two(week))-\(t.abbr)\(suffix)", kind: t.kind,
        title: cardioTitle(dose.template, reps, work.seconds! / 60), minutes: minutes, warmup: warmup, groups: groups,
        cooldown: cooldown, why: cardioWhy(spec, dose, reps, minutes))
}

private func cue(_ s: Step, _ template: Template, _ cardio: CardioActivity) -> String? {
    var cue = s.cue
    if template == .z2 && s.role == .work {
        cue = cardio == .walking
            ? "Brisk or uphill; you can still talk in full sentences." : "You can still talk in full sentences."
    }
    guard let f = s.fallback else { return cue }
    let low = borgWord(Int(f.low.rounded()))
    let high = borgWord(Int(f.high.rounded()))
    let feel = low == high ? low : "\(low) to \(high)"
    let fallback = "No heart rate? Go by feel: \(feel)."
    return cue.map { "\($0) \(fallback)" } ?? fallback
}

// The walking templates are walks whatever the profile's activity, as their names say; the rest run as the chosen
// activity.
private func walkTemplate(_ t: Template) -> Bool { t == .mobility || t == .walkEasy || t == .brisk || t == .continuous }

private func hardStep(_ s: Step) -> Bool {
    s.role == .work && (s.target.type == .hrPctMax ? s.target.low >= 0.6 : s.target.low >= 12)
}

private func cardioFigure(_ s: Step, _ t: Template, _ cardio: CardioActivity) -> String {
    if t == .mobility { return "breathe" }
    if walkTemplate(t) || cardio == .walking { return hardStep(s) ? "briskWalk" : "walk" }
    switch cardio {
    case .walking: return "walk"
    case .running: return "run"
    case .cycling: return "cycle"
    case .elliptical: return "elliptical"
    case .rowing: return "rowErg"
    case .stairs: return "stairs"
    }
}

/// The menu id of a cardio block drawn as `figure`, for blocks built before ids.
func variantForFigure(_ figure: String?) -> String? {
    if figure == "stretch" { return "mobility" }
    let cardio: [(id: String, figure: String)] = [
        ("walk", "walk"), ("brisk-walk", "briskWalk"), ("run", "run"), ("cycle", "cycle"), ("row-erg", "rowErg"),
        ("elliptical", "elliptical"), ("stairs", "stairs"),
    ]
    return cardio.first { $0.figure == figure }?.id
}

// Standard coaching for each kind of step (judgement, not a sourced rule).
private func cardioHowTo(_ s: Step, _ t: Template, _ cardio: CardioActivity) -> [String] {
    if t == .mobility {
        return [
            "Gentle moves, each shown in turn: slow breathing, then loosening up standing, then stretches on the floor.",
            "Move slowly and stay well within what feels easy.",
            "Hold each stretch still, without bouncing; a one-sided move switches sides halfway.",
        ]
    }
    let a: CardioActivity = walkTemplate(t) ? .walking : cardio
    let form =
        switch a {
        case .walking: "Tall posture, quick short steps, arms bent and swinging from the shoulder."
        case .running: "Relaxed shoulders, short quiet strides landing under your hips."
        case .cycling: "A gear that lets you spin smoothly, around 80–90 turns a minute."
        case .elliptical: "Stand tall, push and pull through the handles, heels down."
        case .rowing: "Legs, then body, then arms on the drive; arms, body, legs on the way back."
        case .stairs: "Whole foot on each step, stand tall, a light hand on the rail."
        }
    switch s.role {
    case .warmup:
        return [
            "Start easy and build gradually over these minutes.", form,
            "By the end you should be warm and breathing a little faster.",
        ]
    case .cooldown: return ["Bring the pace right down.", "Let your breathing settle before you stop."]
    case .recovery:
        return ["Drop straight to an easy pace; keep moving.", "Let your breathing come back down before the next effort."]
    case .work:
        if t == .intervalsIntro || t == .fourByFour {
            return [
                "Build to a pace you could hold for this spell and no longer.", form,
                "Talk test: only a few words at a time.", "Ease off straight into the easy pace when the time is up.",
            ]
        }
        if t == .z2 {
            return [
                "A steady effort: breathing deeper, but under control.", form,
                "Talk test: you can talk in full sentences the whole way.",
            ]
        }
        if hardStep(s) {
            return [
                "Pick up the pace until your breathing is deeper and quicker.", form,
                "Talk test: you can talk in sentences, but not sing.",
            ]
        }
        return ["A comfortable, steady pace.", form, "Talk test: you can talk in full sentences the whole way."]
    }
}

/// Borg's words for the 6 to 20 scale; even numbers take the word below.
private func borgWord(_ rpe: Int) -> String {
    switch rpe {
    case ...6: "no effort"
    case 7, 8: "extremely light"
    case 9, 10: "very light"
    case 11, 12: "light"
    case 13, 14: "somewhat hard"
    case 15, 16: "hard"
    case 17, 18: "very hard"
    case 19: "extremely hard"
    default: "maximal"
    }
}

private func cardioTitle(_ template: Template, _ reps: Int, _ workMinutes: Int) -> String {
    switch template {
    case .mobility: "Breathe and stretch"
    case .walkEasy: "Easy walk"
    case .brisk: "Brisk walk \(reps)×\(workMinutes)"
    case .continuous: "Brisk walk"
    case .z2: "Steady cardio"
    case .intervalsIntro, .fourByFour: "\(reps)×\(workMinutes) intervals"
    }
}

private func cardioWhy(_ spec: Week, _ dose: CardioDose, _ reps: Int, _ minutes: Int) -> String {
    let lighter = spec.stage == .lighter
    switch dose.template {
    case .mobility:
        return "Gentle breathing and stretching to get your body used to moving again. It should feel very easy."
    case .walkEasy:
        return spec.stage == .salman2
            ? "An easy walk, a little longer as the week goes on. You should be able to talk the whole way."
            : "An easy walk between the brisk days, to keep moving without strain."
    case .brisk:
        return "Short brisk spells with easy walking between: the first time the plan asks you to push a little."
    case .continuous:
        return "One unbroken brisk walk, breathing harder but still able to talk."
    case .z2:
        let base =
            lighter
            ? "A lighter week: steady effort you could talk through, while your body catches up."
            : "Steady effort you could talk through. It builds the base the harder sessions stand on."
        // Aird 2018: eating first helps prolonged efforts only; the 60-minute line is judgement (§6.1).
        return minutes >= 60 ? "\(base) Eat beforehand: sessions this long go better fed." : base
    case .intervalsIntro:
        return "Your first hard efforts: short spells that push your heart and lungs, with easy recovery between."
    case .fourByFour:
        if dose.marker {
            return "Four hard 4-minute spells. After the last one, see how far your heart rate falls in a minute: "
                + "it tracks your fitness."
        }
        if reps < 4 {
            return "Two hard 4-minute spells in a lighter week, keeping the habit without the full load."
        }
        if dose.workTarget != nil {
            return "Four 4-minute spells, a little below full effort while you get used to them."
        }
        return "Four hard 4-minute spells: the session with the strongest evidence for raising fitness."
    }
}

private func strengthPlan(
    _ week: Int, _ spec: Week, _ s: StrengthTemplate, _ dose: StrengthDose, _ kit: Set<Equipment>
) -> SessionPlan {
    let rir = Target(.rir, Double(dose.rirLow), Double(dose.rirHigh))
    let list = exercises.first { $0.0 == s }!.1
    let blocks = list.map { strengthBlock($0, variantFor($0, kit, dose.bodyweight), dose, rir) }
    let letter =
        switch s {
        case .a: "A"
        case .b: "B"
        case .c: "C"
        }
    let rirText = dose.rirLow == dose.rirHigh ? "\(dose.rirLow)" : "\(dose.rirLow)–\(dose.rirHigh)"
    let why =
        dose.bodyweight
        ? "Bodyweight only, to relearn the moves: stop each set with \(rirText) reps still in you."
        : spec.stage == .lighter
            ? "A lighter week with fewer sets: stop each set with \(rirText) reps still in you."
            : "Full-body strength, legs first: stop each set with \(rirText) reps still in you. When every set "
                + "reaches the top of its range, go heavier or harder next time."
    let warm = strengthWarmup(s)
    return SessionPlan(
        key: "n-w\(two(week))-str-\(letter.lowercased())", kind: .strength, title: "Strength \(letter)",
        minutes: strengthMinutes([warm] + blocks), warmup: [warm], groups: [BlockGroup(blocks: blocks)], why: why)
}

// Not in the evidence's table; a few easy minutes before lifting (judgement): moves that loosen what the session's
// lifts load, drawn in turn.
private func strengthWarmup(_ s: StrengthTemplate) -> Block {
    Block(
        name: "Warm-up", seconds: 300, target: rpe(9, 11),
        cue: "Follow each move as it comes up; easy at first, then bigger.", figure: "march",
        howTo: [
            "Five minutes of easy moves, each shown in turn: follow the figure.",
            "Start small and let each move get bigger as you warm up.",
            "Then do a few light reps of the first exercise before its first set.",
        ], variant: "warm-up", moves: blockMoves(warmupMoves(s)))
}

private func warmupMoves(_ s: StrengthTemplate) -> [(String, Int)] {
    switch s {
    case .a: [("march", 60), ("leg-swings", 60), ("hip-circles", 45), ("arm-circles", 45), ("inchworm", 90)]
    case .b:
        [
            ("march", 60), ("hip-circles", 45), ("worlds-greatest-stretch", 75), ("torso-twist", 30),
            ("arm-circles", 45), ("shoulder-rolls", 45),
        ]
    case .c:
        [
            ("march", 45), ("ankle-bounces", 30), ("leg-swings", 60), ("inchworm", 75), ("arm-circles", 45),
            ("shoulder-rolls", 45),
        ]
    }
}

/// "Breathe and stretch", per 10 minutes: breathing first, then standing moves, then the floor (judgement).
private let breatheAndStretch: [(String, Int)] = [
    ("breathe", 90), ("shoulder-rolls", 60), ("arm-circles", 60), ("side-bend", 75), ("hip-circles", 60),
    ("cat-cow", 90), ("hip-flexor-stretch", 75), ("hamstring-stretch", 90),
]

/// `moves` scaled to `seconds` in 5-second steps, what is left over handed out 5 seconds at a time from the first
/// move, any last odd seconds to the first.
private func scaled(_ moves: [(String, Int)], _ seconds: Int) -> [(String, Int)] {
    let of = moves.reduce(0) { $0 + $1.1 }
    var s = moves.map { Int((Double($0.1) * Double(seconds) / Double(of) / 5).rounded(.down)) * 5 }
    var rest = seconds - s.reduce(0, +)
    var i = 0
    while rest >= 5 {
        s[i] += 5
        i = (i + 1) % s.count
        rest -= 5
    }
    s[0] += rest
    return moves.indices.map { (moves[$0].0, s[$0]) }
}

private func blockMoves(_ moves: [(String, Int)]) -> [BlockMove] {
    moves.map { BlockMove(variant: $0.0, seconds: $0.1) }
}

/// The strength exercises `kit` allows, each once: of every table exercise, the first variant the kit can do.
public func strengthMenu(kit: Set<Equipment>) -> [MenuExercise] {
    var seen = Set<String>()
    var out: [MenuExercise] = []
    for (_, list) in exercises {
        for e in list {
            guard let v = e.variants.first(where: { $0.needs.isSubset(of: kit) }), seen.insert(v.id).inserted,
                let item = menuExercise(v.id, kit: kit)
            else { continue }
            out.append(item)
        }
    }
    return out
}

/// The strength variant `id` alone as a session: the warm-up of the first table session that holds it, then the
/// exercise dosed as `week` doses strength (a week without strength takes the next week that has it). Nil when it
/// is not a table variant or `kit` cannot do it.
public func strengthSession(_ id: String, week: Int, kit: Set<Equipment>) -> SessionSpec? {
    guard let (v, e) = tableVariant(id), v.needs.isSubset(of: kit),
        let template = exercises.first(where: { $0.1.contains { $0.variants.contains { $0.id == id } } })?.0
    else { return nil }
    var w = max(week, 1)
    while weekSpec(w).strength == nil { w += 1 }
    let dose = weekSpec(w).strength!
    let block = strengthBlock(e, v, dose, Target(.rir, Double(dose.rirLow), Double(dose.rirHigh)))
    let warm = strengthWarmup(template)
    let plan = SessionPlan(
        key: "add", kind: .strength, title: v.name, minutes: strengthMinutes([warm, block]), warmup: [warm],
        groups: [BlockGroup(blocks: [block])])
    return snapshotOf(plan)?.spec
}

/// A table variant and its exercise by menu id, for a coach's step that names one.
func tableVariant(_ id: String) -> (Variant, Exercise)? {
    for (_, list) in exercises {
        for e in list {
            if let v = e.variants.first(where: { $0.id == id }) { return (v, e) }
        }
    }
    return nil
}

/// Each table variant once, in the table's order.
func tableVariants() -> [Variant] {
    var seen = Set<String>()
    return exercises.flatMap { $0.1.flatMap(\.variants) }.filter { seen.insert($0.id).inserted }
}

private func variantFor(_ e: Exercise, _ kit: Set<Equipment>, _ bodyweight: Bool) -> Variant {
    bodyweight ? e.variants.last! : e.variants.first { $0.needs.isSubset(of: kit) }!
}

private func strengthBlock(_ e: Exercise, _ v: Variant, _ dose: StrengthDose, _ rir: Target) -> Block {
    let sets =
        switch e.group {
        case .legs: dose.legSets
        case .upper: dose.upperSets
        case .core: 2
        }
    return Block(
        name: strengthBlockName(v.name, sets, v.reps), sets: sets,
        reps: (v.perSide ?? e.perSide) ? "\(v.reps) each side" : v.reps, restSeconds: e.compound ? 120 : 60,
        target: rir, needs: v.needs, cue: v.cue, figure: v.figure, howTo: v.howTo, variant: v.id, load: v.load)
}

/// "Goblet squat 3×8–15": the exercise, its sets and its range, short enough for the Watch.
func strengthBlockName(_ exercise: String, _ sets: Int, _ range: String) -> String { "\(exercise) \(sets)×\(range)" }

/// A strength session's length: timed blocks as they are, and for each exercise its sets of about 40 seconds' work
/// (both sides where it is per side; a hold's longest time) plus the rest after each. Rounded to 5 minutes.
func strengthMinutes(_ blocks: [Block]) -> Int {
    var seconds = 0
    for b in blocks {
        if let d = b.seconds {
            seconds += d
            continue
        }
        let reps = b.reps ?? ""
        var work = 40
        if let r = reps.range(of: "[0-9]+ s", options: .regularExpression) {
            work = Int(reps[r].dropLast(2))!
        }
        if reps.contains("each side") { work *= 2 }
        seconds += (b.sets ?? 1) * (work + (b.restSeconds ?? 60))
    }
    let minutes = Int((Double(seconds) / 60).rounded(.toNearestOrAwayFromZero))
    return ((minutes + 2) / 5) * 5
}

// MARK: - Snapshots

private func zone(_ t: Target) -> Zone? {
    func r(_ v: Double, _ lo: Int, _ hi: Int) -> Int { min(max(Int(v.rounded(.toNearestOrAwayFromZero)), lo), hi) }
    switch t.type {
    case .none: return nil
    case .hrPctMax: return Zone(.hr, r(t.low * 100, 40, 100), r(t.high * 100, 40, 100))
    case .rpe: return Zone(.rpe, r(t.low, 6, 20), r(t.high, 6, 20))
    case .rir: return Zone(.rir, r(t.low, 0, 5), r(t.high, 0, 5))
    }
}

/// The first `max` UTF-16 units of `s`, as Dart's `substring`.
private func cut(_ s: String, _ max: Int) -> String {
    let u = Array(s.utf16)
    return u.count <= max ? s : String(decoding: u[0..<max], as: UTF16.self)
}

private func stepOf(_ b: Block) -> StepSpec {
    let variant = b.variant ?? variantForFigure(b.figure) ?? (b.seconds == nil ? "push-up" : "walk")
    var name = b.name
    if let r = name.range(of: " [0-9]+×.*$", options: .regularExpression) { name.removeSubrange(r) }
    if let d = b.seconds {
        let seconds = min(max(d, 10), maxStepSeconds)
        return StepSpec(
            variant: variant, name: cut(name, 60), seconds: seconds, zone: zone(b.target), cue: b.cue.map { cut($0, 120) },
            moves: movesOf(b, seconds), bounds: b.bounds?.stored)
    }
    var reps = (b.reps ?? "")
    if let r = reps.range(of: " each side") { reps.removeSubrange(r) }
    if !repsInBounds(reps) { reps = "AMRAP" }
    return StepSpec(
        variant: variant, name: cut(name, 60), sets: min(max(b.sets ?? 1, 1), 6), reps: reps,
        restSec: b.restSeconds.map { min(max($0, 0), 600) }, zone: zone(b.target), cue: b.cue.map { cut($0, 120) },
        kg: b.kg, bounds: b.bounds?.stored)
}

/// Only a sequence the spec reads back: 2 to 8 moves of 10 to 600 seconds adding up to the step.
private func movesOf(_ b: Block, _ seconds: Int) -> [MoveSpec] {
    let moves = b.moves.map { MoveSpec(id: $0.variant, seconds: $0.seconds) }
    let reads =
        moves.count >= minMoves && moves.count <= maxMoves && moves.allSatisfy { (10...600).contains($0.seconds) }
        && moves.reduce(0) { $0 + $1.seconds } == seconds
    return reads ? moves : []
}

/// A coach's session as the player, the plan and the Watch read it. Port of `planFromSnapshot` and `blockForStep`
/// over the table's variants; the frozen app's gym lifts and timed-move figures are not ported, so their steps show
/// the coach's own name and no figure.
public func planFromSnapshot(_ snapshot: SessionSnapshot) -> SessionPlan {
    let spec = snapshot.spec
    return SessionPlan(
        key: snapshot.key, kind: spec.kind, title: spec.title, minutes: snapshot.minutes,
        warmup: spec.warmup.map(blockForStep),
        groups: spec.groups.map { BlockGroup(blocks: $0.steps.map(blockForStep), iterations: $0.rounds) },
        cooldown: spec.cooldown.map(blockForStep), why: spec.why, hrStop: spec.hrStop)
}

private func blockForStep(_ step: StepSpec) -> Block {
    let lift = tableVariant(step.variant)
    let name = lift?.0.name ?? step.name ?? "Step"
    let figure = lift?.0.figure ?? cardioFigureFor(step.variant)
    if let seconds = step.seconds {
        return Block(
            name: name + zoneWord(step.zone, after: name), seconds: seconds, target: target(step.zone), cue: step.cue ?? lift?.0.cue,
            figure: figure, howTo: lift?.0.howTo ?? [], variant: step.variant,
            moves: step.moves.map { BlockMove(variant: $0.id, seconds: $0.seconds) }, bounds: step.bounds.map(StepBounds.init))
    }
    let perSide = lift.map { $0.0.perSide ?? $0.1.perSide } ?? false
    let reps = step.reps ?? ""
    return Block(
        name: strengthBlockName(name, step.sets ?? 1, reps), sets: step.sets, reps: perSide ? "\(reps) each side" : reps,
        restSeconds: step.restSec ?? lift.map { $0.1.compound ? 120 : 60 } ?? 60, target: target(step.zone),
        needs: lift?.0.needs ?? [], cue: step.cue ?? lift?.0.cue, figure: figure, howTo: lift?.0.howTo ?? [],
        variant: step.variant, kg: step.kg, load: lift?.0.load, bounds: step.bounds.map(StepBounds.init))
}

private func cardioFigureFor(_ variant: String) -> String? {
    let figures = [
        "walk": "walk", "brisk-walk": "briskWalk", "run": "run", "cycle": "cycle", "row-erg": "rowErg",
        "elliptical": "elliptical", "stairs": "stairs", "mobility": "stretch",
    ]
    return figures[variant]
}

private func target(_ z: Zone?) -> Target {
    guard let z else { return .none }
    switch z.type {
    case .hr: return Target(.hrPctMax, Double(z.low) / 100, Double(z.high) / 100)
    case .rpe: return Target(.rpe, Double(z.low), Double(z.high))
    case .rir: return Target(.rir, Double(z.low), Double(z.high))
    }
}

/// How hard, unless the name says so already ("Easy walk").
private func zoneWord(_ z: Zone?, after name: String) -> String {
    guard let z, z.type != .rir else { return "" }
    let middle = (z.low + z.high) / 2
    let word = (z.type == .hr ? EffortWord(percentOfMax: middle) : EffortWord(borg: middle)).rawValue
    return name.lowercased().contains(word) ? "" : " · \(word)"
}

/// How hard, in the words a workout logged by hand is asked in.
public enum EffortWord: String, CaseIterable, Sendable {
    case easy, steady, hard
    case veryHard = "very hard"
    case flatOut = "flat out"

    /// Borg's 6 to 20.
    public init(borg: Int) {
        self = switch borg {
        case ...10: .easy
        case 11...13: .steady
        case 14...16: .hard
        case 17...18: .veryHard
        default: .flatOut
        }
    }

    /// A share of the most the heart can do, by the ACSM's bands.
    init(percentOfMax p: Int) {
        self = switch p {
        case ..<64: .easy
        case 64..<77: .steady
        case 77..<90: .hard
        case 90..<96: .veryHard
        default: .flatOut
        }
    }

    /// What a workout logged as this keeps.
    public var borg: Int {
        switch self {
        case .easy: 9
        case .steady: 12
        case .hard: 15
        case .veryHard: 17
        case .flatOut: 19
        }
    }
}

/// Any served plan as the snapshot a log and a ledger entry keep. A snack or a session without groups has none.
public func snapshotOf(_ plan: SessionPlan) -> SessionSnapshot? {
    guard SessionKind.authored.contains(plan.kind), !plan.groups.isEmpty else { return nil }
    return SessionSnapshot(
        key: plan.key,
        spec: SessionSpec(
            kind: plan.kind, title: cut(plan.title, 40), warmup: plan.warmup.prefix(4).map(stepOf),
            groups: plan.groups.prefix(8).map { g in
                GroupSpec(steps: g.blocks.prefix(8).map(stepOf), rounds: min(max(g.iterations, 1), 12))
            },
            cooldown: plan.cooldown.prefix(4).map(stepOf),
            why: plan.why.map { cut($0, 300) }, hrStop: plan.hrStop),
        minutes: plan.minutes)
}
