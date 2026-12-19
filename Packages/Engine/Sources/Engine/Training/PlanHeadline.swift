import Foundation
import Store

/// The plan's header: the only producer of "Week n of m", the goal and the next test date, for the plan page, the
/// coach's brief, the session Need and the widget.
public struct PlanHeadline: Equatable, Sendable {
    /// Counted from the person's start, never the programme's week: day one is week 1.
    public var week: Int
    /// 0 once the table's sixteen weeks are behind and its last four repeat.
    public var of: Int
    /// What the plan is doing now: "Easy walks now, running from week 3", a block's phase.
    public var line: String
    /// "Week 3 of 12", or "Week 20" once the table repeats.
    public var title: String
    /// The programme week the person entered at, when their level put them past week 1.
    public var enteredAt: Int?
    /// What the plan builds to: the block's goal, else what the table's last week reaches in the person's activity.
    public var reaches: String?
    /// The block's next re-test on or after today.
    public var nextTest: DayKey?
    /// The table's week the replay is on, whoever wrote this week's sessions.
    public var programmeWeek: Int

    public init(
        week: Int, of: Int, line: String, title: String? = nil, enteredAt: Int? = nil, reaches: String? = nil,
        nextTest: DayKey? = nil, programmeWeek: Int? = nil
    ) {
        self.week = week
        self.of = of
        self.line = line
        self.title = title ?? (of > 0 ? "Week \(week) of \(of)" : "Week \(week)")
        self.enteredAt = enteredAt
        self.reaches = reaches
        self.nextTest = nextTest
        self.programmeWeek = programmeWeek ?? week
    }
}

/// Nil until the person has chosen where to start. While the coach runs the plan and its block holds today, the
/// block's week, goal and next re-test; otherwise the table's.
public func planHeadline(profile: TrainingProfile, state: CoachState, logs: [SessionLog], now: Date, days: DayModel)
    -> PlanHeadline?
{
    guard let start = profile.startWeek.map(Int.init) else { return nil }
    let today = days.day(containing: now)
    let programmeWeek = trainState(profile: profile, logs: logs, now: now, days: days).week

    if state.runsPlan, let block = state.block, let begin = DayKey(parsing: block.start) {
        let offset = begin.days(to: today)
        let length = Int(block.weeks)
        if offset >= 0 && offset < length * 7 {
            let week = offset / 7 + 1
            let next = block.retests.compactMap { DayKey(parsing: $0.day) }.filter { !($0 < today) }.min()
            return PlanHeadline(
                week: week, of: length, line: phase(of: block, week: week) ?? block.goal, reaches: block.goal,
                nextTest: next, programmeWeek: programmeWeek)
        }
    }

    let last = programmeWeeks()
    let week = max(programmeWeek - start + 1, 1)
    let of = programmeWeek > last ? 0 : last - start + 1
    return PlanHeadline(
        week: week, of: of, line: tableLine(programmeWeek, start: start, cardio: profile.cardio),
        enteredAt: start > 1 ? start : nil,
        reaches: of > 0 ? "4×4 \(intervalWord(profile.cardio)) intervals by week \(of)" : nil,
        programmeWeek: programmeWeek)
}

private func phase(of block: CoachState.TrainingBlock, week: Int) -> String? {
    var end = 0
    for p in block.phases {
        end += Int(p.weeks)
        if week <= end { return p.name }
    }
    return nil
}

/// Weeks 1 to 4 are walking whatever the chosen activity (evidence.md §3.2); from week 5 the cardio is played in it.
private func tableLine(_ week: Int, start: Int, cardio: CardioActivity) -> String {
    switch programmeStage(week) {
    case .salman1, .salman2, .salman3, .salman4:
        let words = week <= 2 ? "Easy walks now" : "Brisk walks now"
        guard cardio != .walking else { return words }
        return "\(words), \(activityWord(cardio)) from week \(6 - start)"
    case .base: return "Easy base in \(activityWord(cardio))"
    case .build: return week > programmeWeeks() ? "Keeping it up" : "Building"
    case .lighter: return "A lighter week"
    }
}

private func activityWord(_ c: CardioActivity) -> String {
    switch c {
    case .walking: "walking"
    case .running: "running"
    case .cycling: "cycling"
    case .elliptical: "the elliptical"
    case .rowing: "rowing"
    case .stairs: "stairs"
    }
}

private func intervalWord(_ c: CardioActivity) -> String {
    switch c {
    case .walking: "walking"
    case .running: "running"
    case .cycling: "cycling"
    case .elliptical: "elliptical"
    case .rowing: "rowing"
    case .stairs: "stair"
    }
}
