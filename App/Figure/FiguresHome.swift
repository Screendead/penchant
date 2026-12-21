import Foundation

extension Fig {
    nonisolated(unsafe) static let _homeFigures: [String: FigureDef] = {
        var m: [String: FigureDef] = [:]
        m["gluteBridge"] = _hGluteBridge()
        m["deadBug"] = _hDeadBug()
        m["birdDog"] = _hBirdDog()
        m["clamshell"] = _hClamshell()
        m["sideLegRaise"] = _hSideLegRaise()
        m["bandWalk"] = _hBandWalk()
        m["lateralRaise"] = _keys(
            [(Pose(upper: 6, fore: 10), 0.3, 1.0), (Pose(upper: 86, fore: 94), 0.4, 1.6)], still: 1,
            highlight: _both(["upper", "fore"]), trace: "wrist",
            front: { c, r, t in
                c.circle(r["wrist"], 0.065)
                c.circle(r["wrist2"], 0.065)
            }, frontView: true)
        m["bicepsCurl"] = _keys(
            [(Pose(upper: 3, fore: 5), 0.3, 1.0), (Pose(upper: 12, fore: 150), 0.4, 1.6)], still: 1,
            highlight: _both(["upper", "fore"]), trace: "wrist", front: { c, r, t in _dumbbells(c, r) })
        m["tricepsExtension"] = _keys(
            // The forearm's -50 to -160 turns it in over the head; 200 would swing it out and down.
            [(Pose(upper: 160, fore: -50), 0.3, 1.2), (Pose(upper: 172, fore: -160), 0.4, 1.5)], still: 0,
            highlight: _both(["upper", "fore"]), trace: "wrist",
            back: { c, r, t in _hHangingBell(c, Offset.lerp(r["wrist"], r["wrist2"], 0.5)! + Offset(0, 0.04)) },
            frontView: true)
        m["kneePushUp"] = _hKneePushUp()
        m["inclinePushUp"] = _hInclinePushUp()
        m["mountainClimber"] = FigureDef(
            seconds: 0.7, rig: _hClimber, still: 0, highlight: _both(["thigh"]), trace: "knee")
        m["burpee"] = _hBurpee()
        m["superman"] = _keys(
            [
                (
                    Pose(
                        torso: 90, thigh: -90, shin: -90, foot: -84, upper: 92, fore: 92, anchor: "hip",
                        at: Offset(0, 0.09)), 0.4, 1.1
                ),
                (
                    Pose(
                        torso: 102, head: 6, thigh: -101, shin: -101, foot: -100, upper: 120, fore: 120, anchor: "hip",
                        at: Offset(0, 0.09)), 1.4, 1.3
                ),
            ], still: 1, highlight: ["torso", "thigh", "thigh2"])
        m["wallSit"] = _keys(
            [
                (Pose(thigh: 90, upper: 88, fore: 90, at: Offset(0.44, 0)), 0.2, 1.8),
                (Pose(torso: 180.5, thigh: 90.8, shin: 0.4, upper: 90, fore: 92, at: Offset(0.44, 0)), 0.2, 2.2),
            ], still: 0, highlight: _both(["thigh"]),
            back: { c, r, t in c.box(Rect.fromLTRB(-0.28, 0, -0.13, 1.85), radius: 0) },
            extent: Rect.fromLTRB(-0.28, 0, -0.13, 1.85))
        m["russianTwist"] = _hTracked(
            [([-60], 0.15, 0.75), ([60], 0.15, 0.75)], { v in _hTwist(v[0]) }, still: 1, highlight: ["torso"],
            trace: "wrist", front: { c, r, t in c.circle(r["wrist"], 0.06) })
        m["bicycleCrunch"] = _hBicycle()
        m["bandPullApart"] = _hTracked(
            [([10], 0.3, 1.0), ([88], 0.5, 1.4)], { v in _hPullApart(v[0]) }, still: 1, highlight: _both(["upper"]),
            trace: "wrist",
            front: { c, r, t in
                let a = r["wrist2"]
                let b = r["wrist"]
                let slack: Double = 0.07 * (1 - ((b.dx - a.dx) / 1.5).clamp(0.0, 1.0))
                _hCurve(c, a, b, Offset.lerp(a, b, 0.5)! - Offset(0, 0.05 + slack))
            }, frontView: true)
        m["swim"] = FigureDef(
            seconds: 1.5, rig: _hSwim, still: 0.75, highlight: _both(["upper", "fore"]),
            back: { c, r, t in
                c.path(
                    (0...46).map { i in
                        Offset(
                            -1.15 + Double(i) * 0.05,
                            0.61 + 0.015 * sin(2 * Double.pi * (-1.15 + Double(i) * 0.05 + t) / 0.5))
                    }, faint: true)
            }, floor: false, extent: Rect.fromLTRB(-1.15, 0.5, 1.15, 0.65))
        m["skipRope"] = FigureDef(
            seconds: 0.55, rig: _hSkip, still: 0.5, highlight: _both(["shin"]),
            front: { c, r, t in
                let turn: Double = 2 * Double.pi * t + Double.pi
                let a = r["wrist2"] + Offset(0, -0.08)
                let b = r["wrist"] + Offset(0, -0.08)
                let apex = Offset(0, 1.0 + 0.98 * cos(turn))
                _hCurve(c, a, b, apex, faint: sin(turn) < -0.05)
                c.line(r["wrist2"], a, weight: 1.6)
                c.line(r["wrist"], b, weight: 1.6)
            }, extent: Rect.fromLTRB(-0.5, 0, 0.5, 2.0), frontView: true)
        return m
    }()
    typealias _HKey = ([Double], Double, Double)
    static func _hTrack(_ keys: [_HKey], _ t: Double) -> [Double] {
        let total: Double = keys.reduce(0, { s, k in s + k.1 + k.2 })
        var at: Double = (t - t.rounded(.down)) * total
        for i in 0..<(keys.count) {
            let (v, hold, move) = keys[i]
            if at < hold { return v }
            at -= hold
            if at < move {
                let x: Double = at / move
                let e: Double = x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
                let w: [Double] = keys[(i + 1) % keys.count].0
                return v.indices.map { k in v[k] + (w[k] - v[k]) * e }
            }
            at -= move
        }
        return keys[0].0
    }

    static func _hTracked(
        _ keys: [_HKey], _ build: @escaping ([Double]) -> Rig, still: Int, highlight: Set<String> = [],
        trace: String? = nil, back: PropsAt? = nil, front: PropsAt? = nil, extent: Rect? = nil, frontView: Bool = false
    ) -> FigureDef {
        let total: Double = keys.reduce(0, { s, k in s + k.1 + k.2 })
        var at: Double = keys[still].1 / 2
        for i in 0..<(still) { at += keys[i].1 + keys[i].2 }
        return FigureDef(
            seconds: total, rig: { t in build(_hTrack(keys, t)) }, still: at / total, highlight: highlight,
            trace: trace, back: back, front: front, extent: extent, frontView: frontView)
    }
    static func _hJoint(_ root: Offset, _ end: Offset, _ a: Double, _ b: Double, _ bend: Double) -> Offset {
        let v = end - root
        let d: Double = v.distance.clamp(abs(a - b) + 1e-4, a + b - 1e-4)
        let cosA: Double = ((a * a + d * d - b * b) / (2 * a * d)).clamp(-1.0, 1.0)
        let mid: Double = atan2(v.dy, v.dx) + bend * acos(cosA)
        return root + Offset(cos(mid), sin(mid)) * a
    }
    static func _hCurve(_ c: PropCanvas, _ a: Offset, _ b: Offset, _ through: Offset, faint: Bool = false) {
        let q = through * 2 - (a + b) / 2
        c.path(
            (0...20).map { i in
                let u = Double(i) / 20
                return a * ((1 - u) * (1 - u)) + q * (2 * (1 - u) * u) + b * (u * u)
            }, faint: faint)
    }
    static func _hHangingBell(_ c: PropCanvas, _ top: Offset) {
        let handle = Offset(0, 0.24)
        c.line(top, top - handle, weight: 1.2)
        for p in ([top, top - handle]) { c.box(Rect.fromCenter(center: p, width: 0.17, height: 0.05), radius: 0.015) }
    }
    static func _hFront(_ arms: Pose, pelvis: Offset, ankle: Offset, ankle2: Offset, tiptoe: Bool = false) -> Rig {
        let base = resolveFront(arms)
        let shift = pelvis - base["hip"]
        var j: [String: Offset] = base.j.mapValues { $0 + shift }
        for (s, side, a) in ([("", 1.0, ankle), ("2", -1.0, ankle2)]) {
            let root = pelvis + Offset(0.1 * side, 0)
            j["legRoot\(s)"] = root
            j["knee\(s)"] = _hJoint(root, a, 0.37, Bones.shin, side)
            j["ankle\(s)"] = a
            j["heel\(s)"] = a + (tiptoe ? Offset(0, 0.01) : Offset(-0.02 * side, -0.07))
            j["toe\(s)"] = a + (tiptoe ? Offset(0.03 * side, -0.1) : Offset(0.08 * side, -0.07))
        }
        return Rig(j)
    }

    static func _hGluteBridge() -> FigureDef {
        let foot = Offset(0.88, 0)
        func p(_ torso: Double) -> Pose {
            Pose(
                torso: torso, head: -90 - torso, upper: 90, fore: 90, anchor: "shoulder", at: Offset(0, 0.08),
                ankle: foot, ankle2: foot)
        }
        return _keys([(p(-88), 0.3, 1.0), (p(-66), 0.9, 1.4)], still: 1, highlight: _both(["thigh"]), trace: "hip")
    }

    static func _hDeadBug() -> FigureDef {
        // An arm reaching overhead is at 250, not -110, so it travels back over the head rather than through the body.
        func p(arm: Double = 180, arm2: Double = 180, leg: Bool = false, leg2: Bool = false) -> Pose {
            Pose(
                torso: -90, thigh: leg ? 96 : 180, shin: leg ? 96 : 90, foot: leg ? 176 : 180, thigh2: leg2 ? 96 : 180,
                shin2: leg2 ? 96 : 90, foot2: leg2 ? 176 : 180, upper: arm, fore: arm, upper2: arm2, fore2: arm2,
                anchor: "hip", at: Offset(0, 0.09))
        }
        return _keys(
            [
                (p(), 0.2, 1.1), (p(arm: 250, leg2: true), 0.5, 1.1), (p(), 0.2, 1.1),
                (p(arm2: 250, leg: true), 0.5, 1.1),
            ], still: 1, highlight: ["torso"])
    }

    static func _hBirdDog() -> FigureDef {
        func p(reach: Bool = false, reach2: Bool = false) -> Pose {
            Pose(
                torso: 98, head: -10, thigh: reach2 ? -94 : 0, shin: reach2 ? -94 : -90, foot: reach2 ? -4 : -80,
                thigh2: reach ? -94 : 0, shin2: reach ? -94 : -90, foot2: reach ? -4 : -80, upper: reach ? 96 : 0,
                fore: reach ? 96 : 0, upper2: reach2 ? 96 : 0, fore2: reach2 ? 96 : 0, anchor: "hip",
                at: Offset(0, 0.49))
        }
        return _keys(
            [(p(), 0.2, 1.0), (p(reach: true), 0.8, 1.0), (p(), 0.2, 1.0), (p(reach2: true), 0.8, 1.0)], still: 1,
            highlight: ["torso"])
    }
    static func _hSideLying(knee: Offset, ankle: Offset, knee2: Offset, ankle2: Offset) -> Rig {
        let shoulder = Offset(-0.5, 0.21)
        var j: [String: Offset] = [
            "hip": Offset(0, 0.19), "shoulder": shoulder, "neck": shoulder + Offset(-0.09, 0),
            "head": shoulder + Offset(-0.21, 0), "armRoot": Offset(-0.47, 0.38), "elbow": Offset(-0.2, 0.4),
            "wrist": Offset(0.05, 0.34), "armRoot2": Offset(-0.47, 0.04), "elbow2": Offset(-0.76, 0.04),
            "wrist2": Offset(-1.02, 0.04), "legRoot": Offset(0, 0.29), "legRoot2": Offset(0, 0.09),
        ]
        for (s, k, a) in ([("", knee, ankle), ("2", knee2, ankle2)]) {
            let along = (a - k) / (a - k).distance
            j["knee\(s)"] = k
            j["ankle\(s)"] = a
            j["heel\(s)"] = a - along * 0.03
            j["toe\(s)"] = a + along * 0.07 + Offset(0, -0.02)
        }
        return Rig(j)
    }

    static func _hClamshell() -> FigureDef {
        _hTracked(
            // The upper knee turns about the line from hip to ankle: below it closed, above it open.
            [([0.33, 0.215], 0.3, 0.9), ([0.37, 0.5], 0.6, 1.1)],
            { v in
                _hSideLying(
                    knee: Offset(v[0], v[1]), ankle: Offset(0.64, 0.17), knee2: Offset(0.33, 0.06),
                    ankle2: Offset(0.64, 0.06))
            }, still: 1, highlight: ["thigh"], frontView: true)
    }

    static func _hSideLegRaise() -> FigureDef {
        _hTracked(
            [([-8], 0.3, 1.0), ([38], 0.6, 1.3)],
            { v in
                let a: Double = v[0] * Double.pi / 180
                let along = Offset(cos(a), sin(a))
                let knee = Offset(0, 0.29) + along * Bones.thigh
                return _hSideLying(
                    knee: knee, ankle: knee + along * Bones.shin, knee2: Offset(0.44, 0.07), ankle2: Offset(0.87, 0.06))
            }, still: 1, highlight: ["thigh", "shin"], frontView: true)
    }

    static func _hBandWalk() -> FigureDef {
        // Pelvis x, then each ankle's x and lift, the right of the picture first: a step right and a step back.
        let narrow: [Double] = [0, 0.17, 0, -0.17, 0]
        let out: [Double] = [0.05, 0.3, 0.08, -0.17, 0]
        let wide: [Double] = [0.11, 0.39, 0, -0.17, 0]
        let follow: [Double] = [0.17, 0.39, 0, -0.04, 0.08]
        let narrow2: [Double] = [0.22, 0.39, 0, 0.05, 0]
        return _hTracked(
            [
                (narrow, 0.1, 0.22), (out, 0, 0.22), (wide, 0.08, 0.22), (follow, 0, 0.22), (narrow2, 0.1, 0.22),
                (follow, 0, 0.22), (wide, 0.08, 0.22), (out, 0, 0.22),
            ],
            { v in
                _hFront(
                    Pose(upper: 30, fore: -30), pelvis: Offset(v[0], 0.83), ankle: Offset(v[1], 0.07 + v[2]),
                    ankle2: Offset(v[3], 0.07 + v[4]))
            }, still: 2, highlight: _both(["thigh"]),
            front: { c, r, t in
                let a = Offset.lerp(r["legRoot"], r["knee"], 0.8)!
                let b = Offset.lerp(r["legRoot2"], r["knee2"], 0.8)!
                c.line(b - Offset(0.05, 0), a + Offset(0.05, 0), weight: 1.8)
            }, frontView: true)
    }

    static func _hKneePushUp() -> FigureDef {
        func p(_ body: Double) -> Pose {
            Pose(torso: body, thigh: body - 180, shin: -122, foot: -128, anchor: "knee", at: Offset(0, 0.05))
        }
        let up = p(124)
        let down = p(100)
        let hand = Offset(resolve(up)["shoulder"].dx, 0)
        return _keys(
            [(up.copyWith(hand: hand, hand2: hand), 0.3, 1.2), (down.copyWith(hand: hand, hand2: hand), 0.25, 0.9)],
            still: 1, highlight: _both(["upper", "fore"]), trace: "shoulder")
    }

    static func _hInclinePushUp() -> FigureDef {
        let top: Double = 0.45
        func p(_ body: Double) -> Pose {
            Pose(torso: body, thigh: body - 180, shin: body - 180, foot: body - 90, anchor: "toe")
        }
        let up = p(130)
        let down = p(114)
        let hand = Offset(resolve(up)["shoulder"].dx + 0.22, top + 0.01)
        let bench = Rect.fromLTRB(hand.dx - 0.1, 0, hand.dx + 0.5, top)
        return _keys(
            [(up.copyWith(hand: hand, hand2: hand), 0.3, 1.2), (down.copyWith(hand: hand, hand2: hand), 0.25, 0.9)],
            still: 1, highlight: _both(["upper", "fore"]), trace: "shoulder",
            back: { c, r, t in _bench(c, bench.left, bench.right, top) }, extent: bench)
    }
    static func _hClimber(_ t: Double) -> Rig {
        let p: Double = 2 * Double.pi * t
        func leg(_ q: Double) -> (Double, Double, Double) {
            let thigh: Double = -5 + 65 * cos(q)
            let s: Double = sin(q)
            let shin: Double = thigh - (70 + 70 * cos(q) + 40 * s * s)
            return (thigh, shin, shin + 100)
        }

        let (t1, s1, f1) = leg(p)
        let (t2, s2, f2) = leg(p + Double.pi)
        return resolve(
            Pose(
                torso: 101 + 9 * cos(2 * p), thigh: t1, shin: s1, foot: f1, thigh2: t2, shin2: s2, foot2: f2, upper: 0,
                fore: 0, anchor: "wrist", at: Offset(0.9, 0)))
    }
    static func _hPut(_ p: Pose, joint: String = "ankle", x: Double = 0, lift: Double = 0) -> Pose {
        let r = resolve(p)
        let low: Double = ["toe", "heel", "toe2", "heel2"].map({ k in r[k].dy }).reduce(Double.infinity, min)
        return p.copyWith(at: p.at + Offset(x - r[joint].dx, lift - low))
    }

    static func _hBurpee() -> FigureDef {
        let stand = Pose(upper: 4, fore: 8)
        let crouch = Pose(torso: 125, head: 25, thigh: 105, shin: -35, foot: 70, upper: 30, fore: 30)
        let plank = Pose(torso: 110, thigh: -70, shin: -70, foot: 28, upper: 0, fore: 0)
        let jump = Pose(torso: 182, head: -4, thigh: 4, shin: -4, foot: 25, upper: 158, fore: 166)
        let hands: Double = resolve(crouch)["wrist"].dx
        return _keys(
            [
                (_hPut(stand), 0.25, 0.4), (_hPut(crouch), 0.05, 0.3),
                (_hPut(plank, joint: "wrist", x: hands), 0.2, 0.3), (_hPut(crouch), 0.05, 0.35),
                (_hPut(jump, lift: 0.28), 0.05, 0.35),
            ], still: 1, highlight: _both(["thigh", "shin"]))
    }
    static func _hTwist(_ phi: Double) -> Rig {
        let look: Double = 20 * Double.pi / 180
        func flat(_ x: Double, _ y: Double, _ z: Double) -> Offset { Offset(x, y * cos(look) - z * sin(look)) }
        let s: Double = sin(phi * Double.pi / 180)
        let c: Double = cos(phi * Double.pi / 180)
        let lean: Double = 40 * Double.pi / 180
        let sx: Double = -sin(lean)
        let sy = cos(lean)
        let hx: Double = 0
        let hy = 0.12
        let cx: Double = hx + Bones.torso * sx
        let cy = hy + Bones.torso * sy
        let handX: Double = cx - 0.08 * sx + 0.42 * c
        let handY: Double = cy - 0.08 * sy - 0.06 - 0.22 * abs(s)
        let handZ: Double = 0.42 * s
        var j: [String: Offset] = [
            "hip": flat(hx, hy, 0), "shoulder": flat(cx, cy, 0), "neck": flat(cx - 0.04, cy + 0.08, 0),
            "head": flat(cx - 0.09, cy + 0.18, 0),
        ]
        for (k, side) in ([("", 1.0), ("2", -1.0)]) {
            // The near shoulder (side 1) goes back as the chest turns to the near side.
            let rx: Double = cx - 0.18 * side * s
            let rz = 0.18 * side * c
            j["armRoot\(k)"] = flat(rx, cy, rz)
            j["elbow\(k)"] = flat((rx + handX) / 2 + 0.03, (cy + handY) / 2 - 0.05, (rz + handZ) / 2 + 0.05 * side)
            j["wrist\(k)"] = flat(handX, handY, handZ + 0.03 * side)
            let z: Double = 0.1 * side - 0.06 * s
            let kx: Double = 0.44 * cos(lean)
            let ky = hy + 0.44 * sin(lean)
            let ax: Double = kx + 0.39
            let ay = ky - 0.18
            j["knee\(k)"] = flat(kx, ky, z)
            j["ankle\(k)"] = flat(ax, ay, z)
            j["heel\(k)"] = flat(ax - 0.04, ay + 0.02, z)
            j["toe\(k)"] = flat(ax + 0.13, ay - 0.06, z)
        }
        return Rig(j)
    }

    static func _hBicycle() -> FigureDef {
        // Lying on the back, head to the left, shoulders curled up; the elbow opposite the driven knee comes forward to it.
        func p(near: Bool) -> Pose {
            Pose(
                torso: -112, head: -16, thigh: near ? 196 : 98, shin: near ? 94 : 98, foot: near ? 178 : 178,
                thigh2: near ? 98 : 196, shin2: near ? 98 : 94, foot2: near ? 178 : 178, upper: near ? 210 : 125,
                upper2: near ? 125 : 210, anchor: "hip", at: Offset(0, 0.09))
        }
        let keys: [Key] = [(p(near: true), 0.15, 0.6), (p(near: false), 0.15, 0.6)]
        func rig(_ t: Double) -> Rig {
            let r = resolve(keyframes(keys, t))
            let spine = (r["head"] - r["neck"]) / Bones.headRadius
            let hands = r["head"] + Offset(spine.dy, -spine.dx) * 0.08
            return Rig(r.j.merging(["wrist": hands, "wrist2": hands]) { _, b in b })
        }

        return FigureDef(seconds: keysSeconds(keys), rig: rig, still: keyT(keys, 0), highlight: ["torso"])
    }
    static func _hPullApart(_ phi: Double) -> Rig {
        let s: Double = sin(phi * Double.pi / 180)
        let c: Double = cos(phi * Double.pi / 180)
        let base = resolveFront(Pose())
        var j: [String: Offset] = base.j
        for (k, side) in ([("", 1.0), ("2", -1.0)]) {
            let root = base["armRoot\(k)"]
            j["elbow\(k)"] = root + Offset(side * Bones.upper * s, -0.28 * Bones.upper * c)
            j["wrist\(k)"] =
                root + Offset(side * (Bones.upper + Bones.fore) * s, -0.28 * (Bones.upper + Bones.fore) * c)
        }
        return Rig(j)
    }
    static func _hSwim(_ t: Double) -> Rig {
        func arm(_ q: Double) -> (Double, Double) {
            let q = mod(q, 1)
            let up: Double = 90 - 360 * q
            if q < 0.5 { return (up, up - 35 * sin(2 * Double.pi * q)) }
            // Recovery, as (loop position, upper, fore): the elbow rises up and back, the hand hangs below it and then
            // reaches forward.
            let over: [(Double, Double, Double)] = [
                (0.5, -90, -90), (0.62, -125, -40), (0.75, -160, 10), (0.88, -220, 60), (1.0, -270, 90),
            ]
            var i: Int = 0
            while over[i + 1].0 < q { i += 1 }
            let (q0, u0, f0) = over[i]
            let (q1, u1, f1) = over[i + 1]
            let x: Double = (q - q0) / (q1 - q0)
            return (u0 + (u1 - u0) * x, f0 + (f1 - f0) * x)
        }

        func leg(_ k: Double) -> (Double, Double, Double) {
            let thigh: Double = -90 + 9 * sin(k)
            let shin: Double = thigh - 7 * (1 + sin(k - 0.8))
            return (thigh, shin, shin - 4)
        }

        let (u1, f1) = arm(t)
        let (u2, f2) = arm(t + 0.5)
        let k: Double = 6 * Double.pi * t
        let (h1, s1, p1) = leg(k)
        let (h2, s2, p2) = leg(k + Double.pi)
        return resolve(
            Pose(
                torso: 92, thigh: h1, shin: s1, foot: p1, thigh2: h2, shin2: s2, foot2: p2, upper: u1, fore: f1,
                upper2: u2, fore2: f2, anchor: "hip", at: Offset(0, 0.5)))
    }
    static func _hSkip(_ t: Double) -> Rig {
        let c: Double = cos(2 * Double.pi * t)
        let lift: Double = 0.08 * pow(max(0, c), 1.5)
        let dip: Double = 0.03 * max(0, -c)
        let circle: Double = 6 * sin(2 * Double.pi * t)
        return _hFront(
            Pose(upper: 22 + circle, fore: 62 - circle), pelvis: Offset(0, 0.93 + lift - dip),
            ankle: Offset(0.08, 0.11 + lift), ankle2: Offset(-0.08, 0.11 + lift), tiptoe: true)
    }

}
