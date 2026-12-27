import Engine
import Kit
import Store
import SwiftUI

/// An exercise over the sessions that logged sets of it: with a weight the strength estimate, with none the most reps in a
/// set, for a hold the longest.
struct LiftHistory: Identifiable {
    enum Measure { case load, reps, hold }
    struct Point: Identifiable {
        let id: String
        let day: DayKey
        let value: Double
        /// "12 × 16 kg", "14 reps", "45 s".
        let best: String
    }

    let variant: String
    let name: String
    let measure: Measure
    /// Oldest first.
    let points: [Point]
    var id: String { variant }

    var best: Point? { points.max { $0.value < $1.value } }

    /// Every exercise of sets, the one done most recently first.
    static func all(_ logs: [SessionLog], days: DayModel, today: DayKey, pounds: Bool, name: (String) -> String) -> [LiftHistory] {
        var sets: [String: [(log: String, day: DayKey, sets: [SetLog])]] = [:]
        for log in logs.filter({ $0.outcome != .skipped }).sorted(by: { ($0.loggedAtMs ?? 0) < ($1.loggedAtMs ?? 0) }) {
            let steps = log.served?.spec.steps ?? []
            for (variant, rows) in Dictionary(grouping: log.results.filter { steps.indices.contains($0.step) }, by: { steps[$0.step].variant }) {
                sets[variant, default: []].append((log.id, doneDay(log, days: days, today: today), rows))
            }
        }
        return sets.map { variant, sessions in
            let every = sessions.flatMap(\.sets)
            let measure: Measure = every.contains { ($0.kg ?? 0) > 0 && ($0.reps ?? 0) > 0 } ? .load : every.contains { $0.reps != nil } ? .reps : .hold
            let points = sessions.compactMap { s -> Point? in
                let ranked = s.sets.compactMap { set -> (Double, String)? in
                    switch measure {
                    case .load:
                        guard let kg = set.kg, let reps = set.reps, let e = estimatedMax(kg: kg, reps: reps) else { return nil }
                        return (e, "\(reps) × \(SessionWords.load(kg, pounds: pounds))")
                    case .reps: return set.reps.map { (Double($0), "\($0) reps") }
                    case .hold: return set.seconds.map { (Double($0), SessionWords.length($0)) }
                    }
                }
                return ranked.max { $0.0 < $1.0 }.map { Point(id: s.log, day: s.day, value: $0.0, best: $0.1) }
            }
            return LiftHistory(variant: variant, name: name(variant), measure: measure, points: points)
        }
        .filter { !$0.points.isEmpty }
        .sorted { $0.points.last!.day != $1.points.last!.day ? $0.points.last!.day > $1.points.last!.day : $0.name < $1.name }
    }
}

extension JournalModel {
    func lifts(_ logs: [SessionLog]) -> [LiftHistory] {
        LiftHistory.all(logs, days: days, today: today, pounds: sessionPerson.inPounds, name: variantName(in: logs))
    }
}

/// Every exercise ever logged, each to its own page.
struct LiftsScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var all: [SessionLog]?

    var body: some View {
        let lifts = journal.lifts(all ?? journal.sessionLogs)
        Page("Your lifts", back: { navigator.back() }) {
            if lifts.isEmpty { Text("No lifts yet").type(TypeScale.displayL).padding(.top, Space.l) }
            VStack(spacing: Space.xs) {
                ForEach(lifts) { lift in
                    Button { navigator.open(.lift(lift.variant)) } label: {
                        HStack(spacing: Space.m) {
                            ExerciseFigure(figure: Fig.id(forMove: lift.variant), animate: false).frame(width: 56, height: 56)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(lift.name).type(TypeScale.rowTitle).multilineTextAlignment(.leading)
                                Text("\(lift.points.last!.best) \u{00B7} \(journal.dayWords(lift.points.last!.day))").type(TypeScale.body, .muted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            if lift.points.count > 1 { MiniLine(values: lift.points.suffix(12).map(\.value)).frame(width: 72) }
                            Chevron()
                        }
                        .padding(Space.m).card(.tile)
                    }
                    .buttonStyle(SkinPress(.linkRow))
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, Space.l)
        }
        .task { all = await journal.everySessionLog() }
    }
}

/// One exercise: each session's best set on a chart over a range, the best ringed, and every session listed.
struct LiftScreen: View {
    let variant: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look
    @State private var all: [SessionLog]?
    @State private var range = Range.quarter
    @State private var shown = 12

    enum Range: CaseIterable {
        case quarter, half, year, all
        var words: String {
            switch self {
            case .quarter: "3 months"
            case .half: "6 months"
            case .year: "1 year"
            case .all: "All"
            }
        }
        var days: Int? {
            switch self {
            case .quarter: 92
            case .half: 183
            case .year: 365
            case .all: nil
            }
        }
    }

    var body: some View {
        let lift = journal.lifts(all ?? journal.sessionLogs).first { $0.variant == variant }
        Page("Your lifts", back: { navigator.back() }) {
            if let lift {
                let from = range.days.map { journal.today.adding(days: -$0) }
                let points = lift.points.filter { p in from.map { p.day >= $0 } ?? true }
                VStack(alignment: .leading, spacing: Space.l) {
                    HStack(spacing: Space.m) {
                        Text(lift.name).type(TypeScale.displayL).accessibilityAddTraits(.isHeader).frame(maxWidth: .infinity, alignment: .leading)
                        ExerciseFigure(figure: Fig.id(forMove: variant)).frame(width: 96, height: 96)
                    }
                    Segments("Range", Range.allCases.map { .init($0, $0.words) }, selected: range) { range = $0 }
                    chart(lift, points)
                    VStack(alignment: .leading, spacing: 0) {
                        GroupLabel(lift.points.count == 1 ? "1 session" : "\(lift.points.count) sessions")
                        ForEach(lift.points.reversed().prefix(shown)) { p in
                            LinkRow(p.best, lead: journal.dayWords(p.day), value: p.id == lift.best?.id && lift.points.count > 1 ? "Best" : nil) {
                                navigator.open(.sessionLog(id: p.id))
                            }
                        }
                        if lift.points.count > shown { QuietButton("Earlier sessions") { shown += 12 }.padding(.top, Space.s) }
                    }
                }
                .padding(.top, Space.l)
            } else {
                Text("Nothing logged yet").type(TypeScale.displayL).padding(.top, Space.l)
            }
        }
        .task { all = await journal.everySessionLog() }
    }

    @ViewBuilder private func chart(_ lift: LiftHistory, _ points: [LiftHistory.Point]) -> some View {
        let best = points.max { $0.value < $1.value }
        VStack(alignment: .leading, spacing: Space.s) {
            Text(lift.measure == .load ? "Estimated strength" : lift.measure == .reps ? "Most reps in a set" : "Longest hold").type(TypeScale.bodyS, .muted)
            if let best, let last = points.last {
                AdaptiveRow {
                    Text(words(last.value, lift.measure)).type(TrainType.numeralM)
                    Spacer(minLength: 0)
                    if best.id != last.id { Text("Best \(words(best.value, lift.measure))").type(TypeScale.label, .muted) }
                }
            }
            if points.count > 1 { LiftChart(points: points, best: best?.id).frame(height: 180) } else {
                Text("Fewer than two sessions in the last \(range.words).").type(TypeScale.body, .muted)
            }
            if points.count > 1, let first = points.first, let last = points.last {
                HStack {
                    Text(journal.chartDay(first.day)).type(TypeScale.monoS, .muted)
                    Spacer()
                    Text(journal.chartDay(last.day)).type(TypeScale.monoS, .muted)
                }
            }
        }
        .padding(Space.m).frame(maxWidth: .infinity, alignment: .leading).card(.tile)
        .accessibilityElement(children: .combine)
    }

    private func words(_ value: Double, _ measure: LiftHistory.Measure) -> String {
        switch measure {
        case .load: journal.loadWords((value * 2).rounded() / 2)
        case .reps: "\(Int(value)) reps"
        case .hold: SessionWords.length(Int(value))
        }
    }
}

/// Points by their day, joined, the best ringed.
private struct LiftChart: View {
    let points: [LiftHistory.Point]
    let best: String?
    @Environment(\.look) private var look

    var body: some View {
        Canvas { ctx, size in
            let first = points[0].day, span = Double(max(first.days(to: points.last!.day), 1)), inset = 10.0
            let lo = points.map(\.value).min()!, hi = max(points.map(\.value).max()!, lo + 1)
            let at = { (p: LiftHistory.Point) in
                CGPoint(
                    x: inset + (size.width - 2 * inset) * Double(first.days(to: p.day)) / span,
                    y: inset + (size.height - 2 * inset) * (1 - (p.value - lo) / (hi - lo)))
            }
            let ink = look.hue(.work).fill.color
            for i in 0..<4 {
                let y = inset + (size.height - 2 * inset) * Double(i) / 3
                ctx.stroke(Path { $0.addLines([CGPoint(x: 0, y: y), CGPoint(x: size.width, y: y)]) }, with: .color(look.palette.line.color), lineWidth: 1)
            }
            ctx.stroke(Path { $0.addLines(points.map(at)) }, with: .color(ink), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            for p in points {
                let c = at(p)
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - 3.5, y: c.y - 3.5, width: 7, height: 7)), with: .color(ink))
                if p.id == best {
                    ctx.stroke(Path(ellipseIn: CGRect(x: c.x - 8, y: c.y - 8, width: 16, height: 16)), with: .color(look.train.leaf.ink.color), lineWidth: 2.5)
                }
            }
        }
        .accessibilityHidden(true)
    }
}
