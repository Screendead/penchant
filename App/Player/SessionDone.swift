import Engine
import Kit
import Store
import SwiftUI

/// A session just over, celebrated once: its ring closes with a throw of paper, the figures count up, then what it was the
/// best of, and each new medal takes the window.
struct SessionDone: View {
    enum Log { case saving, unsaved, saved }

    let run: SessionRun
    let state: Log
    let finish: (_ save: Bool) -> Void
    /// To the questions about it.
    let next: () -> Void
    @Environment(\.look) private var look
    @Environment(JournalModel.self) private var journal
    @Environment(ConversationModel.self) private var conversation
    @Environment(CoachCenter.self) private var coach
    @Environment(Navigator.self) private var navigator
    @State private var began: Date?
    @State private var landed = false
    @State private var every: [SessionLog]?
    @State private var km: Double?
    @State private var earned: [CoachState.MedalAward] = []
    @State private var showing: CoachState.MedalAward?

    /// Ring, then burst, then the counts, in seconds.
    private static let ring = 0.6, burst = 1.6, countsFrom = 1.0, counts = 0.9
    /// Between looks in Health, which has the workout a little after the log is saved.
    private static let looks = [0, 4, 6, 10, 15, 25]

    private var log: SessionLog? {
        journal.sessionLogs.first { $0.id == run.id } ?? run.log(outcome: run.outcome, at: journal.clock(), zone: journal.timeZone)
    }

    var body: some View {
        if state == .unsaved {
            FlowPage(
                "Not saved", eyebrow: run.plan.title, primary: FlowAction("Try again") { finish(true) },
                secondary: FlowAction("Discard", ink: .danger) { finish(false) })
        } else if let log {
            TimelineView(.animation(paused: landed || began == nil)) { time in
                let t = look.reduceMotion || landed ? 10 : began.map { time.date.timeIntervalSince($0) } ?? 0
                ZStack {
                    page(log, SessionFacts(log, pounds: run.inPounds), t)
                    PaperBurst(t: (t - Self.ring) / Self.burst, count: run.outcome == .done ? 44 : 18)
                }
            }
            .overlay { if let medal = showing { AwardMoment(id: medal.id, detail: medal.detail, done: another).transition(.opacity) } }
            .animation(look.change(), value: showing?.id)
            .task(id: state) { if state == .saved { await celebrate() } }
            .task(id: state) { if state == .saved { await look(for: log) } }
        }
    }

    private func celebrate() async {
        began = Date()
        async let kept: Void = RecordKeeper.keep(journal, conversation)
        try? await Task.sleep(for: .seconds(look.reduceMotion ? 0 : Self.ring))
        guard !Task.isCancelled else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        try? await Task.sleep(for: .seconds(look.reduceMotion ? 0 : Self.burst))
        landed = true
        await kept
        let logs = await journal.everySessionLog()
        every = logs
        guard let log, !Task.isCancelled else { return }
        for _ in 0..<20 where journal.coachState.medals.isEmpty { try? await Task.sleep(for: .milliseconds(100)) }
        earned = medals(of: log, in: journal.coachState, logs: logs)
        waiting = earned
        another()
    }

    @State private var waiting: [CoachState.MedalAward] = []

    private func another() { showing = waiting.isEmpty ? nil : waiting.removeFirst() }

    private func look(for log: SessionLog) async {
        guard [.walk, .easy, .intervals].contains(run.plan.kind) else { return }
        for wait in Self.looks where km == nil {
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            km = workout(of: log, in: await journal.healthWorkouts?(journal.days.start(of: journal.today)) ?? [])?.km
        }
    }

    private func ease(_ t: Double, _ from: Double, _ length: Double) -> Double { 1 - pow(1 - min(1, max(0, (t - from) / length)), 3) }

    private func page(_ log: SessionLog, _ facts: SessionFacts, _ t: Double) -> some View {
        let ring = ease(t, 0, Self.ring), counts = ease(t, Self.countsFrom, Self.counts), minutes = facts.minutes ?? facts.plannedMinutes
        let asks = coach.consent.given ? "Tell your coach how it went" : "Say how it went"
        return FlowPage(
            facts.headline, eyebrow: "\(journal.dayWords(journal.today)) \u{00B7} \(facts.title)",
            primary: FlowAction(asks, enabled: state == .saved, action: next),
            secondary: FlowAction("Later", enabled: state == .saved) {
                SessionDebrief.passOver(log.id, journal)
                navigator.endFlow()
            }
        ) {
            VStack(alignment: .leading, spacing: Space.l) {
                ZStack {
                    SessionRing(face: .clock(facts.share * ring), hue: look.train.leaf)
                    VStack(spacing: 0) {
                        if !facts.early {
                            Image(systemName: "checkmark").font(.system(size: 34, weight: .black)).foregroundStyle(look.train.leaf.ink.color)
                                .scaleEffect(0.6 + 0.4 * ring).opacity(max(0, (ring - 0.6) / 0.4))
                        }
                        HStack(alignment: .firstTextBaseline, spacing: Space.xxs) {
                            Text("\(Int((Double(minutes) * counts).rounded()))").type(TrainType.numeralL).monospacedDigit()
                            Text("min").type(TypeScale.bodyL, .muted)
                        }
                    }
                }
                .frame(height: 208).frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(minutes) minutes")
                AdaptiveRow(spacing: Space.s) {
                    if facts.sets > 0 { tile("\(Int((Double(facts.sets) * counts).rounded()))", facts.sets == 1 ? "set" : "sets") }
                    if facts.kg > 0 {
                        let moved = run.inPounds ? facts.kg / kgPerPound : facts.kg
                        tile(journal.number((moved * counts).rounded()), run.inPounds ? "lb lifted" : "kg lifted")
                    }
                    if let km { tile(journal.number((km * counts * 10).rounded() / 10), "kilometres") }
                }
                .fixedSize(horizontal: false, vertical: true)
                if let heart = log.heart {
                    AdaptiveRow(spacing: Space.s) {
                        tile("\(Int((60 + Double(heart.avgBpm - 60) * counts).rounded()))", "bpm average", zone(heart.avgBpm))
                        tile("\(Int((60 + Double(heart.maxBpm - 60) * counts).rounded()))", "bpm peak", zone(heart.maxBpm))
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                if facts.early {
                    Text(facts.endedAtLimit ? "It ended at the session’s heart-rate limit. Everything before that counts."
                        : "You stopped before the end. What you did counts.").type(TypeScale.bodyL)
                }
                ForEach(earned.prefix(2), id: \.id) { medal in
                    HStack(spacing: Space.m) {
                        MedalGlyph(face: MedalFace(id: medal.id), size: 60)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("New medal").type(TrainType.eyebrow, .accent).textCase(.uppercase)
                            Text(medalRule(medal.id)?.title ?? medal.id).type(TypeScale.rowTitle)
                            Text(medal.detail ?? medalRule(medal.id)?.rule ?? "").type(TypeScale.bodyS, .muted)
                        }
                    }
                    .padding(Space.m).frame(maxWidth: .infinity, alignment: .leading).card(.tile)
                    .accessibilityElement(children: .combine)
                }
                bests(log)
            }
        }
    }

    @ViewBuilder private func bests(_ log: SessionLog) -> some View {
        let held = Set(earned.map(\.id).filter { $0.hasPrefix("pb-") }.map { String($0.dropFirst(3)) })
        let all = every ?? journal.sessionLogs
        let bests = sessionBests(log, all, name: journal.variantName(in: all + [log]), pounds: run.inPounds)
            .filter { $0.variant.map { !held.contains($0) } ?? true }.prefix(3)
        if !bests.isEmpty {
            VStack(alignment: .leading, spacing: Space.s) {
                ForEach(bests) { best in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(best.title).type(TypeScale.rowTitle)
                        Text(best.detail).type(TypeScale.body, .muted)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(Space.m).frame(maxWidth: .infinity, alignment: .leading).card(.tile)
        }
    }

    private func zone(_ bpm: Int) -> TrainHue? { run.hrMax.map { look.hue(zone: heartZone(bpm, of: $0)) } }

    private func tile(_ value: String, _ unit: String, _ hue: TrainHue? = nil) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).type(TrainType.numeralM, hue: hue?.ink.color ?? look.color(.text)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
            Text(unit).type(TypeScale.bodyS, .muted)
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(.tile)
        .accessibilityElement(children: .combine)
    }
}
