import Foundation
import Store

/// Why a plan may not be saved. `code` is master's (`plan_check.dart`, `functions/coach_talk.js`), pinned by
/// `functions/coach_talk_fixture.json`'s `mealPlanAsks`; the buying-level and budget codes are cut with their feature.
public struct MealPlanRefusal: Equatable, Sendable {
    public var code: String
    public var hint: String?

    public init(code: String, hint: String? = nil) {
        self.code = code
        self.hint = hint
    }
}

/// What the checks need beyond the plan.
public struct PlanCheckInput: Sendable {
    public var now: Date
    public var zone: TimeZone
    /// The planner's own targets; in a household each member's, by uid, from their shared summary.
    public var targets: [String: MealTargets] = [:]
    public var avoidAnswered = false
    public var household: ShelfHome?
    public var children: [(id: String, child: Dependent)] = []
    /// By uid: a dairy-free adult's meals refuse milk words.
    public var milkFree: Set<String> = []
    public var extras: MealExtras?
    public var ladder: LadderGate = .closed

    public init(now: Date, zone: TimeZone) {
        self.now = now
        self.zone = zone
    }
}

/// The device's half of the plan checks; the server runs the same over the same fixture and is never relaxed to
/// these alone. The first failing check wins, in master's order. Runs before every save of a plan, by the coach or
/// by hand, and says nothing unless one fails.
public enum PlanCheck {
    /// The port is not written: until it is, every plan is refused, so nothing unchecked can be saved.
    public static let notPorted = "not_checked"

    public static func refusal(_ plan: MealPlan, _ input: PlanCheckInput) -> MealPlanRefusal? {
        MealPlanRefusal(code: notPorted)
    }

    /// Words for every code; no known code falls through to a generic line.
    public static func words(_ refusal: MealPlanRefusal, childName: (String) -> String?) -> String? { nil }
}
