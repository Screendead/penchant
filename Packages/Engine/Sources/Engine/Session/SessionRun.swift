import Foundation
import Store
import Wire

/// A change to a running session, from the player, the Watch, the Live Activity, an intent or the coach.
public enum SessionOp: Equatable, Sendable {
    case pause, resume, next
    case setDone(SetLog)
    case decide(BreachVerdict, restSeconds: Int?)
    /// A heart-rate reading from the Watch or a strap.
    case heart(bpm: Int)
}

/// A session in progress as pure state: the plan served, where the person is, and what they have done. Every
/// countdown is kept as an end time, so a run read back from its device file resumes by the wall clock.
public struct SessionRun: Equatable, Sendable {
    public let id: String
    public let ref: SessionRef?
    public let plan: SessionPlan
    public let startedAt: Date
    public var step = 0
    public var pausedAt: Date?
    public var sets: [SetLog] = []
    public var marks: [StepMark] = []
    public var breaches: [BreachRecord] = []

    public init(id: String, ref: SessionRef?, plan: SessionPlan, startedAt: Date) {
        self.id = id
        self.ref = ref
        self.plan = plan
        self.startedAt = startedAt
    }

    public mutating func apply(_ op: SessionOp, at now: Date) {}

    /// What the Watch and the Live Activity show now.
    public func cue(at now: Date) -> TrainCue? { nil }

    /// The log `session.end` saves.
    public func log(outcome: SessionOutcome, at now: Date, zone: TimeZone) -> SessionLog? { nil }
}
