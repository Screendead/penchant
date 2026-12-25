import Foundation

extension Fig {
    /// Nothing left to do today: lying in a hammock with a knee up and an arm over the side, rocking slowly.
    static func _hammock() -> FigureDef {
        let hook = Offset(1.24, 1.16)
        let end = Offset(0.98, 0.94)
        let low = 0.5
        /// The cloth's height at `x` from its middle.
        func cloth(_ x: Double) -> Double { low + (end.dy - low) * (x / end.dx) * (x / end.dx) }
        func on(_ x: Double) -> Offset { Offset(x, cloth(x) + 0.06) }
        /// The point lying on the cloth a bone's length from `p`, towards the feet (1) or the head (-1).
        func along(_ p: Offset, _ bone: Double, _ side: Double) -> Offset {
            var lo = 0.0, hi = bone
            for _ in 0..<30 {
                let mid = (lo + hi) / 2
                if (on(p.dx + side * mid) - p).distance < bone { lo = mid } else { hi = mid }
            }
            return on(p.dx + side * lo)
        }
        /// Rocked with the cloth, about a point well above it.
        func rocked(_ p: Offset, _ t: Double) -> Offset {
            let a: Double = 1.6 * .pi / 180 * sin(2 * .pi * t)
            let v = p - Offset(0, 2.7)
            return Offset(v.dx * cos(a) - v.dy * sin(a), 2.7 + v.dx * sin(a) + v.dy * cos(a))
        }

        let hip = on(0.03)
        let shoulder = along(hip, Bones.torso, -1)
        let nape = shoulder + dir(-140) * Bones.neck
        let farKnee = along(hip, Bones.thigh, 1)
        let farAnkle = along(farKnee, Bones.shin, 1)
        let (knee, ankle) = _ik(hip, on(0.52), Bones.thigh, Bones.shin, 1)
        let sole = (on(0.62) - on(0.52)) / (on(0.62) - on(0.52)).distance
        // The far arm lies behind the body, so it has no joints.
        let lying: [String: Offset] = [
            "hip": hip, "shoulder": shoulder, "neck": nape, "head": nape + dir(-140) * Bones.headRadius,
            "knee2": farKnee, "ankle2": farAnkle, "toe2": farAnkle + dir(188) * Bones.toe,
            "heel2": farAnkle - dir(188) * Bones.heel,
            "knee": knee, "ankle": ankle, "toe": ankle + sole * Bones.toe, "heel": ankle - sole * Bones.heel,
        ]
        return FigureDef(
            seconds: 5.2,
            rig: { t in
                var j = lying.mapValues { rocked($0, t) }
                // The hanging arm follows the cloth a little late.
                let elbow = j["shoulder"]! + dir(-5 + 4 * sin(2 * .pi * t - 0.7)) * Bones.upper
                j["elbow"] = elbow
                j["wrist"] = elbow + dir(-2 + 7 * sin(2 * .pi * t - 1.1)) * Bones.fore
                return Rig(j)
            }, still: 0,
            back: { c, r, t in
                for side in [-1.0, 1.0] {
                    c.line(Offset(side * hook.dx, 0), Offset(side * hook.dx, hook.dy + 0.12), weight: 1.4)
                    c.line(Offset(side * hook.dx, hook.dy), rocked(Offset(side * end.dx, end.dy), t), weight: 0.8)
                }
                c.path((-20...20).map { i in
                    let x = Double(i) / 20 * end.dx
                    return rocked(Offset(x, cloth(x)), t)
                }, hot: true)
            }, extent: Rect.fromLTRB(-hook.dx - 0.05, 0, hook.dx + 0.05, hook.dy + 0.12))
    }
}
