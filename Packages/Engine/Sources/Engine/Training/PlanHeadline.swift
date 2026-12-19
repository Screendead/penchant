import Foundation
import Store

/// The plan's header: the only producer of "Week n of m", the goal and the next test date, for the plan page, the
/// coach's brief, the session Need and the widget.
public struct PlanHeadline: Equatable, Sendable {
    public var week: Int
    public var of: Int
    public var line: String
    public init(week: Int, of: Int, line: String) {
        self.week = week
        self.of = of
        self.line = line
    }
}

public func planHeadline(profile: TrainingProfile, state: CoachState, logs: [SessionLog], now: Date, days: DayModel)
    -> PlanHeadline?
{
    nil
}
