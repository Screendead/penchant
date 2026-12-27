import Engine
import Foundation
import Store
import SwiftUI

/// "Race last time": the last run of this session laid beside the one under way, step by step. Each step starts where this
/// one's did, so one that ran long last time does not push later ones out of line. Read from Health and held for the session.
@MainActor @Observable final class LastTimeRun {
    static let key = "train.raceLastTime"
    static let shared = LastTimeRun()
    static var on: Bool { UserDefaults.standard.bool(forKey: key) }

    struct Read: Equatable {
        /// Last time's rate at this point of the step.
        let bpm: Int?
        /// Seconds this step began sooner than last time's; negative is behind.
        let ahead: Int?

        /// "142 now, 151 last time", "38 s ahead of last time".
        func words(now: Int?) -> String? {
            let heart = now.flatMap { n in bpm.map { "\(n) now, \($0) last time" } }
            let pace = ahead.map { a -> String in
                if abs(a) < 2 { return "Level with last time" }
                return "\(abs(a) < 60 ? "\(abs(a)) s" : playerClock(Double(abs(a)))) \(a > 0 ? "ahead of" : "behind") last time"
            }
            let said = [heart, pace].compactMap(\.self)
            return said.isEmpty ? nil : said.joined(separator: " \u{00B7} ")
        }
    }

    /// A step's or a rest's place in a session, told apart by how often it has come round.
    private struct Place: Hashable {
        let step: Int
        let rest: Bool
        let nth: Int
    }

    private var run: String?
    private var stretches: [Place: (from: Int, to: Int)] = [:]
    private var line: [HeartPoint] = []

    private static func places(_ marks: [StepMark]) -> [Place] {
        var seen: [Place: Int] = [:]
        return marks.map { m in
            let key = Place(step: m.step, rest: m.rest, nth: 0)
            seen[key, default: 0] += 1
            return Place(step: m.step, rest: m.rest, nth: seen[key]!)
        }
    }

    /// The newest finished session of the same title, else of the same kind and as many steps.
    static func last(_ plan: SessionPlan, in logs: [SessionLog]) -> SessionLog? {
        let done = logs.filter { $0.outcome == .done && $0.startedAtMs != nil && !$0.timeline.isEmpty }
            .sorted { ($0.loggedAtMs ?? 0) > ($1.loggedAtMs ?? 0) }
        let steps = PlayerSteps.of(plan).count
        return done.first { $0.served?.spec.title == plan.title }
            ?? done.first { $0.served?.spec.kind == plan.kind && $0.served.map { PlayerSteps.of(planFromSnapshot($0)).count } == steps }
    }

    func load(_ session: SessionRun, _ journal: JournalModel) async {
        guard Self.on, run != session.id else { return }
        (run, stretches, line) = (session.id, [:], [])
        guard let log = Self.last(session.plan, in: journal.sessionLogs), let ms = log.startedAtMs, let end = log.loggedAt else { return }
        let start = Date(timeIntervalSince1970: Double(ms) / 1000), length = Int(end.timeIntervalSince(start))
        for (i, place) in Self.places(log.timeline).enumerated() {
            stretches[place] = (log.timeline[i].atSec, i + 1 < log.timeline.count ? log.timeline[i + 1].atSec : length)
        }
        let read = await journal.healthHeart?(start, end, 10) ?? []
        if run == session.id { line = read }
    }

    func read(_ session: SessionRun, at now: Date) -> Read? {
        guard Self.on, run == session.id, let place = Self.places(session.marks).last, let mark = session.marks.last, let then = stretches[place]
        else { return nil }
        let at = then.from + Int(now.timeIntervalSince(session.startedAt)) - mark.atSec
        let near = at < then.to ? line.min { abs($0.sec - at) < abs($1.sec - at) } : nil
        return Read(bpm: near.flatMap { abs($0.sec - at) <= 15 ? $0.bpm : nil }, ahead: mark.atSec == 0 ? nil : then.from - mark.atSec)
    }

    /// Last time's line on this session's clock.
    func line(_ session: SessionRun, to now: Date) -> [HeartPoint] {
        guard Self.on, run == session.id, !line.isEmpty else { return [] }
        let end = Int(now.timeIntervalSince(session.startedAt))
        return zip(Self.places(session.marks), session.marks.indices).flatMap { place, i -> [HeartPoint] in
            guard let then = stretches[place] else { return [] }
            let from = session.marks[i].atSec, to = i + 1 < session.marks.count ? session.marks[i + 1].atSec : end
            return line.filter { $0.sec >= then.from && $0.sec < then.to }.map { HeartPoint(sec: $0.sec - then.from + from, bpm: $0.bpm) }
                .filter { $0.sec < to }
        }
    }
}
