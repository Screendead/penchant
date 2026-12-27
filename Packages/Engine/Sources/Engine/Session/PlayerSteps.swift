import Foundation
import Store

/// One step the player walks through.
public struct PlayerStep: Equatable, Sendable {
    public enum Kind: String, Sendable { case timed, set, rest }

    public var kind: Kind
    /// For a rest, the block done just before it.
    public var block: Block
    /// "Warm-up", "Round 2 of 4", "Cool-down"; empty for the main part.
    public var section: String
    public var seconds: Int?
    public var set: Int?
    public var sets: Int?
    public var side: Int?
    /// The block's index among the served snapshot's steps, which a set names; nil past what a snapshot keeps.
    public var stepIndex: Int?
    public var slot = 0
    public var part = 0
    public var round = 1
    public var place: StepPlace = .main
    public var boundsKind: StepKind = .easy
    public var cardio = true

    /// Its place in a session, whichever plan it was made from.
    var order: [Int] { [part, round, slot, set ?? 1, side ?? 1, kind == .rest ? 1 : 0] }

    public var recordable: Bool { stepIndex != nil && (kind == .set || (kind == .timed && set != nil)) }
    /// The index a breach, a timeline mark and the coach name.
    public var specStep: Int { stepIndex ?? min(max(slot, 0), 19) }
}

public enum PlayerSteps {
    /// The timed moves of no effort: a warm-up's, a mobility session's and the stretches'. They have no low heart-rate end.
    static let mobility = [
        "breathe", "mobility", "stretch", "warm-up", "march", "arm-circles", "shoulder-rolls", "leg-swings",
        "hip-circles", "torso-twist", "side-bend", "ankle-bounces", "inchworm", "worlds-greatest-stretch", "cat-cow",
        "childs-pose", "down-dog", "hip-flexor-stretch", "hamstring-stretch", "open-book",
    ]

    static func isCardio(_ b: Block) -> Bool {
        guard b.seconds != nil else { return false }
        guard let id = b.variant ?? variantForFigure(b.figure) else { return true }
        return !mobility.contains(id)
    }

    /// Warm-up, each group as many times as it repeats, each strength block as its sets with a rest after each but
    /// the session's last, then the cool-down. A hold is timed at the top of its range, each side in turn.
    public static func of(_ plan: SessionPlan) -> [PlayerStep] {
        var steps: [PlayerStep] = []
        func add(
            _ b: Block, _ section: String, _ index: Int?, _ slot: Int, _ part: Int, _ round: Int,
            place: StepPlace = .main, first: Bool = true
        ) {
            var s = PlayerStep(kind: .timed, block: b, section: section, stepIndex: index)
            s.slot = slot
            s.part = part
            s.round = round
            s.place = place
            s.boundsKind = Bounds.stepKind(session: plan.kind, place: place, block: b, first: first)
            s.cardio = isCardio(b)
            if let d = b.seconds {
                s.seconds = d
                steps.append(s)
                return
            }
            let sets = b.sets ?? 1
            let reps = b.reps ?? ""
            let hold = reps.firstMatch(of: /(\d+)(?:–(\d+))? s/)
            let perSide = reps.contains("each side")
            for set in 1...max(sets, 1) where set <= sets {
                s.set = set
                s.sets = sets
                if let hold {
                    s.kind = .timed
                    s.seconds = Int(hold.2 ?? hold.1)
                    for side in 1...(perSide ? 2 : 1) {
                        s.side = perSide ? side : nil
                        steps.append(s)
                    }
                    s.side = nil
                } else {
                    s.kind = .set
                    s.seconds = nil
                    steps.append(s)
                }
                if let rest = b.restSeconds {
                    var r = s
                    r.kind = .rest
                    r.seconds = rest
                    r.side = nil
                    steps.append(r)
                }
            }
        }
        var next = 0
        func indexOf(_ i: Int, _ keep: Int) -> Int? {
            guard i < keep else { return nil }
            defer { next += 1 }
            return next
        }
        var slot = 0
        for (i, b) in plan.warmup.enumerated() {
            add(b, "Warm-up", indexOf(i, 4), slot, 0, 1, place: .warmup)
            slot += 1
        }
        let groupIndex: [[Int?]] = plan.groups.enumerated().map { gi, g in
            g.blocks.indices.map { i in gi < 8 ? indexOf(i, 8) : nil }
        }
        let rounds = plan.groups.reduce(0) { $0 + $1.iterations }
        var round = 0
        for (gi, g) in plan.groups.enumerated() {
            for i in 0..<max(g.iterations, 0) {
                round += 1
                for (bi, b) in g.blocks.enumerated() {
                    add(
                        b, rounds > 1 ? "Round \(round) of \(rounds)" : "", groupIndex[gi][bi], slot + bi, gi + 1, i + 1,
                        first: bi == 0)
                }
            }
            slot += g.blocks.count
        }
        if steps.last?.kind == .rest { steps.removeLast() }
        for (i, b) in plan.cooldown.enumerated() {
            add(b, "Cool-down", indexOf(i, 4), slot, plan.groups.count + 1, 1, place: .cooldown)
            slot += 1
        }
        return steps
    }
}
