import Foundation

extension Fig {
    /// The drawing for an exercise this build has no figure id for, read from its id and name: a coach's step, a
    /// retired variant, a move id such as "worlds-greatest-stretch". Rules run most specific first, so a leg swing is
    /// not a kettlebell swing and a band walk is not a walk; the kit named in the words picks the variant that draws
    /// it. Nil when nothing matches.
    static func figure(forExercise words: String) -> String? {
        let w = " " + words.lowercased().replacing(/[^a-z0-9]+/, with: " ").trimmingCharacters(in: .whitespaces) + " "
        let kit = kitIn(w)
        return rules.first { w.contains($0.pattern) }?.figure(kit)
    }

    enum MatchKit { case none, db, kb, bb, machine }

    static func kitIn(_ w: String) -> MatchKit {
        if w.contains(try! Regex(" (kettlebells?|kb) ")) { return .kb }
        if w.contains(try! Regex(" (dumbbells?|db) ")) { return .db }
        if w.contains(try! Regex(" (barbells?|bb|ez bar|trap bar) ")) { return .bb }
        return w.contains(try! Regex(" (machine|cable|seated|lying) ")) ? .machine : .none
    }

    struct MatchRule: @unchecked Sendable {
        let pattern: Regex<AnyRegexOutput>
        let plain: String
        var db: String? = nil
        var kb: String? = nil
        var bb: String? = nil
        var machine: String? = nil

        init(
            _ pattern: String, _ plain: String, db: String? = nil, kb: String? = nil, bb: String? = nil,
            machine: String? = nil
        ) {
            self.pattern = try! Regex(" (?:\(pattern))")
            self.plain = plain
            self.db = db
            self.kb = kb
            self.bb = bb
            self.machine = machine
        }

        func figure(_ kit: MatchKit) -> String {
            let pick: String? =
                switch kit {
                case .db: db
                case .kb: kb
                case .bb: bb
                case .machine: machine
                case .none: nil
                }
            return pick ?? plain
        }

        var figures: [String] { [plain, db, kb, bb, machine].compactMap { $0 } }
    }

    nonisolated(unsafe) static let rules: [MatchRule] = [
        // Warm-up, mobility and stretches named for one move, before the lifts whose words they share.
        MatchRule("breath", "breathe"), MatchRule("cat cow|cat camel", "catCow"), MatchRule("child", "childsPose"),
        MatchRule("down(ward)? dog|downward", "downDog"),
        MatchRule("hip flexor|couch stretch|lunge stretch", "hipFlexorStretch"),
        MatchRule("hamstring stretch|toe touch|forward fold", "hamstringStretch"), MatchRule("world", "worldsGreatest"),
        MatchRule("open book|thread the needle|thoracic", "openBook"), MatchRule("inchworm|walk ?outs? ", "inchworm"),
        MatchRule("leg swing", "legSwings"), MatchRule("arm (circle|swing)", "armCircles"),
        MatchRule("shoulder roll|shrug", "shoulderRolls"), MatchRule("hip (circle|rotation)", "hipCircles"),
        MatchRule("side bend", "sideBend"), MatchRule("(torso|trunk) (twist|rotation)", "torsoTwist"),
        MatchRule("ankle (bounce|hop)|pogo", "ankleBounce"),
        // Cardio moves named by what they are, before the lifts and walks they could be read as.
        MatchRule("jumping jack|star jump", "jumpingJack"), MatchRule("high knee", "highKnees"),
        MatchRule("mountain climb", "mountainClimber"), MatchRule("burpee", "burpee"),
        MatchRule("skip|jump ?rope|rope jump|double under", "skipRope"),
        MatchRule("swim|breaststroke|front crawl|backstroke|freestyle", "swim"),
        MatchRule("ellipt|cross ?trainer", "elliptical"),
        MatchRule("row(ing)? (machine|erg)|erg |rowing |rower", "rowErg"), MatchRule("bicycle crunch", "bicycleCrunch"),
        // Core.
        MatchRule("side plank", "sidePlank"), MatchRule("plank|bear (hold|crawl)", "plank"),
        MatchRule("hollow", "hollowHold"), MatchRule("dead ?bug", "deadBug"), MatchRule("bird ?dog", "birdDog"),
        MatchRule("superman|back extension|hyperextension", "superman"),
        MatchRule("russian|twist|wood ?chop", "russianTwist"),
        MatchRule("side( lying)? leg (raise|lift)|side lying|abduction|fire hydrant", "sideLegRaise"),
        MatchRule("clam", "clamshell"), MatchRule("band(ed)? walk|monster walk|crab walk|lateral walk", "bandWalk"),
        MatchRule("crunch|sit ?ups? |v ?ups? |toes to bar", "bicycleCrunch"), MatchRule("leg raise", "hollowHold"),
        // Legs: squats, lunges and steps.
        MatchRule("wall (sit|squat)", "wallSit"),
        MatchRule("bulgarian|rear foot|rfe |split squat", "splitSquatBodyweight", db: "splitSquat", kb: "splitSquat"),
        MatchRule("lunge", "reverseLunge", db: "reverseLungeDb", kb: "reverseLungeDb"),
        MatchRule("step ?ups? |box step", "stepUp", db: "stepUpDb", kb: "stepUpDb"),
        MatchRule("front squat", "frontSquat"), MatchRule("back squat|barbell squat|high bar|low bar", "backSquat"),
        MatchRule("goblet", "gobletSquat", kb: "gobletSquatKb"),
        MatchRule("heels? (up|raised|elevated)|cyclist", "heelsUpSquat", db: "heelsUpSquatDb", kb: "heelsUpSquatKb"),
        MatchRule("leg press|hack squat", "legPress"),
        MatchRule(
            "squat|thruster|(box|tuck|broad) jump", "squat", db: "gobletSquat", kb: "gobletSquatKb", bb: "backSquat"),
        // Hinges.
        MatchRule("(single|one) leg(ged)? (rdl|deadlift|romanian)", "oneLegDeadlift"),
        MatchRule(
            "romanian|rdl |stiff leg|good ?morning", "romanianDeadlift", kb: "romanianDeadliftKb",
            bb: "romanianDeadliftBar"),
        MatchRule("dead ?lift", "deadlift", db: "romanianDeadlift", kb: "romanianDeadliftKb"),
        MatchRule("swing|clean|snatch|high pull", "swing", db: "swingDb"),
        MatchRule("hip thrust", "hipThrust", db: "hipThrustDb", bb: "hipThrustBar"), MatchRule("bridge", "gluteBridge"),
        MatchRule("calf|heel raise", "calfRaise", db: "calfRaiseDb"),
        MatchRule("nordic|(leg|hamstring) curl", "legCurl", machine: "legCurlMachine"),
        MatchRule("(leg|quad) extension", "legExtension"),
        // Pushing.
        MatchRule("pike", "pikePushUp"), MatchRule("knee(ling)? push", "kneePushUp"),
        MatchRule("(incline|wall|bench) push", "inclinePushUp"), MatchRule("(push|press) ?ups? |dips? ", "pushUp"),
        MatchRule("floor press", "floorPress"), MatchRule("incline (bench|press|chest)", "inclinePress"),
        MatchRule("bench press|chest (press|fly)|pec ", "benchPress", db: "floorPress"),
        MatchRule("band(ed)? (press|chest)|pallof", "bandPress"),
        MatchRule("(overhead|shoulder|military|arnold|push) press|ohp ", "overheadPress", bb: "overheadPressBar"),
        // Pulling and arms.
        MatchRule("face pull", "facePull"), MatchRule("pull ?aparts? |reverse fly|rear delt", "bandPullApart"),
        MatchRule("(lateral|side|front|delt|y) raise", "lateralRaise"),
        MatchRule("triceps?|skull|kickback|push ?down", "tricepsExtension"), MatchRule("curl", "bicepsCurl"),
        MatchRule("assisted pull|band(ed)? pull ?up|negative", "assistedPullUp"),
        MatchRule("(pull|chin) ?ups? |muscle ?up|dead hang|hang ", "pullUp"), MatchRule("pull ?down", "latPulldown"),
        MatchRule("cable row|seated row|low row", "cableRow"),
        MatchRule("inverted row|body ?weight row|towel|door row|table row|australian", "towelRow"),
        MatchRule("band(ed)? row", "bandRow"), MatchRule("(one|single) arm( [a-z]+)? row|kroc", "oneArmRow"),
        MatchRule("row ", "row", bb: "rowBar", machine: "cableRow"),
        MatchRule("press ", "overheadPress", bb: "overheadPressBar"),
        // Steady cardio, after every lift and core move that names a walk or a bike.
        MatchRule("cycl|bike|spin", "cycle"), MatchRule("stair|stepmill|step machine", "stairs"),
        MatchRule("run |running|jog|sprint|treadmill", "run"),
        MatchRule("brisk|power walk|hik(e|ing)|incline walk|ruck", "briskWalk"),
        MatchRule("walk|carry|farmer|suitcase", "walk"),
        // Whatever is left of a warm-up or a stretch.
        MatchRule("march", "march"), MatchRule("warm ?up", "march"),
        MatchRule("stretch|mobility|yoga|pose |pigeon|cobra|cool ?down", "stretch"),
    ]
}
