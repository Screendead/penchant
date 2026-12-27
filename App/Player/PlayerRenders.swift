import Engine
import Kit
import Store
import SwiftUI

enum PlayerRenders {
    @MainActor static var cases: [RenderCase] {
        let states: [[RenderCase]] = [
            state("player-move", .strength) { run, t in pass(&run, t + 40) },
            state("player-set", .strength) { run, t in toSet(&run, t) },
            state("player-second-set", .strength) { run, t in secondSet(&run, t) },
            state("player-sets", .strength, page: .sets) { run, t in
                let at = toSet(&run, t)
                run.apply(.setDone(run.draft(run.step)!), at: at + 30)
                return at + 48
            },
            state("player-how", .strength, page: .how) { run, t in toSet(&run, t) },
            state("player-rest", .strength) { run, t in
                let at = toSet(&run, t)
                run.apply(.setDone(run.draft(run.step)!), at: at + 30)
                return pass(&run, at + 48)
            },
            state("player-paused", .strength) { run, t in
                let at = toSet(&run, t) + 5
                run.apply(.pause, at: at)
                return at
            },
            state("player-heart", .intervals) { run, t in beat(&run, from: t, to: t + 520, bpm: 152) },
            state("player-breach", .intervals) { run, t in
                run.coach = .open
                var at = beat(&run, from: t, to: t + 420, bpm: 122)
                while run.breach == nil, !run.finished { at = beat(&run, from: at, to: at + 5, bpm: 184) }
                return at + 4
            },
            state("player-done", .strength) { run, t in
                var at = toSet(&run, t)
                beat(&run, from: at, to: at + 60, bpm: 128)
                for _ in 0..<200 where !run.finished {
                    at += 40
                    if run.phase == .waiting, var set = run.draft(run.step) {
                        if set.kg != nil { set.kg! += 2 }
                        run.apply(.setDone(set), at: at)
                    } else {
                        run.apply(.next, at: at)
                    }
                }
                return at
            },
        ]
        return states.flatMap { $0 } + [
            RenderCase("player-none", seed: .switchBuild) { _ in PlayerScreen() },
            RenderCase("player-feedback", seed: .switchBuild, prepare: ProgressRenders.seed) { _ in SessionFeedbackFlow(logID: "seed-session-14") },
            RenderCase("player-morning", seed: .switchBuild) { _ in MorningCheckFlow(logID: "s-1") },
            RenderCase("player-lock", seed: .switchBuild, size: CGSize(width: 360, height: 160)) { _ in
                SessionActivityView(
                    state: .init(
                        title: "Strength A", step: "Goblet squat", stepIndex: 3, steps: 14, detail: "Set 2 of 3 \u{00B7} 8–15 reps \u{00B7} 16 kg",
                        next: "Rest"))
            },
        ]
    }

    /// One state in Paper, Neon and Terminal.
    @MainActor private static func state(
        _ name: String, _ kind: SessionKind, page: PlayerScreen.Page = .step,
        _ drive: @escaping @Sendable (inout SessionRun, Date) -> Date
    ) -> [RenderCase] {
        [
            RenderCase(name, seed: .switchBuild, prepare: { hold($0, kind, drive) }) { _ in
                screen(page)
            },
            RenderCase("\(name)-neon", seed: .switchBuild, theme: .neon, time: 0.6, prepare: { hold($0, kind, drive) }) { _ in
                screen(page)
            },
            RenderCase(
                "\(name)-terminal", seed: .switchBuild, theme: .terminal, time: 0.6, prepare: { hold($0, kind, drive) }) { _ in
                screen(page)
            },
        ]
    }

    @MainActor @ViewBuilder private static func screen(_ page: PlayerScreen.Page) -> some View {
        if host.run?.finished == true { Landed().environment(host) } else { PlayerScreen(page: page).environment(host) }
    }

    /// The render run's own host; the app's is empty in previews.
    @MainActor static let host = SessionHost()

    /// The page as it lands, its motion over.
    private struct Landed: View {
        @Environment(\.look) private var look
        var body: some View {
            SessionDone(run: PlayerRenders.host.run!, state: .saved, finish: { _ in }, next: {})
                .environment(\.look, Look(theme: look.theme, brightness: look.brightness, faces: look.faces, reduceMotion: true))
        }
    }

    @MainActor private static func hold(_ journal: JournalModel, _ kind: SessionKind, _ drive: (inout SessionRun, Date) -> Date) {
        host.hold(run(kind, endingAt: journal.clock(), drive), recorder: .watch)
    }

    /// A week's session with dumbbells and last time's sets, driven to a moment that is `now`. The Watch's pictures use it
    /// too, so neither shows a step the engine never makes.
    static func run(_ kind: SessionKind, endingAt now: Date, _ drive: (inout SessionRun, Date) -> Date) -> SessionRun {
        let weeks = (6...16).lazy.flatMap { weekSessions($0, equipment: [.dumbbells], cardio: .running) }
        guard var plan = weeks.first(where: { $0.kind == kind }) else { fatalError("no \(kind) session in the programme") }
        var last: [String: LastDone] = [:]
        for g in plan.groups.indices {
            for b in plan.groups[g].blocks.indices where plan.groups[g].blocks[b].load != nil {
                last[plan.groups[g].blocks[b].variant ?? ""] = LastDone(reps: [12, 12, 10], kg: 14)
            }
        }
        plan.why = nil
        plan.hrStop = 92
        func driven(_ start: Date) -> (run: SessionRun, end: Date) {
            var run = SessionRun(id: "render", ref: nil, plan: plan, startedAt: start, hrMax: 186, lastDone: last)
            let end = drive(&run, start)
            return (run, end)
        }
        // Driven once to learn how long it takes, then again ending now.
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        return driven(now.addingTimeInterval(-driven(start).end.timeIntervalSince(start))).run
    }

    @discardableResult private static func pass(_ run: inout SessionRun, _ at: Date) -> Date {
        run.apply(.resume, at: at)
        return at
    }

    @discardableResult private static func toSet(_ run: inout SessionRun, _ start: Date) -> Date {
        var at = start
        while run.phase != .waiting, !run.finished {
            at += 5
            pass(&run, at)
        }
        return at
    }

    static func secondSet(_ run: inout SessionRun, _ start: Date) -> Date {
        var at = toSet(&run, start) + 30
        run.apply(.setDone(run.draft(run.step)!), at: at)
        while run.phase != .waiting, !run.finished {
            at += 5
            pass(&run, at)
        }
        return at
    }

    @discardableResult static func beat(_ run: inout SessionRun, from: Date, to: Date, bpm: Int) -> Date {
        var at = from
        while at < to {
            at += 5
            run.apply(.heart(bpm: bpm + Int(at.timeIntervalSince1970) % 5), at: at)
        }
        return at
    }
}
