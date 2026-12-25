import Foundation

/// The exercise figures: a side-view (or front-view) stick figure in metres, floor at y 0, y up. Ported from the
/// frozen app's `lib/train/figures/`; the drawings and their timings are the same.
enum Fig {}

extension Fig {
    struct Offset: Equatable, Sendable {
        var dx: Double
        var dy: Double

        init(_ dx: Double, _ dy: Double) {
            self.dx = dx
            self.dy = dy
        }

        static let zero = Offset(0, 0)
        var distance: Double { (dx * dx + dy * dy).squareRoot() }
        var distanceSquared: Double { dx * dx + dy * dy }

        static func + (a: Offset, b: Offset) -> Offset { Offset(a.dx + b.dx, a.dy + b.dy) }
        static func - (a: Offset, b: Offset) -> Offset { Offset(a.dx - b.dx, a.dy - b.dy) }
        static func * (a: Offset, k: Double) -> Offset { Offset(a.dx * k, a.dy * k) }
        static func / (a: Offset, k: Double) -> Offset { Offset(a.dx / k, a.dy / k) }
        static prefix func - (a: Offset) -> Offset { Offset(-a.dx, -a.dy) }

        static func lerp(_ a: Offset?, _ b: Offset?, _ t: Double) -> Offset? {
            guard let a, let b else { return nil }
            return Offset(a.dx + (b.dx - a.dx) * t, a.dy + (b.dy - a.dy) * t)
        }
    }

    /// A box in world space; `top` is the smaller y, as the source wrote them.
    struct Rect: Equatable, Sendable {
        var left, top, right, bottom: Double

        static func fromLTRB(_ l: Double, _ t: Double, _ r: Double, _ b: Double) -> Rect {
            Rect(left: l, top: t, right: r, bottom: b)
        }

        static func fromCenter(center: Offset, width: Double, height: Double) -> Rect {
            Rect(
                left: center.dx - width / 2, top: center.dy - height / 2, right: center.dx + width / 2,
                bottom: center.dy + height / 2)
        }

        var width: Double { right - left }
        var height: Double { bottom - top }
        var center: Offset { Offset((left + right) / 2, (top + bottom) / 2) }
        var topLeft: Offset { Offset(left, top) }
        var bottomRight: Offset { Offset(right, bottom) }

        func expandToInclude(_ o: Rect) -> Rect {
            Rect(
                left: min(left, o.left), top: min(top, o.top), right: max(right, o.right), bottom: max(bottom, o.bottom)
            )
        }
    }

    /// Every angle is a segment's absolute direction in degrees from its proximal joint: 0 down, 90 forward (+x),
    /// 180 up, -90 back. The second arm and leg are the far side; unset, they copy the near side.
    struct Pose: Sendable {
        var torso: Double = 180
        var head: Double = 0
        var thigh: Double = 0
        var shin: Double = 0
        var foot: Double = 90
        var thigh2: Double? = nil
        var shin2: Double? = nil
        var foot2: Double? = nil
        var upper: Double = 4
        var fore: Double = 10
        var upper2: Double? = nil
        var fore2: Double? = nil
        /// The joint held at `at`; everything else hangs off it.
        var anchor = "ankle"
        var at = Offset.zero
        /// Planted wrists and ankles; set, the limb is solved to reach it and its angles are ignored.
        var hand: Offset? = nil
        var hand2: Offset? = nil
        var ankle: Offset? = nil
        var ankle2: Offset? = nil
        /// Which side of the root-to-target line the knee or elbow falls on: 1 counter-clockwise, -1 clockwise.
        var legBend: Double = 1
        var armBend: Double = -1

        func copyWith(
            torso: Double? = nil, head: Double? = nil, thigh: Double? = nil, shin: Double? = nil, foot: Double? = nil,
            thigh2: Double? = nil, shin2: Double? = nil, foot2: Double? = nil, upper: Double? = nil,
            fore: Double? = nil, upper2: Double? = nil, fore2: Double? = nil, at: Offset? = nil, hand: Offset? = nil,
            hand2: Offset? = nil, ankle: Offset? = nil, ankle2: Offset? = nil
        ) -> Pose {
            Pose(
                torso: torso ?? self.torso, head: head ?? self.head, thigh: thigh ?? self.thigh,
                shin: shin ?? self.shin, foot: foot ?? self.foot, thigh2: thigh2 ?? self.thigh2,
                shin2: shin2 ?? self.shin2, foot2: foot2 ?? self.foot2, upper: upper ?? self.upper,
                fore: fore ?? self.fore, upper2: upper2 ?? self.upper2, fore2: fore2 ?? self.fore2, anchor: anchor,
                at: at ?? self.at, hand: hand ?? self.hand, hand2: hand2 ?? self.hand2, ankle: ankle ?? self.ankle,
                ankle2: ankle2 ?? self.ankle2, legBend: legBend, armBend: armBend)
        }

        static func lerp(_ a: Pose, _ b: Pose, _ t: Double) -> Pose {
            func l(_ x: Double, _ y: Double) -> Double { x + (y - x) * t }
            func o(_ x: Offset?, _ y: Offset?) -> Offset? {
                x == nil || y == nil ? (t < 0.5 ? x : y) : Offset.lerp(x, y, t)
            }
            return Pose(
                torso: l(a.torso, b.torso), head: l(a.head, b.head), thigh: l(a.thigh, b.thigh),
                shin: l(a.shin, b.shin), foot: l(a.foot, b.foot), thigh2: l(a.thigh2 ?? a.thigh, b.thigh2 ?? b.thigh),
                shin2: l(a.shin2 ?? a.shin, b.shin2 ?? b.shin), foot2: l(a.foot2 ?? a.foot, b.foot2 ?? b.foot),
                upper: l(a.upper, b.upper), fore: l(a.fore, b.fore),
                upper2: l(a.upper2 ?? a.upper, b.upper2 ?? b.upper), fore2: l(a.fore2 ?? a.fore, b.fore2 ?? b.fore),
                anchor: a.anchor, at: Offset.lerp(a.at, b.at, t)!, hand: o(a.hand, b.hand), hand2: o(a.hand2, b.hand2),
                ankle: o(a.ankle, b.ankle), ankle2: o(a.ankle2, b.ankle2), legBend: a.legBend, armBend: a.armBend)
        }
    }

    /// Segment lengths, in metres, of a figure about 1.75 m tall.
    enum Bones {
        static let torso = 0.50
        static let neck = 0.09
        static let headRadius = 0.11
        static let upper = 0.30
        static let fore = 0.27
        static let thigh = 0.44
        static let shin = 0.43
        static let toe = 0.15
        static let heel = 0.05
    }

    static func dir(_ degrees: Double) -> Offset {
        let r = degrees * .pi / 180
        return Offset(sin(r), -cos(r))
    }

    /// The figure's joints in world space.
    struct Rig: Sendable {
        var j: [String: Offset]

        init(_ j: [String: Offset]) { self.j = j }

        subscript(name: String) -> Offset { j[name] ?? .zero }

        var points: Dictionary<String, Offset>.Values { j.values }

        func shifted(_ by: Offset) -> Rig { Rig(j.mapValues { $0 + by }) }
    }

    static func _ik(_ root: Offset, _ target: Offset, _ a: Double, _ b: Double, _ bend: Double) -> (Offset, Offset) {
        let v = target - root
        let d = v.distance.clamp(abs(a - b) + 1e-4, a + b - 1e-4)
        let base = atan2(v.dy, v.dx)
        let cosA = ((a * a + d * d - b * b) / (2 * a * d)).clamp(-1.0, 1.0)
        let mid = base + bend * acos(cosA)
        let m = root + Offset(cos(mid), sin(mid)) * a
        let end = atan2(target.dy - m.dy, target.dx - m.dx)
        return (m, m + Offset(cos(end), sin(end)) * b)
    }

    static func resolve(_ p: Pose) -> Rig {
        var j: [String: Offset] = [:]
        let hip = Offset.zero
        j["hip"] = hip
        let shoulder = hip + dir(p.torso) * Bones.torso
        j["shoulder"] = shoulder
        let neck = shoulder + dir(p.torso + p.head) * Bones.neck
        j["neck"] = neck
        j["head"] = neck + dir(p.torso + p.head) * Bones.headRadius

        func arm(_ s: String, _ upper: Double, _ fore: Double) {
            let e = shoulder + dir(upper) * Bones.upper
            j["elbow\(s)"] = e
            j["wrist\(s)"] = e + dir(fore) * Bones.fore
        }
        func leg(_ s: String, _ thigh: Double, _ shin: Double, _ foot: Double) {
            let k = hip + dir(thigh) * Bones.thigh
            j["knee\(s)"] = k
            let a = k + dir(shin) * Bones.shin
            j["ankle\(s)"] = a
            j["toe\(s)"] = a + dir(foot) * Bones.toe
            j["heel\(s)"] = a - dir(foot) * Bones.heel
        }
        arm("", p.upper, p.fore)
        arm("2", p.upper2 ?? p.upper, p.fore2 ?? p.fore)
        leg("", p.thigh, p.shin, p.foot)
        leg("2", p.thigh2 ?? p.thigh, p.shin2 ?? p.shin, p.foot2 ?? p.foot)

        let shift = p.at - (j[p.anchor] ?? .zero)
        j = j.mapValues { $0 + shift }

        func plantArm(_ s: String, _ target: Offset) {
            let (e, w) = _ik(j["shoulder"]!, target, Bones.upper, Bones.fore, p.armBend)
            j["elbow\(s)"] = e
            j["wrist\(s)"] = w
        }
        func plantLeg(_ s: String, _ target: Offset, _ foot: Double) {
            let (k, a) = _ik(j["hip"]!, target, Bones.thigh, Bones.shin, p.legBend)
            j["knee\(s)"] = k
            j["ankle\(s)"] = a
            j["toe\(s)"] = a + dir(foot) * Bones.toe
            j["heel\(s)"] = a - dir(foot) * Bones.heel
        }
        if let h = p.hand { plantArm("", h) }
        if let h = p.hand2 { plantArm("2", h) }
        if let a = p.ankle { plantLeg("", a, p.foot) }
        if let a = p.ankle2 { plantLeg("2", a, p.foot2 ?? p.foot) }
        return Rig(j)
    }

    /// One keyframe: the pose, how long it holds there, and how long the move to the next takes, in seconds.
    typealias Key = (Pose, Double, Double)

    /// Dart's `%` on doubles: never negative for a positive divisor.
    static func mod(_ a: Double, _ b: Double) -> Double {
        let r = fmod(a, b)
        return r < 0 ? r + b : r
    }

    static func ease(_ x: Double) -> Double { x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2 }

    /// Loops through `keys` with an ease in and out on each move; t runs 0 to 1 over the whole loop.
    static func keyframes(_ keys: [Key], _ t: Double) -> Pose {
        let total = keysSeconds(keys)
        var at = (t - t.rounded(.down)) * total
        for i in keys.indices {
            let (pose, hold, move) = keys[i]
            if at < hold { return pose }
            at -= hold
            if at < move { return Pose.lerp(pose, keys[(i + 1) % keys.count].0, ease(at / move)) }
            at -= move
        }
        return keys[0].0
    }

    static func keysSeconds(_ keys: [Key]) -> Double { keys.reduce(0) { $0 + $1.1 + $1.2 } }

    /// The loop position where keyframe `index` is held, for the still pose.
    static func keyT(_ keys: [Key], _ index: Int) -> Double {
        var at = 0.0
        for i in 0..<index { at += keys[i].1 + keys[i].2 }
        return (at + keys[index].1 / 2) / keysSeconds(keys)
    }

    /// A figure facing the viewer. `torso` is the spine's direction from the pelvis (180 upright); arm angles are
    /// from the spine's downward line: 0 hangs, 90 points out, 180 points up past the ear. The first arm is on the
    /// right of the picture and the second mirrors it outwards. The legs stand straight.
    static func resolveFront(_ p: Pose) -> Rig {
        var j: [String: Offset] = [:]
        let pelvis = Offset(0, 0.93)
        j["hip"] = pelvis
        let shoulder = pelvis + dir(p.torso) * Bones.torso
        j["shoulder"] = shoulder
        j["neck"] = shoulder + dir(p.torso + p.head) * Bones.neck
        j["head"] = j["neck"]! + dir(p.torso + p.head) * Bones.headRadius
        let down = p.torso - 180
        let sides: [(String, Double, Double, Double)] = [
            ("", 1, p.upper, p.fore), ("2", -1, p.upper2 ?? p.upper, p.fore2 ?? p.fore),
        ]
        for (s, side, upper, fore) in sides {
            let root = shoulder + dir(p.torso - 90 * side) * 0.18 - dir(p.torso) * 0.03
            j["armRoot\(s)"] = root
            let elbow = root + dir(down + side * upper) * Bones.upper
            j["elbow\(s)"] = elbow
            j["wrist\(s)"] = elbow + dir(down + side * fore) * Bones.fore
            let hip = pelvis + Offset(0.1 * side, 0)
            let ankle = Offset(0.13 * side, 0.07)
            j["legRoot\(s)"] = hip
            j["knee\(s)"] = Offset.lerp(hip, ankle, 0.5)!
            j["ankle\(s)"] = ankle
            j["heel\(s)"] = Offset(0.11 * side, 0)
            j["toe\(s)"] = Offset(0.21 * side, 0)
        }
        return Rig(j)
    }

    /// Draws props in world space.
    protocol PropCanvas {
        func drawLine(_ a: Offset, _ b: Offset, weight: Double, faint: Bool)
        func drawCircle(_ c: Offset, _ r: Double, fill: Bool)
        func drawBox(_ r: Rect, radius: Double)
        /// `hot` draws it as the working segments are drawn.
        func drawPath(_ points: [Offset], faint: Bool, close: Bool, hot: Bool)
    }

    typealias PropsAt = (PropCanvas, Rig, Double) -> Void

    struct FigureDef {
        /// One loop's length.
        var seconds: Double
        var rig: (Double) -> Rig
        /// Where in the loop the most informative pose sits, for a still figure.
        var still: Double
        /// Segments drawn in the accent: torso, upper, fore, thigh, shin, foot, with a 2 for the far side.
        var highlight: Set<String> = []
        /// A joint whose path over the loop is drawn faintly.
        var trace: String? = nil
        var back: PropsAt? = nil
        var front: PropsAt? = nil
        var floor = true
        /// Metres the floor's marks move back per loop, so a figure walking on the spot reads as moving.
        var scroll: Double = 0
        /// Props' reach beyond the figure, kept in view.
        var extent: Rect? = nil
        /// Drawn facing the viewer: both sides at full strength, and a trace on both wrists.
        var frontView = false
        /// How strongly the working segments glow at each point of the loop, 0 to 1: a held position's sign of life.
        var pulse: ((Double) -> Double)? = nil
    }
}

extension Fig.PropCanvas {
    func line(_ a: Fig.Offset, _ b: Fig.Offset, weight: Double = 1, faint: Bool = false) {
        drawLine(a, b, weight: weight, faint: faint)
    }
    func circle(_ c: Fig.Offset, _ r: Double, fill: Bool = true) { drawCircle(c, r, fill: fill) }
    func box(_ r: Fig.Rect, radius: Double = 0.03) { drawBox(r, radius: radius) }
    func path(_ points: [Fig.Offset], faint: Bool = false, close: Bool = false, hot: Bool = false) {
        drawPath(points, faint: faint, close: close, hot: hot)
    }
}

extension Double {
    /// Dart's `clamp`, kept so the figure port reads like its source.
    func clamp(_ lo: Double, _ hi: Double) -> Double { Swift.min(Swift.max(self, lo), hi) }
}
