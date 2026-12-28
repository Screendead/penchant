import Actions
import CoachPhone
import Engine
import Foundation
import struct Kit.Theme
import Store

/// The phone tier's answers, no Claude. It answers only what it reads whole: an entry by words through `WordsParser`
/// (a drink whose food it does not know goes to Claude for that, and is logged here alone when Claude cannot be asked),
/// today's count, "what's next", a page to open, a setting (`SettingsTalk.swift`), History (`HistoryTalk.swift`), the kept
/// report (`PatternTalk.swift`) and where something is in the app (`AppGuide`). Everything else goes to Claude, with what
/// was read as the hint, and as the review card shown only when Claude cannot be asked.
@MainActor struct PhoneTier: PhoneAnswering {
    func answer(_ text: String, spoken: Bool, context: PhoneTierContext) async -> PhoneReply {
        let journal = context.journal
        let said = Self.plain(text)
        if Self.thanks.contains(said) { return PhoneReply([CoachBlock(.text("Any time."))]) }
        if let blocks = await Self.patterns(text, said, journal: journal) { return PhoneReply(blocks) }
        if let blocks = await Self.history(said, journal: journal, settings: context.settings) { return PhoneReply(blocks) }
        if let blocks = Self.next(said, journal) { return PhoneReply(blocks) }
        if let blocks = Self.count(said, journal) { return PhoneReply(blocks) }
        if let blocks = Self.open(said) { return PhoneReply(blocks) }
        // Before the parser, which would read the habit in "stop writing coffee to Health" as an entry.
        if let blocks = Self.health(said, journal) { return PhoneReply(blocks) }

        let result = Self.parser(journal, context.settings).read(text, now: journal.clock())
        let wheels = Self.wheels(result)
        var hint: ParseHint?
        var fallback: [CoachBlock] = []
        switch result.outcome {
        case .handled(let read, let confirm):
            guard let lines = Self.soFar(read, said, journal) else {
                let had = journal.habit(read[0].input.habitId).map { journal.amountWords(journal.count(of: $0.id, on: read[0].day), of: $0) }
                return PhoneReply([CoachBlock(.text("\(had ?? "That") already logged."))])
            }
            // A day's total so far is far above one entry's usual; what it adds may not be.
            let far = journal.farAboveUsual
            let confirm = lines == read || lines.contains { far($0.input.habitId, $0.input.quantity) } ? confirm : confirm.subtracting([.unusualAmount])
            let alone: @MainActor @Sendable () async -> [CoachBlock] = {
                guard confirm.isEmpty else {
                    return [CoachBlock(.review(heard: text, items: Self.items(lines, result, hint: nil, journal: journal)))] + wheels
                }
                return await Self.apply(lines, result, heard: text, spoken: spoken, journal: journal) + wheels
            }
            if lines.contains(where: { journal.isEaten($0.input.habitId) && journal.knownFood($0) == nil }) {
                return PhoneReply([], handOff: PhoneReply.HandOff(whole: ReadWhole(read: result, spoken: spoken, alone: alone)))
            }
            let blocks = await alone()
            if !blocks.isEmpty { return PhoneReply(blocks) }
        case .clarify(let question, let chips):
            fallback = [CoachBlock(.text(question)), CoachBlock(.replies(Array(Self.replies(text, chips, journal).prefix(2))))]
        case .notRoutine(let read):
            hint = read
            let items = Self.items(read?.read ?? [], result, hint: read, journal: journal)
            let review = items.contains { if case .unread = $0.kind { false } else { true } } || !items.isEmpty && !wheels.isEmpty
            fallback = (review ? [CoachBlock(.review(heard: text, items: items))] : []) + wheels
        }
        // After the parser, so a sentence that also logs something is never cut down to its setting.
        if let blocks = Self.settings(said, context.settings) { return PhoneReply(blocks) }
        if let entry = AppGuide.answer(said) {
            return PhoneReply([CoachBlock(.guide(title: entry.title, body: entry.body, target: entry.target))])
        }
        // Words that change something already logged, or say what a habit is, are not an entry to save.
        if Self.asksForAChange(said) || Self.describes(said) { (hint, fallback) = (nil, []) }
        return PhoneReply(fallback, handOff: PhoneReply.HandOff(hint: hint))
    }

    /// The words as every whole-phrase match reads them: lower case, straight apostrophes, single spaces, no
    /// punctuation at either end.
    static func plain(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
    }

    /// "4 vapes so far today" is the day's total, so what it adds to those already logged; nil when it adds none. Not
    /// for food or drink, which Claude reads from the words themselves.
    static func soFar(_ lines: [LogLine], _ said: String, _ journal: JournalModel) -> [LogLine]? {
        guard lines.count == 1, said.contains("so far"), !journal.isEaten(lines[0].input.habitId) else { return lines }
        var line = lines[0]
        line.input.quantity -= journal.count(of: line.input.habitId, on: line.day)
        return line.input.quantity > 0 ? [line] : nil
    }

    static let thanks: Set<String> = [
        "thanks", "thank you", "thanks a lot", "thanks so much", "thank you so much", "many thanks", "thx", "ta", "cheers", "nice one",
        "thanks mate", "cheers mate", "thanks coach", "cheers coach",
    ]

    static func words(_ said: String) -> [String] {
        said.split { !$0.isLetter && !$0.isNumber && $0 != "'" }.map(String.init)
    }

    static let changeWords: Set<String> = [
        "delete", "remove", "undo", "rename", "change", "edit", "correct", "fix", "archive", "unarchive", "actually", "instead",
        "wrong", "mistake", "meant", "swap", "move", "scrap", "cancel",
    ]

    /// "I had 3 coffees yesterday, not 2".
    static let correction = #"\bnot (?:\d+|an?|one|two|three|four|five|six)\b"#

    static func asksForAChange(_ said: String) -> Bool {
        words(said).contains(where: changeWords.contains) || said.range(of: correction, options: .regularExpression) != nil
    }

    /// A sentence that tells what happened.
    static let told: Set<String> = ["had", "ate", "drank", "did", "ran", "walked", "was", "felt", "just", "done", "finished"]
    static let factWords: Set<String> = ["is", "are", "costs", "cost", "limit", "max", "maximum"]

    /// "My coffee is 95 mg a cup", "my limit is 4 coffees": a fact, with nothing had.
    static func describes(_ said: String) -> Bool {
        let words = Set(words(said))
        return !words.isDisjoint(with: factWords) && words.isDisjoint(with: told)
    }

    // MARK: Log by words

    static func parser(_ journal: JournalModel, _ settings: SettingsModel) -> WordsParser {
        let habits = journal.habits.map(WordsHabit.init)
        let pounds = settings[.units] == .name("pounds")
        return WordsParser(
            habits: habits, model: journal.days, moodWords: moodWords, massUnit: pounds ? .pounds : .kilograms, farAboveUsual: journal.farAboveUsual)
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
        return [CoachBlock(.receipt(words: line, undo: receipt.undo?.id, refused: false), did: ReviewItem.Kind.mood(input).did)]
    }

    /// Runs each line and answers "Logged." with a receipt per change. The thread's receipt carries the Undo, so the
    /// shell's Undo bar is put away to leave one.
    static func apply(_ lines: [LogLine], _ result: WordsResult, heard: String, spoken: Bool, journal: JournalModel) async
        -> [CoachBlock]
    {
        let via: LoggedVia = spoken ? .spoken : .coach
        var receipts: [CoachBlock] = []
        func add(_ receipt: ActionReceipt?, _ words: String, _ kind: ReviewItem.Kind) {
            guard let receipt else {
                receipts.append(CoachBlock(.receipt(words: "That wasn't saved. Try it again.", undo: nil, refused: true)))
                return
            }
            if case .applied = receipt.outcome {
                receipts.append(CoachBlock(.receipt(words: words, undo: receipt.undo?.id, refused: false), did: kind.did))
            } else {
                receipts.append(CoachBlock(.receipt(words: receipt.words, undo: nil, refused: true)))
            }
        }
        var taken: Set<String> = []
        for line in lines {
            if let food = journal.knownFood(line) {
                let row = ReviewItem(id: "", kind: .meal(food), ticked: true, line: FoodCoach.mealLine(food, journal: journal))
                receipts += await saved(row, via: via, heard: heard, taken: &taken, journal: journal)
                continue
            }
            if let once = await joined(line.input, via: via, heard: heard, taken: &taken, journal: journal) {
                receipts += once
                continue
            }
            let before = journal.count(of: line.input.habitId, on: line.day)
            let receipt = await journal.run(EntryLog.self, line.input, via: via)
            add(receipt, entryLine(line, journal), .entry(line.input))
            if case .applied? = receipt?.outcome, let habit = journal.habit(line.input.habitId) {
                journal.flashRow(habit.id)
                let after = before + line.input.quantity
                let day = line.day == journal.today ? "Today" : journal.dayWords(line.day)
                receipts.append(
                    CoachBlock(.stat("\(day): \(journal.number(before)) → \(journal.amountWords(after, of: habit))")))
            }
        }
        for (input, line) in moods(result) {
            add(await journal.run(MoodNew.self, input, via: via), line, .mood(input))
        }
        for weight in result.weights {
            let input = WeightLog.Input(value: weight.value, unit: weight.unit)
            add(await journal.run(WeightLog.self, input, via: via), weightLine(weight, journal), .weight(input))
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
        for line in lines {
            if let food = journal.knownFood(line) {
                add(.meal(food), ticked: true, FoodCoach.mealLine(food, journal: journal))
            } else {
                add(.entry(line.input), ticked: true, entryLine(line, journal))
            }
        }
        for id in hint?.named ?? [] {
            guard let habit = journal.habit(id) else { continue }
            add(.entry(EntryLog.Input(habitId: id, quantity: 1)), ticked: false, "\(habit.name) · \(ReviewItem.howMany)")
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
        var blocks: [CoachBlock] = []
        var taken: Set<String> = []
        var undo: [UndoToken] = [], entries = 0, all = 0
        for item in items where item.ticked {
            blocks += await saved(item, via: spoken ? .spoken : .coach, heard: "", taken: &taken, journal: journal)
            guard let token = journal.offer?.token else { continue }
            undo.append(token)
            all += 1
            if case .entry = item.kind { entries += 1 }
            journal.dismissOffer()
        }
        journal.dismissOffer()
        // Several at once go back with one Undo, as well as each by its own receipt.
        if undo.count > 1, let last = undo.popLast() {
            journal.show(
                UndoOffer(
                    id: UUID().uuidString, words: "Logged \(all) \(entries == all ? "entries" : "things").", token: last, refused: false,
                    before: undo.reversed()))
        }
        return blocks.isEmpty ? [] : [CoachBlock(.text("Logged."))] + blocks
    }

    /// One row saved: its receipt, and what goes under it.
    static func saved(_ item: ReviewItem, via: LoggedVia, heard: String, taken: inout Set<String>, journal: JournalModel) async -> [CoachBlock] {
        let receipt: ActionReceipt?
        var once: [Date] = []
        switch item.kind {
        case .entry(let input):
            if let already = await joined(input, via: via, heard: heard, taken: &taken, journal: journal) { return already }
            receipt = await journal.run(EntryLog.self, input, via: via, confirmed: true)
        case .mood(let input): receipt = await journal.run(MoodNew.self, input, via: via)
        case .urge(let input): receipt = await journal.run(UrgeLog.self, input, via: via)
        case .weight(let input): receipt = await journal.run(WeightLog.self, input, via: via)
        case .meal(let input):
            let one = JournalModel.isAnother(heard) ? (input, []) : journal.joined(input, but: &taken)
            once = one.1
            receipt = await journal.run(MealLog.self, one.0, via: via)
        case .note(let input): receipt = await journal.run(DayNoteSet.self, input, via: via)
        case .unread: return []
        }
        var applied = false
        if case .applied? = receipt?.outcome { applied = true }
        // A meal's card finds the meal's own words in its line.
        let said = if case .meal = item.kind { item.line } else { journal.words(item).receipt }
        var blocks = [
            CoachBlock(
                .receipt(
                    words: applied ? said : (receipt?.words ?? "That wasn't saved. Try it again."),
                    undo: applied ? receipt?.undo?.id : nil, refused: !applied), did: item.kind.did)
        ]
        // Where a meal leaves the day, under its receipt.
        if applied, case .meal = item.kind, let id = receipt?.refs.first(where: { $0.collection == .meals })?.id {
            blocks.append(CoachBlock(.meal(id: id)))
            blocks += journal.countedOnce(once, item.kind.did, instead: receipt?.undo?.id)
        }
        if applied, let word = item.learn, case .entry(let input) = item.kind,
            let learned = await learn(word, for: input.habitId, via: via, journal: journal)
        {
            blocks.append(learned)
        }
        return blocks
    }

    /// An entry told that a tap within two hours already is: that tap takes its count, and nothing is added. Nil when it is new.
    static func joined(_ input: EntryLog.Input, via: LoggedVia, heard: String, taken: inout Set<String>, journal: JournalModel) async -> [CoachBlock]? {
        guard !JournalModel.isAnother(heard), let habit = journal.habit(input.habitId) else { return nil }
        let there = journal.already(input.habitId, input.quantity, at: input.at ?? journal.clock(), tapsOnly: true, but: taken)
        guard !there.isEmpty else { return nil }
        taken.formUnion(there.map(\.entry.id))
        var undo: String?
        for (entry, quantity) in there where abs(quantity - journal.amount(of: entry)) > 0.005 {
            undo = await journal.run(EntryEdit.self, .init(entryId: entry.id, quantity: quantity), via: via, confirmed: true)?.undo?.id
        }
        let did = ReviewItem.Kind.entry(input).did
        let words = "\(habit.name), \(journal.amountWords(input.quantity, of: habit)) · \(journal.timeWords(there[0].entry.createdAt.date))"
        return [CoachBlock(.receipt(words: words, undo: undo, refused: false), did: did)] + journal.countedOnce(there.map(\.entry.createdAt.date), did, instead: undo)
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
        return CoachBlock(
            .receipt(words: receipt.words, undo: receipt.undo?.id, refused: false),
            did: ProposedAction(tool: HabitEdit.id.rawValue, input: .object(["habitId": .string(habitID)])))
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

    static let nextShapes =
        #"^(?:so )?(?:what's|whats|what is|what) (?:next|now|left|on|due|left to do|next up)(?: for me| for)?(?: today| now| tonight)?$|^next$|^what (?:do i|should i) (?:need to )?do (?:next|now|today)$|^what have i got (?:on |left )?(?:today|now)$"#

    static func next(_ said: String, _ journal: JournalModel) -> [CoachBlock]? {
        guard PatternAsk.match(said, nextShapes) != nil else { return nil }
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
        let named = journal.activeHabits.filter { h in
            let names = ([h.name] + (h.aliases ?? [])).map { $0.lowercased() }
            let units = [h.unitLabel, h.unitSingular].compactMap { $0?.lowercased() }.filter { !$0.isEmpty }
            return names.contains { n in [n, n + "s"].contains(said) || units.contains { said == "\($0) \(n)" } } || units.contains(said)
        }
        guard named.count == 1 else { return nil }
        let habit = named.first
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
}

/// A setting and its value in words, for confirm cards and the guide.
enum SettingWords {
    static func name(_ key: SettingKey) -> String {
        switch key {
        case .units: "Units"
        case .theme: "Theme"
        case .appearance: "Appearance"
        case .reduceMotion: "Reduce motion"
        case .bedtime: "Bedtime"
        case .checkInPace: "Check-ins"
        case .checkInWindowStart: "Check-ins from"
        case .checkInWindowEnd: "Check-ins until"
        case .moodPrompts: "Ask how you feel"
        case .sessionReminders: "Session reminders"
        case .morningChecks: "Morning-after question"
        case .stillThereReminders: "“Still there?”"
        case .weighInDay: "Weigh-in"
        case .weighInTime: "Weigh-in time"
        case .crashReports: "Crash reports"
        case .stillInYouOnToday: "What's still in you, on Today"
        }
    }

    static func value(_ key: SettingKey, _ value: SettingValue) -> String {
        switch value {
        case .on(let b): return b ? "on" : "off"
        case .number(let n):
            if key == .weighInDay {
                return (1...7).contains(n) ? RemindersScreen.weekdays[n - 1] + "s" : "off"
            }
            return String(format: "%02d:%02d", n / 60, n % 60)
        case .name(let s):
            switch s {
            case MotionChoice.system.rawValue where key == .reduceMotion: return "as the iPhone does"
            case MotionChoice.reduce.rawValue where key == .reduceMotion: return "on"
            case MotionChoice.full.rawValue where key == .reduceMotion: return "never"
            case CheckInPace.off.rawValue, MoodPromptPace.never.rawValue: return "off"
            case CheckInPace.once.rawValue: return "once a day"
            case CheckInPace.twice.rawValue: return "twice a day"
            case CheckInPace.three.rawValue: return "3 times a day"
            case CheckInPace.hourly.rawValue: return "every waking hour"
            case MoodPromptPace.oneInThree.rawValue: return "1 in 3 logs"
            case MoodPromptPace.always.rawValue: return "every log"
            case Appearance.system.rawValue: return Appearance.system.title.lowercased()
            default: return key == .theme ? Theme.named(s).name : s
            }
        }
    }

    /// "Theme: Neon", a setting as it now stands.
    static func now(_ key: SettingKey, _ to: SettingValue) -> String {
        let value = value(key, to)
        return "\(name(key)): \(value.prefix(1).uppercased() + value.dropFirst())"
    }

    /// "Check-ins: once a day → off"
    static func line(_ key: SettingKey, from: SettingValue, to: SettingValue) -> String {
        "\(name(key)): \(value(key, from)) → \(value(key, to))"
    }
}
