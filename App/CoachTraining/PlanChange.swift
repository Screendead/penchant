import Actions
import CoachPhone
import Engine
import Foundation
import Store

/// What a reply changed in the plan, for the one week its card shows: the sessions it touched and their lines as they
/// were. A line counts as changed only while the plan still reads as the change left it, so an Undo clears its mark.
struct PlanChange: Codable, Equatable, Sendable {
    struct Line: Codable, Equatable, Sendable {
        let variant: String
        /// The step as the change left it; nil when the change took the step out.
        let now: String?
        /// What stood there: another exercise, or another dose of this one. Both nil: a step added.
        var wasName: String?
        var wasDose: String?
    }

    struct Session: Codable, Equatable, Sendable {
        let day: String
        let title: String
        var lines: [Line] = []
        var wasDay: String?
        /// Taken out of that day, not moved within the week.
        var gone = false
        var added = false
    }

    var sessions: [Session]
    /// The other weeks the reply changed: in just this way, or otherwise.
    var same = 0
    var other = 0

    typealias Planned = (day: DayKey, spec: SessionSpec)

    /// The sessions ahead in the week from `start`, logged ones left out.
    @MainActor static func ahead(_ start: DayKey, _ journal: JournalModel) -> [Planned] {
        let end = start.adding(days: 7)
        let logged = Set(journal.sessionLogs.map { "\($0.plannedFor) \($0.served?.spec.title ?? "")" })
        return WeekCard.planned(start, journal).filter {
            $0.day >= max(start, journal.today) && $0.day < end && !logged.contains("\($0.day.text) \($0.spec.title)")
        }
    }

    /// The session actions that change what was done, not what is planned.
    static let onLog: Set<String> = [
        "session.logWithoutPlayer", "session.fixSet", "session.deleteLog", "session.feedback", "session.morningCheck",
    ]

    /// The Mondays an action touches, and the days it names; no days when it writes the whole week.
    static func touched(_ action: ProposedAction, today: DayKey) -> (weeks: [DayKey], days: Set<DayKey>?)? {
        if action.tool == PlanSetWeek.id.rawValue {
            return action.input["weekStart"]?.string.flatMap(DayKey.init(parsing:)).map { ([$0], nil) }
        }
        guard action.tool.hasPrefix("session."), !onLog.contains(action.tool) else { return nil }
        let named = [action.input["session"]?.string.map { String($0.prefix(10)) }, action.input["to"]?.string, action.input["day"]?.string]
        let days = named.compactMap { $0.flatMap(DayKey.init(parsing:)) } + (action.tool == SessionDoToday.id.rawValue ? [today] : [])
        return days.isEmpty ? nil : (days.map(\.monday), Set(days))
    }

    @MainActor static func between(_ old: [Planned], _ new: [Planned], days: Set<DayKey>? = nil, journal: JournalModel) -> [Session] {
        let named = { (p: Planned) in days?.contains(p.day) ?? true }
        var was = old.filter(named)
        var out: [Session] = []
        var unmatched: [Planned] = []
        for p in new.filter(named) {
            guard let at = was.firstIndex(where: { $0.day == p.day && $0.spec.title == p.spec.title }) else {
                unmatched.append(p)
                continue
            }
            let lines = lines(was.remove(at: at).spec.steps, p.spec.steps, journal: journal)
            if !lines.isEmpty { out.append(Session(day: p.day.text, title: p.spec.title, lines: lines)) }
        }
        for p in unmatched {
            if let at = was.firstIndex(where: { $0.spec.title == p.spec.title }) {
                let from = was.remove(at: at)
                out.append(
                    Session(
                        day: p.day.text, title: p.spec.title, lines: lines(from.spec.steps, p.spec.steps, journal: journal), wasDay: from.day.text))
            } else {
                out.append(Session(day: p.day.text, title: p.spec.title, added: true))
            }
        }
        out += was.map { Session(day: $0.day.text, title: $0.spec.title, gone: true) }
        return out.sorted { $0.day < $1.day }
    }

    /// The steps that differ. An exercise with no partner of its own takes the place of one that went.
    @MainActor private static func lines(_ old: [StepSpec], _ new: [StepSpec], journal: JournalModel) -> [Line] {
        var was = old.filter { $0.variant != "warm-up" }
        var out: [Line] = []
        var unmatched: [StepSpec] = []
        for x in new where x.variant != "warm-up" {
            guard let at = was.firstIndex(where: { $0.variant == x.variant }) else {
                unmatched.append(x)
                continue
            }
            let (then, now) = (StepWords.dose(was.remove(at: at), journal: journal), StepWords.dose(x, journal: journal))
            if then != now { out.append(Line(variant: x.variant, now: now, wasDose: then)) }
        }
        for x in unmatched {
            let went = was.isEmpty ? nil : was.removeFirst()
            out.append(Line(variant: x.variant, now: StepWords.dose(x, journal: journal), wasName: went.map(StepWords.name)))
        }
        return out + was.map { Line(variant: $0.variant, now: nil, wasName: StepWords.name($0)) }
    }

    /// The first week touched as the card shows it, the later ones counted.
    static func card(_ weeks: [(start: DayKey, sessions: [Session])]) -> (start: DayKey, change: PlanChange)? {
        let changed = weeks.filter { !$0.sessions.isEmpty }.sorted { $0.start < $1.start }
        guard let first = changed.first else { return nil }
        let undated = { (s: Session) in Session(day: "", title: s.title, lines: s.lines, gone: s.gone, added: s.added) }
        let shown = first.sessions.map(undated)
        let same = changed.dropFirst().filter { $0.sessions.map(undated).allSatisfy(shown.contains) }.count
        return (first.start, PlanChange(sessions: first.sessions, same: same, other: changed.count - 1 - same))
    }

    /// Under the week: what the reply did to the ones after it.
    var later: String? {
        let n = same + other
        let words = other == 0 ? "Same in" : "Changes in"
        return n == 0 ? nil : n == 1 ? "\(words) the next week" : "\(words) the next \(n) weeks"
    }
}
