import Actions
import CoachPhone
import Engine
import Foundation
import Store

/// The phone tier's answers, no Claude: log by words through `WordsParser` (a receipt with Undo, or a review card
/// when a phrase is not read whole), open a page, counts, "what's next", settings by talk (a confirm card), and
/// History by talk (`HistoryTalk.swift`), pattern questions from the kept report (`PatternTalk.swift`), and questions
/// about the app from `AppGuide`.
@MainActor struct PhoneTier: PhoneAnswering {
    func answer(_ text: String, spoken: Bool, context: PhoneTierContext) async -> PhoneReply {
        let journal = context.journal
        let lower = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        if let blocks = Self.settings(lower, context.settings) { return PhoneReply(blocks) }
        if let blocks = Self.patterns(text, lower, journal: journal) { return PhoneReply(blocks) }
        if let blocks = await Self.history(lower, journal: journal, settings: context.settings) { return PhoneReply(blocks) }
        if let blocks = Self.next(lower, journal) { return PhoneReply(blocks) }
        if let blocks = Self.count(lower, journal) { return PhoneReply(blocks) }
        if let blocks = Self.open(lower) { return PhoneReply(blocks) }
        if let entry = AppGuide.answer(lower) {
            return PhoneReply([CoachBlock(.guide(title: entry.title, body: entry.body, target: entry.target))])
        }

        let result = Self.parser(journal, context.settings).read(text, now: journal.clock())
        let wheels = Self.wheels(result)
        var hint: ParseHint?
        switch result.outcome {
        case .handled(let lines, let confirm) where confirm.isEmpty:
            let blocks = await Self.apply(lines, result, spoken: spoken, journal: journal) + wheels
            if !blocks.isEmpty { return PhoneReply(blocks) }
        case .handled(let lines, _):
            let items = Self.items(lines, result, hint: nil, journal: journal)
            return PhoneReply([CoachBlock(.review(heard: text, items: items))] + wheels)
        case .clarify(let question, let chips):
            return PhoneReply([
                CoachBlock(.text(question)), CoachBlock(.replies(Array(Self.replies(text, chips, journal).prefix(2)))),
            ])
        case .notRoutine(let read):
            hint = read
            let handOff = PhoneReply.HandOff(hint: read)
            let items = Self.items(read?.read ?? [], result, hint: read, journal: journal)
            if items.contains(where: { if case .unread = $0.kind { false } else { true } }) {
                return PhoneReply([CoachBlock(.review(heard: text, items: items))] + wheels, handOff: handOff)
            }
            if !wheels.isEmpty {
                return PhoneReply((items.isEmpty ? [] : [CoachBlock(.review(heard: text, items: items))]) + wheels)
            }
        }
        return PhoneReply(
            [CoachBlock(.notice("I didn't follow that.")), CoachBlock(.replies(["2 coffees", "What's next?"]))],
            handOff: PhoneReply.HandOff(hint: hint))
    }

    // MARK: Log by words

    static func parser(_ journal: JournalModel, _ settings: SettingsModel) -> WordsParser {
        let habits = journal.habits.map(WordsHabit.init)
        let pounds = settings[.units] == .name("pounds")
        return WordsParser(
            habits: habits, model: journal.days, moodWords: moodWords, massUnit: pounds ? .pounds : .kilograms)
    }

    /// Every word, family and synonym in the mood vocabulary. A label beats a synonym; a synonym of two words is left
    /// out, so it goes to the review card unread rather than to a guess.
    static let moodWords: [String: MoodWord] = {
        let vocabulary = MoodVocabulary.shared
        var out: [String: MoodWord] = [:]
        func key(_ s: String) -> String { s.lowercased().replacingOccurrences(of: "\u{2019}", with: "'") }
        for w in vocabulary.words where out[key(w.label)] == nil {
            out[key(w.label)] = MoodWord(family: w.family, word: w.id)
        }
        for f in vocabulary.families where out[key(f.label)] == nil { out[key(f.label)] = MoodWord(family: f.id) }
        var synonyms: [String: Set<MoodWord>] = [:]
        for w in vocabulary.words {
            for s in w.synonyms { synonyms[key(s), default: []].insert(MoodWord(family: w.family, word: w.id)) }
        }
        for f in vocabulary.families {
            for s in f.synonyms { synonyms[key(s), default: []].insert(MoodWord(family: f.id)) }
        }
        for (s, words) in synonyms where out[s] == nil && words.count == 1 { out[s] = words.first }
        return out
    }()

    /// "Mood · Anxious", "Mood · Content · 7 of 10"
    static func moodLine(_ input: MoodNew.Input, said: Int? = nil, outOf: Int = 10) -> String {
        let label = MoodVocabulary.shared.label(word: input.word, family: input.family)
        guard let said else { return "Mood · \(label)" }
        return "Mood · \(label) · \(said) of \(outOf)"
    }

    static func moods(_ result: WordsResult) -> [(MoodNew.Input, String)] {
        result.moods.map {
            let input = MoodNew.Input(family: $0.family, word: $0.word)
            return (input, moodLine(input))
        }
    }

    /// A number said for mood saves nothing by itself (Jack, 2026-12-19): each one gets the wheel.
    static func wheels(_ result: WordsResult) -> [CoachBlock] {
        result.ratings.map { CoachBlock(.moodWheel(said: $0.said, outOf: $0.outOf)) }
    }

    /// The word picked on a number's wheel, saved with the number as its strength when the word sits on the
    /// number's side: 6 to 10 of 10 are 1 to 5, 4 to 1 are 2 to 5. A 5, or a word on another side, has none.
    static func pickMood(_ word: MoodVocabulary.Word, said: Int, outOf: Int, spoken: Bool, journal: JournalModel)
        async -> [CoachBlock]
    {
        let side = MoodVocabulary.Side(said: said, outOf: outOf)
        let tenths = Int((Double(said) * 10 / Double(max(outOf, 1))).rounded())
        var strength: Int64?
        if MoodVocabulary.shared.family(word.family)?.side == side {
            switch side {
            case .pleasant: strength = Int64(min(max(tenths - 5, 1), 5))
            case .unpleasant: strength = Int64(min(max(6 - tenths, 1), 5))
            case .middle: strength = nil
            }
        }
        let input = MoodNew.Input(family: word.family, word: word.id, strength: strength)
        let receipt = await journal.run(MoodNew.self, input, via: spoken ? .spoken : .coach)
        journal.dismissOffer()
        let line = moodLine(input, said: said, outOf: outOf)
        guard let receipt else {
            return [CoachBlock(.receipt(words: "That wasn't saved. Try it again.", undo: nil, refused: true))]
        }
        guard case .applied = receipt.outcome else {
            return [CoachBlock(.receipt(words: receipt.words, undo: nil, refused: true))]
        }
        return [CoachBlock(.receipt(words: line, undo: receipt.undo?.id, refused: false))]
    }

    /// Runs each line and answers "Logged." with a receipt per change. The thread's receipt carries the Undo, so the
    /// shell's Undo bar is put away to leave one.
    static func apply(_ lines: [LogLine], _ result: WordsResult, spoken: Bool, journal: JournalModel) async
        -> [CoachBlock]
    {
        let via: LoggedVia = spoken ? .spoken : .coach
        var receipts: [CoachBlock] = []
        func add(_ receipt: ActionReceipt?, _ words: String) {
            guard let receipt else {
                receipts.append(CoachBlock(.receipt(words: "That wasn't saved. Try it again.", undo: nil, refused: true)))
                return
            }
            if case .applied = receipt.outcome {
                receipts.append(CoachBlock(.receipt(words: words, undo: receipt.undo?.id, refused: false)))
            } else {
                receipts.append(CoachBlock(.receipt(words: receipt.words, undo: nil, refused: true)))
            }
        }
        for line in lines {
            let before = journal.count(of: line.input.habitId, on: line.day)
            let receipt = await journal.run(EntryLog.self, line.input, via: via)
            add(receipt, entryLine(line, journal))
            if case .applied? = receipt?.outcome, let habit = journal.habit(line.input.habitId) {
                journal.flashRow(habit.id)
                let after = before + line.input.quantity
                let day = line.day == journal.today ? "Today" : journal.dayWords(line.day)
                receipts.append(
                    CoachBlock(.stat("\(day): \(journal.number(before)) → \(journal.amountWords(after, of: habit))")))
            }
        }
        for (input, line) in moods(result) {
            add(await journal.run(MoodNew.self, input, via: via), line)
        }
        for weight in result.weights {
            let receipt = await journal.run(
                WeightLog.self, WeightLog.Input(value: weight.value, unit: weight.unit), via: via)
            add(receipt, weightLine(weight, journal))
        }
        journal.dismissOffer()
        return receipts.isEmpty ? [] : [CoachBlock(.text("Logged."))] + receipts
    }

    /// "Coffee · 2 cups · 09:12"
    static func entryLine(_ line: LogLine, _ journal: JournalModel) -> String {
        guard let habit = journal.habit(line.input.habitId) else { return "" }
        var parts = [habit.name, journal.amountWords(line.input.quantity, of: habit)]
        parts.append(journal.timeWords(line.input.at ?? journal.clock()))
        if line.day != journal.today { parts.append(journal.dayWords(line.day)) }
        return parts.joined(separator: " · ")
    }

    static func weightLine(_ weight: SaidWeight, _ journal: JournalModel) -> String {
        "Weight · \(journal.number(weight.value)) \(weight.unit == .pounds ? "lb" : "kg")"
    }

    static func items(_ lines: [LogLine], _ result: WordsResult, hint: ParseHint?, journal: JournalModel)
        -> [ReviewItem]
    {
        var items: [ReviewItem] = []
        func add(_ kind: ReviewItem.Kind, ticked: Bool, _ line: String) {
            items.append(ReviewItem(id: "\(items.count)", kind: kind, ticked: ticked, line: line))
        }
        for line in lines { add(.entry(line.input), ticked: true, entryLine(line, journal)) }
        for id in hint?.named ?? [] {
            guard let habit = journal.habit(id) else { continue }
            add(.entry(EntryLog.Input(habitId: id, quantity: 1)), ticked: false, "\(habit.name) · how many?")
        }
        for (input, line) in moods(result) { add(.mood(input), ticked: true, line) }
        for weight in result.weights {
            add(.weight(WeightLog.Input(value: weight.value, unit: weight.unit)), ticked: true, weightLine(weight, journal))
        }
        for urge in result.urges {
            guard let id = urge.habitId, let habit = journal.habit(id) else {
                add(.unread(urge.words), ticked: false, didntFollow([urge.words]))
                continue
            }
            add(.urge(UrgeLog.Input(habitId: id, level: 3)), ticked: false, "Urge · \(habit.name) · 3 of 5")
        }
        var heard = hint?.heard ?? []
        if heard.isEmpty {
            heard = ([hint?.addHabit].compactMap { $0 } + (hint?.unread ?? [])).filter { !$0.isEmpty }
        }
        if !heard.isEmpty {
            let pick = hint?.addHabit.flatMap { TextBound.alias.accepts($0) && !$0.isEmpty ? $0 : nil }
            add(.unread(heard.joined(separator: " "), pick: pick), ticked: false, didntFollow(heard))
        }
        return items
    }

    /// The card read again with `word` as another name for `habitID`. The entry it gives carries the word to learn;
    /// when the sentence still does not read, the picked row becomes one of that habit.
    static func repick(
        _ text: String, _ rows: [ReviewItem], word: String, habitID: String, journal: JournalModel,
        settings: SettingsModel
    ) -> [ReviewItem] {
        var parser = parser(journal, settings)
        guard let at = parser.habits.firstIndex(where: { $0.id == habitID }) else { return rows }
        parser.habits[at].aliases.append(word)
        let result = parser.read(text, now: journal.clock())
        var next: [ReviewItem] =
            switch result.outcome {
            case .handled(let lines, _): items(lines, result, hint: nil, journal: journal)
            case .notRoutine(let hint): items(hint?.read ?? [], result, hint: hint, journal: journal)
            case .clarify: []
            }
        let before = rows.compactMap { if case .entry(let i) = $0.kind { i.habitId } else { nil } }
        if let i = next.firstIndex(where: {
            if case .entry(let input) = $0.kind { input.habitId == habitID && !before.contains(habitID) } else { false }
        }) {
            next[i].ticked = true
            next[i].learn = word
            return next
        }
        guard let habit = journal.habit(habitID) else { return rows }
        return rows.map { row in
            guard case .unread(_, let pick) = row.kind, pick == word else { return row }
            var row = row
            row.kind = .entry(EntryLog.Input(habitId: habitID, quantity: 1))
            row.ticked = true
            row.learn = word
            row.line = "\(habit.name) · \(journal.amountWords(1, of: habit))"
            return row
        }
    }

    /// "Didn't follow “an hour on tiktok”"
    static func didntFollow(_ words: [String]) -> String {
        "Didn't follow " + words.map { "“\($0)”" }.joined(separator: ", ")
    }

    /// Saves the rows ticked on a review card, as one "Logged." with a receipt each.
    static func save(_ items: [ReviewItem], spoken: Bool, journal: JournalModel) async -> [CoachBlock] {
        let via: LoggedVia = spoken ? .spoken : .coach
        var blocks: [CoachBlock] = []
        for item in items where item.ticked {
            let receipt: ActionReceipt?
            switch item.kind {
            case .entry(let input): receipt = await journal.run(EntryLog.self, input, via: via)
            case .mood(let input): receipt = await journal.run(MoodNew.self, input, via: via)
            case .urge(let input): receipt = await journal.run(UrgeLog.self, input, via: via)
            case .weight(let input): receipt = await journal.run(WeightLog.self, input, via: via)
            case .meal(let input): receipt = await journal.run(MealLog.self, input, via: via)
            case .note(let input): receipt = await journal.run(DayNoteSet.self, input, via: via)
            case .unread: continue
            }
            var applied = false
            if case .applied? = receipt?.outcome { applied = true }
            blocks.append(
                CoachBlock(
                    .receipt(
                        words: applied ? item.line : (receipt?.words ?? "That wasn't saved. Try it again."),
                        undo: applied ? receipt?.undo?.id : nil, refused: !applied)))
            if applied, let word = item.learn, case .entry(let input) = item.kind,
                let learned = await learn(word, for: input.habitId, via: via, journal: journal)
            {
                blocks.append(learned)
            }
        }
        journal.dismissOffer()
        return blocks.isEmpty ? [] : [CoachBlock(.text("Logged."))] + blocks
    }

    /// Adds `word` to the habit's other names, dropping the oldest when the list is full. Nil when it already has it
    /// or the change was refused: the entry stands either way.
    static func learn(_ word: String, for habitID: String, via: LoggedVia, journal: JournalModel) async -> CoachBlock? {
        guard let habit = journal.habit(habitID), !habit.locked else { return nil }
        var names = habit.aliases ?? []
        guard !names.contains(where: { $0.lowercased() == word.lowercased() }) else { return nil }
        names.append(word)
        if names.count > Limits.maxAliases { names.removeFirst(names.count - Limits.maxAliases) }
        var input = HabitEdit.Input(habitId: habitID)
        input.aliases = .set(names)
        guard let receipt = await journal.run(HabitEdit.self, input, via: via, confirmed: true),
            case .applied = receipt.outcome
        else { return nil }
        return CoachBlock(.receipt(words: receipt.words, undo: receipt.undo?.id, refused: false))
    }

    /// Quick replies that answer a clarify question by saying the sentence again with the answer in it.
    static func replies(_ text: String, _ chips: [Chip], _ journal: JournalModel) -> [String] {
        chips.compactMap { chip in
            guard let q = chip.quantity else { return nil }
            if let id = chip.habitId, let habit = journal.habit(id) {
                if chip.label.contains(":") {
                    return text.replacingOccurrences(
                        of: #"\bat \d{1,2}(:\d\d)?\b"#, with: "at \(chip.label)", options: .regularExpression)
                }
                return "\(journal.number(q)) \(habit.name)"
            }
            return text.replacingOccurrences(
                of: #"\ba (couple|few)( of)?\b"#, with: journal.number(q), options: [.regularExpression, .caseInsensitive])
        }
    }

    // MARK: Lookups

    static func next(_ text: String, _ journal: JournalModel) -> [CoachBlock]? {
        let asks = ["what's next", "whats next", "what next", "what now", "what's left today", "what's left", "next"]
        guard asks.contains(text) else { return nil }
        var blocks = [CoachBlock(.stat(journal.needs.statusLine))]
        if !journal.walkThrough.isEmpty { blocks.append(CoachBlock(.needs)) }
        return blocks
    }

    /// "how many coffees today", "how many cigs yesterday": the count, in the habit's units.
    static func count(_ text: String, _ journal: JournalModel) -> [CoachBlock]? {
        var words = text.split(separator: " ").map(String.init)
        guard words.starts(with: ["how", "many"]) || words.starts(with: ["how", "much"]) else { return nil }
        words.removeFirst(2)
        let yesterday = words.contains("yesterday")
        let day = yesterday ? journal.today.adding(days: -1) : journal.today
        let when = yesterday ? "yesterday" : "today"
        words.removeAll { ["today", "yesterday", "have", "i", "had", "did", "so", "far", "logged", "of"].contains($0) }
        let said = words.joined(separator: " ")
        if said == "urges" || said == "cravings" {
            let n = journal.urges(on: day).count
            return [CoachBlock(.stat("\(n) \(n == 1 ? "urge" : "urges") \(when)."))]
        }
        let habit = journal.activeHabits.first { h in
            let name = h.name.lowercased()
            return [name, name + "s", (h.unitLabel ?? "").lowercased()].contains(said)
        }
        guard let habit else { return nil }
        let n = journal.count(of: habit.id, on: day)
        return [
            CoachBlock(.stat("\(amountPhrase(journal.number(n), unit: journal.unitWord(n, of: habit), name: habit.name)) \(when).")),
            CoachBlock(.link(label: habit.name, target: .route(.habit(id: habit.id)), button: false)),
        ]
    }

    /// "open settings", "show reminders": a link to the place.
    static func open(_ text: String) -> [CoachBlock]? {
        let leads = ["open ", "show me ", "show ", "go to ", "take me to "]
        guard let lead = leads.first(where: text.hasPrefix) else { return nil }
        let rest = String(text.dropFirst(lead.count)).replacingOccurrences(of: "my ", with: "")
        guard let entry = AppGuide.entries.first(where: { $0.asks.contains(rest) || $0.title.lowercased() == rest }),
            let target = entry.target
        else { return nil }
        return [CoachBlock(.link(label: entry.title, target: target, button: true))]
    }

    // MARK: Settings by talk

    static func settings(_ text: String, _ settings: SettingsModel) -> [CoachBlock]? {
        func propose(_ key: SettingKey, _ value: SettingValue) -> CoachBlock? {
            guard settings[key] != value else { return nil }
            let line = SettingWords.line(key, from: settings[key], to: value)
            return CoachBlock(.confirm(.settings(SettingProposal(key: key, value: value, line: line))))
        }
        func already(_ key: SettingKey) -> CoachBlock {
            CoachBlock(.text("\(SettingWords.name(key)): already \(SettingWords.value(key, settings[key]))."))
        }
        let off = ["off", "stop", "no more", "disable"].contains(where: text.contains)
        let on = !off && (text.hasPrefix("turn on") || text.hasSuffix(" on") || text.contains("enable"))
        let change = ["use ", "switch", "change"].contains(where: text.contains)
        if text.contains("all reminders") || text.contains("all notifications") {
            guard off else { return nil }
            let keys = SettingKey.allCases.filter { $0.isReminder && $0.off != nil && settings[$0] != $0.off }
            let line = keys.map { SettingWords.line($0, from: settings[$0], to: $0.off!) }.joined(separator: "\n")
            let changes = Dictionary(uniqueKeysWithValues: keys.map { ($0, $0.off!) })
            guard let proposal = SettingProposal(changes: changes, line: line) else {
                return [CoachBlock(.text("Reminders: already off."))]
            }
            return [CoachBlock(.confirm(.settings(proposal)))]
        }
        if change, text.contains("pounds") || text.hasSuffix(" lb") || text.hasSuffix(" lbs") {
            return [propose(.units, .name("pounds")) ?? already(.units)]
        }
        if change, text.contains("kilos") || text.contains("kilograms") || text.hasSuffix(" kg") {
            return [propose(.units, .name("kilograms")) ?? already(.units)]
        }
        if text.contains("check-in") || text.contains("check in") || text.contains("checkin") {
            let pace: CheckInPace? =
                off
                ? .off
                : text.contains("three") ? .three : text.contains("twice") || text.contains("two") ? .twice
                : text.contains("once") || on ? .once : nil
            guard let pace else { return nil }
            return [propose(.checkInPace, .name(pace.rawValue)) ?? already(.checkInPace)]
        }
        if text.contains("mood prompt") || text.contains("mood question") {
            let pace: MoodPromptPace? =
                off ? .never : text.contains("always") || text.contains("every") ? .always : on ? .oneInThree : nil
            guard let pace else { return nil }
            return [propose(.moodPrompts, .name(pace.rawValue)) ?? already(.moodPrompts)]
        }
        if text.contains("still there") {
            guard off || on else { return nil }
            return [propose(.stillThereReminders, .on(on)) ?? already(.stillThereReminders)]
        }
        if text.contains("reduce motion") || text.contains("animations") {
            guard off || on else { return nil }
            let reduce = text.contains("animations") ? off : on
            return [propose(.reduceMotion, .on(reduce)) ?? already(.reduceMotion)]
        }
        if text.contains("crash report") {
            guard off || on else { return nil }
            return [propose(.crashReports, .on(on)) ?? already(.crashReports)]
        }
        return nil
    }
}

/// A setting and its value in words, for confirm cards and the guide.
enum SettingWords {
    static func name(_ key: SettingKey) -> String {
        switch key {
        case .units: "Units"
        case .theme: "Theme"
        case .reduceMotion: "Reduce motion"
        case .bedtime: "Bedtime"
        case .checkInPace: "Check-ins"
        case .checkInWindowStart: "Check-ins from"
        case .checkInWindowEnd: "Check-ins until"
        case .moodPrompts: "Mood prompts"
        case .sessionReminders: "Session reminders"
        case .morningChecks: "The morning-after question"
        case .stillThereReminders: "Still there? reminders"
        case .weighInDay: "Weigh-in day"
        case .crashReports: "Crash reports"
        }
    }

    static func value(_ key: SettingKey, _ value: SettingValue) -> String {
        switch value {
        case .on(let b): return b ? "on" : "off"
        case .number(let n):
            if key == .weighInDay {
                return n == 0 ? "none" : Calendar(identifier: .gregorian).weekdaySymbols[(n - 1) % 7]
            }
            return String(format: "%02d:%02d", n / 60, n % 60)
        case .name(let s):
            switch s {
            case CheckInPace.off.rawValue, MoodPromptPace.never.rawValue: return "off"
            case CheckInPace.once.rawValue: return "once a day"
            case CheckInPace.twice.rawValue: return "twice a day"
            case CheckInPace.three.rawValue: return "three times a day"
            case MoodPromptPace.oneInThree.rawValue: return "1 in 3 entries"
            case MoodPromptPace.always.rawValue: return "every entry"
            default: return s
            }
        }
    }

    /// "Check-ins: once a day → off"
    static func line(_ key: SettingKey, from: SettingValue, to: SettingValue) -> String {
        "\(name(key)): \(value(key, from)) → \(value(key, to))"
    }
}
