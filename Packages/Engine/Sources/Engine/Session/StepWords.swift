import Foundation
import Store

/// The five colours training speaks in, everywhere: a part of a session, or a heart-rate zone.
public enum StepPhase: String, Sendable, CaseIterable {
    case warmUp, work, rest, coolDown

    public var word: String {
        switch self {
        case .warmUp: "Warm-up"
        case .work: "Work"
        case .rest: "Recover"
        case .coolDown: "Cool-down"
        }
    }
}

extension PlayerStep {
    /// Its place in the session; a rest between sets and an interval's recovery are rest.
    public var phase: StepPhase {
        if place == .warmup { return .warmUp }
        if place == .cooldown { return .coolDown }
        return kind == .rest || boundsKind == .recovery ? .rest : .work
    }

    /// What it takes where a length is needed for it: a set counts 40 seconds.
    public var length: Double { Double(seconds ?? 40) }

    /// "Work · set 2 of 3", "Warm-up · move 2 of 4", "Work · round 2 of 4".
    public func eyebrow(move: MoveNow? = nil) -> String {
        let parts: [String?] = [
            phase.word, section.hasPrefix("Round") ? section.lowercased() : nil, set.map { "set \($0) of \(sets ?? $0)" },
            side.map { "side \($0) of 2" }, move.map { "move \($0.index + 1) of \($0.count)" },
        ]
        return parts.compactMap { $0 }.joined(separator: " \u{00B7} ")
    }

    /// What to do and how hard: "10 min · 114–133 bpm", "8–12 reps · Stop 2 reps short of failure".
    public func dose(hrMax: Int?) -> String? {
        let amount: String? =
            switch kind {
            case .timed: set == nil ? seconds.map(SessionWords.length) : block.reps ?? seconds.map(SessionWords.length)
            case .set: SessionWords.reps(block.reps)
            case .rest: nil
            }
        // A hold has no reps to stop short of.
        let hold = kind == .timed && set != nil && block.target.type == .rir
        let words = [amount, hold ? nil : block.target.words(hrMax: hrMax)].compactMap { $0 }.joined(separator: " \u{00B7} ")
        return words.isEmpty ? nil : words
    }
}

extension Target {
    /// "151–160 bpm", "Somewhat hard · effort 12–14 of 20", "Stop 2 reps short of failure"; nil for none.
    public func words(hrMax: Int?) -> String? {
        let range = { (a: Int, b: Int) in a == b ? "\(a)" : "\(a)–\(b)" }
        let (lo, hi) = (Int(low.rounded()), Int(high.rounded()))
        switch type {
        case .hrPctMax:
            if let hrMax {
                return "\(range(Int((low * Double(hrMax)).rounded()), Int((high * Double(hrMax)).rounded()))) bpm"
            }
            return "\(range(Int((low * 100).rounded()), Int((high * 100).rounded())))% of your top heart rate"
        case .rpe:
            return "\(borgWords(lo, hi)) \u{00B7} effort \(range(lo, hi)) of 20"
        case .rir: return "Stop \(range(lo, hi)) \(lo == 1 && hi == 1 ? "rep" : "reps") short of failure"
        case .none: return nil
        }
    }
}

extension SessionWords {
    /// "40 s", "4 min", "1 min 30 s".
    public static func length(_ seconds: Int) -> String {
        let (m, s) = (seconds / 60, seconds % 60)
        return m == 0 ? "\(s) s" : s == 0 ? "\(m) min" : "\(m) min \(s) s"
    }

    /// A cardio step's cue while its heart rate is live: the "No heart rate? Go by feel" that closes it is left off.
    public static func cueWithHeart(_ cue: String?) -> String? {
        guard let cue else { return nil }
        let kept = (cue.range(of: "No heart rate?").map { String(cue[..<$0.lowerBound]) } ?? cue).trimmingCharacters(in: .whitespaces)
        return kept.isEmpty ? nil : kept
    }
}

/// One part of a session at a glance, for the pages before it starts: its heading and what it holds, each thing once.
public struct GlancePart: Identifiable, Sendable {
    public struct Row: Identifiable, Sendable {
        public let id: Int
        public let block: Block
        public let name: String
        /// "3 × 8–12 · 16 kg", "4 min".
        public let dose: String
    }

    public let phase: StepPhase
    /// "Warm-up", "4 rounds", "Main part", "Cool-down".
    public let label: String
    public let rows: [Row]
    public var id: String { phase.rawValue }
}

extension SessionPlan {
    /// A round's easier step is its recovery.
    public func recovers(_ block: Block) -> Bool {
        guard let g = groups.first(where: { $0.blocks.contains(block) }), let i = g.blocks.firstIndex(of: block) else { return false }
        return Bounds.stepKind(session: kind, place: .main, block: block, first: i == 0) == .recovery
    }

    public func glance(pounds: Bool) -> [GlancePart] {
        func rows(_ blocks: [Block]) -> [GlancePart.Row] {
            var out: [GlancePart.Row] = []
            for b in blocks {
                let name = SessionRun.name(b)
                let amount = b.seconds.map(SessionWords.length) ?? b.reps.map { reps in b.sets.map { "\($0) × \(reps)" } ?? reps }
                let dose = [amount, b.kg.map { SessionWords.load($0, pounds: pounds) }].compactMap { $0 }.joined(separator: " \u{00B7} ")
                if out.contains(where: { $0.name == name && $0.dose == dose }) { continue }
                out.append(.init(id: out.count, block: b, name: name, dose: dose))
            }
            return out
        }
        let rounds = groups.reduce(0) { $0 + $1.iterations }
        return [
            GlancePart(phase: .warmUp, label: "Warm-up", rows: rows(warmup)),
            GlancePart(phase: .work, label: rounds > 1 ? "\(rounds) rounds" : "Main part", rows: rows(groups.flatMap(\.blocks))),
            GlancePart(phase: .coolDown, label: "Cool-down", rows: rows(cooldown)),
        ].filter { !$0.rows.isEmpty }
    }
}

/// Borg's words for a range of ratings: "Somewhat hard" for 12 to 14, "Very light to light" for 9 to 11.
private func borgWords(_ low: Int, _ high: Int) -> String {
    let words = [7: "Extremely light", 9: "Very light", 11: "Light", 13: "Somewhat hard", 15: "Hard", 17: "Very hard", 19: "Extremely hard"]
    func anchor(_ r: Int, up: Bool) -> Int {
        let c = min(max(r, 7), 19)
        return c % 2 == 1 ? c : up ? c + 1 : c - 1
    }
    let a = anchor(low, up: true), b = anchor(high, up: low >= high)
    return a >= b ? words[a]! : "\(words[a]!) to \(words[b]!.lowercased())"
}
