import Foundation
import Observation

/// A value worked out from observable state: made on the first read after anything `work` read has changed, then held.
/// Its readers redraw when an input changes and at no other time.
///
/// `work` runs under observation, so an input needs no wiring. Observation cannot see the clock, so a value that
/// depends on it names the moment it stops being true, and a read past that moment makes it again whether or not
/// anything redrew.
@MainActor @Observable final class Derived<Value> {
    @ObservationIgnored private let clock: (() -> Date)?
    @ObservationIgnored private let work: @MainActor (Date) -> (value: Value, until: Date)
    @ObservationIgnored private var held: (value: Value, from: Date, until: Date)?
    private var changes = 0

    init(_ work: @escaping @MainActor () -> Value) {
        clock = nil
        self.work = { _ in (work(), .distantFuture) }
    }

    init(clock: @escaping () -> Date, _ work: @escaping @MainActor (Date) -> (value: Value, until: Date)) {
        self.clock = clock
        self.work = work
    }

    var value: Value {
        _ = changes
        let now = clock?() ?? .distantPast
        if let held, clock == nil || (held.from <= now && now < held.until) { return held.value }
        let made = withObservationTracking { work(now) } onChange: { [weak self] in
            // Every input is main-actor state. This runs before the input's new value is stored, so it only lets go.
            MainActor.assumeIsolated { self?.drop() }
        }
        held = (made.value, now, made.until)
        return made.value
    }

    private func drop() {
        guard held != nil else { return }
        held = nil
        changes += 1
    }
}

/// Calls `read` now and again after anything it read has changed, once for each burst of changes, until it returns
/// false; `act` follows each call, unobserved.
///
/// Observation reports one change twice to a reader of both a value and a `Derived` made from it, so code that simply
/// followed each report again would double its runs with every change.
@MainActor func follow(
    settle: Duration = .zero, _ read: @escaping @MainActor () -> Bool, then act: @escaping @MainActor () -> Void = {}
) {
    let report = Report()
    let going = withObservationTracking(read) {
        Task { @MainActor in
            guard !report.taken else { return }
            report.taken = true
            if settle > .zero { try? await Task.sleep(for: settle) }
            follow(settle: settle, read, then: act)
        }
    }
    if going { act() }
}

@MainActor private final class Report { var taken = false }

/// Values made on first asking and held by key, inside a `Derived` that throws the lot away when an input changes.
@MainActor final class Memo<Key: Hashable, Value> {
    private let work: @MainActor (Key) -> Value
    private var held: [Key: Value] = [:]

    init(_ work: @escaping @MainActor (Key) -> Value) { self.work = work }

    subscript(key: Key) -> Value {
        if let value = held[key] { return value }
        let value = work(key)
        held[key] = value
        return value
    }
}
