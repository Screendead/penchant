import CoachPhone
import Foundation

/// The phone's side of routing (`coach-brain.md` 5.1): names the ability, and which of talk's coaches, when the entry or
/// the words make it plain, so the server's router is skipped and the answer starts sooner. Anything unclear is left
/// nil for the server's router; a coach given someone else's message hands it on.
@MainActor struct CoachRouter: CoachRouting {
    func plan(_ ask: CoachAsk, ability: Ability?, context: PhoneTierContext) -> RoutePlan {
        if let ability = ability ?? Self.named(by: ask.trigger) {
            let domain: TalkDomain? =
                switch ask.trigger {
                case .planDay: .food
                case .breach, .weekStart, .intakeDone, .afterSession, .weekReview, .checkInDue: .train
                default: ability == .talk ? Self.domain(PhoneTier.plain(ask.text)) : nil
                }
            return RoutePlan(
                ability: ability, needs: ability == .log ? [.habits] : ask.trigger == .planDay ? [.food] : [], domain: domain)
        }
        // Logging with leftovers: the parser read part of it, so the words are entries.
        if let hint = ask.hint, !hint.read.isEmpty { return RoutePlan(ability: .log, needs: [.habits]) }
        let said = PhoneTier.plain(ask.text)
        // Of a photo sent before: only talk can look back at one.
        if !context.journal.coachState.album.isEmpty, PhotoWords.about(ask.text) {
            return RoutePlan(ability: .talk, domain: Self.domain(said) ?? PhotoWords.desk(ask.text))
        }
        if let domain = Self.domain(said) { return RoutePlan(ability: .talk, domain: domain) }
        // Said to a coach, "can't be arsed" is about the session, and never a mood to log.
        if context.journal.trainingProfile != nil, said.range(of: Self.reluctance, options: .regularExpression) != nil {
            return RoutePlan(ability: .talk, domain: .train)
        }
        if Self.counts(said, journal: context.journal) { return RoutePlan(ability: .ask, needs: [.habits]) }
        // A fact about a habit, or one wanted and not had: the journal's own desk sets the one and logs the other as an urge.
        if !ask.text.contains("?"),
            said.range(of: Self.wanting, options: .regularExpression) != nil
                || PhoneTier.describes(said) && Self.names(said, journal: context.journal)
        {
            return RoutePlan(ability: .talk, domain: .general)
        }
        return RoutePlan(ability: nil)
    }

    static let wanting = #"^(?:i'm |im |am |still |really |so )*(?:craving|craved|dying for|gagging for|tempted|resisted|fancy an?|fancied)\b"#

    /// A background trigger always names its ability.
    static func named(by trigger: Trigger) -> Ability? {
        switch trigger {
        case .note, .olderNotes: .notes
        case .tidyTags: .tags
        case .habitNames: .names
        case .planDay, .breach, .weekStart, .intakeDone, .afterSession, .weekReview, .checkInDue: .talk
        case .escalate: .look
        case .weekReady: .week
        case .message, .retry, .notWhatIMeant: nil
        }
    }

    static let training: Set<String> = [
        "train", "training", "session", "sessions", "workout", "workouts", "exercise", "exercises", "gym", "dumbbell",
        "dumbbells", "kettlebell", "kettlebells", "squat", "squats", "deadlift", "deadlifts", "lifting", "reps", "sets", "cardio",
        "mobility", "programme", "lunge", "lunges", "plank", "planks", "burpee", "burpees",
        // Push-ups, pull-ups, sit-ups.
        "ups",
    ]
    static let food: Set<String> = [
        "meal", "meals", "dinner", "dinners", "lunch", "lunches", "breakfast", "breakfasts", "protein", "calories", "recipe",
        "recipes", "cook", "fridge", "freezer", "kitchen", "shopping", "shop", "shops", "groceries",
    ]
    /// A sentence that tells what happened is an entry or a meal, which the server's router reads.
    static let told: Set<String> = ["had", "ate", "drank", "did", "ran", "walked", "was", "felt", "just", "done", "finished"]

    static func domain(_ said: String) -> TalkDomain? {
        let words = Set(PhoneTier.words(said))
        let trains = !words.isDisjoint(with: training), eats = !words.isDisjoint(with: food)
        let changes = PhoneTier.asksForAChange(said)
        if trains && !eats { return !changes && !words.isDisjoint(with: told) ? nil : .train }
        if eats && !trains { return !changes && !words.isDisjoint(with: told) ? nil : .food }
        return changes && !trains && !eats ? .general : nil
    }

    static let reluctance = #"\b(?:can't|cannot|couldn't|can not) be (?:arsed|bothered|fucked)\b|\b(?:don't|do not) (?:want|feel like) (?:to )?(?:train|training|working out|it today)\b|\bno motivation\b"#

    static let countShapes =
        #"^(?:how many|how much|how often|when did i last|when was my last|which days?|what day|(?:what's|whats|what is|what was) (?:my|the) (?:average|most|highest|least|lowest|longest|total)|average |total |(?:am|have|did|do) i .*\b(?:more|less|fewer|most|least)\b|(?:more|less|fewer) .* than )"#
    /// "How much coffee should I have" wants advice, not a count.
    static let advice: Set<String> = ["should", "could", "can", "safe", "ideal", "need", "allowed", "ok", "okay", "left"]

    /// A question the journal's habits and entries answer: a count or a comparison naming one, or drinking or smoking.
    static func counts(_ said: String, journal: JournalModel) -> Bool {
        let words = Set(PhoneTier.words(said))
        guard said.range(of: countShapes, options: .regularExpression) != nil, words.isDisjoint(with: advice) else { return false }
        if !words.isDisjoint(with: ["drink", "drinks", "drinking", "drank", "smoke", "smoked", "smoking", "alcohol", "caffeine"]) { return true }
        return names(said, journal: journal)
    }

    /// One of their habits, by any of its names.
    static func names(_ said: String, journal: JournalModel) -> Bool {
        let words = Set(PhoneTier.words(said))
        return journal.habits.contains { h in
            ([h.name] + (h.aliases ?? [])).map { $0.lowercased() }.contains { n in
                n.contains(" ") ? said.contains(n) : words.contains(n) || words.contains(n + "s")
            }
        }
    }
}
