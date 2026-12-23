import Foundation

extension Fig {
    nonisolated(unsafe) static let _warmupFigures: [String: FigureDef] = {
        var m: [String: FigureDef] = [:]
        m["march"] = FigureDef(
            seconds: 1.3, rig: { t in _wMarch(t, knee: 72, arm: 30, hop: 0, lean: 0) }, still: 0.25,
            highlight: _both(["thigh"]))
        m["highKnees"] = FigureDef(
            seconds: 0.62, rig: { t in _wMarch(t, knee: 96, arm: 46, hop: 0.06, lean: 4) }, still: 0.25,
            highlight: _both(["thigh", "shin"]))
        m["armCircles"] = FigureDef(
            seconds: 1.6, rig: _wArmCircles, still: 0.36, highlight: _both(["upper", "fore"]), trace: "wrist")
        m["legSwings"] = FigureDef(
            seconds: 1.5, rig: _wLegSwings, still: 0, highlight: ["thigh", "shin"], trace: "ankle")
        m["hipCircles"] = FigureDef(
            seconds: 2.4, rig: _wHipCircles, still: 0.1, highlight: ["torso"], trace: "hip", frontView: true)
        m["torsoTwist"] = FigureDef(
            seconds: 2.4, rig: _wTwist, still: 0.25, highlight: _both(["upper", "fore"]), trace: "wrist",
            frontView: true)
        m["sideBend"] = _wSideBend()
        m["jumpingJack"] = FigureDef(
            seconds: 1.0, rig: _wJack, still: 0.5, highlight: _both(["upper", "fore", "thigh", "shin"]), frontView: true
        )
        m["inchworm"] = _wInchworm()
        m["catCow"] = _wCatCow()
        m["childsPose"] = _wChildsPose()
        m["downDog"] = _wDownDog()
        m["hipFlexorStretch"] = _wHipFlexor()
        m["hamstringStretch"] = _wHamstring()
        m["worldsGreatest"] = _wWorldsGreatest()
        m["openBook"] = _wOpenBook()
        m["shoulderRolls"] = FigureDef(
            seconds: 1.8, rig: _wShoulderRolls, still: 0.15, highlight: _both(["upper"]), trace: "armRoot")
        m["ankleBounce"] = _wAnkleBounce()
        return m
    }()
    typealias _W3 = (Double, Double, Double)
    static let _wDepth: Double = 0.3
    static func _wSee(_ p: _W3) -> Offset { Offset(p.0, p.1 - _wDepth * p.2) }
    static func _wIk(_ root: Offset, _ target: Offset, _ a: Double, _ b: Double, _ bend: Double) -> (Offset, Offset) {
        let v = target - root
        let d: Double = v.distance.clamp(abs(a - b) + 1e-4, a + b - 1e-4)
        let base: Double = atan2(v.dy, v.dx)
        let cosA: Double = ((a * a + d * d - b * b) / (2 * a * d)).clamp(-1.0, 1.0)
        let mid: Double = base + bend * acos(cosA)
        let m = root + Offset(cos(mid), sin(mid)) * a
        let end: Double = atan2(target.dy - m.dy, target.dx - m.dx)
        return (m, m + Offset(cos(end), sin(end)) * b)
    }
    static func _wFront(
        pelvis: _W3 = (0, 0.93, 0), torso: Double = 180, head: Double = 0, twist: Double = 0, upper: Double = 8,
        fore: Double = 10, upper2: Double? = nil, fore2: Double? = nil, arms: [_W3]? = nil,
        hands: (Offset, Offset)? = nil, stance: Double = 0.13, lift: Double = 0
    ) -> Rig {
        var j: [String: Offset] = [:]
        let hip = _wSee(pelvis) + Offset(0, lift)
        j["hip"] = hip
        j["hip2"] = hip
        let spine = dir(torso)
        let across = dir(torso - 90)
        let shoulder = hip + spine * Bones.torso
        j["shoulder"] = shoulder
        j["neck"] = shoulder + dir(torso + head) * Bones.neck
        j["head"] = j["neck"]! + dir(torso + head) * Bones.headRadius
        let tw: Double = twist * Double.pi / 180
        func body(_ p: _W3) -> Offset {
            let x: Double = p.0 * cos(tw) + p.2 * sin(tw)
            let z: Double = -p.0 * sin(tw) + p.2 * cos(tw)
            return shoulder + across * x + spine * p.1 - Offset(0, _wDepth * z)
        }

        let down: Double = torso - 180
        for (s, side, up, lo) in ([("", 1.0, upper, fore), ("2", -1.0, upper2 ?? upper, fore2 ?? fore)]) {
            let root = body((0.18 * side, -0.03, 0))
            j["armRoot\(s)"] = root
            if let arms {
                j["elbow\(s)"] = body(arms[s.isEmpty ? 0 : 2])
                j["wrist\(s)"] = body(arms[s.isEmpty ? 1 : 3])
            } else if let hands {
                let (e, w) = _wIk(root, s.isEmpty ? hands.0 : hands.1, Bones.upper, Bones.fore, side)
                j["elbow\(s)"] = e
                j["wrist\(s)"] = w
            } else {
                let elbow = root + dir(down + side * up) * Bones.upper
                j["elbow\(s)"] = elbow
                j["wrist\(s)"] = elbow + dir(down + side * lo) * Bones.fore
            }
            let legRoot = hip + Offset(0.1 * side, 0)
            let ankle = Offset(stance * side, 0.07 + lift)
            j["legRoot\(s)"] = legRoot
            let leg = ankle - legRoot
            let reach: Double = (Bones.thigh + Bones.shin) / 2
            let slack: Double = max(0, reach * reach - leg.distanceSquared / 4)
            let out = Offset(-leg.dy, leg.dx) / leg.distance * side
            j["knee\(s)"] = Offset.lerp(legRoot, ankle, 0.5)! + out * sqrt(slack) * 0.4
            j["ankle\(s)"] = ankle
            j["heel\(s)"] = Offset((stance - 0.02) * side, lift)
            j["toe\(s)"] = Offset((stance + 0.08) * side, lift)
        }
        return Rig(j)
    }
    static func _wArch(_ r: Rig, _ bulge: Double) -> Rig {
        if abs(bulge) < 1e-3 { return r }
        let hip = r["hip"]
        let shoulder = r["shoulder"]
        let u = (shoulder - hip) / Bones.torso
        let apex = Offset.lerp(hip, shoulder, 0.5)! + Offset(-u.dy, u.dx) * bulge
        let top = shoulder - apex
        let up = top / top.distance
        let turn: Double = atan2(up.dy, up.dx) - atan2(u.dy, u.dx)
        let look = (r["head"] - r["neck"]) / Bones.headRadius
        let turned = Offset(look.dx * cos(turn) - look.dy * sin(turn), look.dx * sin(turn) + look.dy * cos(turn))
        let neck = shoulder + up * Bones.neck
        return Rig(
            r.j.merging([
                "shoulder": apex, "armRoot": shoulder, "armRoot2": shoulder, "neck": neck,
                "head": neck + turned * Bones.headRadius,
            ]) { _, b in b })
    }
    typealias _WKey = (Pose, Double, Double, Double)
    static func _wFlow(
        _ keys: [_WKey], still: Int, highlight: Set<String> = [], trace: String? = nil, back: PropsAt? = nil,
        front: PropsAt? = nil, extent: Rect? = nil
    ) -> FigureDef {
        let poses: [Key] = keys.map { k in (k.0, k.2, k.3) }
        let arches: [Key] = keys.map { k in (Pose(torso: k.1), k.2, k.3) }
        return FigureDef(
            seconds: keysSeconds(poses), rig: { t in _wArch(resolve(keyframes(poses, t)), keyframes(arches, t).torso) },
            still: keyT(poses, still), highlight: highlight, trace: trace, back: back, front: front, extent: extent)
    }
    static func _wMat(_ left: Double, _ right: Double) -> PropsAt {
        { c, r, t in c.box(Rect.fromLTRB(left, -0.075, right, -0.04), radius: 0.015) }
    }

    static func _wMarch(_ t: Double, knee: Double, arm: Double, hop: Double, lean: Double) -> Rig {
        let p: Double = 2 * Double.pi * t
        func leg(_ phase: Double) -> (Double, Double, Double) {
            let up: Double = pow(max(0, sin(phase)), 1.3)
            let thigh: Double = knee * up
            let shin: Double = thigh - (knee + 8) * up
            let stance: Double = hop > 0 ? 62 : 90
            return (thigh, shin, shin + stance + (68 - stance) * up)
        }

        let (h1, s1, f1) = leg(p)
        let (h2, s2, f2) = leg(p + Double.pi)
        let a: Double = arm * sin(p)
        let r = _ground(
            resolve(
                Pose(
                    torso: 180 - lean, head: lean, thigh: h1, shin: s1, foot: f1, thigh2: h2, shin2: s2, foot2: f2,
                    upper: -a, fore: -a + 85, upper2: a, fore2: a + 85, anchor: "hip", at: Offset(0, 1))))
        let c: Double = cos(p)
        return r.shifted(Offset(0, hop * pow(c * c, 6)))
    }

    static func _wArmCircles(_ t: Double) -> Rig {
        let a: Double = 360 * t
        return resolve(Pose(head: 4, upper: a + 6, fore: a + 12, upper2: a - 24, fore2: a - 18))
    }

    static func _wLegSwings(_ t: Double) -> Rig {
        let c: Double = cos(2 * Double.pi * t)
        let thigh: Double = 22 + 52 * c
        let flex: Double = 6 + 22 * max(0, -c)
        let shin: Double = thigh - flex
        return resolve(
            Pose(
                torso: 180 + 0.08 * (thigh - 22), head: -0.08 * (thigh - 22), thigh: thigh, shin: shin, foot: shin + 80,
                thigh2: 0, shin2: 0, foot2: 90, upper: -26 * c, fore: -26 * c + 24, upper2: 26 * c, fore2: 26 * c + 24,
                anchor: "ankle2"))
    }

    static func _wHipCircles(_ t: Double) -> Rig {
        let p: Double = 2 * Double.pi * t
        let x: Double = 0.13 * cos(p)
        let pelvis = (x, 0.89, 0.16 * sin(p))
        let hip = _wSee(pelvis)
        let lean: Double = asin((1.4 * x).clamp(-1.0, 1.0)) * 180 / Double.pi
        return _wFront(
            pelvis: pelvis, torso: 180 + lean, head: -lean * 0.8,
            hands: (hip + Offset(0.17, 0.1), hip + Offset(-0.17, 0.1)), stance: 0.2)
    }

    static func _wTwist(_ t: Double) -> Rig {
        let twist: Double = 62 * sin(2 * Double.pi * t)
        let r = _wFront(
            pelvis: (0, 0.91, 0), twist: twist,
            arms: [(0.11, -0.04, 0.27), (0.03, -0.05, 0.55), (-0.11, -0.04, 0.27), (-0.03, -0.05, 0.55)], stance: 0.22)
        return Rig(r.j.merging(["head": r["head"] + Offset(0.05 * sin(twist * Double.pi / 180), 0)]) { _, b in b })
    }

    static func _wSideBend() -> FigureDef {
        let keys: [Key] = [
            (Pose(upper: 8, fore: 10), 0.5, 2.2),
            (Pose(torso: 154, upper: 6, fore: 0, upper2: 168, fore2: 222), 1.6, 2.2),
            (Pose(upper: 8, fore: 10), 0.5, 2.2),
            (Pose(torso: 206, upper: 168, fore: 222, upper2: 6, fore2: 0), 1.6, 2.2),
        ]
        return FigureDef(
            seconds: keysSeconds(keys),
            rig: { t in
                let p = keyframes(keys, t)
                return _wFront(
                    pelvis: (0, 0.91, 0), torso: p.torso, head: (180 - p.torso) * 0.3, upper: p.upper, fore: p.fore,
                    upper2: p.upper2, fore2: p.fore2, stance: 0.2)
            }, still: keyT(keys, 1), highlight: ["torso"], frontView: true)
    }

    static func _wJack(_ t: Double) -> Rig {
        let p: Double = 2 * Double.pi * t
        let open: Double = (1 - cos(p)) / 2
        let s: Double = sin(p)
        let stance: Double = 0.13 + 0.3 * open
        let leg: Double = Bones.thigh + Bones.shin - 0.02
        let drop: Double = leg - sqrt(leg * leg - (stance - 0.1) * (stance - 0.1))
        return _wFront(
            pelvis: (0, 0.93 - drop, 0), upper: 10 + 158 * open, fore: 12 + 166 * open, stance: stance,
            lift: 0.08 * s * s)
    }

    static func _wInchworm() -> FigureDef {
        let toe = Offset(0.15, 0)
        let stand = Pose(upper: 4, fore: 8, anchor: "toe", at: toe)
        let fold = Pose(torso: 36, head: 10, thigh: 40, shin: -12, anchor: "toe", at: toe)
        let pike = Pose(torso: 58, thigh: -26, shin: -26, foot: 52, anchor: "toe", at: toe)
        let plank = Pose(torso: 109, head: -4, thigh: -71, shin: -71, foot: 20, anchor: "toe", at: toe)
        func under(_ p: Pose, _ ahead: Double) -> Offset { Offset(resolve(p)["shoulder"].dx + ahead, 0) }
        let hang = resolve(stand)["wrist"]
        let down = under(fold, 0.42)
        let out = under(pike, 0.12)
        let flat = under(plank, 0)
        func at(_ p: Pose, _ h: Offset) -> Pose { p.copyWith(hand: h, hand2: h) }
        return _wFlow(
            [
                (at(stand, hang), 0, 0.5, 1.3), (at(fold, down), 0.07, 0.3, 1.1), (at(pike, out), 0, 0, 1.0),
                (at(plank, flat), 0, 0.9, 1.0), (at(pike, out), 0, 0, 1.1), (at(fold, down), 0.07, 0.3, 1.4),
            ], still: 3, highlight: _both(["upper", "fore"]), trace: "hip")
    }

    static func _wCatCow() -> FigureDef {
        let hand = Offset(0.5, 0)
        func p(_ torso: Double, _ head: Double) -> Pose {
            Pose(
                torso: torso, head: head, thigh: 0, shin: -90, foot: -100, anchor: "knee", at: Offset.zero, hand: hand,
                hand2: hand)
        }
        return _wFlow(
            [(p(102, -62), 0.13, 0.9, 2.1), (p(98, 52), -0.12, 0.9, 2.1)], still: 0, highlight: ["torso", "neck"],
            back: _wMat(-0.6, 0.75), extent: Rect.fromLTRB(-0.6, 0, 0.75, 0.1))
    }

    static func _wChildsPose() -> FigureDef {
        let hand = Offset(0.62, 0.02)
        func p(_ torso: Double) -> Pose {
            Pose(
                torso: torso, head: 8, thigh: 42, shin: -90, foot: -96, anchor: "knee", at: Offset.zero, hand: hand,
                hand2: hand)
        }
        return _wFlow(
            [(p(68), 0.05, 0.6, 3.2), (p(71), 0.08, 0.6, 3.6)], still: 0, highlight: ["torso", "neck"],
            back: _wMat(-0.75, 0.85), extent: Rect.fromLTRB(-0.75, 0, 0.85, 0.1))
    }

    static func _wDownDog() -> FigureDef {
        let hand = Offset(1.1, 0)
        func p(_ ankle: Offset, _ foot: Double, _ ankle2: Offset, _ foot2: Double) -> Pose {
            Pose(
                torso: 42, head: 2, foot: foot, foot2: foot2, anchor: "hip", at: Offset(0.4, 0.8), hand: hand,
                hand2: hand, ankle: ankle, ankle2: ankle2)
        }
        let flat = Offset(0.02, 0.02)
        let up = Offset(0.1, 0.1)
        return _wFlow(
            [
                (p(flat, 92, flat, 92), 0, 0.8, 0.7), (p(up, 32, flat, 92), 0, 0.4, 0.7),
                (p(flat, 92, flat, 92), 0, 0.2, 0.7), (p(flat, 92, up, 32), 0, 0.4, 0.7),
            ], still: 0, highlight: ["torso", "thigh", "shin"], back: _wMat(-0.25, 1.3),
            extent: Rect.fromLTRB(-0.25, 0, 1.3, 0.1))
    }

    static func _wHipFlexor() -> FigureDef {
        let front = Offset(0.62, 0)
        func p(_ thigh: Double, _ torso: Double, _ upper: Double, _ fore: Double) -> Pose {
            Pose(
                torso: torso, head: 180 - torso, thigh: thigh, shin: -88, foot: -98, foot2: 90, upper: upper,
                fore: fore, anchor: "knee", at: Offset.zero, ankle2: front)
        }
        func onKnee(_ pose: Pose) -> Pose { pose.copyWith(hand2: resolve(pose)["knee2"] + Offset(0.02, 0.05)) }
        return _wFlow(
            [(onKnee(p(-6, 178, 4, 10)), 0, 0.6, 2.0), (onKnee(p(-30, 186, 176, 190)), 0, 2.4, 2.0)], still: 1,
            highlight: ["thigh", "torso"], trace: "hip", back: _wMat(-0.65, 0.85),
            extent: Rect.fromLTRB(-0.65, 0, 0.85, 0.1))
    }

    static func _wHamstring() -> FigureDef {
        let heel = Offset(0.36, 0.045)
        func p(_ hip: Offset, _ torso: Double, _ head: Double, _ arm: Double) -> Pose {
            Pose(
                torso: torso, head: head, foot: 148, foot2: 90, upper: arm, fore: arm + 6, upper2: arm - 4,
                fore2: arm + 2, anchor: "hip", at: hip, ankle: heel, ankle2: Offset(-0.1, 0))
        }
        return _wFlow(
            [(p(Offset(-0.06, 0.8), 178, 0, 8), 0, 0.6, 2.0), (p(Offset(-0.2, 0.72), 116, 14, 36), 0, 2.2, 1.8)],
            still: 1, highlight: ["thigh", "shin"], trace: "shoulder")
    }

    static func _wWorldsGreatest() -> FigureDef {
        let ankle = Offset(0.5, 0)
        let rear = Offset(-0.78, 0.05)
        let floor = Offset(0.44, 0)
        let base = Pose(
            torso: 112, head: 12, foot: 90, foot2: 25, anchor: "hip", at: Offset(0, 0.38), ankle: ankle, ankle2: rear)
        let open = base.copyWith(head: 70, hand2: floor)
        let sky = resolve(open)["shoulder"] + Offset(0.02, 0.56)
        return _wFlow(
            [(base.copyWith(hand: floor, hand2: floor), 0, 0.5, 1.3), (open.copyWith(hand: sky), 0, 1.6, 1.3)],
            still: 1, highlight: ["upper", "fore", "torso"], trace: "wrist", back: _wMat(-1.0, 0.8),
            extent: Rect.fromLTRB(-1.0, 0, 0.8, 0.1))
    }
    static func _wOpenBook() -> FigureDef {
        let keys: [Key] = [(Pose(torso: 0), 0.6, 2.4), (Pose(torso: 176), 1.6, 2.4)]
        let reach: Double = Bones.upper + Bones.fore
        let hip = Offset(-0.5, 0)
        let knee = Offset(-0.5, -0.44)
        let ankle = Offset(-0.93, -0.42)
        let under = Offset(0.03, -0.03)
        return FigureDef(
            seconds: keysSeconds(keys),
            rig: { t in
                let a: Double = keyframes(keys, t).torso * Double.pi / 180
                let b: Double = 0.55 * a
                let top = Offset(0.05 * cos(b), 0.17 * sin(b))
                let wrist = top + Offset(0.5 * sin(a), -cos(a)) * reach
                let bottom = -top
                let wrist2 = bottom + Offset(0.04, -reach)
                return Rig([
                    "hip": hip, "shoulder": Offset.zero, "neck": Offset(Bones.neck, 0),
                    "head": Offset(Bones.neck + Bones.headRadius, 0.05 * (1 - cos(a)) / 2), "armRoot": top,
                    "armRoot2": bottom, "elbow": Offset.lerp(top, wrist, Bones.upper / reach)!, "wrist": wrist,
                    "elbow2": Offset.lerp(bottom, wrist2, Bones.upper / reach)!, "wrist2": wrist2, "legRoot": hip,
                    "knee": knee, "ankle": ankle, "heel": ankle + Offset(0.05, 0), "toe": ankle + Offset(-0.15, -0.02),
                    "legRoot2": hip + under, "knee2": knee + under, "ankle2": ankle + under,
                    "heel2": ankle + under + Offset(0.05, 0), "toe2": ankle + under + Offset(-0.15, -0.02),
                ])
            }, still: keyT(keys, 1), highlight: ["upper", "fore", "torso"], trace: "wrist",
            back: { c, r, t in
                c.path(
                    [Offset(-1.15, -0.35), Offset(0.45, -0.35), Offset(0.45, 0.35), Offset(-1.15, 0.35)], faint: true,
                    close: true)
            }, floor: false, extent: Rect.fromLTRB(-1.15, -0.8, 0.45, 0.8), frontView: true)
    }

    static func _wShoulderRolls(_ t: Double) -> Rig {
        let p: Double = 2 * Double.pi * t
        let roll = Offset(-0.1 * sin(p), 0.1 * cos(p))
        let swing: Double = -10 * sin(p)
        let r = resolve(Pose(upper: 6 + swing, fore: 20 + swing, upper2: 2 + swing, fore2: 16 + swing))
        return Rig(
            r.j.merging([
                "shoulder": r["shoulder"] + roll, "armRoot": r["shoulder"] + roll, "armRoot2": r["shoulder"] + roll,
                "elbow": r["elbow"] + roll, "wrist": r["wrist"] + roll, "elbow2": r["elbow2"] + roll,
                "wrist2": r["wrist2"] + roll,
            ]) { _, b in b })
    }

    static func _wAnkleBounce() -> FigureDef {
        func p(_ knee: Double, _ foot: Double, _ rise: Double) -> Pose {
            Pose(
                torso: 178, head: 2, thigh: knee, shin: -knee, foot: foot, upper: 10, fore: 60, upper2: 4, fore2: 54,
                anchor: "toe", at: Offset(0.15, rise))
        }
        return _keys(
            [(p(12, 66, 0), 0.03, 0.2), (p(0, 42, 0.1), 0.02, 0.2)], still: 1, highlight: _both(["shin", "foot"]),
            trace: "heel")
    }

}
