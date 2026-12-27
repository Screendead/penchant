import Actions
import Engine
import Foundation
import Kit
import Store
import SwiftUI

/// A saved session's heart rate over time from Health, shaded by warm-up, work and rest with each step's range, and marked
/// where a limit broke. Nothing without readings.
struct SessionHeartGraph: View {
    let log: SessionLog
    @Environment(JournalModel.self) private var journal
    @State private var line: [HeartPoint] = []

    /// Seconds a point stands for.
    private static let every = 10

    var body: some View {
        let end = log.loggedAt.flatMap { to in log.startedAtMs.map { to.timeIntervalSince1970 - Double($0) / 1000 } } ?? 0
        Group {
            if line.count > 1, let most = journal.sessionPerson.hrMax {
                VStack(alignment: .leading, spacing: Space.s) {
                    GroupLabel("Heart rate")
                    HeartChart(line: line, most: most, spans: spans(most, end), stop: stop, end: end, flags: flags).frame(height: 190)
                    HStack {
                        Text("0:00").type(TypeScale.monoS, .muted)
                        Spacer()
                        Text(playerClock(end)).type(TypeScale.monoS, .muted)
                    }
                    HStack(spacing: Space.s) {
                        ForEach(StepPhase.allCases.filter { p in spans(most, end).contains { $0.phase == p } }, id: \.self) { phase in PhaseKey(phase: phase) }
                    }
                }
                .padding(.top, Space.xl)
                .accessibilityElement(children: .combine)
            }
        }
        .task(id: log.id) {
            guard let ms = log.startedAtMs, let to = log.loggedAt else { return }
            line = await journal.healthHeart?(Date(timeIntervalSince1970: Double(ms) / 1000), to, Self.every) ?? []
        }
    }

    private struct PhaseKey: View {
        let phase: StepPhase
        @Environment(\.look) private var look
        var body: some View {
            HStack(spacing: Space.xxs) {
                look.dot.fill(look.hue(phase).fill.color).frame(width: 10, height: 10)
                Text(phase == .rest ? "Rest" : phase.word).type(TypeScale.bodyS, .muted)
            }
        }
    }

    private var plan: SessionPlan? { log.served.map(planFromSnapshot) }

    private var stop: Double? {
        let person = journal.sessionPerson
        return plan.flatMap { plan in person.hrMax.flatMap { Bounds.stopBpm(plan, hrMax: $0, pregnant: person.pregnant, hrMeds: person.hrMeds) } }
            .map(Double.init)
    }

    private func spans(_ most: Int, _ end: Double) -> [HeartSpan] {
        guard let plan else { return [] }
        let steps = Dictionary(PlayerSteps.of(plan).filter { $0.kind != .rest }.map { ($0.specStep, $0) }) { a, _ in a }
        let marks = log.timeline.sorted { $0.atSec < $1.atSec }
        return marks.enumerated().compactMap { i, m in
            // A list cut off at its limit has no known last stretch.
            if i + 1 == marks.count, marks.count >= StepMark.maxPerLog { return nil }
            let step = steps[m.step], range = m.rest ? nil : step.flatMap { hr($0.block, most) }
            return HeartSpan(
                from: Double(m.atSec), to: i + 1 < marks.count ? Double(marks[i + 1].atSec) : end, phase: m.rest ? .rest : step?.phase ?? .work,
                low: range?.low, high: range?.high)
        }
    }

    private func hr(_ b: Block, _ most: Int) -> BoundRange? {
        if let r = b.bounds?.hr { return BoundRange(low: r.low.map { $0 * Double(most) / 100 }, high: r.high.map { $0 * Double(most) / 100 }) }
        return b.target.type == .hrPctMax ? BoundRange(low: b.target.low * Double(most), high: b.target.high * Double(most)) : nil
    }

    /// Where each step a limit broke in began: the log keeps no time for the breach itself.
    private var flags: [Double] {
        log.breaches.filter { $0.kind.isHeart }.compactMap { b in
            guard let i = log.timeline.firstIndex(where: { $0.step == b.step && !$0.rest }) else { return nil }
            let from = log.timeline[i].atSec, to = log.timeline.indices.contains(i + 1) ? log.timeline[i + 1].atSec : .max
            return line.filter { $0.sec >= from && $0.sec <= to }.min { abs(Double($0.bpm) - b.value) < abs(Double($1.bpm) - b.value) }.map { Double($0.sec) }
        }
    }
}

/// Gives a session of the last two days that has no heart rate the one Health recorded, whichever app recorded it: matched
/// to its workout by day, length and the mark Penchant's Watch app leaves, each minute held against the step it fell in.
@MainActor enum SessionHeartFill {
    private static var tried: [String: Date] = [:]
    private static let again: TimeInterval = 600

    static func attach(_ journal: JournalModel) {
        Task { [weak journal] in
            await journal?.recordsLoaded()
            follow(settle: .seconds(2)) { [weak journal] in
                guard let journal else { return false }
                _ = due(journal).map(\.id)
                return true
            } then: { [weak journal] in
                guard let journal else { return }
                Task { await fill(journal) }
            }
        }
    }

    static func due(_ journal: JournalModel) -> [SessionLog] {
        let since = journal.today.adding(days: -2).text
        return journal.sessionLogs.filter { $0.heart == nil && $0.outcome != .skipped && !$0.isSnack && $0.plannedFor >= since }
    }

    /// Also at each return to the app: Health has a workout a little after its session.
    static func fill(_ journal: JournalModel) async {
        guard journal.trainingProfile != nil, let hrMax = journal.sessionPerson.hrMax else { return }
        let now = journal.clock()
        for log in due(journal) where tried[log.id].map({ now.timeIntervalSince($0) > again }) ?? true {
            tried[log.id] = now
            guard let plan = log.served.map(planFromSnapshot), let day = DayKey(parsing: log.plannedFor) else { continue }
            let from = journal.days.start(of: day), to = journal.days.start(of: day.adding(days: 1))
            let found = await journal.healthWorkouts?(from).filter { $0.start < to } ?? []
            guard let span = match(found, log, planned: plan.minutes) else { continue }
            let minutes = await journal.healthHeart?(span.start, span.end, 60) ?? []
            guard let heart = heart(minutes, plan, hrMax: hrMax, length: span.end.timeIntervalSince(span.start)) else { continue }
            var input = SessionFillHeart.Input(
                logID: log.id, minutes: Int64(heart.minutes), avgBpm: Int64(heart.avgBpm), maxBpm: Int64(heart.maxBpm))
            (input.below, input.within, input.above) = (Int64(heart.below), Int64(heart.within), Int64(heart.above))
            _ = try? await journal.runner.run(SessionFillHeart.self, input, ctx: journal.context(via: .sheet), confirmed: true)
        }
    }

    /// One Penchant's Watch app saved for this session wins, then one of its own with no session named, then any; the nearest
    /// the plan's length. It started by half an hour after the log was saved and ran five minutes.
    static func match(_ workouts: [HealthWorkout], _ log: SessionLog, planned: Int) -> HealthWorkout? {
        let ids = [log.ref, log.sessionKey, "\(log.plannedFor)_\(log.sessionKey)"].compactMap(\.self)
        func rank(_ w: HealthWorkout) -> Int? {
            if let s = w.session, !s.isEmpty { return ids.contains(s) ? 2 : nil }
            return w.own ? 1 : 0
        }
        let minutes = { (w: HealthWorkout) in Int(w.end.timeIntervalSince(w.start) / 60) }
        return workouts.filter { w in
            minutes(w) >= 5 && rank(w) != nil && (log.loggedAt.map { w.start <= $0.addingTimeInterval(1800) } ?? true)
        }
        .min { a, b in (-rank(a)!, abs(minutes(a) - planned)) < (-rank(b)!, abs(minutes(b) - planned)) }
    }

    /// Minutes against the plan's timed steps, read as starting with the workout; past the first step with no length nobody
    /// knows where the person was.
    static func heart(_ minutes: [HeartPoint], _ plan: SessionPlan, hrMax: Int, length: TimeInterval) -> SessionHeart? {
        guard !minutes.isEmpty else { return nil }
        let blocks = plan.warmup + plan.groups.flatMap { g in (0..<g.iterations).flatMap { _ in g.blocks } } + plan.cooldown
        var spans: [(to: Int, range: ClosedRange<Double>?)] = [], at = 0
        for b in blocks {
            guard let s = b.seconds else { break }
            at += s
            spans.append((at, b.target.type == .hrPctMax ? (b.target.low * Double(hrMax)).rounded()...(b.target.high * Double(hrMax)).rounded() : nil))
        }
        var (below, within, above) = (0, 0, 0)
        for m in minutes {
            guard let range = spans.first(where: { m.sec < $0.to })?.range else { continue }
            if Double(m.bpm) < range.lowerBound { below += 1 } else if Double(m.bpm) > range.upperBound { above += 1 } else { within += 1 }
        }
        let bpm = minutes.map(\.bpm)
        return SessionHeart(
            minutes: min(max(Int((length / 60).rounded(.up)), 1), 600), avgBpm: Int((Double(bpm.reduce(0, +)) / Double(bpm.count)).rounded()),
            maxBpm: bpm.max()!, below: below, within: within, above: above)
    }
}
