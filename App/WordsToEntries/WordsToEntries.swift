import Actions
import CoachPhone
import Engine
import Foundation
import Store

// Owner 5. `log`: words the phone could not read whole, turned into entries by Claude and shown on the review
// card. One entry per amount said, notes only as quoted; nothing is saved before the card's Save.

@MainActor struct WordsToEntries: AbilityHandling {
    /// How far back a sentence may place an entry (`logging-and-inputs.md` section 12: up to 14 days back).
    static let reach = EntryLimits.dart.catchUpReach

    func needs(_ ask: CoachAsk, context: PhoneTierContext) -> Set<CoachArea> { [.habits] }

    /// `log`: the frozen entry reader's request (mode, words, local time, the dates allowed, each open habit by the
    /// card's number) plus what the phone already read, so Claude reads the rest without counting it twice.
    func parts(_ ask: CoachAsk, attach: [String], context: PhoneTierContext) async -> [String: AttachedPart] {
        let journal = context.journal
        let habits = Self.numbered(journal)
        let request = EntryChecks.request(
            .days, text: ask.text, now: journal.clock(), days: Self.days(journal), habits: habits, model: journal.days)
        guard case .object(var fields) = Self.wire(request) else { return [:] }
        fields["read"] = ask.hint.map { Self.wire($0, habits: habits, journal: journal) } ?? .null
        return ["log": AttachedPart(.habits, .object(fields), count: "1 message")]
    }

    func blocks(_ outcome: TurnOutcome, ask: CoachAsk, context: PhoneTierContext) async -> [CoachBlock] {
        guard let reply = outcome.reply else { return [] }
        let others = Reply(text: reply.text, blocks: reply.blocks.filter { $0.type != "review" })
        let proposed = Self.proposals(reply)
        if proposed.isEmpty { return ReplyBlocks.plain(others) }
        let rows = Self.review(proposed, text: ask.text, journal: context.journal)
        // Nothing survived the checks: an empty answer lets the conversation show the phone's own card instead.
        guard rows.contains(where: \.savable) else { return ReplyBlocks.plain(others) }
        // The phone and Claude each read every word and read the same: there is nothing to check.
        if let whole = ask.whole, let same = Self.agreed(rows, with: whole.read, journal: context.journal) {
            return await PhoneTier.save(same, spoken: whole.spoken, journal: context.journal) + PhoneTier.wheels(whole.read)
        }
        let prose = reply.text.isEmpty ? [] : [CoachBlock(.text(reply.text))]
        return prose + [CoachBlock(.review(heard: ask.text, items: rows))]
    }

    /// The reply's proposals: its actions, else the `review` block's `proposals` (the caps list `block.review`).
    static func proposals(_ reply: Reply) -> [ProposedAction] {
        if !reply.actions.isEmpty { return reply.actions }
        let listed = reply.blocks.first { $0.type == "review" }?.fields["proposals"]?.array ?? []
        return listed.compactMap { proposal in
            guard let tool = proposal["tool"]?.string, let input = proposal["input"] else { return nil }
            return ProposedAction(tool: tool, input: input)
        }
    }

    // MARK: Checking the proposals

    /// The review card's rows for Claude's proposed actions, each checked again on the phone: an entry by the ported
    /// entry checks, a mood against the vocabulary, a weight against what every reader accepts. A proposal that
    /// fails is left out and counted in one quiet row.
    static func review(_ actions: [ProposedAction], text: String, journal: JournalModel) -> [ReviewItem] {
        let now = journal.clock()
        let days = days(journal)
        var listed: [JSONValue] = []
        var others: [(ReviewItem.Kind, String)] = []
        var refused = 0
        for action in actions {
            switch action.tool {
            case "entry.log":
                listed.append(entry(action.input, now: now, journal: journal))
            case "mood.log":
                if let row = mood(action.input, days: days, journal: journal) { others.append(row) } else { refused += 1 }
            case "weight.log":
                if let row = weight(action.input, days: days, journal: journal) { others.append(row) } else { refused += 1 }
            case MealLog.id.rawValue:
                if let (input, lost) = meal(action.input, text: text, now: now, days: days, journal: journal) {
                    others.append((.meal(input), FoodCoach.mealLine(input, journal: journal)))
                    refused += lost
                } else {
                    refused += 1
                }
            default:
                refused += 1
            }
        }
        let checked = EntryChecks.check(
            .object(JSONObject(["entries": .array(listed)])), mode: .days, text: text, now: now, days: days,
            habits: numbered(journal), model: journal.days)
        refused += checked.dropped
        settle(&others, with: Set(checked.entries.map(\.at)), journal: journal)
        let ctx = journal.context(via: .coach)
        var rows: [ReviewItem] = []
        func add(_ kind: ReviewItem.Kind, ticked: Bool, _ line: String) {
            rows.append(ReviewItem(id: "c\(rows.count)", kind: kind, ticked: ticked, line: line))
        }
        for draft in checked.entries {
            guard let habit = journal.habit(draft.habit.id) else { continue }
            let input = EntryLog.Input(
                habitId: habit.id, quantity: draft.amount, at: draft.at,
                tags: draft.triggers.isEmpty ? nil : draft.triggers, note: draft.note.flatMap { note($0, beyond: habit, journal) })
            add(.entry(input), ticked: true, entryLine(input, habit, far: ctx.farAboveUsual(habit.id, draft.amount), journal))
        }
        for (kind, line) in others { add(kind, ticked: true, line) }
        if refused > 0 { add(.unread(""), ticked: false, "Left out \(refused) I couldn't match to your words") }
        return rows
    }

    /// A meal, each thing in it counted to the habit its number names once that passes an entry's own checks, and how many
    /// did not.
    static func meal(_ input: WireValue, text: String, now: Date, days: [DayKey], journal: JournalModel) -> (MealLog.Input, lost: Int)? {
        guard case .object(var o) = input else { return nil }
        let items = o["items"]?.array ?? []
        o["items"] = .array(items.map { item in
            guard case .object(var i) = item else { return item }
            i["counts"] = nil
            return .object(i)
        })
        guard var meal = FoodCoach.decode(MealLog.Input.self, .object(o)) else { return nil }
        var lost = 0
        for (n, item) in items.enumerated() {
            for count in item["counts"]?.array ?? [] {
                guard case .object(var said) = count else { continue }
                said["date"] = o["day"]
                said["time"] = o["time"]
                let checked = EntryChecks.check(
                    .object(JSONObject(["entries": .array([entry(.object(said), now: now, journal: journal)])])), mode: .days,
                    text: text, now: now, days: days, habits: numbered(journal), model: journal.days)
                guard let draft = checked.entries.first, let habit = journal.habit(draft.habit.id) else {
                    lost += 1
                    continue
                }
                meal.items[n].counts = (meal.items[n].counts ?? []) + [
                    MealCountInput(
                        habitId: habit.id, quantity: draft.amount, tags: draft.triggers.isEmpty ? nil : draft.triggers,
                        note: draft.note.flatMap { note($0, beyond: habit, journal) })
                ]
            }
        }
        return (meal, lost)
    }

    /// Claude's rows when they are what the phone read, habit for habit and number for number, each at the time the phone
    /// read. Nil when they differ, or the phone would have asked too: those go on the card.
    static func agreed(_ rows: [ReviewItem], with read: WordsResult, journal: JournalModel) -> [ReviewItem]? {
        guard case .handled(let lines, let confirm) = read.outcome, confirm.isEmpty else { return nil }
        var counted: [String: Double] = [:]
        var (moods, weights) = (0, 0)
        for row in rows {
            switch row.kind {
            case .entry(let input): counted[input.habitId, default: 0] += input.quantity
            case .meal(let input):
                guard input.items.allSatisfy({ $0.counts?.isEmpty == false }) else { return nil }
                for count in input.items.flatMap({ $0.counts ?? [] }) { counted[count.habitId, default: 0] += count.quantity }
            case .mood: moods += 1
            case .weight: weights += 1
            case .urge, .note, .unread: return nil
            }
        }
        let said = Dictionary(lines.map { ($0.input.habitId, $0.input.quantity) }, uniquingKeysWith: +)
        guard moods == read.moods.count, weights == read.weights.count, said.count == counted.count,
            said.allSatisfy({ abs((counted[$0.key] ?? 0) - $0.value) < 0.01 })
        else { return nil }
        return rows.map { row in
            var row = row
            switch row.kind {
            case .entry(var input):
                let mine = lines.filter { $0.input.habitId == input.habitId }
                if mine.count == 1 { input.at = mine[0].input.at }
                row.kind = .entry(input)
            case .meal(var meal):
                let mine = lines.filter { $0.input.habitId == meal.counted?.count.habitId }
                guard mine.count == 1 else { break }
                meal.day = mine[0].day.text
                meal.time = journal.timeWords(mine[0].input.at ?? journal.clock())
                row.kind = .meal(meal)
                row.line = FoodCoach.mealLine(meal, journal: journal)
            default: break
            }
            return row
        }
    }

    /// A meal with no time takes the one the rest of the sentence was said with ("a glass at 10 last night and two
    /// slices of pizza"), or now for one had today, as an entry does.
    private static func settle(_ others: inout [(ReviewItem.Kind, String)], with times: Set<Date>, journal: JournalModel) {
        for i in others.indices {
            guard case .meal(var meal) = others[i].0, meal.time == nil else { continue }
            let said = times.count == 1 ? times.first : nil
            if let said, journal.days.day(containing: said).text == meal.day {
                meal.time = journal.timeWords(said)
            } else if meal.day == journal.today.text {
                meal.time = journal.timeWords(journal.clock())
            }
            others[i] = (.meal(meal), FoodCoach.mealLine(meal, journal: journal))
        }
    }

    /// What a quoted note adds to its entry, its ends cut of the habit, the amount and the time: "glass of wine at 10
    /// last night" gives "wine", "after the gym" stays; nil when nothing is left.
    static func note(_ quoted: String, beyond habit: Habit, _ journal: JournalModel) -> String? {
        let units = [1, 2].map { journal.amountWords($0, of: habit) }
        let own = Set(([habit.name] + (habit.aliases ?? []) + units).flatMap { PhoneTier.words($0.lowercased()) })
        let said = { (word: Substring) in
            PhoneTier.words(word.lowercased()).allSatisfy { w in
                w.contains(where: \.isNumber) || plain.contains(w) || own.contains(w) || own.contains { w == $0 + "s" || w == $0 + "es" }
            }
        }
        var left = quoted.split(whereSeparator: \.isWhitespace)[...]
        while let first = left.first, said(first) { left.removeFirst() }
        while let last = left.last, said(last) { left.removeLast() }
        return left.isEmpty ? nil : left.joined(separator: " ")
    }

    /// Words that count an entry or place it in time.
    private static let plain: Set<String> = [
        "a", "an", "the", "i", "had", "have", "of", "and", "some", "another", "one", "two", "three", "four", "five", "six", "couple", "few", "at",
        "around", "about", "am", "pm", "last", "this", "night", "morning", "afternoon", "evening", "lunchtime", "noon", "midnight", "today", "tonight",
        "yesterday", "o'clock", "then", "in", "on",
    ]

    /// "Coffee · 2 cups · 08:10 · Thu 10 Dec · “after the gym”": the phone's own card's words, and the note.
    static func entryLine(_ input: EntryLog.Input, _ habit: Habit, far: Bool, _ journal: JournalModel) -> String {
        let at = input.at ?? journal.clock()
        var parts = [habit.name, journal.amountWords(input.quantity, of: habit), journal.timeWords(at)]
        let day = journal.days.day(containing: at)
        if day != journal.today { parts.append(journal.dayWords(day)) }
        if far { parts.append("well above usual") }
        if let note = input.note, !note.isEmpty { parts.append("“\(note)”") }
        return parts.joined(separator: " · ")
    }

    /// One proposal as the entry reader's entry. `habit` is the card's number; a missing date is today, a missing
    /// time now (noon on an earlier day), a missing note or tag list empty. `quantity` is read as `amount`.
    static func entry(_ input: WireValue, now: Date, journal: JournalModel) -> JSONValue {
        guard case .object(let o) = input else { return .null }
        let today = journal.today.text
        let stamped = o["at"]?.number.map { Date(timeIntervalSince1970: $0 / 1000) }
        let date = o["date"]?.string ?? stamped.map { journal.days.day(containing: $0).text } ?? today
        let time =
            o["time"]?.string ?? stamped.map { journal.timeWords($0) }
            ?? (date == today ? journal.timeWords(now) : "12:00")
        return .object(
            JSONObject(entries: [
                ("habit", o["habit"].map(json) ?? .null),
                ("amount", (o["amount"] ?? o["quantity"]).map(json) ?? .null),
                ("date", .string(date)),
                ("time", .string(time)),
                ("note", o["note"].map(json) ?? .string("")),
                ("tags", o["tags"].map(json) ?? .array([])),
            ]))
    }

    /// `{family, word?, date?, time?}`: ids from the person's vocabulary only.
    static func mood(_ input: WireValue, days: [DayKey], journal: JournalModel) -> (ReviewItem.Kind, String)? {
        let vocabulary = MoodVocabulary.shared
        guard let family = input["family"]?.string, vocabulary.family(family) != nil else { return nil }
        let word = input["word"]?.string
        if let word, vocabulary.word(word)?.family != family { return nil }
        guard let when = when(input, days: days, journal: journal) else { return nil }
        let strength = input["strength"]?.number.flatMap { (1...5).contains($0) ? Int64($0) : nil }
        let mood = MoodNew.Input(family: family, word: word, strength: strength, at: when.at)
        return (.mood(mood), PhoneTier.moodLine(mood) + (strength.map { " · \($0) of 5" } ?? ""))
    }

    /// `{value, unit: "kg" | "lb", date?, time?}`, inside the 20 to 400 kg every reader accepts.
    static func weight(_ input: WireValue, days: [DayKey], journal: JournalModel) -> (ReviewItem.Kind, String)? {
        guard let value = input["value"]?.number, value.isFinite, let unit = input["unit"]?.string,
            let units = unit == "kg" ? MassUnits.kilograms : unit == "lb" ? MassUnits.pounds : nil,
            (20...400).contains(units == .pounds ? value * 0.45359237 : value),
            let when = when(input, days: days, journal: journal)
        else { return nil }
        return (.weight(WeightLog.Input(value: value, unit: units, at: when.at)), "Weight · \(journal.number(value)) \(unit)")
    }

    struct When { var at: Date? }

    /// A proposal's `date` and `time`, or `at` in ms; `at` nil is now. Nil for a date outside `days`, a bad time or a
    /// future one.
    static func when(_ input: WireValue, days: [DayKey], journal: JournalModel) -> When? {
        if input["date"] == nil, let ms = input["at"]?.number {
            let at = Date(timeIntervalSince1970: ms / 1000)
            guard ms.isFinite, days.contains(journal.days.day(containing: at)), at <= journal.clock() else { return nil }
            return When(at: at)
        }
        guard let date = input["date"]?.string else { return When(at: nil) }
        guard let day = DayKey(parsing: date), days.contains(day) else { return nil }
        let time = input["time"]?.string ?? "12:00"
        let hm = time.split(separator: ":").compactMap { Int($0) }
        guard time.count == 5, hm.count == 2, (0...23).contains(hm[0]), (0...59).contains(hm[1]) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = journal.timeZone
        let now = journal.clock()
        guard
            let at = calendar.date(
                from: DateComponents(year: day.year, month: day.month, day: day.day, hour: hm[0], minute: hm[1]))
        else { return nil }
        if day == journal.today && time == journal.timeWords(now) { return When(at: nil) }
        return at <= now ? When(at: at) : nil
    }

    // MARK: What is sent

    /// The days a sentence may mean, oldest first, today last.
    static func days(_ journal: JournalModel) -> [DayKey] {
        let today = journal.today
        return (0...reach).reversed().map { today.adding(days: -$0) }
    }

    /// The open habits under the card's numbers (`ContextCard.habits[].n`: place in the journal's list, archived
    /// counted), so a number in the reply names the same habit as in the card.
    static func numbered(_ journal: JournalModel) -> [NumberedHabit] {
        EntryChecks.habits(journal.habits.map(WordsHabit.init)).compactMap { numbered in
            guard let at = journal.habits.firstIndex(where: { $0.id == numbered.habit.id }) else { return nil }
            var renumbered = numbered
            renumbered.number = at + 1
            return renumbered
        }
    }

    /// What the phone read before it handed over: its entries by the card's numbers, the habits it heard with no
    /// amount, and the words it could not place.
    static func wire(_ hint: ParseHint, habits: [NumberedHabit], journal: JournalModel) -> WireValue {
        func number(_ id: String) -> WireValue {
            habits.first { $0.habit.id == id }.map { .number(Double($0.number)) } ?? .null
        }
        let entries: [WireValue] = hint.read.map { line in
            .object([
                "habit": number(line.input.habitId), "amount": .number(line.input.quantity),
                "date": .string(line.day.text), "time": .string(journal.timeWords(line.input.at ?? journal.clock())),
            ])
        }
        return .object([
            "reason": .string(hint.reason.rawValue),
            "entries": .array(entries),
            "named": .array(hint.named.map(number)),
            "unread": .array(hint.heard.map(WireValue.string)),
            "addHabit": hint.addHabit.map(WireValue.string) ?? .null,
        ])
    }

    static func wire(_ value: JSONValue) -> WireValue {
        switch value {
        case .null: .null
        case .bool(let b): .bool(b)
        case .int(let i): .number(Double(i))
        case .double(let d): .number(d)
        case .string(let s): .string(s)
        case .array(let a): .array(a.map(wire))
        case .object(let o): .object(Dictionary(o.map { ($0.key, wire($0.value)) }, uniquingKeysWith: { $1 }))
        }
    }

    /// A whole number becomes an int: the entry checks read a habit's number only as one.
    static func json(_ value: WireValue) -> JSONValue {
        switch value {
        case .null: .null
        case .bool(let b): .bool(b)
        case .number(let n): n.isFinite && n.rounded() == n && abs(n) < 1e15 ? .int(Int64(n)) : .double(n)
        case .string(let s): .string(s)
        case .array(let a): .array(a.map(json))
        case .object(let o): .object(JSONObject(entries: o.keys.sorted().map { ($0, json(o[$0]!)) }))
        }
    }
}

extension ReviewItem {
    /// A row that saves something when ticked.
    var savable: Bool { if case .unread = kind { false } else { true } }
}
