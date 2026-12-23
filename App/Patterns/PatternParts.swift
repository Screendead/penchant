import CoachPhone
import Engine
import Foundation
import Store

/// What a talk turn sends on round 0 for the coach's pattern abilities (`docs/architecture/server.md`, `patterns1`):
/// marked dates, the kept report's findings and descriptions, and saved letters, each row by an id the coach names
/// back. Empty parts are left out, so the server offers nothing that would name one.
@MainActor enum PatternParts {
    /// The server shows no description longer than this.
    static let longestDescription = 300

    static func all(_ journal: JournalModel) async -> [String: AttachedPart] {
        guard let model = journal.patterns else { return [:] }
        // The pages load these on open; a turn may come first.
        await model.loadRecords()
        if model.letters.isEmpty { model.loadLetters(journal) }
        let report = model.report ?? journal.deviceFile(.insightsReport)?.read().flatMap(KeptReport.decode)
        let names = PatternsModel.names(journal)
        let built: [(String, AttachedPart?)] = [
            ("markers", markers(model.markers)),
            ("findings", findings(report, names: names)),
            ("descriptions", descriptions(report, names: names)),
            ("letters", letters(model.letters, days: journal.days)),
            ("moments", moments(model.lastWeekBuilt, today: journal.today)),
        ]
        var out: [String: AttachedPart] = [:]
        for (name, part) in built { if let part { out[name] = part } }
        return out
    }

    static func markers(_ markers: [DateMarker]) -> AttachedPart? {
        guard !markers.isEmpty else { return nil }
        let rows = markers.map { m in
            WireValue.object(["id": .string(m.id), "day": .string(m.day), "name": .string(m.name)])
        }
        return AttachedPart(.habits, .array(rows), count: counted(rows.count, "marked date", "marked dates"))
    }

    static func findings(_ report: InsightsReport?, names: [String: String]) -> AttachedPart? {
        guard let patterns = report?.patterns, !patterns.isEmpty else { return nil }
        let rows = patterns.map { p in
            let sentence = PatternWords.sentence(p.link) { names[$0] ?? "" }
            let text = sentence + " " + PatternWords.strength(p.link)
            return WireValue.object(["id": .string(p.id), "text": .string(text)])
        }
        return AttachedPart(.findings, .array(rows), count: counted(rows.count, "pattern", "patterns"))
    }

    /// Each under Habits, and also under whatever area its words come from: a tag's name needs Notes, a mood word
    /// Mood, a meal's name Food, session days Training and busy evenings the calendar.
    static func descriptions(_ report: InsightsReport?, names: [String: String]) -> AttachedPart? {
        var rows: [WireValue] = []
        var areas: [Set<CoachArea>] = []
        for d in report?.descriptions ?? [] {
            let name = names[d.habitID] ?? ""
            let text = name.isEmpty ? d.text : "\(name). \(d.text)"
            // Counted as the server counts, in UTF-16 units.
            guard text.utf16.count <= longestDescription else { continue }
            rows.append(.object(["id": .string("d\(rows.count + 1)"), "text": .string(text)]))
            areas.append(quotes(d.kind))
        }
        guard !rows.isEmpty else { return nil }
        let gate = AttachedPart.RowGate(areas: areas, one: "description", many: "descriptions")
        return AttachedPart(.habits, .array(rows), count: counted(rows.count, gate.one, gate.many), rows: gate)
    }

    static func quotes(_ kind: Description.Kind) -> Set<CoachArea> {
        switch kind {
        case .triggerShare: [.notes]
        case .moodWord: [.mood]
        case .mealKind: [.food]
        case .sessionDays: [.training]
        case .busyEvenings: [.calendar]
        case .busiestWeekday, .busiestHour, .withHabit: []
        }
    }

    static func letters(_ letters: [SavedLetter], days: DayModel) -> AttachedPart? {
        guard !letters.isEmpty else { return nil }
        func day(_ ms: Int64) -> String { days.day(containing: Date(timeIntervalSince1970: Double(ms) / 1000)).text }
        let rows = letters.map { l in
            WireValue.object(["id": .string(l.id), "from": .string(day(l.fromMs)), "to": .string(day(l.toMs))])
        }
        return AttachedPart(.habits, .array(rows), count: counted(rows.count, "letter", "letters"))
    }

    /// The last four week cards, as Look back lists them, and the year's in its season.
    static func moments(_ last: DayKey?, today: DayKey) -> AttachedPart? {
        var rows = (0..<4).compactMap { n in last?.adding(days: -7 * n).text }.map {
            WireValue.object(["id": .string("w\($0)"), "kind": .string("week card"), "ref": .string($0)])
        }
        if let year = Year.inSeason(today) {
            rows.append(.object(["id": .string("y\(year)"), "kind": .string("year card"), "ref": .string("\(year)")]))
        }
        return rows.isEmpty ? nil : AttachedPart(.habits, .array(rows), count: counted(rows.count, "week or year card", "week and year cards"))
    }

    static func counted(_ n: Int, _ one: String, _ many: String) -> String { "\(n) \(n == 1 ? one : many)" }
}
