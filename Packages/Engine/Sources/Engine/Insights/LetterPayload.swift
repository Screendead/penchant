import Foundation
import Store

/// What a letter sends (`coach-brain.md` 5.2): the frozen `writeLetter` input, ported from
/// `lib/letter/letter_payload.dart`, with `period.months` also 12 or "thisYear". Figures are strings of ASCII digits,
/// so the server's digits check reads the same text the phone wrote. A period over the budget is trimmed from its
/// start, oldest days first, and says so (`shortened`).
public struct LetterPayload: Sendable {
    public let json: JSONObject
    public let from: DayKey
    public let to: DayKey
    public let span: LetterSpan
    public let shortened: Bool
    public let counts: LetterCounts
    /// The entry notes, day notes, follow-ups or tags it carries: those are the Notes area's.
    public let carriesNotes: Bool
    /// The period's figures as sent, for "See everything sent".
    public let habits: [(habit: String, unit: String, total: String, entries: String, days: String)]
    public let months: [(month: String, entries: Int)]

    /// A note as it is sent, its follow-up with it.
    public struct SentNote: Hashable, Sendable {
        public let day: DayKey
        /// Nil for a day's note.
        public let habit: String?
        public let text: String
        public let question: String?
        public let answer: String?
    }

    /// Every note in `json`, read back from it so the preview cannot say less than goes; in day order.
    public var sentNotes: [SentNote] {
        func notes(_ key: String, text: String) -> [SentNote] {
            (json[key]?.array ?? []).compactMap { v in
                guard let o = v.object, let day = o["date"]?.string.flatMap(DayKey.init(parsing:)) else { return nil }
                let words = o[text]?.string ?? "", follow = o["followUp"]?.object
                guard !words.isEmpty || follow != nil else { return nil }
                return SentNote(
                    day: day, habit: o["habit"]?.string, text: words, question: follow?["question"]?.string, answer: follow?["answer"]?.string)
            }
        }
        let all = notes("entries", text: "note") + notes("dayNotes", text: "text")
        return all.enumerated().sorted { ($0.element.day, $0.offset) < ($1.element.day, $1.offset) }.map(\.element)
    }

    public var isEmpty: Bool { counts.entries == 0 && counts.dayNotes == 0 }
    public var chars: Int { JSON.encode(json).count }

    /// Under the server's 200,000-character cap, measured in UTF-8 bytes, never fewer than its UTF-16 units.
    public static let budget = 190_000
    static let maxEntries = 5000
    static let maxDayNotes = 200
    static let maxName = 60
    static let maxUnit = 20
    static let maxTag = 200
    static let maxTags = 10
    static let maxTopTags = 10
    static let maxNote = 500
    static let maxDayNote = 2000
    static let maxQuestion = 140
    static let maxAnswer = 500
    static let urgeWords = ["barely", "a little", "some", "a lot", "couldn't not"]
    static let monthNames = [
        "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November",
        "December",
    ]

    /// Nil when even today alone is over the budget. `withNotes` false sends no note, follow-up or tag: Notes unticked.
    public static func build(
        span: LetterSpan, today: DayKey, habits: [Habit], entries: [Entry], dayNotes: [DayNote], days: DayModel,
        withNotes: Bool = true, budget: Int = budget
    ) -> LetterPayload? {
        let first = span.range(today: today).lowerBound
        func make(_ from: DayKey, _ shortened: Bool) -> LetterPayload {
            build(
                span: span, from: from, to: today, shortened: shortened, habits: habits, entries: entries, dayNotes: dayNotes,
                days: days, withNotes: withNotes)
        }
        let whole = make(first, false)
        if whole.chars <= budget { return whole }
        var best = make(today, true)
        if best.chars > budget { return nil }
        var tooBig = 0
        var fits = first.days(to: today)
        while fits - tooBig > 1 {
            let mid = (tooBig + fits) / 2
            let trial = make(first.adding(days: mid), true)
            if trial.chars <= budget {
                fits = mid
                best = trial
            } else {
                tooBig = mid
            }
        }
        return best
    }

    /// "2", "1.5", "0.33": a measure as the frozen payload writes it, at most two decimals, no trailing zeros.
    public static func figure(_ value: Double) -> String {
        let rounded = (value * 100).rounded() / 100
        if rounded == rounded.rounded() { return String(Int64(rounded)) }
        var s = String(format: "%.2f", rounded)
        while s.hasSuffix("0") { s.removeLast() }
        return s
    }

    private final class Tally {
        var total = 0.0
        var entries = 0
        var days: Set<DayKey> = []
        func add(_ measure: Double, _ day: DayKey) {
            total += measure
            entries += 1
            days.insert(day)
        }
        func row(_ habit: String, unit: String? = nil) -> JSONObject {
            var o = JSONObject()
            o["habit"] = .string(habit)
            if let unit { o["unit"] = .string(unit) }
            o["total"] = .string(LetterPayload.figure(total))
            o["entries"] = .string(String(entries))
            o["days"] = .string(String(days.count))
            return o
        }
    }

    private static func cut(_ s: String, _ max: Int) -> String { s.count > max ? String(s.prefix(max)) : s }

    private static func oneLine(_ s: String) -> String {
        String(String.UnicodeScalarView(s.unicodeScalars.map { isControl($0) ? " " : $0 }))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func lines(_ s: String) -> String {
        let flat = s.replacingOccurrences(of: "\r\n", with: "\n")
        return String(String.UnicodeScalarView(flat.unicodeScalars.map { $0 != "\n" && isControl($0) ? " " : $0 }))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isControl(_ c: Unicode.Scalar) -> Bool { c.value < 0x20 || (0x7F...0x9F).contains(c.value) }

    private static func tags(_ triggers: [String]) -> [String] {
        triggers.prefix(maxTags).compactMap { t in
            let label = oneLine(cut(TriggerTree.display(t), maxTag))
            return label.isEmpty ? nil : label
        }
    }

    private static func followUp(_ f: FollowUp?) -> JSONObject? {
        guard let f else { return nil }
        let question = oneLine(cut(f.question, maxQuestion))
        let answer = lines(cut(f.answer, maxAnswer))
        guard !question.isEmpty, !answer.isEmpty else { return nil }
        return JSONObject(["question": .string(question), "answer": .string(answer)])
    }

    private static func unitWord(_ habit: Habit, plural: Bool) -> String {
        let one = habit.unitLabel.map { habit.unitSingular ?? $0 } ?? habit.unit.rawValue
        let other = habit.unitLabel ?? habit.unit.rawValue + "s"
        return oneLine(cut(plural ? other : one, maxUnit))
    }

    private static func build(
        span: LetterSpan, from: DayKey, to: DayKey, shortened: Bool, habits: [Habit], entries all: [Entry],
        dayNotes: [DayNote], days: DayModel, withNotes: Bool
    ) -> LetterPayload {
        let start = days.start(of: from)
        let end = days.start(of: to.adding(days: 1))
        let byID = Dictionary(habits.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let inPeriod = all.filter { $0.createdAt.date >= start && $0.createdAt.date < end }
            .sorted { $0.createdAt.date < $1.createdAt.date }

        var entries: [JSONValue] = []
        var tally: [(String, Tally)] = []
        var units: [String: String] = [:]
        var monthly: [(String, [(String, Tally)])] = []
        var tagCounts: [String: Int] = [:]
        var entryNotes = 0
        var followUps = 0
        var leftOut = 0

        func tallied(_ list: inout [(String, Tally)], _ name: String) -> Tally {
            if let t = list.first(where: { $0.0 == name })?.1 { return t }
            let t = Tally()
            list.append((name, t))
            return t
        }

        for e in inPeriod {
            let habit = byID[e.viceID]
            let name = habit.map { oneLine(cut($0.name, maxName)) } ?? ""
            guard let habit, !e.locked, !habit.locked, !name.isEmpty, entries.count < maxEntries else {
                leftOut += 1
                continue
            }
            let at = e.createdAt.date
            let day = days.day(containing: at)
            let minutes = days.clockMinutes(of: at)
            let measure = Measure(quantity: Int(e.quantity), amount: e.amount).value
            let entryTags = withNotes ? tags(e.content.triggers) : []
            let note = withNotes ? e.content.note.map { oneLine(cut($0, maxNote)) }.flatMap { $0.isEmpty ? nil : $0 } : nil
            let follow = withNotes ? followUp(e.content.followUp) : nil
            var o = JSONObject()
            o["date"] = .string(day.text)
            o["time"] = .string(String(format: "%02d:%02d", minutes / 60, minutes % 60))
            o["habit"] = .string(name)
            o["amount"] = .string(figure(measure))
            o["unit"] = .string(unitWord(habit, plural: measure != 1))
            o["tags"] = .array(entryTags.map { .string($0) })
            if let urge = e.content.urge, (1...Int64(urgeWords.count)).contains(urge) { o["urge"] = .string(urgeWords[Int(urge) - 1]) }
            if let note { o["note"] = .string(note) }
            if let follow { o["followUp"] = .object(follow) }
            entries.append(.object(o))
            if note != nil { entryNotes += 1 }
            if follow != nil { followUps += 1 }
            for t in entryTags { tagCounts[t, default: 0] += 1 }
            tallied(&tally, name).add(measure, day)
            if units[name] == nil { units[name] = unitWord(habit, plural: true) }
            let month = "\(monthNames[day.month - 1]) \(day.year)"
            if !monthly.contains(where: { $0.0 == month }) { monthly.append((month, [])) }
            let m = monthly.firstIndex { $0.0 == month }!
            tallied(&monthly[m].1, name).add(measure, day)
        }

        var sentDayNotes: [JSONValue] = []
        if withNotes {
            let dated = dayNotes.compactMap { n -> (DayKey, DayNote)? in
                guard let day = DayKey(parsing: n.day), day >= from, day <= to else { return nil }
                return (day, n)
            }.sorted { $0.0 < $1.0 }
            for (day, note) in dated {
                let text = lines(cut(note.text, maxDayNote))
                if note.locked || text.isEmpty || sentDayNotes.count == maxDayNotes {
                    if note.locked || !text.isEmpty { leftOut += 1 }
                    continue
                }
                let noteTags = tags(note.triggers)
                var o = JSONObject()
                o["date"] = .string(day.text)
                o["text"] = .string(text)
                o["tags"] = .array(noteTags.map { .string($0) })
                if let follow = followUp(note.followUp) {
                    o["followUp"] = .object(follow)
                    followUps += 1
                }
                sentDayNotes.append(.object(o))
                for t in noteTags { tagCounts[t, default: 0] += 1 }
            }
        }

        let topTags = tagCounts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(maxTopTags)
        let monthsValue: JSONValue = {
            switch span {
            case .month: .int(1)
            case .threeMonths: .int(3)
            case .sixMonths: .int(6)
            case .year: .int(12)
            case .thisYear: .string("thisYear")
            }
        }()
        let habitRows = tally.map { $0.1.row($0.0, unit: units[$0.0]) }
        let monthRows: [JSONValue] = monthly.map { month, rows in
            .object(JSONObject(["month": .string(month), "habits": .array(rows.map { .object($0.1.row($0.0)) })]))
        }
        let figures = JSONObject([
            "habits": .array(habitRows.map { .object($0) }),
            "months": .array(monthRows),
            "notes": .object(
                JSONObject([
                    "entryNotes": .string(String(entryNotes)), "dayNotes": .string(String(sentDayNotes.count)),
                    "followUps": .string(String(followUps)),
                ])),
            "tags": .array(topTags.map { .object(JSONObject(["tag": .string($0.key), "count": .string(String($0.value))])) }),
        ])
        let json = JSONObject([
            "period": .object(
                JSONObject(["from": .string(from.text), "to": .string(to.text), "months": monthsValue, "shortened": .bool(shortened)])),
            "entries": .array(entries),
            "dayNotes": .array(sentDayNotes),
            "figures": .object(figures),
        ])
        let counts = LetterCounts(
            entries: Int64(entries.count), entryNotes: Int64(entryNotes), dayNotes: Int64(sentDayNotes.count),
            followUps: Int64(followUps), leftOut: Int64(leftOut))
        let carries = entryNotes > 0 || followUps > 0 || !sentDayNotes.isEmpty || !tagCounts.isEmpty
        return LetterPayload(
            json: json, from: from, to: to, span: span, shortened: shortened, counts: counts, carriesNotes: carries,
            habits: habitRows.map { r in
                (r["habit"]?.string ?? "", r["unit"]?.string ?? "", r["total"]?.string ?? "", r["entries"]?.string ?? "", r["days"]?.string ?? "")
            },
            months: monthly.map { ($0.0, $0.1.reduce(0) { $0 + $1.1.entries }) })
    }
}
