import Engine
import Foundation
import Store

/// History by talk, answered on the phone with nothing sent (history-and-settings.md 4.2, 5a, 6.2): a word search of
/// the Journal as a table, what's still in you with a pretend drink, and a report started from a sentence. Search by
/// meaning ("find where I felt trapped") is not here: it goes to Claude under the Notes tick.
extension PhoneTier {
    static func history(_ lower: String, journal: JournalModel, settings: SettingsModel) async -> [CoachBlock]? {
        if let query = searchQuery(lower) { return await search(query, journal: journal) }
        if let blocks = stillInYou(lower, journal: journal, settings: settings) { return blocks }
        return report(lower, journal: journal)
    }

    // MARK: Word search

    static let searchLeads = [
        #"when did i (?:last )?(?:write|wrote|mention|note down|note) (?:anything )?(?:about |on )?"#,
        #"what did i (?:last )?write about "#, #"where did i write about "#,
        #"search (?:my )?(?:notes|journal) for "#, #"search for "#, #"search (?:my )?(?:notes|journal) "#,
        #"find (?:my )?notes (?:about|on|mentioning|with) "#, #"(?:my )?notes (?:about|mentioning) "#,
    ]

    /// The words after an explicit word-search lead; nil for anything else.
    static func searchQuery(_ lower: String) -> String? {
        for lead in searchLeads {
            guard let range = lower.range(of: "^" + lead, options: .regularExpression) else { continue }
            let rest = lower[range.upperBound...].trimmingCharacters(in: .whitespaces.union(.punctuationCharacters))
            return rest.isEmpty ? nil : rest
        }
        return nil
    }

    static let searchRows = 5

    static func search(_ query: String, journal: JournalModel) async -> [CoachBlock] {
        let index = await journal.journalIndex()
        let hits = index.search(query, today: journal.today, locale: journal.locale).days.flatMap(\.hits)
        var blocks: [CoachBlock] = []
        if let last = hits.first {
            blocks.append(CoachBlock(.stat("Last on \(journal.dayWords(last.item.day)).")))
            let shown = Array(hits.prefix(searchRows))
            blocks.append(
                CoachBlock(
                    .table(
                        AnswerTable(
                            columns: ["Day", "What you wrote"],
                            rows: shown.map { [journal.dayWords($0.item.day), snippet($0)] },
                            opens: shown.map { opens($0.item) }))))
        } else {
            blocks.append(CoachBlock(.text("Nothing you wrote mentions “\(query)”.")))
        }
        if index.locked > 0 {
            blocks.append(
                CoachBlock(.notice(index.locked == 1 ? "1 item is locked on this phone." : "\(index.locked) items are locked on this phone.")))
        }
        blocks.append(CoachBlock(.link(label: "Journal", target: .route(.journal), button: false)))
        return blocks
    }

    static let snippetLength = 80

    /// The words around the first match, or the feeling that matched a mood with no note.
    static func snippet(_ hit: SearchHit) -> String {
        let text = hit.item.text
        guard !text.isEmpty else { return (hit.moodWord ?? hit.item.moodWords.first ?? "").capitalized }
        guard let first = hit.matches.first, text.count > snippetLength else { return text }
        let start = text.index(first.lowerBound, offsetBy: -20, limitedBy: text.startIndex) ?? text.startIndex
        let end = text.index(start, offsetBy: snippetLength, limitedBy: text.endIndex) ?? text.endIndex
        return (start == text.startIndex ? "" : "…") + text[start..<end] + (end == text.endIndex ? "" : "…")
    }

    /// Where a row goes, as the Journal opens it.
    static func opens(_ item: JournalItem) -> BlockTarget? {
        switch item.kind {
        case .entryNote: .flow(.entryEdit(id: item.recordID))
        case .followUp: item.habitID == nil ? .flow(.dayNote(day: item.day)) : .flow(.entryEdit(id: item.recordID))
        case .dayNote: .flow(.dayNote(day: item.day))
        case .moodNote: .flow(.moodEdit(id: item.recordID))
        case .urgeWords: nil
        }
    }

    // MARK: What's still in you

    static let stillInYouWords = ["still in me", "still in my system", "left in me", "left in my system", "in my system", "still in you"]
    static let asksHowMuch = ["what", "how much", "is there", "is any", "anything"]
    static let whatIfLeads = ["if i have", "what if i have", "if i had", "if i drink", "if i get"]
    static let substanceWords: [BodyLoad.Substance: [String]] = [
        .caffeine: ["coffee", "coffees", "espresso", "latte", "tea", "caffeine", "energy drink", "red bull", "cola"],
        .alcohol: ["drink", "drinks", "wine", "beer", "pint", "glass", "alcohol", "gin", "whisky", "vodka", "cocktail"],
    ]

    /// "What's still in me?", "if I have a coffee at 3, what's still in me at bedtime?": the sentence the sheet
    /// shows, with a pretend serving when one is named, and the sheet a tap away. Nothing is saved.
    static func stillInYou(_ lower: String, journal: JournalModel, settings: SettingsModel) -> [CoachBlock]? {
        // "2 coffees at bedtime" is a log; only a question about bedtime is this.
        let asksLoad =
            asksHowMuch.contains(where: lower.hasPrefix) && stillInYouWords.contains(where: lower.contains)
            || lower.contains("bedtime") && lower.hasPrefix("how much")
        let whatIf = whatIfLeads.contains(where: lower.hasPrefix)
        let habit = servingHabit(lower, journal: journal)
        guard asksLoad || (whatIf && habit != nil) else { return nil }
        let link = CoachBlock(.link(label: "What's still in you", target: .route(.stillInYou), button: true))
        let now = journal.clock()
        let bedtime = BodyLoad.nextBedtime(
            after: now, minute: settings.number(.bedtime), timeZone: journal.timeZone)
        guard whatIf, let habit else {
            let bands = journal.bodyLoad(bedtime: bedtime)
            guard !bands.isEmpty else { return [CoachBlock(.text("Give a habit a strength to see it here.")), link] }
            return bands.map { CoachBlock(.stat($0.sentence)) } + [link]
        }
        let at = pretendTime(lower, now: now, timeZone: journal.timeZone)
        let substance = journal.substance(of: habit.id)
        let band = journal.bodyLoad(bedtime: bedtime, pretend: [PretendDose(habitID: habit.id, at: at)])
            .first { $0.substance == substance }
        guard let band else { return nil }
        return [CoachBlock(.text("With one \(habit.name.lowercased()) at \(journal.timeWords(at)):")), CoachBlock(.stat(band.sentence)), link]
    }

    /// A habit What if can add a serving of, by its name or another name, else by a word for its substance.
    static func servingHabit(_ lower: String, journal: JournalModel) -> Habit? {
        let words = Set(lower.split { !$0.isLetter }.map(String.init))
        let servings = journal.servings
        if let named = servings.first(where: { h in
            ([h.name] + (h.aliases ?? [])).map { $0.lowercased() }.contains { n in
                n.contains(" ") ? lower.contains(n) : words.contains(n) || words.contains(n + "s")
            }
        }) {
            return named
        }
        for (substance, names) in substanceWords
        where names.contains(where: { $0.contains(" ") ? lower.contains($0) : words.contains($0) }) {
            if let habit = servings.first(where: { journal.substance(of: $0.id) == substance }) { return habit }
        }
        return nil
    }

    /// "at 3", "at 3pm", "at 15:30": the clock time within the 24 hours the sheet draws. A bare hour is the next
    /// time it comes round; no time is now.
    static func pretendTime(_ lower: String, now: Date, timeZone: TimeZone) -> Date {
        let pattern = #"\bat (\d{1,2})(?:[:.](\d{2}))? ?(am|pm)?\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
            let m = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
            let hourRange = Range(m.range(at: 1), in: lower), var hour = Int(lower[hourRange])
        else { return now }
        let minute = Range(m.range(at: 2), in: lower).flatMap { Int(lower[$0]) } ?? 0
        let meridiem = Range(m.range(at: 3), in: lower).map { String(lower[$0]) }
        guard hour < 24, minute < 60 else { return now }
        if meridiem == "pm", hour < 12 { hour += 12 }
        if meridiem == "am", hour == 12 { hour = 0 }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        func clock(_ h: Int) -> Date {
            let c = calendar.date(bySettingHour: h, minute: minute, second: 0, of: now) ?? now
            return StillInYouScreen.within(now: now, clock: c, timeZone: timeZone)
        }
        guard meridiem == nil, hour >= 1, hour <= 12 else { return clock(hour) }
        let options = [clock(hour % 12), clock(hour % 12 + 12)]
        return options.filter { $0 >= now }.min() ?? options.max()!
    }

    // MARK: The report

    /// "Make a report for my GP": the report's own pages, preset to a habit the words name. The pages are the
    /// confirm; nothing is made until the person taps through them.
    static func report(_ lower: String, journal: JournalModel) -> [CoachBlock]? {
        let words = Set(lower.split { !$0.isLetter }.map(String.init))
        let makes: Set<String> = ["make", "create", "write", "build", "prepare", "want", "need", "get", "give"]
        guard words.contains("report") || words.contains("pdf"), !makes.isDisjoint(with: words), words.isDisjoint(with: ["crash", "bug", "problem"])
        else { return nil }
        let habit = journal.activeHabits.first { h in
            let name = h.name.lowercased()
            return name.contains(" ") ? lower.contains(name) : words.contains(name) || words.contains(name + "s")
        }
        let label = habit.map { "A report on \($0.name), to look at before you share it." }
            ?? "A one-page report, to look at before you share it."
        return [CoachBlock(.flow(label: label, route: .report(habitID: habit?.id)))]
    }
}
