import Foundation
import Store
import Wire

/// What was done last time with an exercise, to start a set from.
public struct LastDone: Codable, Equatable, Sendable {
    /// The last session's sets of it, in order.
    public var reps: [Int]
    /// What each was done with.
    public var loads: [Double?]

    /// The last set's load: after one too heavy, the lighter one that went.
    public var kg: Double? { loads.compactMap(\.self).last }

    public init(reps: [Int], loads: [Double?]) {
        self.reps = reps
        self.loads = loads
    }

    public init(reps: [Int], kg: Double?) { self.init(reps: reps, loads: reps.map { _ in kg }) }
}

extension Array where Element == SessionLog {
    /// The newest session's sets of each exercise, by the exercise's menu id.
    public var lastDone: [String: LastDone] {
        var out: [String: LastDone] = [:]
        for log in sorted(by: { ($0.loggedAtMs ?? 0) > ($1.loggedAtMs ?? 0) }) {
            guard let steps = log.served?.spec.steps else { continue }
            var here: [String: LastDone] = [:]
            for set in log.results where steps.indices.contains(set.step) {
                guard let reps = set.reps else { continue }
                here[steps[set.step].variant, default: LastDone(reps: [], loads: [])].reps.append(reps)
                here[steps[set.step].variant]?.loads.append(set.kg)
            }
            out.merge(here) { newer, _ in newer }
        }
        return out
    }
}

/// The move under way inside a timed step that names several.
public struct MoveNow: Equatable, Sendable {
    public let index: Int
    public let count: Int
    public let variant: String
    public let name: String
    public let next: String?
    public let seconds: Int
    public let left: TimeInterval
}

public enum SessionWords {
    /// "8–12 reps", "10 reps each side", "As many as you can".
    public static func reps(_ reps: String?) -> String? {
        guard let reps, !reps.isEmpty else { return nil }
        if reps == "AMRAP" { return "As many as you can" }
        if reps.contains(" s") { return reps }
        return reps.hasSuffix(" each side") ? reps.dropLast(10) + " reps each side" : "\(reps) reps"
    }

    /// "16", "27.5": kilograms as stored, pounds to the half.
    public static func loadNumber(_ kg: Double, pounds: Bool) -> String {
        let value = pounds ? (kg / kgPerPound * 2).rounded() / 2 : (kg * 100).rounded() / 100
        return value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }

    /// "16 kg", "35 lb".
    public static func load(_ kg: Double, pounds: Bool) -> String { "\(loadNumber(kg, pounds: pounds)) \(pounds ? "lb" : "kg")" }

    /// "10 reps at 12.5 kg", "1 rep", "30 s".
    public static func set(_ set: SetLog, pounds: Bool) -> String {
        if let s = set.seconds { return "\(s) s" }
        let reps = set.reps ?? 0
        let count = "\(reps) \(reps == 1 ? "rep" : "reps")"
        return set.kg.map { "\(count) at \(load($0, pounds: pounds))" } ?? count
    }

    /// What each set came to, and with what: "3 × 12 at 14 kg", "12, 12, 10 at 14 kg", "4 at 20 kg, then 2 × 8 at 14 kg".
    public static func sets(_ done: [(did: String, kg: Double?)], pounds: Bool) -> String {
        var alike: [(did: [String], kg: Double?)] = []
        for set in done {
            if let last = alike.last, last.kg == set.kg { alike[alike.count - 1].did.append(set.did) } else { alike.append(([set.did], set.kg)) }
        }
        return alike.map { did, kg in
            let words = did.count > 1 && Set(did).count == 1 ? "\(did.count) × \(did[0])" : did.joined(separator: ", ")
            return kg.map { "\(words) at \(load($0, pounds: pounds))" } ?? words
        }.joined(separator: ", then ")
    }

    /// The fewest and most reps the plan asks of a set; nil where it gives no figure.
    public static func range(_ reps: String?) -> ClosedRange<Int>? {
        guard let reps, !reps.contains(" s"), let found = reps.firstMatch(of: /(\d+)(?:\s*[–-]\s*(\d+))?/),
            let low = Int(found.1)
        else { return nil }
        return low...max(low, found.2.flatMap { Int($0) } ?? low)
    }

    static func spoken(_ seconds: Int) -> String {
        let (m, s) = (seconds / 60, seconds % 60)
        if m == 0 { return s == 1 ? "1 second" : "\(s) seconds" }
        let minutes = m == 1 ? "1 minute" : "\(m) minutes"
        return s == 0 ? minutes : "\(minutes) \(s)"
    }
}

extension SessionRun {
    /// The most steps a cue carries for the Watch to follow while the phone sleeps.
    static let aheadMax = 24

    // MARK: A set as offered

    /// The set at `i` as Done writes it with nothing changed: what was entered, else this session's last set of the
    /// same step, else last time's reps held to the plan's range, with the plan's load or last time's. A set the coach
    /// has changed since the one before it is offered as the coach asks for it.
    public func draft(_ i: Int) -> SetLog? {
        guard steps.indices.contains(i), steps[i].kind == .set, let index = steps[i].stepIndex else { return nil }
        if let entered = entries[i] { return entered }
        let block = steps[i].block
        let range = SessionWords.range(block.reps)
        for j in stride(from: i - 1, through: 0, by: -1) where steps[j].stepIndex == index && confirmed.contains(j) {
            guard let before = entries[j], let done = before.reps else { continue }
            let changed = steps[j].block.kg != block.kg || steps[j].block.reps != block.reps
            guard changed else { return SetLog(step: index, reps: done, kg: before.kg) }
            return SetLog(
                step: index, reps: range.map { Swift.min(Swift.max(done, $0.lowerBound), $0.upperBound) } ?? done, kg: block.kg ?? before.kg)
        }
        let last = block.variant.flatMap { lastDone[$0] }
        let set = steps[i].set ?? 1
        let before = last.flatMap { l in l.reps.indices.contains(set - 1) ? l.reps[set - 1] : l.reps.last }
        let reps = before.map { b in range.map { Swift.min(Swift.max(b, $0.lowerBound), $0.upperBound) } ?? b } ?? range?.lowerBound ?? 10
        let kg = weighted(block) || block.kg != nil ? block.kg ?? last?.kg : nil
        // Moved to what the kit makes: a step may have been planned before the kit changed.
        return SetLog(step: index, reps: reps, kg: kg.map { nearestLoad(loadsOf(block), $0) ?? $0 })
    }

    public func weighted(_ block: Block) -> Bool { block.load != nil || !block.needs.isDisjoint(with: [.dumbbells, .kettlebell, .gym]) }

    /// What the person's kit makes for `block`, ascending; empty when it does not say.
    func loadsOf(_ block: Block) -> [Double] { block.load.flatMap { loads[$0] } ?? [] }

    /// The loads a set of `block` steps through (`setLoads`).
    public func steppable(_ block: Block, kg: Double?) -> [Double] { setLoads(loadsOf(block), kg, pounds: inPounds) }

    /// Last time's sets of the current exercise: "12, 12, 10 at 14 kg".
    public var lastTime: String? {
        guard let block = current?.block, let last = block.variant.flatMap({ lastDone[$0] }), !last.reps.isEmpty else { return nil }
        return SessionWords.sets(zip(last.reps, last.loads).map { (String($0), $1) }, pounds: inPounds)
    }

    /// "8–12 reps · 16 kg": what the plan asks of a set, its load being what Done would write.
    public func target(_ i: Int) -> String? {
        guard steps.indices.contains(i), steps[i].kind == .set else { return nil }
        let load = (steps[i].block.kg ?? draft(i)?.kg).map { SessionWords.load($0, pounds: inPounds) }
        let parts = [SessionWords.reps(steps[i].block.reps), load].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " \u{00B7} ")
    }

    // MARK: Moves

    static func moveName(_ m: BlockMove) -> String {
        menuName(m.variant) ?? m.variant.replacing("-", with: " ").capitalizedFirst
    }

    /// Each move's length as played: the last runs to the step's end.
    static func moveLengths(_ s: PlayerStep) -> [Int] {
        guard s.kind == .timed, s.block.moves.count >= 2, let total = s.seconds else { return [] }
        var from = 0
        return s.block.moves.enumerated().map { i, m in
            let to = i == s.block.moves.count - 1 ? total : Swift.min(total, from + m.seconds)
            defer { from = to }
            return to - from
        }
    }

    /// The move under way; the first through the lead-in. Nil in a step that names none.
    public func move(at now: Date) -> MoveNow? {
        guard let s = current, !finished, phase == .leadIn || phase == .running else { return nil }
        let lengths = Self.moveLengths(s)
        guard !lengths.isEmpty, let total = s.seconds else { return nil }
        let done = phase == .leadIn ? 0 : Double(total) - (remaining(at: now) ?? Double(total))
        var from = 0
        for (i, length) in lengths.enumerated() {
            let to = from + length
            if done < Double(to) || i == lengths.count - 1 {
                let m = s.block.moves[i]
                return MoveNow(
                    index: i, count: lengths.count, variant: m.variant, name: Self.moveName(m),
                    next: i + 1 < lengths.count ? Self.moveName(s.block.moves[i + 1]) : nil, seconds: length,
                    left: phase == .leadIn ? Double(length) : Swift.max(0, Double(to) - done))
            }
            from = to
        }
        return nil
    }

    // MARK: Words

    /// An exercise's name without the sets the plan adds to it.
    public static func name(_ b: Block) -> String { stepName(b) }

    /// The plan's own names carry the dose: "Goblet squat 3×12", "Steady pace · 60–70 % of max". Shown apart, in beats.
    static func stepName(_ b: Block) -> String {
        b.sets == nil ? b.name.replacing(/\s+·\s+(effort\s+)?\d+–\d+(\s?% of max)?$/, with: "") : b.name.replacing(/\s+\d+×.*$/, with: "")
    }

    /// The line over a step's name: "Round 2 of 4", "Side 1 of 2", a set's target.
    func label(_ i: Int) -> String? {
        let s = steps[i]
        let next = steps.indices.contains(i + 1) ? steps[i + 1] : nil
        let parts: [String?] =
            switch s.kind {
            case .rest: [next.map { n in Self.stepName(n.block) + (n.set.map { ", set \($0) of \(n.sets ?? $0)" } ?? "") }]
            case .set: [s.section, target(i)]
            case .timed:
                [Self.stepName(s.block).hasPrefix(s.section) ? nil : s.section, s.set.map { "Set \($0) of \(s.sets ?? $0)" },
                    s.side.map { "Side \($0) of 2" }, effort(s)]
            }
        let words = parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " \u{00B7} ")
        return words.isEmpty ? nil : words
    }

    /// How hard, where neither the step's name nor its part of the session says so.
    private func effort(_ s: PlayerStep) -> String? {
        guard s.block.target.type == .rpe else { return nil }
        let word = EffortWord(borg: Int((s.block.target.low + s.block.target.high) / 2)).rawValue
        return "\(Self.stepName(s.block)) \(s.section)".lowercased().contains(word) ? nil : word
    }

    /// What the voice says a few seconds before step `i` and as it begins.
    func spoken(_ i: Int, name: String? = nil, seconds: Int? = nil) -> (soon: String, now: String) {
        let s = steps[i]
        let what = s.kind == .rest ? "Rest" : name ?? Self.stepName(s.block)
        let set = s.set.map { "set \($0) of \(s.sets ?? $0)" }
        let length = (seconds ?? s.seconds).map(SessionWords.spoken)
        switch s.kind {
        case .set:
            let reps = SessionWords.reps(s.block.reps)?.replacing("–", with: " to ")
            let detail = [set, reps].compactMap { $0 }
            return ((["\(what) next"] + detail).joined(separator: ", "), ([what] + [set].compactMap { $0 }).joined(separator: ", "))
        case .rest:
            let detail = [length].compactMap { $0 }
            return ((["\(what) next"] + detail).joined(separator: ", "), ([what] + detail).joined(separator: ", "))
        case .timed:
            return ((["\(what) next"] + [length].compactMap { $0 }).joined(separator: ", "), what)
        }
    }

    // MARK: Ahead

    /// The steps the clock alone will move through after where the run is: the rest of a step's moves, then each rest and
    /// timed step, up to the next set, which waits for Done, or the end. `more` when they ran past `aheadMax`.
    func ahead(at now: Date) -> (steps: [TrainStep], more: Bool) {
        var out: [TrainStep] = []
        guard !finished, breach == nil, let s = current, s.kind != .set, phase != .over else { return (out, false) }
        func add(_ step: TrainStep) -> Bool {
            guard out.count < Self.aheadMax else { return false }
            out.append(step)
            return true
        }
        func moves(_ i: Int, from first: Int, lead: Int) -> Bool {
            let lengths = Self.moveLengths(steps[i])
            for m in lengths.indices where m >= first {
                let name = Self.moveName(steps[i].block.moves[m])
                let say = spoken(i, name: name, seconds: lengths[m])
                let step = TrainStep(
                    s: "\(i).\(m)", title: name, label: "\(Self.stepName(steps[i].block)) \u{00B7} \(m + 1) of \(lengths.count)",
                    secs: Int32(lengths[m]), lead: Int32(m == 0 ? lead : 0), soon: say.soon, now: say.now)
                if !add(step) { return false }
            }
            return true
        }
        if let here = move(at: now), !moves(step, from: here.index + 1, lead: 0) { return (out, true) }
        for i in steps.indices where i > step {
            let s = steps[i]
            if !Self.moveLengths(s).isEmpty {
                if !moves(i, from: 0, lead: Self.leadInSeconds) { return (out, true) }
                continue
            }
            let say = spoken(i)
            let next = TrainStep(
                s: "\(i).0", title: s.kind == .rest ? "Rest" : Self.stepName(s.block), label: label(i),
                secs: s.kind == .set ? nil : s.seconds.map { Int32($0) }, lead: s.kind == .timed ? Int32(Self.leadInSeconds) : 0,
                set: s.kind == .set ? s.set.map { Int32($0) } : nil, sets: s.kind == .set ? s.sets.map { Int32($0) } : nil,
                soon: say.soon, now: say.now)
            guard add(next) else { return (out, true) }
            if s.kind == .set { return (out, false) }
        }
        return (out, false)
    }

    // MARK: Faces

    /// What the player, the Watch and the Lock Screen show now.
    public func cue(at now: Date) -> TrainCue? {
        guard !finished, let s = current else { return nil }
        let n = ms(now)
        if let held = breach {
            let title = held.breach.kind.headline
            if let until = held.restUntil {
                return TrainCue.make(
                    n: n, title: "Rest", label: title, endsAtMs: ms(until), totalSeconds: held.seconds.map { Int32($0) },
                    next: s.kind == .rest ? "Rest" : Self.stepName(s.block), step: "breach")
            }
            let label = held.stage == .asking ? "Asking your coach" : held.verdict.map { $0.words(coolNext) } ?? "Look at your iPhone"
            return TrainCue.make(n: n, title: title, label: label, paused: true, step: "breach")
        }
        let hr = watch.bounds?.hr
        let (low, high) = (hr?.low.map { Int32($0) }, hr?.high.map { Int32($0) })
        let after = steps.indices.contains(step + 1) ? steps[step + 1] : nil
        let next = after.map { $0.kind == .rest ? "Rest" : Self.stepName($0.block) }
        if phase == .over {
            return TrainCue.make(
                n: n, title: Self.stepName(s.block), label: "Time's up", bpmLow: low, bpmHigh: high, paused: paused, step: "\(step).0")
        }
        let ahead = ahead(at: now)
        if s.kind == .set {
            return TrainCue.make(
                n: n, title: Self.stepName(s.block), label: label(step), set: s.set.map { Int32($0) }, sets: s.sets.map { Int32($0) },
                bpmLow: low, bpmHigh: high, next: next, paused: paused, step: "\(step).0", sayNow: spoken(step).now)
        }
        let move = move(at: now)
        let holds = s.boundsKind == .recovery && phase == .running && !paused && watch.judge.restHeld
        let left = move?.left ?? (phase == .leadIn ? s.seconds.map(Double.init) : remaining(at: now))
        let ends: Date? =
            if let move, phase == .running { now.addingTimeInterval(move.left) } else {
                endsAt.map { phase == .leadIn ? $0.addingTimeInterval(Double(move?.seconds ?? s.seconds ?? 0)) : $0 }
            }
        return TrainCue.make(
            n: n, title: move?.name ?? (s.kind == .rest ? "Rest" : Self.stepName(s.block)),
            label: move.map { "\(Self.stepName(s.block)) \u{00B7} \($0.index + 1) of \($0.count)" } ?? label(step),
            endsAtMs: paused ? nil : ends.map(ms), secondsLeft: paused ? left.map { Int32($0.rounded(.up)) } : nil,
            totalSeconds: (move?.seconds ?? s.seconds).map { Int32($0) }, bpmLow: s.kind == .rest ? nil : low,
            bpmHigh: s.kind == .rest ? nil : high, next: move?.next ?? next, paused: paused, step: "\(step).\(move?.index ?? 0)",
            sayNow: spoken(step, name: move?.name).now, ahead: ahead.steps, more: ahead.more,
            hold: holds ? Int32(Bounds.restExtensionSec) : nil)
    }
}

extension BreachKind {
    public var headline: String {
        switch self {
        case .hrHigh: "Heart rate above your range"
        case .hrLow: "Heart rate below your range"
        case .hrStop: "Heart rate over your limit"
        case .kgHigh: "Heavier than planned"
        case .kgLow: "Lighter than planned"
        case .repsHigh: "More reps than planned"
        case .repsLow: "Fewer reps than planned"
        }
    }
    public var isHeart: Bool { [.hrHigh, .hrLow, .hrStop].contains(self) }
}

extension BreachVerdict {
    public func words(_ cool: CoolNext) -> String {
        switch self {
        case .carryOn: "Carry on"
        case .rest: "Rest"
        case .ease: "Ease off"
        case .push: "Pick it up"
        case .skip: "Skip this exercise"
        case .cooldown:
            switch cool {
            case .cooldown: "Go to the cool-down"
            case .carryOn: "Finish the cool-down"
            case .end: "End the session"
            }
        case .end: "End the session"
        }
    }
}

extension TrainCue {
    /// Whether two cues show the same thing, so the second need not be sent.
    public func shows(sameAs other: TrainCue?) -> Bool {
        guard var other else { return false }
        other.n = n
        // An end worked out from what is left moves by the time between the two readings.
        if let a = ends, let b = other.ends, abs(a - b) < 0.5 { other.ends = a }
        return self == other
    }
}

extension String {
    fileprivate var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// One point of a session's heart-rate line.
public struct HeartPoint: Codable, Equatable, Sendable {
    /// Seconds since the session began.
    public var sec: Int
    public var bpm: Int
    public init(sec: Int, bpm: Int) { (self.sec, self.bpm) = (sec, bpm) }
}

/// A session's heart rate as it is read: the latest, the peak, and each minute against the range asked of it.
public struct HeartTally: Codable, Equatable, Sendable {
    public private(set) var now: Int?
    public private(set) var peak = 0
    public private(set) var takenAt: Date?
    private struct Minute: Codable, Equatable {
        var sum = 0
        var n = 0
        var low: Int?
        var high: Int?
        var mean: Int { Int((Double(sum) / Double(Swift.max(n, 1))).rounded()) }
    }
    private var minutes: [Int: Minute] = [:]
    /// The session so far for its line: the latest reading of every `every` seconds, by seconds since the start.
    public private(set) var line: [HeartPoint] = []
    static let every = 5
    /// The Watch's own figures at the end, which cover readings the link dropped.
    private var watchAvg: Int?
    private var watchPeak: Int?

    public init() {}

    /// Highest and lowest a person's heart gives; anything else is a misreading.
    static let real = 30...240

    public mutating func take(_ bpm: Int, at: Date, startedAt: Date, low: Int?, high: Int?) {
        guard Self.real.contains(bpm), at >= startedAt else { return }
        if takenAt.map({ at >= $0 }) ?? true {
            now = bpm
            takenAt = at
        }
        peak = Swift.max(peak, bpm)
        let sec = Int(at.timeIntervalSince(startedAt)), point = HeartPoint(sec: sec, bpm: bpm)
        if let last = line.last, last.sec / Self.every >= sec / Self.every {
            if last.sec / Self.every == sec / Self.every { line[line.count - 1] = point }
        } else {
            line.append(point)
        }
        var m = minutes[Int(at.timeIntervalSince(startedAt) / 60)] ?? Minute()
        m.sum += bpm
        m.n += 1
        m.low = low
        m.high = high
        minutes[Int(at.timeIntervalSince(startedAt) / 60)] = m
    }

    public mutating func ended(avg: Int?, peak: Int?) {
        watchAvg = avg.flatMap { Self.real.contains($0) ? $0 : nil }
        watchPeak = peak.flatMap { Self.real.contains($0) ? $0 : nil }
    }

    /// The latest reading, while it is fresh enough to show.
    public func reading(at date: Date) -> Int? {
        guard let now, let takenAt, date.timeIntervalSince(takenAt) < 20 else { return nil }
        return now
    }

    /// What the log keeps; nil without a minute of readings.
    public var summary: SessionHeart? {
        guard !minutes.isEmpty else {
            guard let watchAvg, let watchPeak, watchPeak >= watchAvg else { return nil }
            return SessionHeart(minutes: 1, avgBpm: watchAvg, maxBpm: watchPeak)
        }
        let total = minutes.values.reduce(0) { $0 + $1.sum }, n = minutes.values.reduce(0) { $0 + $1.n }
        var (below, within, above) = (0, 0, 0)
        for m in minutes.values where m.low != nil || m.high != nil {
            if let low = m.low, m.mean < low { below += 1 } else if let high = m.high, m.mean > high { above += 1 } else { within += 1 }
        }
        let avg = watchAvg ?? Int((Double(total) / Double(n)).rounded())
        return SessionHeart(
            minutes: Swift.min(minutes.count, 600), avgBpm: avg, maxBpm: Swift.max(watchPeak ?? 0, peak, avg), below: below,
            within: within, above: above)
    }
}
