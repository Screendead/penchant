import Foundation

/// What the Lock Screen player shows, pushed by the app as the run changes. Countdowns are end times, so the
/// Lock Screen counts without the app running.
public struct SessionActivityState: Codable, Hashable, Sendable {
    public var title: String
    public var step: String
    public var stepIndex: Int32
    public var steps: Int32
    /// When the current step's countdown ends, milliseconds since 1970; nil for a step with no clock.
    public var endsAtMs: Int64?
    public var paused: Bool
    /// While paused, what the step's clock stands at.
    public var secondsLeft: Int32?
    public var bpm: Int32?
    /// The step's set, reps and load, or what a rest is before.
    public var detail: String?
    public var next: String?

    public init(
        title: String, step: String, stepIndex: Int32, steps: Int32, endsAtMs: Int64? = nil, paused: Bool = false,
        secondsLeft: Int32? = nil, bpm: Int32? = nil, detail: String? = nil, next: String? = nil
    ) {
        self.title = title
        self.step = step
        self.stepIndex = stepIndex
        self.steps = steps
        self.endsAtMs = endsAtMs
        self.paused = paused
        self.secondsLeft = secondsLeft
        self.bpm = bpm
        self.detail = detail
        self.next = next
    }
}
