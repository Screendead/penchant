import Engine
import Foundation
import Store

/// Pattern questions answered on the phone from the kept report, with nothing sent (`insights-and-models.md` 11):
/// "does wine affect my sleep", "what leads to vaping", "what changed in October". Findings only when the report
/// holds them; descriptions with their label; chapters and marked dates. With nothing to show, a plain line and the
/// deeper look's offer.
extension PhoneTier {
    static func patterns(_ text: String, _ lower: String, journal: JournalModel) -> [CoachBlock]? {
        guard let ask = PatternAsk(lower, journal: journal) else { return nil }
        let model = journal.patterns
        let report = model?.report
        switch ask {
        case .link(let habitID, let other):
            return link(habitID, other, text: text, report: report, journal: journal)
        case .leadsTo(let habitID):
            return leadsTo(habitID, text: text, report: report, journal: journal)
        case .changed(let span, let words):
            return changed(span, words: words, text: text, model: model, journal: journal)
        }
    }

    static func link(
        _ habitID: String, _ other: PatternAsk.Other, text: String, report: InsightsReport?, journal: JournalModel
    ) -> [CoachBlock] {
        let nodes = other.nodes
        let found = (report?.patterns(for: habitID) ?? []).filter { p in
            let far = p.link.source == .habit(habitID) ? p.link.target : p.link.source
            return nodes.contains(far)
        }
        if !found.isEmpty { return found.map { CoachBlock(.pattern(.finding(id: $0.id))) } }
        let kinds = other.descriptionKinds
        let described = (report?.descriptions(for: habitID) ?? []).filter { kinds.contains($0.kind) }
        if !described.isEmpty { return described.map { CoachBlock(.pattern(.description($0.text))) } }
        let name = journal.habit(habitID)?.name.lowercased() ?? ""
        return nothing("Patterns has nothing on \(name) and \(other.words(journal)) yet.", text: text)
    }

    /// Findings into the habit first, then the share of its entries carrying each trigger, as the engine words them.
    static func leadsTo(_ habitID: String, text: String, report: InsightsReport?, journal: JournalModel) -> [CoachBlock] {
        let found = (report?.patterns(for: habitID) ?? []).filter { p in
            !p.link.directed || p.link.target == .habit(habitID)
        }
        let shares = (report?.descriptions(for: habitID) ?? []).filter {
            if case .triggerShare = $0.kind { true } else { false }
        }
        let blocks =
            found.map { CoachBlock(.pattern(.finding(id: $0.id))) }
            + shares.prefix(Self.sharesShown).map { CoachBlock(.pattern(.description($0.text))) }
        if !blocks.isEmpty { return blocks }
        let name = journal.habit(habitID)?.name.lowercased() ?? ""
        return nothing("Nothing in your journal shows what comes with \(name) yet.", text: text)
    }

    static let sharesShown = 3
    static let changesShown = 3

    /// The changes whose start falls in `span` (every change when nil), newest first, and the dates marked in it
    /// with each habit's four weeks before and after.
    static func changed(
        _ span: ClosedRange<DayKey>?, words: String?, text: String, model: PatternsModel?, journal: JournalModel
    ) -> [CoachBlock] {
        let chapters = model?.report?.changes ?? []
        var blocks: [CoachBlock] = []
        let picked = chapters.indices.dropFirst().reversed().filter { span?.contains(chapters[$0].start) ?? true }
        for c in picked.prefix(Self.changesShown) {
            let chapter = chapters[c]
            var lines = [ChapterWords.boundary(chapter, journal: journal) + "."]
            for level in chapter.levels.prefix(ChaptersView.linesPerChapter) {
                let before = chapters[c - 1].levels.first { $0.series == level.series }?.value
                if let line = ChapterWords.line(level, before: before, journal: journal) { lines.append(line) }
            }
            blocks.append(CoachBlock(.text(lines.joined(separator: "\n"))))
        }
        let markers = (model?.markers ?? []).filter { m in m.dayKey.map { span?.contains($0) ?? true } ?? false }
        if let model, !markers.isEmpty {
            let days = model.input(journal).journal
            for marker in markers.sorted(by: { $0.day > $1.day }).prefix(Self.changesShown) {
                guard let day = marker.dayKey else { continue }
                var lines = ["\(marker.name), \(ChapterWords.date(day, journal: journal))"]
                let about = journal.activeHabits.filter { marker.habitID == nil || marker.habitID == $0.id }
                for habit in about {
                    let compared = Chapters.compare(habit.id, around: day, journal: days, today: journal.today)
                    if let line = compared.line { lines.append("\(habit.name): \(line)") }
                }
                blocks.append(CoachBlock(.text(lines.joined(separator: "\n"))))
            }
        }
        guard !blocks.isEmpty else {
            return nothing(words.map { "Patterns shows no change \($0)." } ?? "Patterns shows no change yet.", text: text)
        }
        return blocks + [CoachBlock(.link(label: "Patterns", target: .route(.patterns(habitID: nil)), button: false))]
    }

    /// The plain line, then "This takes about 30 seconds" with Go. The offer's message id is filled in when Go is
    /// tapped (`lookDeeper`), since the phone tier never sees it.
    static func nothing(_ line: String, text: String) -> [CoachBlock] {
        [CoachBlock(.text(line)), CoachBlock(.pattern(.lookOffer(question: text, messageID: "")))]
    }
}

/// A pattern question in one of its closed shapes, with its habit resolved to exactly one of the person's.
enum PatternAsk: Equatable {
    /// What the habit is asked about: another habit, or a measure.
    enum Other: Equatable {
        case habit(String)
        case measure(String, [LinkNode])

        var nodes: [LinkNode] {
            switch self {
            case .habit(let id): [.habit(id)]
            case .measure(_, let nodes): nodes
            }
        }

        /// Descriptions that answer the same question without a test.
        var descriptionKinds: [Description.Kind] {
            if nodes.contains(.training) { return [.sessionDays] }
            if nodes.contains(.load) { return [.busyEvenings] }
            return []
        }

        @MainActor func words(_ journal: JournalModel) -> String {
            switch self {
            case .habit(let id): journal.habit(id)?.name.lowercased() ?? ""
            case .measure(let word, _): word
            }
        }
    }

    case link(habitID: String, other: Other)
    case leadsTo(habitID: String)
    /// `words`: "in October", "since July"; nil for any time.
    case changed(span: ClosedRange<DayKey>?, words: String?)

    static let linkShapes = [
        #"^(?:does|do|can|will|is|are) (.+?) (?:affect|affects|affecting|change|changes|impact|impacts|influence|influences|go with|come with|linked to|connected to|related to) (?:my |the |how i |how much i |how well i )?(.+)$"#,
        #"^(?:is|are) (.+?) (?:linked|connected|related) (?:to|with) (?:my |the )?(.+)$"#,
    ]
    static let leadShapes = [
        #"^what (?:leads to|lead to|triggers|sets off|comes with|goes with|comes before|is behind|makes me) (?:my )?(?:late |evening |morning |night )?(.+)$"#,
        #"^what (?:are|is) (?:my )?(?:triggers|trigger) (?:for|to) (?:my )?(.+)$"#,
    ]
    static let changedShape =
        #"^(?:what(?:'s| has| have)? changed|did anything change|has anything changed|any changes)(?: (in|since|during) (.+))?$"#

    @MainActor init?(_ lower: String, journal: JournalModel) {
        let said = lower.replacingOccurrences(of: "\u{2019}", with: "'")
        if let m = Self.match(said, Self.changedShape) {
            guard m.count < 2 || !m[0].isEmpty else {
                self = .changed(span: nil, words: nil)
                return
            }
            guard m.count == 2, let span = Self.span(m[1], since: m[0] == "since", today: journal.today) else { return nil }
            self = .changed(span: span, words: "\(m[0]) \(Self.capitalisedMonths(m[1]))")
            return
        }
        for shape in Self.leadShapes {
            guard let m = Self.match(said, shape), let id = Self.habit(m[0], journal) else { continue }
            self = .leadsTo(habitID: id)
            return
        }
        for shape in Self.linkShapes {
            guard let m = Self.match(said, shape), m.count == 2 else { continue }
            if let id = Self.habit(m[0], journal), let other = Self.other(m[1], besides: id, journal) {
                self = .link(habitID: id, other: other)
                return
            }
            if let id = Self.habit(m[1], journal), let other = Self.other(m[0], besides: id, journal) {
                self = .link(habitID: id, other: other)
                return
            }
        }
        return nil
    }

    /// The capture groups of a whole match; nil when the shape does not match. A group that took part in no match
    /// reads as "".
    static func match(_ text: String, _ shape: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: shape) else { return nil }
        let whole = NSRange(text.startIndex..., in: text)
        guard let m = regex.firstMatch(in: text, range: whole) else { return nil }
        return (1..<m.numberOfRanges).map { i in Range(m.range(at: i), in: text).map { String(text[$0]) } ?? "" }
    }

    // MARK: Names

    /// The one habit the words name, by name, other name or a form of it ("vape" for Vaping); nil for none or two.
    @MainActor static func habit(_ words: String, _ journal: JournalModel) -> String? {
        let said = words.split { !$0.isLetter && $0 != "'" }.map(String.init).filter { !fillers.contains($0) }
        guard !said.isEmpty else { return nil }
        let phrase = said.joined(separator: " ")
        let named = journal.activeHabits.filter { habit in
            let names = ([habit.name] + (habit.aliases ?? [])).map { $0.lowercased() }
            return names.contains { name in
                if phrase == name || phrase == name + "s" { return true }
                let parts = name.split(separator: " ").map(String.init)
                if parts.count > 1 { return phrase.contains(name) }
                return said.contains { stem($0) == stem(name) }
            }
        }
        return named.count == 1 ? named[0].id : nil
    }

    @MainActor static func other(_ words: String, besides habitID: String, _ journal: JournalModel) -> Other? {
        if let id = habit(words, journal), id != habitID { return .habit(id) }
        let said = Set(words.split { !$0.isLetter }.map { String($0) })
        let measures = Self.measures.filter { !said.isDisjoint(with: $0.words) }
        guard measures.count == 1, let measure = measures.first else { return nil }
        return .measure(measure.name, measure.nodes)
    }

    static let fillers: Set<String> = ["my", "the", "a", "much", "more", "less", "late", "evening", "morning", "night", "i", "me"]

    /// What the person may ask a habit about, by the words they use for it.
    static let measures: [(name: String, words: Set<String>, nodes: [LinkNode])] = [
        ("sleep", ["sleep", "sleeping", "slept"], [.sleepAmount, .sleepTiming]),
        ("bedtime", ["bedtime"], [.sleepTiming]),
        ("mood", ["mood", "feel", "feeling", "feelings", "happiness"], [.moodPleasantness]),
        ("energy", ["energy", "tired", "tiredness"], [.moodEnergy]),
        ("weight", ["weight", "weigh"], [.weightTrend]),
        ("training", ["training", "train", "sessions", "session", "workouts", "workout", "gym", "exercise"], [.training]),
        ("steps", ["steps", "walking"], [.movement]),
        ("urges", ["urges", "urge", "cravings", "craving"], [.urge]),
        ("caffeine", ["caffeine"], [.caffeine]),
        ("alcohol", ["alcohol", "drinking"], [.alcohol]),
        ("eating", ["eating", "food", "calories", "meals", "eat"], [.eatingEnergy, .eatingTiming]),
        ("busy days", ["busy", "work", "calendar", "meetings"], [.load]),
        ("recovery", ["recovery", "hrv"], [.recovery]),
    ]

    /// "vaping", "vapes" and "vape" read alike.
    static func stem(_ word: String) -> String {
        var w = word.lowercased()
        for suffix in ["ing", "es", "s", "e"] where w.count > suffix.count + 2 && w.hasSuffix(suffix) {
            w.removeLast(suffix.count)
            break
        }
        return w
    }

    // MARK: When

    static let monthNames = [
        "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november",
        "december",
    ]

    /// "october" is the latest October that has begun; "october 2025" that one; "since" runs on to today.
    static func span(_ words: String, since: Bool, today: DayKey) -> ClosedRange<DayKey>? {
        let parts = words.split(separator: " ").map(String.init)
        guard let first = parts.first else { return nil }
        if parts.count == 1, let year = Int(first), (2000...today.year).contains(year) {
            let start = DayKey(year: year, month: 1, day: 1)!
            return start...(since ? today : min(today, DayKey(year: year, month: 12, day: 31)!))
        }
        guard let index = monthNames.firstIndex(where: { $0 == first || ($0.hasPrefix(first) && first.count >= 3) }),
            parts.count <= 2
        else { return nil }
        let month = index + 1
        var year = month <= today.month ? today.year : today.year - 1
        if parts.count == 2 {
            guard let said = Int(parts[1]), (2000...today.year).contains(said) else { return nil }
            year = said
        }
        let start = DayKey(year: year, month: month, day: 1)!
        guard start <= today else { return nil }
        let next: DayKey
        if month == 12 { next = DayKey(year: year + 1, month: 1, day: 1)! } else { next = DayKey(year: year, month: month + 1, day: 1)! }
        return start...(since ? today : min(today, next.adding(days: -1)))
    }

    static func capitalisedMonths(_ words: String) -> String {
        words.split(separator: " ").map { part in
            let w = String(part)
            guard let month = monthNames.first(where: { $0 == w || ($0.hasPrefix(w) && w.count >= 3) }) else { return w }
            return month.prefix(1).uppercased() + month.dropFirst()
        }.joined(separator: " ")
    }
}
