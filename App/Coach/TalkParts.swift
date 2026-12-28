import Actions
import CoachPhone
import Engine
import Foundation
import Store

/// Every part of the journal a talk turn may carry or look up, by the name the server knows it by, each under one
/// consent area. `CoachClient` drops a part whose area is not ticked; `lookUp` refuses it before it is read.
@MainActor enum TalkParts {
    static let food = ["meals", "foods", "aim", "kitchen", "household", "shopping"]
    static let training = ["plan", "logs", "ledger", "intake", "medals"]
    /// What an edit or a delete names by id.
    static let records = ["entries", "urges", "checkIns", "mood"]

    static let areas: [String: CoachArea] = [
        "habits": .habits, "entries": .habits, "urges": .habits, "checkIns": .habits, "markers": .habits,
        "descriptions": .habits, "letters": .habits, "moments": .habits, "findings": .findings, "mood": .mood, "notes": .notes,
        "body": .health, "health": .health, "sessionHearts": .health, "calendar": .calendar, "moodDays": .mood, "mealGuide": .food,
        "person": .training, "standing": .training, "meals": .food, "foods": .food, "aim": .food, "kitchen": .food, "household": .food, "shopping": .food,
        "foodToday": .food, "plan": .training, "logs": .training, "ledger": .training, "intake": .training, "medals": .training,
        "trainingNow": .training, "remembered": .training, "coachBook": .training, "album": .training, "outsideTraining": .health,
    ]

    static func part(_ name: String, days: Int? = nil, journal: JournalModel) async -> AttachedPart? {
        func back(_ usual: Int, _ most: Int) -> Int { min(max(days ?? usual, 1), most) }
        switch name {
        // The journal's loaded window is eight weeks; a longer range would read days it does not hold.
        case "habits": return habits(days: back(28, 56), journal)
        case "entries": return entries(days: back(14, 56), journal)
        case "urges": return urges(days: back(7, 56), journal)
        case "checkIns": return checkIn(journal)
        case "mood": return mood(days: back(14, 56), journal)
        case "notes": return notes(days: back(14, 56), journal)
        case "body": return body(days: back(90, 365), journal)
        case "foodToday": return FoodParts.today(journal)
        case "meals": return FoodParts.meals(journal)
        case "foods": return FoodParts.foods(journal)
        case "aim": return FoodParts.aim(journal)
        case "kitchen": return FoodParts.kitchen(journal)
        case "household": return FoodParts.household(journal)
        case "shopping": return FoodParts.shopping(journal)
        case "trainingNow": return TrainingParts.now(journal)
        case "plan", "logs", "ledger", "intake", "medals": return TrainingParts.part(name, journal: journal)
        case "remembered": return CoachBookParts.remembered(journal)
        case "coachBook": return CoachBookParts.book(journal)
        case "album": return await PhotoParts.listed(journal)
        case "outsideTraining": return CoachBookParts.outsideTraining(journal)
        case "person": return KnownParts.person(journal)
        case "standing": return KnownParts.standing(journal)
        case "mealGuide": return KnownParts.mealGuide(journal)
        case "health": return KnownParts.health(journal)
        case "sessionHearts": return KnownParts.sessionHearts(journal)
        case "moodDays": return KnownParts.moodDays(journal)
        case "calendar": return await KnownParts.calendar(journal)
        case "markers", "findings", "descriptions", "letters", "moments": return await PatternParts.all(journal)[name]
        default: return nil
        }
    }

    static func parts(_ names: some Sequence<String>, journal: JournalModel) async -> [String: AttachedPart] {
        var out: [String: AttachedPart] = [:]
        for name in Set(names) { if let part = await part(name, journal: journal) { out[name] = part } }
        return out
    }

    /// `{part, range?: {days}}`; a part that holds nothing comes back null.
    static func lookUp(_ call: ToolCall, areas ticked: Set<CoachArea>, journal: JournalModel) async -> ToolResult {
        guard call.tool == "look_up", let name = call.input["part"]?.string, let area = areas[name] else {
            return ToolResult(id: call.id, tool: call.tool, refused: "unknown_tool")
        }
        guard ticked.contains(area) else { return ToolResult(id: call.id, tool: call.tool, refused: "area") }
        let days = call.input["range"]?["days"]?.number.map { Int($0) }
        let part = await part(name, days: days, journal: journal)?.sendable(under: ticked)
        return ToolResult(id: call.id, tool: call.tool, output: part?.value ?? .null, areas: [area])
    }

    // MARK: The journal's

    static func number(_ habitID: String, _ journal: JournalModel) -> WireValue {
        journal.habits.firstIndex { $0.id == habitID }.map { .number(Double($0 + 1)) } ?? .null
    }

    /// "2026-12-22T21:10", on the person's clock.
    static func local(_ date: Date, _ journal: JournalModel) -> WireValue {
        .string("\(journal.days.day(containing: date).text)T\(journal.timeWords(date))")
    }

    static func counted(_ n: Int, _ one: String, _ many: String) -> String { PatternParts.counted(n, one, many) }

    /// Each habit's daily totals, oldest day first, with its id, category and line; habits by their card number. A day
    /// is an evening's day, as on History, so a figure the coach works out from these agrees with the chart.
    static func habits(days: Int, _ journal: JournalModel) -> AttachedPart? {
        guard !journal.habits.isEmpty else { return nil }
        let model = journal.days
        let first = journal.today.adding(days: -(days - 1))
        var totals: [String: [Double]] = [:]
        for entry in journal.entries {
            let offset = first.days(to: model.day(of: HabitUse(entry: entry), counting: .evening))
            guard offset >= 0, offset < days else { continue }
            totals[entry.viceID, default: Array(repeating: 0, count: days)][offset] += journal.amount(of: entry)
        }
        let habits = journal.habits.enumerated().map { index, habit -> WireValue in
            var o: [String: WireValue] = [
                "n": .number(Double(index + 1)), "id": .string(habit.id), "category": .string(habit.category.rawValue),
                "totals": .array((totals[habit.id] ?? Array(repeating: 0, count: days)).map { .number($0) }),
            ]
            if let line = habit.line {
                o["line"] = .object(["amount": .number(line.amount), "period": .string(line.period.rawValue)])
            }
            if let s = habit.strength {
                let figures = ["servingMl": s.servingMl, "abv": s.abv, "drinkGrams": s.drinkGrams, "caffeineMg": s.caffeineMg]
                o["strength"] = .object(figures.compactMapValues { $0.map(WireValue.number) }.merging(["unit": .string(s.unit.rawValue)]) { a, _ in a })
            }
            // The switch is theirs alone to turn, so the coach is told how it stands.
            if let health = journal.habitHealth, health.available, HealthWriteKind(habit.strength) != nil {
                o["writtenToAppleHealth"] = .bool(health.isOn(habit))
            }
            return .object(o)
        }
        let value = WireValue.object(["from": .string(first.text), "days": .number(Double(days)), "habits": .array(habits)])
        return AttachedPart(.habits, value, count: "\(days) days of habit totals")
    }

    static let maxEntries = 60

    /// Newest first. Notes and tags stay out: they are under Notes.
    static func entries(days: Int, _ journal: JournalModel) -> AttachedPart? {
        let from = journal.days.start(of: journal.today.adding(days: -(days - 1)))
        // A habit whose taps they keep from the coach is told by its daily totals alone.
        let kept = Set(journal.coachState.unshared)
        let rows = journal.entries.filter { $0.createdAt.date >= from && !kept.contains($0.viceID) }.sorted { $0.createdAt.date > $1.createdAt.date }.prefix(maxEntries)
        guard !rows.isEmpty else { return nil }
        let value = rows.map { e in
            WireValue.object([
                "id": .string(e.id), "habit": number(e.viceID, journal), "amount": .number(journal.amount(of: e)),
                "at": local(e.createdAt.date, journal),
            ])
        }
        return AttachedPart(.habits, .array(value), count: counted(rows.count, "entry", "entries"))
    }

    static func urges(days: Int, _ journal: JournalModel) -> AttachedPart? {
        let from = journal.days.start(of: journal.today.adding(days: -(days - 1)))
        let rows = journal.urges.filter { !$0.locked && $0.createdAt.date >= from }.sorted { $0.createdAt.date > $1.createdAt.date }
        guard !rows.isEmpty else { return nil }
        let value = rows.prefix(maxEntries).map { u -> WireValue in
            var o: [String: WireValue] = ["id": .string(u.id), "habit": number(u.viceID, journal), "at": local(u.createdAt.date, journal)]
            if let level = u.content.strength { o["level"] = .number(Double(level)) }
            if let outcome = u.content.outcome { o["outcome"] = .string(outcome.rawValue) }
            return .object(o)
        }
        return AttachedPart(.habits, .array(value), count: counted(value.count, "urge", "urges"))
    }

    /// The check-in open now, if one is.
    static func checkIn(_ journal: JournalModel) -> AttachedPart? {
        let now = journal.clock()
        let open = journal.checkInFacts?.moments.last {
            !$0.answered && !$0.withdrawn && $0.at <= now && now < $0.at.addingTimeInterval(CheckInSchedule.counts)
        }
        guard let open else { return nil }
        let value = WireValue.object([
            "promptId": .string(open.id), "promptedAt": .string(Schema.text(open.at)),
            "closesAt": .string(Schema.text(open.at.addingTimeInterval(CheckInSchedule.counts))),
        ])
        return AttachedPart(.habits, value, count: "an open check-in")
    }

    static let maxMoods = 40

    /// A row per feeling, newest first. Notes stay out: they are under Notes.
    static func mood(days: Int, _ journal: JournalModel) -> AttachedPart? {
        let from = journal.days.start(of: journal.today.adding(days: -(days - 1)))
        let rows = journal.moods.filter { $0.createdAt.date >= from }.sorted { $0.createdAt.date > $1.createdAt.date }
            .flatMap { mood -> [WireValue] in
                guard case .log(let log)? = mood.content else { return [] }
                return log.feelings.map { f in
                    var o: [String: WireValue] = [
                        "id": .string(mood.id), "family": .string(f.family), "at": local(mood.createdAt.date, journal),
                    ]
                    if let word = f.word { o["word"] = .string(word) }
                    if let strength = f.strength { o["strength"] = .number(Double(strength)) }
                    return .object(o)
                }
            }.prefix(maxMoods)
        guard !rows.isEmpty else { return nil }
        return AttachedPart(.mood, .array(Array(rows)), count: counted(rows.count, "mood", "moods"))
    }

    static func notes(days: Int, _ journal: JournalModel) -> AttachedPart? {
        let from = journal.today.adding(days: -(days - 1)).text
        let rows = journal.dayNotes.filter { !$0.locked && $0.day >= from && !$0.text.isEmpty }.sorted { $0.day > $1.day }
        guard !rows.isEmpty else { return nil }
        let value = rows.map { WireValue.object(["day": .string($0.day), "text": .string(String($0.text.prefix(500)))]) }
        return AttachedPart(.notes, .array(value), count: counted(rows.count, "day's note", "days' notes"))
    }

    static let maxWeighIns = 30

    /// `unit` is what the person reads weights in; every figure is kilograms.
    static func body(days: Int, _ journal: JournalModel) -> AttachedPart? {
        let from = Int64(journal.days.start(of: journal.today.adding(days: -(days - 1))).timeIntervalSince1970 * 1000)
        let rows = journal.weighIns.map(\.weighIn).filter { $0.atMs >= from }.sorted { $0.atMs > $1.atMs }.prefix(maxWeighIns)
        guard !rows.isEmpty else { return nil }
        let value = rows.map { w -> WireValue in
            var o: [String: WireValue] = [
                "at": local(Date(timeIntervalSince1970: Double(w.atMs) / 1000), journal), "kg": FoodParts.number(w.kg),
            ]
            if let waist = w.waistCm { o["waistCm"] = FoodParts.number(waist) }
            return .object(o)
        }
        let unit = journal.sessionPerson.inPounds ? "lb" : "kg"
        var o: [String: WireValue] = ["unit": .string(unit), "weighIns": .array(value)]
        let weeks = Dictionary(grouping: rows) { journal.days.day(containing: Date(timeIntervalSince1970: Double($0.atMs) / 1000)).monday.text }
        o["weeklyMeanKg"] = .object(weeks.mapValues { FoodParts.number($0.reduce(0) { $0 + $1.kg } / Double($0.count)) })
        if let fat = journal.bodyFat(newestFirst: Array(rows)) {
            o["bodyFatEstimate"] = .object([
                "pct": FoodParts.number(fat.pct), "from": .string("a tape measure, within 3 to 4 points"),
                "day": .string(journal.days.day(containing: Date(timeIntervalSince1970: Double(fat.atMs) / 1000)).text),
            ])
        }
        return AttachedPart(.health, .object(o), count: counted(rows.count, "weigh-in", "weigh-ins"))
    }
}
