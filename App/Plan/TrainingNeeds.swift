import Engine
import Foundation
import Store

/// What the Needs engine and Today's line read about training: today's and owed sessions with their state, from
/// the profile, the logs and the coach's weeks.
@MainActor enum TrainingNeeds {
    /// The session Need kinds whose pages are built; a kind joins the walk-through once it is here.
    static let builtKinds: Set<NeedKind> = []

    static func sessions(_ journal: JournalModel) -> [SessionFact] { [] }
    static func doneToday(_ journal: JournalModel) -> Bool { false }
    static func next(_ journal: JournalModel) -> ScheduledMoment? { nil }
}
