import Actions
import CoachPhone
import Engine
import Foundation
import Store

/// A confirm card's question and button for a proposed change: the thing itself, named and with its figures, and what it
/// becomes. A second line holds the detail.
@MainActor enum ProposalWords {
    static func card(_ action: ProposedAction, summary: String, journal: JournalModel) async -> (line: String, button: String) {
        let i = action.input
        func id(_ key: String) -> String { i[key]?.string ?? "" }
        func habit() -> Habit? { journal.habit(id("habitId")) }
        switch action.tool {
        case HabitCreate.id.rawValue:
            return ("Add \(id("name"))?" + detail([i["unitLabel"]?.string.map { "Counted in \($0)" }, cost(i)]), "Add")
        case HabitEdit.id.rawValue:
            let name = habit()?.name ?? "this habit"
            if let new = i["name"]?.string { return ("Rename \(name) to \(new)?" + detail(habitChanges(i, but: "name")), "Rename") }
            return ("Change \(name)?" + detail(habitChanges(i, but: nil)), "Change")
        case HabitArchive.id.rawValue: return ("Archive \(habit()?.name ?? "this habit")?", "Archive")
        case HabitUnarchive.id.rawValue: return ("Bring back \(habit()?.name ?? "this habit")?", "Bring back")
        case HabitSetLine.id.rawValue:
            guard let habit = habit() else { break }
            guard let amount = i["amount"]?.number else { return ("Take away \(habit.name)'s line?", "Take away") }
            let period = i["period"]?.string ?? habit.line?.period.rawValue ?? "day"
            return ("Set \(habit.name)'s line at \(journal.amountWords(amount, of: habit)) a \(period)?", "Set")
        case EntryLog.id.rawValue:
            guard let habit = habit(), let quantity = i["quantity"]?.number else { break }
            return ("Log \(journal.amountWords(quantity, of: habit)) of \(habit.name)?", "Log")
        case EntryDelete.id.rawValue, EntryEdit.id.rawValue:
            guard let entry = await entry(id("entryId"), journal), let habit = journal.habit(entry.viceID) else { break }
            let what = [journal.food(of: entry.id)?.item.name ?? habit.name, journal.amountWords(journal.amount(of: entry), of: habit), when(entry.createdAt.date, journal)]
                .joined(separator: ", ")
            if action.tool == EntryDelete.id.rawValue { return ("Delete \(what)?", "Delete") }
            var to: [String?] = [i["quantity"]?.number.map { journal.amountWords($0, of: habit) }]
            to.append(i["at"]?.string.flatMap(Schema.date).map { when($0, journal) })
            to.append(i["abv"]?.number.map { "\(journal.number($0))%" })
            to.append(i["caffeineMg"]?.number.map { "\(journal.number($0)) mg caffeine" })
            return ("Change \(what)?" + detail(to, lead: "To "), "Change")
        case MoodDelete.id.rawValue, MoodEdit.id.rawValue:
            guard let mood = journal.mood(id("moodId")), case .log(let log)? = mood.content, let felt = log.feelings.first else { break }
            let what = "\(MoodVocabulary.shared.label(word: felt.word, family: felt.family)), \(when(mood.createdAt.date, journal))"
            if action.tool == MoodDelete.id.rawValue { return ("Delete \(what)?", "Delete") }
            let family = i["family"]?.string ?? felt.family
            let word = i["word"] == nil ? felt.word : i["word"]?.string
            let new = MoodVocabulary.shared.label(word: word, family: family)
            return ("Change \(what)?" + detail([new, i["strength"]?.number.map { "\(Int($0)) of 5" }], lead: "To "), "Change")
        case MarkerRemove.id.rawValue:
            guard let marker = try? await journal.runner.journal.record(.dateMarkers, id: id("markerId"))?.dateMarker else { break }
            let day = marker.dayKey.map { ", " + journal.dayWords($0) } ?? ""
            return ("Remove \(marker.name)\(day)?", "Remove")
        case MealDelete.id.rawValue, MealFix.id.rawValue:
            guard let meal = journal.meals.first(where: { $0.id == id("mealId") })?.meal else { break }
            let what = [name(meal), day(meal.day, meal.time, journal)].joined(separator: ", ")
            if action.tool == MealDelete.id.rawValue {
                return ("Delete \(what)?" + detail([figures(meal.items.map(\.nutrients.values), journal)]), "Delete")
            }
            let items = FoodCoach.decode(MealFix.Input.self, i)?.items
            var to: [String?] = [i["text"]?.string]
            if let moved = i["day"]?.string, moved != meal.day {
                to.append(day(moved, i["time"]?.string ?? meal.time, journal))
            } else {
                to.append(i["time"]?.string)
            }
            to += (items ?? []).map { "\($0.name), \(journal.number($0.amount)) \(unit($0.unit, $0.amount))" }
            to.append(items.map { figures($0.map { named($0.nutrients ?? [:]) }, journal) } ?? nil)
            return ("Change \(what)?" + detail(to, lead: "To ", between: "\n"), "Change")
        case PhotoDelete.id.rawValue:
            guard let photo = journal.coachState.album.first(where: { $0.id == id("photo") }) else { break }
            return ("Delete the photo from \(journal.photoDay(photo.at))?" + detail([photo.note, "This can't be undone"], between: "\n"), "Delete")
        case SpendDelete.id.rawValue:
            guard let shop = journal.shops.first(where: { $0.id == id("id") })?.entry else { break }
            let total = shop.total.formatted(.currency(code: shop.currency).locale(journal.locale))
            return ("Delete the \(total) shop, \(when(Date(timeIntervalSince1970: Double(shop.atMs) / 1000), journal))?", "Delete")
        case ChildRemove.id.rawValue:
            let name = journal.children.first { $0.id == id("childId") }?.value.name ?? "this child"
            return ("Remove \(name)?\nTheir page, allergies and milk ladder go too.", "Remove")
        case FoodSave.id.rawValue:
            // "Hilltop" is often the first word of the name already.
            let brand = i["brand"]?.string.flatMap { id("name").localizedCaseInsensitiveContains($0) ? nil : $0 }
            return ("Save \([brand, id("name")].compactMap { $0 }.joined(separator: " "))?" + detail(food(i, journal)), "Save")
        case FoodEdit.id.rawValue: return ("Change \(id("food"))?" + detail([i["name"]?.string] + food(i, journal), lead: "To "), "Change")
        case FoodDelete.id.rawValue: return ("Delete \(id("food")) from your foods?", "Delete")
        case WorkoutLog.id.rawValue:
            let at = i["start"]?.string.flatMap(Schema.date).map { when($0, journal) }
            let km = i["distanceM"]?.number.map { "\(journal.number(($0 / 10).rounded() / 100)) km" }
            let minutes = i["minutes"]?.number.map { "\(journal.number($0)) min" }
            let kind = id("kind"), noun = WorkoutLog.noun(kind.lowercased())
            let what = noun == "workout" && kind != "other" ? kind.replacingOccurrences(of: "-", with: " ").capitalizedFirst : nil
            return ("Log a \(noun)?" + detail([what, minutes, km, at]), "Log")
        case SessionDeleteLog.id.rawValue:
            guard let log = journal.sessionLogs.first(where: { $0.id == id("logId") }) else { break }
            let title = log.served?.spec.title ?? "the session"
            return ("Delete \([title, DayKey(parsing: log.plannedFor).map { journal.dayWords($0) }].compactMap { $0 }.joined(separator: ", "))?", "Delete")
        case TrainingSetStartWeek.id.rawValue:
            return ("Start afresh at programme week \(i["week"]?.number.map(journal.number) ?? "1")?", "Start afresh")
        case PlanSetWeek.id.rawValue: return (summary, "Use this week")
        case PlanSetBlock.id.rawValue: return (summary, "Use this block")
        case CoachSetRunsPlan.id.rawValue:
            return i["on"] == .bool(true) ? ("Let the coach run your plan?", "Let it") : ("Stop the coach running your plan?", "Stop it")
        default: break
        }
        return (summary, "Do it")
    }

    /// "Logged a mood, stressed, at 09:12.", as an urge's receipt names its habit.
    static func felt(_ input: WireValue, _ receipt: String) -> String {
        let said = [input, input["also"]].compactMap { $0 }.filter { $0["family"]?.string != nil }
            .map { MoodVocabulary.shared.label(word: $0["word"]?.string, family: $0["family"]?.string).lowercased() }
        guard !said.isEmpty else { return receipt }
        return receipt.replacingOccurrences(of: "a mood", with: "a mood, \(said.joined(separator: " and ")),")
            .replacingOccurrences(of: ",.", with: ".")
    }

    /// "Noted: 9 out of 10": what the coach wrote down about the person, in their terms.
    static func noted(_ input: WireValue) -> String {
        let id = input["id"]?.string ?? ""
        let scale = CoachQuestion.all.first { $0.id == id }.flatMap { $0.kind == .scale ? $0.high : nil }
        let said = input["text"]?.string ?? input["choices"]?.array.map { $0.compactMap(\.string).joined(separator: ", ") }
            ?? input["number"]?.number.map { n in "\(n.formatted())" + (scale.map { " out of \($0)" } ?? "") }
            ?? (input["yes"] == .bool(true) ? "yes" : input["yes"] == .bool(false) ? "no" : nil)
        return [about[id] ?? "Noted", said].compactMap { $0 }.joined(separator: ": ")
    }

    /// The questions the coach may answer for the person, by a short name.
    private static let about = [
        "goals.look": "Goals", "goals.main": "Goal", "goals.more": "Goals", "goals.sport": "Sport", "goals.number": "Number to hit",
        "goals.date": "Date that matters", "health.conditions": "Conditions", "health.injuries": "Injuries", "health.meds": "Medicines",
        "health.hrMeds": "Heart-rate medicine", "health.restingHr": "Resting heart rate", "body.sex": "Sex", "body.height": "Height, cm",
        "body.goalWeight": "Goal weight", "diet.meals": "Meals a day", "diet.way": "Way of eating", "diet.pattern": "Way of eating",
        "diet.avoid": "Won't eat", "diet.skill": "Cooking", "diet.weekday": "Cooking on a weekday", "diet.weekend": "Cooking at the weekend",
        "diet.kit": "Cooking kit", "diet.cookFor": "Cooking for", "diet.leftovers": "The same dish twice", "diet.budget": "Food budget",
        "schedule.days": "Days", "schedule.time": "Time of day", "schedule.minutes": "Minutes a session", "schedule.sessions": "Sessions a week",
        "kit.have": "Kit", "kit.more": "Kit", "kit.gym": "Gym", "kit.gymKind": "Gym", "kit.budget": "Kit budget", "push.overall": "Push you",
        "push.cardio": "Push on cardio", "push.strength": "Push your strength", "push.food": "Push on food", "push.sleep": "Push on sleep",
        "push.habits": "Push on habits", "push.noExcuses": "No excuses", "style.tone": "Tone", "style.swearing": "Swearing",
        "style.length": "Message length", "style.excuses": "Excuses", "style.praise": "Praise", "style.skip": "A skipped session",
    ]

    // MARK: Words

    private static func detail(_ parts: [String?], lead: String = "", between: String = " · ") -> String {
        let said = parts.compactMap { $0 }.filter { !$0.isEmpty }
        return said.isEmpty ? "" : "\n" + lead + said.joined(separator: between)
    }

    private static func when(_ date: Date, _ journal: JournalModel) -> String {
        "\(near(journal.days.day(containing: date), journal)) \(journal.timeWords(date))"
    }

    private static func day(_ day: String, _ time: String?, _ journal: JournalModel) -> String {
        [DayKey(parsing: day).map { near($0, journal) } ?? day, time].compactMap { $0 }.joined(separator: " ")
    }

    private static func near(_ day: DayKey, _ journal: JournalModel) -> String {
        day == journal.today ? "today" : day == journal.today.adding(days: -1) ? "yesterday" : journal.dayWords(day)
    }

    private static func entry(_ id: String, _ journal: JournalModel) async -> Entry? {
        if let held = journal.entries.first(where: { $0.id == id }) { return held }
        return try? await journal.runner.journal.entry(id: id)
    }

    private static func name(_ meal: Meal) -> String {
        let words = meal.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return words.isEmpty ? meal.items.map(\.name).joined(separator: ", ") : words
    }

    private static func named(_ nutrients: [String: Double]) -> [Nutrient: Double] {
        Dictionary(uniqueKeysWithValues: nutrients.compactMap { k, v in Nutrient(rawValue: k).map { ($0, v) } })
    }

    /// "420 kcal, 31 g protein"; nil when nobody gave either.
    private static func figures(_ items: [[Nutrient: Double]], _ journal: JournalModel) -> String? {
        func sum(_ n: Nutrient) -> Double? {
            let given = items.compactMap { $0[n] }
            return given.isEmpty ? nil : given.reduce(0, +)
        }
        let words = [
            sum(.kcal).map { "\(journal.number($0.rounded()))\u{00A0}kcal" }, sum(.proteinG).map { "\(journal.number(($0 * 10).rounded() / 10)) g\u{00A0}protein" },
        ].compactMap { $0 }
        return words.isEmpty ? nil : words.joined(separator: ", ")
    }

    private static func unit(_ unit: String, _ amount: Double) -> String {
        ["serving", "pack"].contains(unit) && amount != 1 ? unit + "s" : unit
    }

    private static func food(_ i: WireValue, _ journal: JournalModel) -> [String?] {
        var out: [String?] = []
        if let f = i["figures"], case .object(let o)? = f["nutrients"], let basis = f["basis"]?.number, let unit = f["unit"]?.string {
            out.append(figures([named(o.compactMapValues(\.number))], journal).map { "\($0) per \(journal.number(basis)) \(unit)" })
        }
        let measure = i["figures"]?["unit"]?.string ?? "g"
        out.append(i["serving"]?.number.map { "a serving is \(journal.number($0)) \(measure)" })
        out.append(i["pack"]?.number.map { "a pack is \(journal.number($0)) \(measure)" })
        return out
    }

    private static func cost(_ i: WireValue) -> String? {
        i["costPerUnit"]?.number.map { $0.formatted(.currency(code: i["currency"]?.string ?? "GBP")) + " each" }
    }

    private static func habitChanges(_ i: WireValue, but left: String?) -> [String?] {
        guard case .object(let o) = i else { return [] }
        let names = i["aliases"]?.array?.compactMap(\.string)
        return [
            left == "name" ? nil : o["name"]?.string,
            o["unitLabel"]?.string.map { "Counted in \($0)" } ?? o["unit"]?.string.map { "Counted in \($0)s" },
            o["costPerUnit"] == .null ? "No price" : cost(i), o["category"]?.string.map { $0.capitalized },
            o["strength"] == nil ? nil : o["strength"] == .null ? "No strength" : strength(i["strength"]),
            names.map { $0.isEmpty ? "No other names" : "Also called " + $0.joined(separator: ", ") },
        ]
    }

    private static func strength(_ s: WireValue?) -> String {
        let parts = [
            s?["servingMl"]?.number.map { "\($0.formatted()) ml" }, s?["abv"]?.number.map { "\($0.formatted())%" },
            s?["caffeineMg"]?.number.map { "\($0.formatted()) mg caffeine" }, s?["drinkGrams"]?.number.map { "\($0.formatted()) g alcohol" },
        ]
        return parts.compactMap { $0 }.joined(separator: ", ")
    }
}
