import Foundation

extension Fig {
    static func _both(_ s: [String]) -> Set<String> { Set(s + s.map { "\($0)2" }) }

    static func _keys(
        _ keys: [Key], still: Int, highlight: Set<String> = [], trace: String? = nil, back: PropsAt? = nil,
        front: PropsAt? = nil, ground: Bool = false, extent: Rect? = nil, frontView: Bool = false, floor: Bool = true,
        pulse: ((Double) -> Double)? = nil, adjust: ((Pose, Rig) -> Pose)? = nil
    ) -> FigureDef {
        FigureDef(
            seconds: keysSeconds(keys),
            rig: { t in
                var p = keyframes(keys, t)
                var r = frontView ? resolveFront(p) : resolve(p)
                if let adjust {
                    p = adjust(p, r)
                    r = frontView ? resolveFront(p) : resolve(p)
                }
                return ground ? _ground(r) : r
            }, still: keyT(keys, still), highlight: highlight, trace: trace, back: back, front: front, floor: floor,
            extent: extent, frontView: frontView, pulse: pulse)
    }

    static func _ground(_ r: Rig) -> Rig {
        let low: Double = ["toe", "heel", "toe2", "heel2"].map({ k in r[k].dy }).reduce(Double.infinity, min)
        return r.shifted(Offset(0, -low))
    }

    static func _dumbbells(_ c: PropCanvas, _ r: Rig, _ both: Bool = true) {
        if both { c.circle(r["wrist2"], 0.06) }
        c.circle(r["wrist"], 0.065)
    }

    static func _bump(_ phase: Double, _ centre: Double, _ width: Double) -> Double {
        var d: Double = mod(phase - centre, 2 * Double.pi)
        if d > Double.pi { d -= 2 * Double.pi }
        return exp(-(d / width) * (d / width))
    }

    static func _gait(
        _ t: Double, hipAmp: Double, hipMid: Double, swing: Double, load: Double, armAmp: Double, elbow: Double,
        lean: Double
    ) -> Rig {
        func leg(_ p: Double) -> (Double, Double, Double) {
            let hip: Double = hipMid + hipAmp * cos(p)
            let flex: Double =
                swing * _bump(p, 1.4 * Double.pi, 0.38 * Double.pi) + load * _bump(p, 0.2 * Double.pi, 0.2 * Double.pi)
            let shin: Double = hip - flex
            let foot: Double = shin + 90 - 25 * _bump(p, 0.95 * Double.pi, 0.18 * Double.pi)
            return (hip, shin, foot)
        }

        let p: Double = 2 * Double.pi * t
        let (h1, s1, f1) = leg(p)
        let (h2, s2, f2) = leg(p + Double.pi)
        let a1: Double = -armAmp * cos(p)
        return _ground(
            resolve(
                Pose(
                    torso: 180 - lean, head: lean * 0.6, thigh: h1, shin: s1, foot: f1, thigh2: h2, shin2: s2,
                    foot2: f2, upper: a1, fore: a1 + elbow, upper2: -a1, fore2: -a1 + elbow, anchor: "hip",
                    at: Offset(0, 1))))
    }

    nonisolated(unsafe) static let figureDefs: [String: FigureDef] = {
        var m: [String: FigureDef] = [:]
        m["squat"] = _keys(
            [
                (Pose(upper: 12, fore: 20), 0.6, 1.5),
                (Pose(torso: 145, head: 18, thigh: 88, shin: -32, upper: 82, fore: 86), 0.3, 1.3),
            ], still: 1, highlight: _both(["thigh", "shin"]), trace: "hip")
        m["gobletSquat"] = _squatFigure(heelsUp: false, held: _Held.dumbbell)
        m["gobletSquatKb"] = _squatFigure(heelsUp: false, held: _Held.kettlebell)
        m["heelsUpSquat"] = _squatFigure(heelsUp: true, held: _Held.none)
        m["heelsUpSquatDb"] = _squatFigure(heelsUp: true, held: _Held.dumbbell)
        m["heelsUpSquatKb"] = _squatFigure(heelsUp: true, held: _Held.kettlebell)
        m["splitSquat"] = _splitSquat()
        m["splitSquatBodyweight"] = _splitSquat(dumbbells: false)
        m["reverseLunge"] = _reverseLunge()
        m["reverseLungeDb"] = _reverseLunge(dumbbells: true)
        m["stepUp"] = _stepUp()
        m["stepUpDb"] = _stepUp(dumbbells: true)
        m["stepUpStairs"] = _stepUp(stairs: true)
        m["romanianDeadlift"] = _keys(
            _hingeKeys, still: 1, highlight: _both(["thigh"]), trace: "wrist", front: { c, r, t in _dumbbells(c, r) })
        m["romanianDeadliftKb"] = _keys(
            _hingeKeys, still: 1, highlight: _both(["thigh"]), trace: "wrist",
            front: { c, r, t in _kettlebell(c, r["wrist"], Offset(0, -1)) })
        m["oneLegDeadlift"] = _keys(
            [
                (Pose(thigh2: 8, shin2: -40, foot2: 50, upper: 2, fore: 2), 0.4, 1.6),
                (
                    Pose(
                        torso: 100, head: 10, thigh: 25, shin: -6, thigh2: -80, shin2: -80, foot2: 2, upper: 0, fore: 0),
                    0.4, 1.4
                ),
            ], still: 1, highlight: ["thigh", "shin"], front: { c, r, t in _dumbbells(c, r, false) })
        m["hipThrust"] = _hipThrust()
        m["hipThrustDb"] = _hipThrust(dumbbell: true)
        m["calfRaise"] = _calfRaise()
        m["calfRaiseDb"] = _calfRaise(dumbbell: true)
        m["legCurl"] = _legCurl()
        m["pushUp"] = _pushUp()
        m["pikePushUp"] = _pikePushUp()
        m["floorPress"] = _floorPress()
        m["overheadPress"] = _keys(
            _pressKeys, still: 1, highlight: _both(["upper", "fore"]), trace: "wrist",
            front: { c, r, t in
                _frontDumbbell(c, r["wrist"])
                _frontDumbbell(c, r["wrist2"])
            }, frontView: true)
        m["bandPress"] = _bandPress()
        m["row"] = _keys(
            _rowKeys, still: 1, highlight: _both(["upper", "fore"]), trace: "wrist",
            front: { c, r, t in _dumbbells(c, r) })
        m["oneArmRow"] = _oneArmRow()
        m["towelRow"] = _towelRow()
        m["bandRow"] = _bandRow()
        m["pullUp"] = FigureDef(
            seconds: keysSeconds(_pullUpKeys), rig: { t in resolve(keyframes(_pullUpKeys, t)) },
            still: keyT(_pullUpKeys, 1), highlight: _both(["upper", "fore"]), trace: "shoulder",
            back: { c, r, t in
                c.line(Offset(-0.5, 0), Offset(0.5, 0), weight: 0.6, faint: true)
                c.circle(Offset.zero, 0.035)
            }, floor: false, extent: Rect.fromLTRB(-0.5, -0.05, 0.5, 0.05))
        m["assistedPullUp"] = _assistedPullUp()
        m["hollowHold"] = _hold(
            Pose(
                torso: -100, head: -18, thigh: 100, shin: 100, foot: 112, upper: -112, fore: -110, anchor: "hip",
                at: Offset(0, 0.06)),
            Pose(
                torso: -102, head: -21, thigh: 101.5, shin: 101.5, foot: 113, upper: -115, fore: -113, anchor: "hip",
                at: Offset(0, 0.06)), highlight: ["torso", "thigh", "thigh2"])
        m["sidePlank"] = _sidePlank()
        m["plank"] = _hold(
            Pose(torso: 96, thigh: -84, shin: -84, foot: 10, upper: 0, fore: 90, anchor: "elbow", at: Offset.zero),
            Pose(
                torso: 96.6, head: 4, thigh: -83.4, shin: -83.4, foot: 10.6, upper: 0, fore: 90, anchor: "elbow",
                at: Offset.zero), highlight: ["torso"])
        m["swing"] = _swing(held: _Held.kettlebell)
        m["swingDb"] = _swing(held: _Held.dumbbell)
        m["walk"] = FigureDef(
            seconds: 1.1,
            rig: { t in _gait(t, hipAmp: 20, hipMid: 3, swing: 58, load: 12, armAmp: 16, elbow: 14, lean: 2) },
            still: 0, highlight: _both(["thigh", "shin"]), scroll: 1.4)
        m["briskWalk"] = FigureDef(
            seconds: 0.95,
            rig: { t in _gait(t, hipAmp: 24, hipMid: 4, swing: 64, load: 15, armAmp: 34, elbow: 80, lean: 5) },
            still: 0, highlight: _both(["thigh", "shin"]), scroll: 1.6)
        m["run"] = FigureDef(
            seconds: 0.72,
            rig: { t in _gait(t, hipAmp: 30, hipMid: 12, swing: 105, load: 25, armAmp: 38, elbow: 95, lean: 9) },
            still: 0.1, highlight: _both(["thigh", "shin"]), scroll: 2.4)
        m["cycle"] = FigureDef(
            seconds: 0.7, rig: _cycle, still: 0.1, highlight: _both(["thigh", "shin"]), back: _bike,
            front: { c, r, t in
                let p = _pedal(t)
                c.line(_crank, p, weight: 0.8)
            }, extent: Rect.fromLTRB(-0.8, 0, 1.1, 1.3))
        m["rowErg"] = _rowErg()
        m["elliptical"] = FigureDef(
            seconds: 1.15, rig: _elliptical, still: 0, highlight: _both(["thigh", "shin"]),
            back: { c, r, t in
                c.line(Offset(-0.45, 0.06), Offset(0.85, 0.06))
                c.line(Offset(0.7, 0.06), Offset(0.7, 0.3))
                c.path(
                    (0...32).map { i in
                        _ellipseCentre
                            + Offset(0.23 * cos(Double(i) * Double.pi / 16), 0.07 * sin(Double(i) * Double.pi / 16))
                    }, faint: true)
                c.line(Offset(0.7, 0.3), r["wrist2"], weight: 0.7, faint: true)
            },
            front: { c, r, t in
                c.line(Offset(0.7, 0.3), r["wrist"], weight: 0.7)
                c.line(r["heel"], r["toe"], weight: 0.6)
            }, extent: Rect.fromLTRB(-0.45, 0, 0.85, 1.1))
        m["stairs"] = FigureDef(
            seconds: 1.2, rig: _stairs, still: 0.1, highlight: _both(["thigh", "shin"]),
            back: { c, r, t in
                let s: Double = mod(2 * t, 1)
                var pts: [Offset] = []
                for k in -5...7 {
                    let x = Double(k)
                    pts.append(Offset(0.28 * x, 0.18 * x) - Offset(0.28, 0.18) * s)
                    pts.append(Offset(0.28 * (x + 1), 0.18 * x) - Offset(0.28, 0.18) * s)
                }
                c.path(_clipX(pts, -0.6, 0.8))
            }, floor: false, extent: Rect.fromLTRB(-0.6, -0.4, 0.8, 0))
        m["breathe"] = _keys(
            [(Pose(upper: 10, fore: 12), 0.6, 4), (Pose(upper: 166, fore: 170), 1.2, 5.5)], still: 1,
            highlight: ["torso"], trace: "wrist", frontView: true)
        m["hammock"] = _hammock()
        m["stretch"] = _stretch()
        m["generic"] = _keys(
            [
                (Pose(anchor: "hip", at: Offset(0, 1)), 0, 0.4),
                (
                    Pose(
                        thigh: 75, shin: 2, foot: 80, thigh2: 0, shin2: 0, foot2: 90, upper: -22, fore: -10, upper2: 25,
                        fore2: 60, anchor: "hip", at: Offset(0, 1)), 0.1, 0.4
                ), (Pose(anchor: "hip", at: Offset(0, 1)), 0, 0.4),
                (
                    Pose(
                        thigh: 0, shin: 0, foot: 90, thigh2: 75, shin2: 2, foot2: 80, upper: 25, fore: 60, upper2: -22,
                        fore2: -10, anchor: "hip", at: Offset(0, 1)), 0.1, 0.4
                ),
            ], still: 1, highlight: _both(["thigh"]), ground: true)
        m["backSquat"] = _barbellSquat(front: false)
        m["frontSquat"] = _barbellSquat(front: true)
        m["deadlift"] = _deadlift()
        m["romanianDeadliftBar"] = _keys(
            _hingeKeys, still: 1, highlight: _both(["thigh"]), trace: "wrist",
            back: { c, r, t in _plate(c, r["wrist"]) }, front: { c, r, t in _barEnd(c, r["wrist"]) })
        m["rowBar"] = _keys(
            _rowKeys, still: 1, highlight: _both(["upper", "fore"]), trace: "wrist",
            back: { c, r, t in _plate(c, r["wrist"]) }, front: { c, r, t in _barEnd(c, r["wrist"]) })
        m["hipThrustBar"] = _hipThrust(barbell: true)
        m["benchPress"] = _benchPress(incline: false)
        m["inclinePress"] = _benchPress(incline: true)
        m["overheadPressBar"] = _overheadPressBar()
        m["latPulldown"] = _latPulldown()
        m["cableRow"] = _cableRow()
        m["legPress"] = _legPress()
        m["legExtension"] = _seatedLeg(curl: false)
        m["legCurlMachine"] = _seatedLeg(curl: true)
        m["facePull"] = _facePull()
        m.merge(_warmupFigures) { a, _ in a }
        m.merge(_homeFigures) { a, _ in a }
        return m
    }()
    static func _bench(_ c: PropCanvas, _ left: Double, _ right: Double, _ top: Double) {
        c.box(Rect.fromLTRB(left, top - 0.1, right, top))
        c.line(Offset(left + 0.06, top - 0.1), Offset(left + 0.06, 0))
        c.line(Offset(right - 0.06, top - 0.1), Offset(right - 0.06, 0))
    }

    static func _splitSquat(dumbbells: Bool = true) -> FigureDef {
        let rear = Offset(-0.78, 0.47)
        func arms(_ p: Pose) -> Pose { dumbbells ? p : _handsOnHips(p) }
        let keys: [Key] = [
            (Pose(torso: 172, thigh: 15, shin: -5, foot2: -92, upper: 0, fore: 0, ankle2: rear), 0.4, 1.6),
            (Pose(torso: 164, thigh: 86, shin: -14, foot2: -92, upper: 0, fore: 0, ankle2: rear), 0.3, 1.2),
        ]
        return _keys(
            keys.map { (arms($0.0), $0.1, $0.2) }, still: 1, highlight: ["thigh", "shin"], trace: "hip",
            back: { c, r, t in _bench(c, -1.25, -0.62, 0.45) },
            front: dumbbells ? { c, r, t in _dumbbells(c, r) } : nil, extent: Rect.fromLTRB(-1.25, 0, -0.62, 0.45))
    }

    static func _pushUp() -> FigureDef {
        let up = Pose(torso: 109, thigh: -71, shin: -71, foot: 20, anchor: "toe")
        let down = Pose(torso: 99.5, thigh: -80.5, shin: -80.5, foot: 10, anchor: "toe")
        let hand = Offset(resolve(up)["shoulder"].dx, 0)
        return _keys(
            [(up.copyWith(hand: hand, hand2: hand), 0.3, 1.4), (down.copyWith(hand: hand, hand2: hand), 0.25, 0.9)],
            still: 1, highlight: _both(["upper", "fore"]), trace: "shoulder")
    }

    static func _pikePushUp() -> FigureDef {
        let hand = Offset(0.9, 0)
        return _keys(
            [
                (Pose(torso: 50, thigh: -30, shin: -30, foot: 40, anchor: "toe", hand: hand, hand2: hand), 0.3, 1.4),
                (
                    Pose(torso: 35, head: -5, thigh: -40, shin: -40, foot: 50, anchor: "toe", hand: hand, hand2: hand),
                    0.25, 1.0
                ),
            ], still: 1, highlight: _both(["upper", "fore"]), trace: "head")
    }

    static let _pullUpKeys: [Key] = [
        (Pose(torso: 180, thigh: 8, shin: -6, foot: 40, upper: 176, fore: 178, anchor: "wrist"), 0.4, 1.1),
        (Pose(torso: 178, head: 6, thigh: 14, shin: -10, foot: 40, upper: 22, fore: 174, anchor: "wrist"), 0.4, 1.6),
    ]
    static func _hold(_ a: Pose, _ b: Pose, highlight: Set<String>) -> FigureDef {
        let keys: [Key] = [(a, 0.5, 1.6), (b, 0.3, 2.2)]
        // Brightest at the end of the breath out, dimmest at the top of the breath in.
        let peak: Double = 0.92
        return _keys(keys, still: 0, highlight: highlight, pulse: { t in 0.5 + 0.5 * cos(2 * Double.pi * (t - peak)) })
    }

    static let _crank: Offset = Offset(0.12, 0.29)
    static func _pedal(_ t: Double, _ phase: Double = 0) -> Offset {
        let a: Double = Double.pi / 2 - 2 * Double.pi * t + phase
        return _crank + Offset(cos(a), sin(a)) * 0.17
    }

    static func _cycle(_ t: Double) -> Rig {
        let hip = Offset(0, 0.95)
        let bar = Offset(0.68, 1.08)
        func ankle(_ pedal: Offset) -> Offset { pedal - dir(80) * 0.07 }
        return resolve(
            Pose(
                torso: 140, head: 22, foot: 80, anchor: "hip", at: hip, hand: bar, hand2: bar, ankle: ankle(_pedal(t)),
                ankle2: ankle(_pedal(t, Double.pi))))
    }

    static func _bike(_ c: PropCanvas, _ r: Rig, _ t: Double) {
        let rear = Offset(-0.45, 0.33)
        let front = Offset(0.75, 0.33)
        let seat = Offset(-0.02, 0.86)
        let head = Offset(0.58, 0.9)
        c.circle(rear, 0.33, fill: false)
        c.circle(front, 0.33, fill: false)
        c.path([rear, _crank, seat, rear], close: true)
        c.path([seat, head, _crank])
        c.line(head, front)
        c.line(head, Offset(0.66, 1.06))
        c.line(Offset(-0.12, 0.9), Offset(0.08, 0.9), weight: 1.2)
        c.line(_crank, _pedal(t, Double.pi), weight: 0.8, faint: true)
    }

    static func _rowErg() -> FigureDef {
        let foot = Offset(0.65, 0.2)
        func p(_ hipX: Double, _ torso: Double, _ head: Double, _ handle: Offset) -> Pose {
            Pose(
                torso: torso, head: head, foot: 135, anchor: "hip", at: Offset(hipX, 0.38), hand: handle, hand2: handle,
                ankle: foot, ankle2: foot)
        }
        let keys: [Key] = [
            (p(0.25, 150, 22, Offset(0.9, 0.52)), 0.1, 0.45), (p(0.0, 155, 20, Offset(0.68, 0.53)), 0, 0.35),
            (p(-0.19, 195, -12, Offset(-0.08, 0.64)), 0.15, 0.4), (p(-0.19, 168, 6, Offset(0.4, 0.58)), 0, 0.9),
        ]
        return FigureDef(
            seconds: keysSeconds(keys), rig: { t in resolve(keyframes(keys, t)) }, still: keyT(keys, 0),
            highlight: ["thigh", "shin", "thigh2", "shin2", "torso"], trace: "wrist",
            back: { c, r, t in
                let fly = Offset(1.1, 0.45)
                c.line(Offset(-0.45, 0.27), Offset(1.0, 0.27))
                c.line(Offset(-0.4, 0.27), Offset(-0.4, 0))
                c.line(Offset(1.1, 0.3), Offset(1.1, 0))
                c.circle(fly, 0.15, fill: false)
                c.line(Offset(0.6, 0.1), Offset(0.82, 0.36), weight: 1.2)
                c.box(Rect.fromCenter(center: r["hip"] - Offset(0, 0.07), width: 0.26, height: 0.05), radius: 0.02)
                c.line(fly, r["wrist"], weight: 0.5, faint: true)
            }, front: { c, r, t in c.line(r["wrist"] + Offset(0, 0.05), r["wrist"] - Offset(0, 0.05), weight: 1.4) },
            extent: Rect.fromLTRB(-0.45, 0, 1.25, 0.6))
    }

    static let _ellipseCentre: Offset = Offset(0.05, 0.2)
    static func _elliptical(_ t: Double) -> Rig {
        let a: Double = -2 * Double.pi * t
        func pedal(_ x: Double) -> Offset { _ellipseCentre + Offset(0.23 * cos(x), 0.07 * sin(x)) }
        func handle(_ x: Double) -> Offset { Offset(0.48 - 0.13 * cos(x), 1.02 + 0.03 * sin(x)) }
        return resolve(
            Pose(
                torso: 178, head: 2, foot: 85, anchor: "hip", at: Offset(0, 1.0), hand: handle(a + Double.pi),
                hand2: handle(a), ankle: pedal(a) - dir(85) * 0.06, ankle2: pedal(a + Double.pi) - dir(85) * 0.06))
    }

    static func _stairs(_ t: Double) -> Rig {
        let s: Double = mod(2 * t, 1)
        let second = mod(2 * t, 2) >= 1
        let rise = Offset(0.28, 0.18)
        func bez(_ u: Double) -> Offset {
            let p0 = Offset(0.08, 0)
            let p1 = Offset(0.08, 0.42)
            let p2 = Offset(0.5, 0.52)
            let p3 = Offset(0.64, 0.36)
            let v: Double = 1 - u
            return p0 * (v * v * v) + p1 * (3 * v * v * u) + p2 * (3 * v * u * u) + p3 * (u * u * u)
        }

        let stance = Offset(0.36, 0.18) - rise * s
        let swing = bez(s) - rise * s
        let arm: Double = 22 * cos(2 * Double.pi * t)
        return resolve(
            Pose(
                torso: 172, head: 6, foot: 90, upper: arm, fore: arm + 35, upper2: -arm, fore2: -arm + 35,
                anchor: "hip", at: Offset(0.02, 0.86), ankle: second ? swing : stance, ankle2: second ? stance : swing))
    }

    static func _frontDumbbell(_ c: PropCanvas, _ w: Offset) {
        c.line(w - Offset(0.09, 0), w + Offset(0.09, 0), weight: 1.2)
        c.box(Rect.fromCenter(center: w - Offset(0.09, 0), width: 0.05, height: 0.12), radius: 0.015)
        c.box(Rect.fromCenter(center: w + Offset(0.09, 0), width: 0.05, height: 0.12), radius: 0.015)
    }

    static func _hipThrust(barbell: Bool = false, dumbbell: Bool = false) -> FigureDef {
        // With a bar both feet are down; otherwise one leg is lifted.
        let shoulder = Offset(0, 0.44)
        let foot = Offset(0.93, 0)
        func p(_ torso: Double, _ head: Double, _ upper: Double, _ fore: Double, _ thigh2: Double, _ shin2: Double)
            -> Pose
        {
            Pose(
                torso: torso, head: head, foot: 90, thigh2: thigh2, shin2: shin2, foot2: barbell ? 90 : shin2 + 90,
                upper: upper, fore: fore, anchor: "shoulder", at: shoulder, ankle: foot, ankle2: barbell ? foot : nil)
        }
        return _keys(
            [(p(-120, -25, 70, 76, 118, 118), 0.3, 1.0), (p(-90, -45, 98, 96, 135, 135), 0.8, 1.3)], still: 1,
            highlight: barbell ? _both(["thigh"]) : ["thigh"], trace: "hip",
            back: { c, r, t in
                _bench(c, -0.55, 0.06, 0.38)
                if barbell { _plate(c, _onFloor(r["hip"])) }
            },
            front: barbell
                ? { c, r, t in _barEnd(c, _onFloor(r["hip"])) }
                : dumbbell ? { c, r, t in c.circle(_onHip(r), 0.065) } : nil,
            extent: Rect.fromLTRB(-0.55, 0, 0.06, 0.38),
            adjust: dumbbell
                ? { p, r in
                    let grip = _onHip(r) + Offset(0.03, 0)
                    return p.copyWith(hand: grip, hand2: grip)
                } : nil)
    }

    static func _legCurl() -> FigureDef {
        let shoulder = Offset(0, 0.07)
        func p(_ torso: Double, _ ankle: Offset) -> Pose {
            Pose(
                torso: torso, head: -86 - torso, foot: 150, upper: 93, fore: 92, anchor: "shoulder", at: shoulder,
                ankle: ankle, ankle2: ankle)
        }
        return _keys(
            [(p(-68, Offset(0.86, 0.07)), 0.4, 1.4), (p(-81, Offset(1.3, 0.07)), 0.3, 1.0)], still: 0,
            highlight: _both(["thigh"]), trace: "heel",
            front: { c, r, t in
                c.box(Rect.fromCenter(center: Offset(r["heel"].dx, 0.0175), width: 0.3, height: 0.035), radius: 0.015)
            })
    }

    static func _floorPress() -> FigureDef {
        let foot = Offset(-0.5, 0)
        func p(_ upper: Double, _ fore: Double) -> Pose {
            Pose(
                torso: 90, head: 0, foot: -90, upper: upper, fore: fore, anchor: "hip", at: Offset(0, 0.11),
                ankle: foot, ankle2: foot, legBend: -1)
        }
        return _keys(
            [(p(178, 180), 0.4, 1.8), (p(285, 178), 0.4, 1.0)], still: 0, highlight: _both(["upper", "fore"]),
            trace: "wrist", front: { c, r, t in _dumbbells(c, r) })
    }

    static func _sidePlank() -> FigureDef {
        let base = Pose(torso: 102, thigh: -78, shin: -78, foot: -90, upper: 0, fore: 90, anchor: "elbow")
        let at = resolve(base)
        let hand = at["hip"] + Offset(0.04, 0.06)
        return _hold(
            base.copyWith(hand2: hand),
            base.copyWith(torso: 102.8, head: 4, thigh: -77.2, shin: -77.2, hand2: hand + Offset(0, 0.006)),
            highlight: ["torso"])
    }

    static func _stretch() -> FigureDef {
        let down = Pose(upper: 8, fore: 10)
        let up = Pose(upper: 162, fore: 168)
        return _keys(
            [
                (down, 0.5, 3), (up, 0.8, 2.5), (Pose(torso: 164, upper: 162, fore: 168), 2, 2.5), (up, 0.4, 2.5),
                (Pose(torso: 196, upper: 162, fore: 168), 2, 2.5), (up, 0.4, 3),
            ], still: 2, highlight: ["torso"], frontView: true)
    }

    static func _clipX(_ pts: [Offset], _ left: Double, _ right: Double) -> [Offset] {
        var out: [Offset] = []
        for i in 0..<(pts.count - 1) {
            let a = pts[i]
            let b = pts[i + 1]
            if b.dx < left || a.dx > right { continue }
            func at(_ x: Double) -> Offset { b.dx == a.dx ? a : Offset.lerp(a, b, (x - a.dx) / (b.dx - a.dx))! }
            let s = a.dx < left ? at(left) : a
            let e = b.dx > right ? at(right) : b
            if out.isEmpty || out.last != s { out.append(s) }
            out.append(e)
        }
        return out
    }

    static let _hingeKeys: [Key] = [
        (Pose(upper: 4, fore: 4), 0.4, 1.8),
        (Pose(torso: 115, head: 12, thigh: 35, shin: -3, upper: -8, fore: -8), 0.3, 1.3),
    ]
    static let _rowKeys: [Key] = [
        (Pose(torso: 115, head: 25, thigh: 30, shin: -8, upper: 0, fore: 0), 0.3, 0.9),
        (Pose(torso: 115, head: 25, thigh: 30, shin: -8, upper: -75, fore: -8), 0.4, 1.4),
    ]
    static let _plateRadius: Double = 0.22
    static func _plate(_ c: PropCanvas, _ bar: Offset, faint: Bool = false) {
        if !faint {
            c.circle(bar, _plateRadius, fill: false)
            c.circle(bar, 0.12, fill: false)
            return
        }
        c.path(
            (0...40).map { i in
                bar + Offset(cos(Double(i) * Double.pi / 20), sin(Double(i) * Double.pi / 20)) * _plateRadius
            }, faint: true)
    }
    static func _barEnd(_ c: PropCanvas, _ bar: Offset) { c.circle(bar, 0.03) }

    static func _onFloor(_ bar: Offset) -> Offset { Offset(bar.dx, max(bar.dy, _plateRadius)) }

    static func _barbellSquat(front: Bool) -> FigureDef {
        // The arms follow the torso so the bar stays on the shoulders as it leans.
        func p(_ torso: Double, _ head: Double, _ thigh: Double, _ shin: Double) -> Pose {
            Pose(
                torso: torso, head: head, thigh: thigh, shin: shin, upper: front ? torso - 90 : torso - 200,
                fore: front ? torso + 70 : torso - 15)
        }
        let keys: [Key] =
            front
            ? [(p(180, 0, 0, 0), 0.6, 1.5), (p(160, 8, 92, -36), 0.3, 1.3)]
            : [(p(180, 0, 0, 0), 0.6, 1.5), (p(140, 22, 90, -34), 0.3, 1.3)]
        func bar(_ r: Rig) -> Offset {
            let spine = (r["shoulder"] - r["hip"]) / Bones.torso
            let forward = Offset(spine.dy, -spine.dx)
            return r["shoulder"] + forward * (front ? 0.09 : -0.07) - spine * 0.02
        }

        return _keys(
            keys, still: 1, highlight: _both(["thigh", "shin"]), trace: "hip",
            back: { c, r, t in _plate(c, bar(r), faint: true) }, front: { c, r, t in _barEnd(c, bar(r)) },
            extent: Rect.fromLTRB(-0.3, 0, 0.3, 1.7))
    }

    static func _deadlift() -> FigureDef {
        let floorBar = Offset(0.06, _plateRadius)
        let keys: [Key] = [
            (Pose(torso: 120, head: 18, thigh: 72, shin: -24, hand: floorBar, hand2: floorBar), 0.5, 1.3),
            (Pose(hand: Offset(0.04, 0.82), hand2: Offset(0.04, 0.82)), 0.4, 1.5),
        ]
        return _keys(
            keys, still: 0, highlight: _both(["thigh"]), trace: "wrist", back: { c, r, t in _plate(c, r["wrist"]) },
            front: { c, r, t in _barEnd(c, r["wrist"]) })
    }

    static func _benchPress(incline: Bool) -> FigureDef {
        let top: Double = 0.45
        let hip = Offset(0, 0.56)
        let foot = incline ? Offset(0.5, 0.07) : Offset(-0.55, 0.07)
        func p(_ upper: Double, _ fore: Double) -> Pose {
            Pose(
                torso: incline ? 235 : 90, head: incline ? -25 : 0, foot: incline ? 90 : 60, upper: upper, fore: fore,
                anchor: "hip", at: hip, ankle: foot, ankle2: foot, legBend: incline ? 1 : -1)
        }
        let keys: [Key] =
            incline
            ? [(p(172, 175), 0.4, 1.8), (p(15, 150), 0.4, 1.0)] : [(p(178, 180), 0.4, 1.8), (p(285, 178), 0.4, 1.0)]
        return _keys(
            keys, still: 0, highlight: _both(["upper", "fore"]), trace: "wrist",
            back: { c, r, t in
                if incline {
                    let spine = (r["shoulder"] - r["hip"]) / Bones.torso
                    let behind = Offset(-spine.dy, spine.dx) * 0.11
                    c.box(Rect.fromLTRB(-0.12, top - 0.1, 0.3, top))
                    c.line(r["hip"] + behind, r["shoulder"] + behind + spine * 0.12, weight: 1.6)
                    c.line(Offset(0.05, top - 0.1), Offset.zero)
                } else {
                    _bench(c, -0.3, 0.85, top)
                    _plate(c, r["wrist"])
                }
            }, front: { c, r, t in incline ? _dumbbells(c, r) : _barEnd(c, r["wrist"]) },
            extent: incline ? Rect.fromLTRB(-0.55, 0, 0.6, 0.9) : Rect.fromLTRB(-0.3, 0, 0.85, 0.45))
    }

    static func _overheadPressBar() -> FigureDef {
        let keys: [Key] = [(Pose(upper: 50, fore: 172), 0.4, 1.0), (Pose(upper: 160, fore: 165), 0.4, 1.5)]
        return _keys(
            keys, still: 1, highlight: _both(["upper", "fore"]), trace: "wrist",
            front: { c, r, t in
                let y: Double = (r["wrist"].dy + r["wrist2"].dy) / 2
                let reach: Double = max(r["wrist"].dx, -r["wrist2"].dx) + 0.22
                c.line(Offset(-reach - 0.06, y), Offset(reach + 0.06, y), weight: 1.2)
                for side in [-1.0, 1.0] {
                    c.box(
                        Rect.fromCenter(center: Offset(side * reach, y), width: 0.05, height: 2 * _plateRadius),
                        radius: 0.015)
                }
            }, extent: Rect.fromLTRB(-0.75, 1.2, 0.75, 2.4), frontView: true)
    }

    static func _seat(_ c: PropCanvas, _ hip: Offset, back: Double = 0) {
        c.box(Rect.fromLTRB(hip.dx - 0.2, hip.dy - 0.16, hip.dx + 0.25, hip.dy - 0.08))
        c.line(Offset(hip.dx, hip.dy - 0.16), Offset(hip.dx, 0))
        if back > 0 {
            c.line(Offset(hip.dx - 0.16, hip.dy - 0.08), Offset(hip.dx - 0.2, hip.dy - 0.08 + back), weight: 1.6)
        }
    }

    static func _latPulldown() -> FigureDef {
        let hip = Offset(0, 0.58)
        let pulley = Offset(0.03, 2.0)
        func p(_ torso: Double, _ bar: Offset) -> Pose {
            Pose(
                torso: torso, head: 180 - torso + 6, thigh: 90, shin: 0, anchor: "hip", at: hip, hand: bar, hand2: bar,
                armBend: 1)
        }
        let keys: [Key] = [(p(188, Offset(0.0, 1.62)), 0.4, 1.2), (p(196, Offset(0.03, 1.04)), 0.4, 1.6)]
        return _keys(
            keys, still: 1, highlight: _both(["upper", "fore"]), trace: "wrist",
            back: { c, r, t in
                _seat(c, hip)
                c.box(Rect.fromLTRB(0.16, 0.66, 0.42, 0.72), radius: 0.03)
                c.line(r["wrist"], pulley, weight: 0.5, faint: true)
                c.circle(pulley, 0.05, fill: false)
            }, front: { c, r, t in c.circle(r["wrist"], 0.03) }, extent: Rect.fromLTRB(-0.3, 0, 0.5, 2.05))
    }

    static func _cableRow() -> FigureDef {
        let hip = Offset(0, 0.38)
        let foot = Offset(0.78, 0.2)
        let pulley = Offset(1.12, 0.6)
        func p(_ torso: Double, _ hand: Offset) -> Pose {
            Pose(
                torso: torso, head: 180 - torso, foot: 170, anchor: "hip", at: hip, hand: hand, hand2: hand,
                ankle: foot, ankle2: foot)
        }
        let keys: [Key] = [(p(160, Offset(0.72, 0.6)), 0.3, 1.0), (p(182, Offset(0.18, 0.66)), 0.4, 1.5)]
        return _keys(
            keys, still: 1, highlight: _both(["upper", "fore"]), trace: "wrist",
            back: { c, r, t in
                c.box(Rect.fromLTRB(-0.3, 0.22, 0.9, 0.3))
                c.line(Offset(-0.25, 0.22), Offset(-0.25, 0))
                c.line(Offset(0.85, 0.22), Offset(0.85, 0))
                c.line(Offset(0.86, 0.3), Offset(0.86, 0.12), weight: 1.4)
                c.line(Offset(1.15, 0), Offset(1.15, 0.9))
                c.line(r["wrist"], pulley, weight: 0.5, faint: true)
                c.circle(pulley, 0.04, fill: false)
            }, front: { c, r, t in c.circle(r["wrist"], 0.03) }, extent: Rect.fromLTRB(-0.3, 0, 1.2, 0.9))
    }

    static func _legPress() -> FigureDef {
        let hip = Offset(0, 0.45)
        let line: Double = 135
        func p(_ reach: Double) -> Pose {
            let ankle = hip + dir(line) * reach
            return Pose(
                torso: 245, head: -45, foot: 225, upper: 175, fore: 140, anchor: "hip", at: hip,
                hand: Offset(0.08, 0.42), hand2: Offset(0.08, 0.42), ankle: ankle, ankle2: ankle)
        }

        let keys: [Key] = [(p(0.83), 0.4, 1.5), (p(0.42), 0.3, 1.2)]
        return _keys(
            keys, still: 1, highlight: _both(["thigh", "shin"]), trace: "ankle",
            back: { c, r, t in
                let spine = (r["shoulder"] - r["hip"]) / Bones.torso
                let under = Offset(-spine.dy, spine.dx) * 0.1
                c.line(r["hip"] + under, r["shoulder"] + under + spine * 0.12, weight: 1.6)
                c.box(Rect.fromLTRB(-0.2, hip.dy - 0.14, 0.15, hip.dy - 0.08))
                c.line(Offset(0, hip.dy - 0.14), Offset.zero)
                c.line(hip + dir(line) * 0.3, hip + dir(line) * 1.05, weight: 0.6, faint: true)
                c.line(hip + dir(line) * 1.05, Offset((hip + dir(line) * 1.05).dx, 0))
            },
            front: { c, r, t in
                let plate = r["ankle"] + dir(line) * 0.04
                c.line(plate + dir(line + 90) * 0.24, plate - dir(line + 90) * 0.16, weight: 1.6)
            }, extent: Rect.fromLTRB(-0.55, 0, 0.95, 1.25))
    }

    static func _seatedLeg(curl: Bool) -> FigureDef {
        let hip = Offset(0, 0.6)
        func p(_ shin: Double) -> Pose {
            Pose(torso: 176, thigh: 90, shin: shin, foot: shin + 90, upper: 10, fore: 60, anchor: "hip", at: hip)
        }
        let keys: [Key] = curl ? [(p(82), 0.3, 1.2), (p(-10), 0.4, 1.8)] : [(p(-5), 0.3, 1.2), (p(82), 0.6, 1.8)]
        return _keys(
            keys, still: 1, highlight: _both(["shin"]), trace: "ankle",
            back: { c, r, t in
                _seat(c, hip, back: 0.55)
                c.line(Offset(r["knee"].dx, hip.dy - 0.12), Offset(r["knee"].dx, 0.06))
                if curl { c.box(Rect.fromLTRB(0.12, hip.dy + 0.13, 0.4, hip.dy + 0.19), radius: 0.03) }
            },
            front: { c, r, t in
                let along = (r["ankle"] - r["knee"]) / Bones.shin
                let side = Offset(along.dy, -along.dx) * (curl ? -1 : 1)
                c.circle(r["ankle"] - along * 0.06 + side * 0.07, 0.05)
                c.line(r["knee"], r["ankle"] + side * 0.07, weight: 0.5, faint: true)
            }, extent: Rect.fromLTRB(-0.3, 0, 0.95, 1.1))
    }

    static func _facePull() -> FigureDef {
        let pulley = Offset(1.05, 1.75)
        let keys: [Key] = [(Pose(upper: 108, fore: 110), 0.3, 1.1), (Pose(head: 4, upper: 115, fore: 222), 0.5, 1.4)]
        return _keys(
            keys, still: 1, highlight: _both(["upper"]), trace: "wrist",
            back: { c, r, t in
                c.line(Offset(1.1, 0), Offset(1.1, 1.9))
                c.circle(pulley, 0.04, fill: false)
                c.line(r["wrist"], pulley, weight: 0.5, faint: true)
            }, front: { c, r, t in c.line(r["wrist"] + Offset(0, 0.05), r["wrist"] - Offset(0, 0.05), weight: 1.4) },
            extent: Rect.fromLTRB(-0.3, 0, 1.15, 1.9))
    }
    static func _spine(_ r: Rig) -> Offset { (r["shoulder"] - r["hip"]) / Bones.torso }
    static func _ahead(_ v: Offset) -> Offset { Offset(v.dy, -v.dx) }

    static func _unit(_ v: Offset) -> Offset { v / v.distance }
    static func _dumbbellAlong(_ c: PropCanvas, _ a: Offset, _ along: Offset, length: Double = 0.2) {
        let b = a + along * length
        c.line(a, b, weight: 1.2)
        let across = _ahead(along)
        for end in ([a, b]) {
            c.path(
                [
                    end + across * 0.075 + along * 0.025, end - across * 0.075 + along * 0.025,
                    end - across * 0.075 - along * 0.025, end + across * 0.075 - along * 0.025,
                ], close: true)
        }
    }
    static func _kettlebell(_ c: PropCanvas, _ grip: Offset, _ down: Offset) {
        let across = _ahead(down)
        let bell = grip + down * 0.16
        c.path([
            bell + across * 0.06 - down * 0.05, grip + across * 0.05, grip - across * 0.05,
            bell - across * 0.06 - down * 0.05,
        ])
        c.circle(bell, 0.085)
    }
    static func _onHip(_ r: Rig) -> Offset { r["hip"] + _ahead(_spine(r)) * 0.1 }
    static func _gobletArms(_ p: Pose) -> Pose { p.copyWith(upper: p.torso - 152, fore: p.torso - 8) }
    static func _handsOnHips(_ p: Pose) -> Pose { p.copyWith(upper: p.torso - 215, fore: p.torso - 145) }

    enum _Held { case none, dumbbell, kettlebell }

    static func _squatFigure(heelsUp: Bool, held: _Held) -> FigureDef {
        // Heels on a book: the shin can lean far forward, so the torso stays upright.
        let stand = heelsUp ? Pose(foot: 70, anchor: "toe", at: Offset(0.15, 0)) : Pose()
        let bottom =
            heelsUp
            ? Pose(torso: 166, head: 8, thigh: 96, shin: -46, foot: 70, anchor: "toe", at: Offset(0.15, 0))
            : Pose(torso: 152, head: 14, thigh: 90, shin: -32)
        func arms(_ p: Pose, _ down: Bool) -> Pose {
            held == _Held.none ? p.copyWith(upper: down ? 82 : 12, fore: down ? 86 : 20) : _gobletArms(p)
        }
        let front: PropsAt? =
            switch held {
            case .none: nil
            case .dumbbell: { c, r, t in _dumbbellAlong(c, r["wrist"], -_spine(r), length: 0.18) }
            case .kettlebell: { c, r, t in _kettlebell(c, r["wrist"], -_spine(r)) }
            }
        return _keys(
            [(arms(stand, false), 0.5, 1.6), (arms(bottom, true), 0.3, 1.2)], still: 1,
            highlight: _both(["thigh", "shin"]), trace: "hip",
            back: heelsUp ? { c, r, t in c.box(Rect.fromLTRB(-0.17, 0, 0.07, 0.07), radius: 0.01) } : nil, front: front,
            extent: heelsUp ? Rect.fromLTRB(-0.17, 0, 0.2, 0.07) : nil)
    }

    static func _oneArmRow() -> FigureDef {
        // The far knee and hand on a sofa, the near foot on the floor, the near hand rowing.
        let seat: Double = 0.36
        let hip = Offset(0, seat + 0.03 + Bones.thigh)
        let base = Pose(
            torso: 76, head: 8, foot: 90, thigh2: 0, shin2: -90, foot2: -100, anchor: "hip", at: hip,
            hand2: Offset(0.55, seat + 0.03), ankle: Offset(-0.16, 0))
        return _keys(
            [(base.copyWith(upper: 4, fore: 4), 0.3, 0.9), (base.copyWith(upper: -96, fore: 2), 0.35, 1.4)], still: 1,
            highlight: ["upper", "fore"], trace: "wrist", back: { c, r, t in _bench(c, -0.5, 0.72, seat) },
            front: { c, r, t in _dumbbells(c, r, false) }, extent: Rect.fromLTRB(-0.5, 0, 0.72, seat))
    }

    static func _towelRow() -> FigureDef {
        // A towel round a door handle; the body a straight plank pivoting on the heels.
        let handle = Offset(0.12, 0.98)
        func lean(_ angle: Double) -> Pose { Pose(torso: 180 + angle, head: -angle * 0.4, thigh: angle, shin: angle) }
        return _keys(
            [(lean(25), 0.3, 0.9), (lean(9), 0.35, 1.4)], still: 1, highlight: _both(["upper", "fore"]),
            trace: "shoulder",
            back: { c, r, t in
                c.line(Offset(0.16, 0), Offset(0.16, 2.0), weight: 1.4)
                c.line(Offset(0.16, 0.98), handle, weight: 1.4)
            },
            front: { c, r, t in
                c.line(handle, r["wrist"], weight: 1.6)
                c.circle(handle, 0.025)
            }, extent: Rect.fromLTRB(-0.8, 0, 0.2, 2.0),
            adjust: { p, r in
                let grip = handle + _unit(r["shoulder"] - handle) * 0.16
                return p.copyWith(hand: grip, hand2: grip)
            })
    }

    static func _bandRow() -> FigureDef {
        let anchor = Offset(1.0, 1.22)
        let stand = Pose(thigh: 6, shin: -4)
        return _keys(
            [
                (stand.copyWith(upper: 80, fore: 84), 0.3, 0.9),
                (stand.copyWith(head: 2, upper: -42, fore: 86), 0.4, 1.4),
            ], still: 1, highlight: _both(["upper", "fore"]), trace: "wrist",
            back: { c, r, t in
                c.line(Offset(1.06, 0), Offset(1.06, 1.6), weight: 1.6)
                c.circle(anchor, 0.03)
            },
            front: { c, r, t in
                // Thinner as it stretches.
                let stretch: Double = ((anchor - r["wrist"]).distance - 0.4) / 0.6
                c.line(anchor, r["wrist"], weight: 1.3 - 0.6 * stretch.clamp(0, 1))
                c.line(r["wrist"] + Offset(0, 0.05), r["wrist"] - Offset(0, 0.05), weight: 1.4)
            }, extent: Rect.fromLTRB(0, 0, 1.08, 1.6))
    }

    static let _pressKeys: [Key] = [(Pose(upper: 55, fore: 176), 0.4, 1.0), (Pose(upper: 170, fore: 173), 0.4, 1.5)]
    static func _bandPress() -> FigureDef {
        _keys(
            _pressKeys, still: 1, highlight: _both(["upper", "fore"]), trace: "wrist",
            back: { c, r, t in
                // Under both feet and up to each hand, thinner as it stretches.
                let stretch: Double = (r["wrist"].dy - 1.3) / 0.7
                let weight: Double = 1.2 - 0.5 * stretch.clamp(0, 1)
                let under = Offset(0.1, 0.02)
                c.line(r["wrist2"], Offset(-under.dx, under.dy), weight: weight)
                c.line(Offset(-under.dx, under.dy), under, weight: weight)
                c.line(under, r["wrist"], weight: weight)
            },
            front: { c, r, t in
                for s in (["", "2"]) {
                    c.line(r["wrist\(s)"] - Offset(0.05, 0), r["wrist\(s)"] + Offset(0.05, 0), weight: 1.4)
                }
            }, frontView: true)
    }

    static func _calfRaise(dumbbell: Bool = false) -> FigureDef {
        // One foot's ball on the back edge of a step, the heel dropping past it; the far hand on a wall.
        let step: Double = 0.18
        let toe = Offset(0.16, step)
        let base = Pose(
            thigh2: 4, shin2: -62, foot2: 20, upper: 3, fore: 3, anchor: "toe", at: toe, hand2: Offset(0.47, 1.36),
            armBend: 1)
        return _keys(
            [(base.copyWith(foot: 118), 0.5, 0.8), (base.copyWith(head: -3, foot: 48), 1.0, 1.4)], still: 1,
            highlight: ["shin"], trace: "heel",
            back: { c, r, t in
                c.box(Rect.fromLTRB(0.04, 0, 0.44, step), radius: 0.01)
                c.line(Offset(0.5, 0), Offset(0.5, 1.9), weight: 1.4)
            }, front: dumbbell ? { c, r, t in _dumbbells(c, r, false) } : nil, extent: Rect.fromLTRB(0.04, 0, 0.52, 1.9)
        )
    }

    static func _assistedPullUp() -> FigureDef {
        // Kneeling on the machine's pad, which rises with the knees.
        let grip = Offset(0.05, 2.05)
        let kneel = Pose(thigh: 4, shin: -86, foot: -78, anchor: "wrist", at: grip)
        return _keys(
            [
                (kneel.copyWith(upper: 176, fore: 178), 0.4, 1.1),
                (kneel.copyWith(head: 6, upper: 22, fore: 174), 0.4, 1.6),
            ], still: 1, highlight: _both(["upper", "fore"]), trace: "shoulder",
            back: { c, r, t in
                let post: Double = -0.62
                c.line(Offset(post, 0), Offset(post, 2.2), weight: 1.6)
                c.line(Offset(post, 2.2), Offset(grip.dx + 0.04, 2.2))
                c.line(Offset(grip.dx, 2.2), Offset(grip.dx, grip.dy), weight: 0.8)
                c.box(Rect.fromLTRB(-0.85, 0, -0.68, 0.7), radius: 0.02)
                let knee = r["knee"]
                let ankle = r["ankle"]
                let y: Double = min(knee.dy, ankle.dy) - 0.035
                c.box(Rect.fromLTRB(ankle.dx - 0.04, y - 0.06, knee.dx + 0.06, y))
                c.line(Offset(post, 0.6), Offset((knee.dx + ankle.dx) / 2, y - 0.06))
            }, front: { c, r, t in c.circle(r["wrist"], 0.03) }, extent: Rect.fromLTRB(-0.85, 0, 0.2, 2.2))
    }

    static func _reverseLunge(dumbbells: Bool = false) -> FigureDef {
        func arms(_ p: Pose) -> Pose { dumbbells ? p.copyWith(upper: 1, fore: 1) : p }
        return _keys(
            [
                (arms(Pose(ankle2: Offset.zero)), 0.4, 0.6),
                (arms(Pose(torso: 178, thigh: 30, shin: -8, foot2: 70, ankle2: Offset(-0.4, 0.15))), 0, 0.9),
                (arms(Pose(torso: 176, thigh: 85, shin: -12, foot2: 38, ankle2: Offset(-0.8, 0.13))), 0.3, 0.9),
                (arms(Pose(torso: 178, thigh: 30, shin: -8, foot2: 70, ankle2: Offset(-0.4, 0.15))), 0, 0.6),
            ], still: 2, highlight: ["thigh", "shin"], trace: "hip",
            front: dumbbells ? { c, r, t in _dumbbells(c, r) } : nil)
    }

    static func _stepUp(dumbbells: Bool = false, stairs: Bool = false) -> FigureDef {
        // On stairs the near foot goes on the second step and the far one joins it there.
        let top = stairs ? Offset(0.2, 0.37) : Offset(0.05, 0.37)
        func arms(_ p: Pose) -> Pose { dumbbells ? p.copyWith(upper: 1, fore: 1) : p }
        let rising = Pose(
            torso: 172, head: 5, thigh: 40, shin: -10, foot2: 60, at: Offset(0.15, 0.35), ankle2: Offset(-0.25, 0.47))
        return _keys(
            [
                (
                    arms(
                        Pose(
                            torso: 165, head: 10, thigh: 80, shin: -15, at: Offset(0.15, 0.35), ankle2: Offset(-0.3, 0))
                    ), 0.3, 0.6
                ), (arms(rising), 0, 0.6), (arms(Pose(at: Offset(0.15, 0.35), ankle2: top)), 0.4, 0.7),
                (arms(rising), 0, 0.8),
            ], still: 0, highlight: ["thigh", "shin"], trace: "hip",
            back: { c, r, t in
                if stairs {
                    c.box(Rect.fromLTRB(-0.14, 0, 0.62, 0.17), radius: 0.01)
                    c.box(Rect.fromLTRB(0.08, 0.17, 0.62, 0.35), radius: 0.01)
                } else {
                    c.box(Rect.fromLTRB(-0.05, 0, 0.6, 0.35))
                }
            }, front: dumbbells ? { c, r, t in _dumbbells(c, r) } : nil, extent: Rect.fromLTRB(-0.14, 0, 0.62, 0.35))
    }

    static func _swing(held: _Held) -> FigureDef {
        _keys(
            [
                (Pose(torso: 112, head: 25, thigh: 32, shin: -8, upper: -20, fore: -22), 0.1, 0.55),
                (Pose(torso: 182, upper: 92, fore: 92), 0.15, 0.6),
            ], still: 1, highlight: _both(["thigh"]), trace: "wrist",
            front: { c, r, t in
                let w = r["wrist"]
                let along = (w - r["elbow"]) / Bones.fore
                if held == _Held.dumbbell {
                    _dumbbellAlong(c, w + along * 0.02, along, length: 0.2)
                } else {
                    c.line(w, w + along * 0.06)
                    c.circle(w + along * 0.13, 0.09)
                }
            })
    }

}
