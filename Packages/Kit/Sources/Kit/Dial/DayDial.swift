import SwiftUI

/// The 24-hour face: 00 at the top, the day's entries as beads in their habit's colour, the hand at the present minute.
/// Beads sit over the hand so an entry made just now is not hidden under it.
public struct DayDial: View {
    let beads: [DialBead]
    let centre: String
    let diameter: CGFloat
    let now: Int?
    let marks: [RimMark]
    let hours: Bool
    let arrival: BeadArrival?
    let band: [DialBand]
    let tapped: ((DialHit) -> Void)?
    @Environment(\.look) private var look
    @State private var shown = false
    /// Where the dial is in the window, for a bead that comes from outside it.
    @State private var frame = CGRect.zero
    /// The hand's sweep from midnight as today comes into view.
    @State private var swept = 1.0

    /// `centre` is the small line under the time in the hub; `diameter` is the drawn size in points; `now` is the
    /// present minute after local midnight, or nil on a day that is over, which draws no hand and no time. `hours`
    /// draws 00, 06, 12 and 18 outside the rim on spokes that reach them, for a dial large enough to read them.
    /// `arrival` is an entry just logged, on its way in from where it was. `tapped` hears a tap on an entry, a meal, a
    /// session or a mood.
    public init(
        beads: [DialBead], centre: String = "", diameter: CGFloat = DialGeometry.diameter, now: Int? = nil,
        marks: [RimMark] = [], hours: Bool = false, arrival: BeadArrival? = nil, band: [DialBand] = [],
        tapped: ((DialHit) -> Void)? = nil
    ) {
        self.arrival = arrival
        self.band = band
        self.tapped = tapped
        self.beads = beads
        self.marks = marks
        self.hours = hours
        self.centre = centre
        self.diameter = diameter
        self.now = now
    }

    private var scale: CGFloat { diameter / DialGeometry.diameter }

    public var body: some View {
        let busy = DialLayout.busyHours(beads), joined = Set(busy.flatMap { $0.beads.map(\.id) })
        let positions = DialLayout.positions(beads.filter { !joined.contains($0.id) })
        let angles = RimPetal.angles(marks)
        let byID = Dictionary(beads.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        ZStack {
            Face(scale: scale, ring: look.palette.outline.color, tick: look.palette.line.color, spokes: hours)
                .accessibilityHidden(true)
            if hours {
                ForEach([0, 6, 12, 18], id: \.self) { hour in
                    let p = DialLayout.point(minute: Double(hour * 60), radius: Face.numeral)
                    Text(String(format: "%02d", hour))
                        .font(look.font(Face.numeralStyle(scale)))
                        .foregroundStyle(look.color(.muted))
                        .fixedSize()
                        // A theme's backdrop may be bright behind the rim.
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(look.palette.bg.color.opacity(0.72), in: Capsule())
                        .offset(x: p.x * scale, y: p.y * scale)
                }
                .accessibilityHidden(true)
            }
            if !band.isEmpty { BodyBand(parts: band, scale: scale).accessibilityHidden(true) }
            SkinDialFace(diameter: diameter, beads: positions.compactMap { p in
                byID[p.id].map { SkinBead(center: CGPoint(x: p.center.x * scale, y: p.center.y * scale), slot: $0.slot) }
            })
            if !marks.isEmpty {
                RimMarks(marks: marks, scale: scale, ink: look.palette.text.color, ground: look.palette.bg.color)
                    .accessibilityHidden(true)
                ForEach(marks.filter { $0.label != nil }) { mark in
                    let p = mark.centre(angles)
                    Color.clear
                        .frame(width: 12 * scale, height: 12 * scale)
                        .accessibilityElement()
                        .accessibilityLabel(mark.label ?? "")
                        .modifier(TapAction(act: tapped.map { hear in { hear(.mark(mark.id)) } }))
                        .offset(x: p.x * scale, y: p.y * scale)
                }
            }
            if let now {
                let minute = Double(now) * swept
                ZStack {
                    LitRim(minute: minute, scale: scale)
                        .stroke(look.palette.accent.color.opacity(0.22), style: StrokeStyle(lineWidth: Face.stroke * scale, lineCap: .round))
                    Hand(minute: minute, scale: scale)
                        .stroke(look.palette.accent.color, style: StrokeStyle(lineWidth: Face.stroke * scale, lineCap: .round))
                    HandTip(minute: minute, scale: scale).fill(look.palette.bg.color)
                    HandTip(minute: minute, scale: scale).stroke(look.palette.accent.color, lineWidth: Face.stroke * scale)
                }
                .changes(on: now, Curves.travel, milliseconds: Durations.beadTravel)
                .accessibilityHidden(true)
                .transition(.opacity)
                .onAppear {
                    guard shown, !look.reduceMotion else { return }
                    swept = 0
                    withAnimation(Curves.travel.animation(milliseconds: Durations.daySweep, reduceMotion: false)) { swept = 1 }
                }
            }
            ForEach(busy, id: \.hour) { hour in
                HourArc(hour: hour.hour, beads: hour.beads, scale: scale)
                    .transition(look.transition(.opacity))
                if let first = hour.beads.first, first.label != nil {
                    let p = DialLayout.point(minute: Double(hour.hour * 60 + 30), radius: DialGeometry.beadTrack)
                    Color.clear.frame(width: 24 * scale, height: 14 * scale)
                        .accessibilityElement()
                        .accessibilityLabel(hour.beads.compactMap(\.label).joined(separator: "; "))
                        .modifier(TapAction(act: tapped.map { hear in { hear(.hour(hour.hour, hour.beads.map(\.id))) } }))
                        .offset(x: p.x * scale, y: p.y * scale)
                }
            }
            ZStack {
                ForEach(positions) { position in
                    if let bead = byID[position.id] {
                        let x = position.center.x * scale, y = position.center.y * scale
                        let coming = arrival.flatMap { $0.id == bead.id ? $0 : nil }
                        Bead(bead: bead, scale: scale, lands: shown)
                            .beadAccessibility(bead.label)
                            .modifier(TapAction(act: tapped.map { hear in { hear(.bead(bead.id)) } }))
                            .modifier(Arriving(arrival: coming, home: CGPoint(x: frame.midX + x, y: frame.midY + y)))
                            .offset(x: x, y: y)
                            // A day's beads are drawn into the middle as it goes, and come out of it as it comes.
                            .transition(
                                coming != nil && !look.reduceMotion
                                    ? .identity
                                    : look.transition(
                                        .modifier(active: Drawn(x: -x * 0.7, y: -y * 0.7, gone: 1), identity: Drawn(x: 0, y: 0, gone: 0))))
                    }
                }
            }
            .animation(look.change(Curves.travel, milliseconds: Durations.beadTravel), value: positions)
            Circle()
                .fill(look.palette.bg.color)
                .frame(width: 2 * Face.hub * scale, height: 2 * Face.hub * scale)
                .accessibilityHidden(true)
            hub
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(summary)
                .accessibilitySortPriority(1)
        }
        .frame(width: diameter, height: diameter)
        .contentShape(Circle())
        .gesture(
            SpatialTapGesture().onEnded { tap in hear(tap.location, positions, busy) }, including: tapped == nil ? .none : .all)
        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { frame = $0 }
        .skinAnchor(.dialRing)
        .modifier(DialAccessibility(
            perBead: beads.contains { $0.label != nil } || marks.contains { $0.label != nil }, summary: summary))
        .onAppear { shown = true }
    }

    /// The nearest thing under a finger, within a finger's width.
    private func hear(_ at: CGPoint, _ positions: [BeadPosition], _ busy: [(hour: Int, beads: [DialBead])]) {
        let p = CGPoint(x: (at.x - diameter / 2) / scale, y: (at.y - diameter / 2) / scale)
        func far(_ c: CGPoint) -> CGFloat { hypot(c.x - p.x, c.y - p.y) }
        var near: [(CGFloat, DialHit)] = positions.map { (far($0.center), .bead($0.id)) }
        let angles = RimPetal.angles(marks)
        near += marks.map { (far($0.centre(angles)), .mark($0.id)) }
        let r = hypot(p.x, p.y), minute = (atan2(p.x, -p.y) / (2 * .pi) * 1440 + 1440).truncatingRemainder(dividingBy: 1440)
        if let hour = busy.first(where: { $0.hour == Int(minute) / 60 }) {
            near.append((abs(r - DialGeometry.beadTrack), .hour(hour.hour, hour.beads.map(\.id))))
        }
        guard let hit = near.min(by: { $0.0 < $1.0 }), hit.0 * scale <= 24 else { return }
        tapped?(hit.1)
    }

    private var hub: some View {
        VStack(spacing: 3 * scale) {
            if let now {
                Text(String(format: "%02d:%02d", now / 60, now % 60))
                    .font(look.font(Face.timeStyle(scale)))
                    .foregroundStyle(look.color(.text))
            }
            if !centre.isEmpty {
                Text(centre)
                    .font(look.font(Face.centreStyle(scale)))
                    .foregroundStyle(look.color(.muted))
            }
        }
        .lineLimit(2)
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.6)
        .frame(width: 1.8 * Face.hub * scale)
        .offset(y: now != nil && !centre.isEmpty ? 4 * scale : 0)
    }

    private var summary: String {
        var count = beads.count == 0 ? "No entries" : beads.count == 1 ? "1 entry" : "\(beads.count) entries"
        let moods = marks.filter(\.mood).count, meals = marks.filter { $0.minutes == nil && !$0.mood }.count
        let sessions = marks.count - meals - moods
        if meals > 0 { count += meals == 1 ? ", 1 meal" : ", \(meals) meals" }
        if moods > 0 { count += moods == 1 ? ", 1 mood" : ", \(moods) moods" }
        if sessions > 0 { count += sessions == 1 ? ", 1 session" : ", \(sessions) sessions" }
        guard let now else { return count }
        return count + ", " + String(format: "%02d:%02d", now / 60, now % 60)
    }
}

/// One element with the summary, or, when beads carry labels, the summary first and then each bead on its own.
private struct DialAccessibility: ViewModifier {
    let perBead: Bool
    let summary: String

    func body(content: Content) -> some View {
        if perBead {
            content.accessibilityElement(children: .contain)
        } else {
            content.accessibilityElement(children: .ignore).accessibilityLabel(summary)
        }
    }
}

extension View {
    @ViewBuilder fileprivate func beadAccessibility(_ label: String?) -> some View {
        if let label {
            accessibilityElement(children: .ignore).accessibilityLabel(label)
        } else {
            accessibilityHidden(true)
        }
    }
}

/// The rim and the 24 hour ticks, in dial units scaled by `scale`. The prototype's face (`dial()` in
/// docs/rebuild/plan/prototype/index.html, a 200 viewBox) is drawn here at 124/92 so its rim sits on `DialGeometry.rim`
/// and its first bead radius on `beadTrack`.
struct Face: View {
    nonisolated static let majorInner: CGFloat = 70
    nonisolated static let minorInner: CGFloat = 81
    nonisolated static let tickOuter: CGFloat = 116
    nonisolated static let hub: CGFloat = 51
    nonisolated static let hand: CGFloat = 119
    nonisolated static let stroke: CGFloat = 2
    nonisolated static let ring: CGFloat = 1.35
    /// Where 00, 06, 12 and 18 are centred, in the margin between the rim and the frame.
    nonisolated static let numeral: CGFloat = 149
    /// The spokes under the numerals stop short of them.
    nonisolated static let spokeEnd: CGFloat = 139

    nonisolated static func numeralStyle(_ scale: CGFloat) -> TypeStyle {
        let base = TypeScale.dialNumeral
        return TypeStyle(
            face: base.face, weight: base.weight, size: max(base.size * scale, 9), line: base.size * scale,
            tracking: base.tracking * scale, relativeTo: base.relativeTo, grows: false)
    }

    nonisolated static func timeStyle(_ scale: CGFloat) -> TypeStyle {
        TypeStyle(
            face: .mono, weight: 700, size: max(27 * scale, 11), line: 27 * scale, tracking: 0, relativeTo: .caption2,
            grows: false)
    }

    nonisolated static func centreStyle(_ scale: CGFloat) -> TypeStyle {
        TypeStyle(
            face: .text, weight: 500, size: max(12 * scale, 9), line: 12 * scale, tracking: 0, relativeTo: .caption2,
            grows: false)
    }

    let scale: CGFloat
    let ring: Color
    let tick: Color
    let spokes: Bool

    var body: some View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            var ticks = Path()
            for hour in 0..<24 {
                let minute = Double(hour * 60)
                let major = hour % 6 == 0
                let inner = DialLayout.point(minute: minute, radius: major ? Self.majorInner : Self.minorInner)
                let outer = DialLayout.point(minute: minute, radius: major && spokes ? Self.spokeEnd : Self.tickOuter)
                ticks.move(to: CGPoint(x: c.x + inner.x * scale, y: c.y + inner.y * scale))
                ticks.addLine(to: CGPoint(x: c.x + outer.x * scale, y: c.y + outer.y * scale))
            }
            context.stroke(ticks, with: .color(tick), lineWidth: Self.stroke * scale)
            let r = DialGeometry.rim * scale
            context.stroke(
                Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                with: .color(ring.opacity(0.5)), lineWidth: Self.ring * scale)
        }
    }
}

/// Something on the dial under a finger.
public enum DialHit: Hashable, Sendable {
    case bead(String)
    /// An hour whose entries are one arc.
    case hour(Int, [String])
    case mark(String)
}

/// An entry just logged, on its way to its time from `from`, a point in the window. It waits there, unseen, while
/// something covers the dial.
public struct BeadArrival: Hashable, Sendable {
    public let id: String
    public let from: CGPoint
    public var waits: Bool

    public init(id: String, from: CGPoint, waits: Bool = false) {
        self.id = id
        self.from = from
        self.waits = waits
    }
}

/// How much of something is in the body through part of the day: a stretch outside the rim, deeper the more there is.
public struct DialBand: Hashable, Sendable {
    public let from: Double
    public let to: Double
    /// 0 to 1, against the day's most.
    public let depth: Double
    public let slot: Int

    public init(from: Double, to: Double, depth: Double, slot: Int) {
        self.from = from
        self.to = to
        self.depth = depth
        self.slot = slot
    }
}

private struct BodyBand: View {
    let parts: [DialBand]
    let scale: CGFloat
    @Environment(\.look) private var look

    var body: some View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            for part in parts {
                var path = Path()
                path.addArc(
                    center: c, radius: (DialGeometry.rim + 4.5) * scale, startAngle: .radians(DialLayout.angle(minute: part.from)),
                    endAngle: .radians(DialLayout.angle(minute: part.to)), clockwise: false)
                context.stroke(path, with: .color(look.habitFill(slot: part.slot).opacity(0.75 * part.depth)), lineWidth: 6 * scale)
            }
        }
    }
}

private struct TapAction: ViewModifier {
    let act: (() -> Void)?

    func body(content: Content) -> some View {
        if let act { content.accessibilityAddTraits(.isButton).accessibilityAction(.default, act) } else { content }
    }
}

/// A bead's day going or coming: towards the middle, small and faint.
private struct Drawn: ViewModifier {
    let x: CGFloat
    let y: CGFloat
    let gone: Double

    func body(content: Content) -> some View { content.scaleEffect(1 - 0.7 * gone).opacity(1 - gone).offset(x: x, y: y) }
}

/// A logged bead's flight: from where it was tapped to its place, lifted most half-way.
private struct Arriving: ViewModifier {
    let arrival: BeadArrival?
    /// Its place, in the window.
    let home: CGPoint
    @State private var t = 1.0
    @State private var flown: String?
    @Environment(\.look) private var look

    func body(content: Content) -> some View {
        let from = arrival?.from ?? home
        let waiting = arrival.map { flown != $0.id } ?? false
        content
            .modifier(Flight(t: t, x: from.x - home.x, y: from.y - home.y))
            .opacity(waiting && !look.reduceMotion ? 0 : 1)
            .onChange(of: arrival, initial: true) { _, now in
                guard let now, !now.waits, flown != now.id, !look.reduceMotion else { return }
                t = 0
                flown = now.id
                withAnimation(Curves.travel.animation(milliseconds: Durations.beadTravel, reduceMotion: false)) { t = 1 }
            }
    }
}

private struct Flight: ViewModifier, Animatable {
    var t: Double
    let x: CGFloat
    let y: CGFloat

    nonisolated var animatableData: Double {
        get { t }
        set { t = newValue }
    }

    func body(content: Content) -> some View {
        content
            .scaleEffect(1 + 0.8 * sin(.pi * t))
            .offset(x: x * (1 - t), y: y * (1 - t) - 36 * sin(.pi * t))
    }
}

/// The hour's entries as one arc a bead wide, shared between their habits in the order they came.
private struct HourArc: View {
    let hour: Int
    let beads: [DialBead]
    let scale: CGFloat
    @Environment(\.look) private var look

    var body: some View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2), span = DialLayout.arc(hour: hour)
            let slots = beads.reduce(into: [(slot: Int, count: Int)]()) { out, bead in
                if let i = out.firstIndex(where: { $0.slot == bead.slot }) { out[i].count += 1 } else { out.append((bead.slot, 1)) }
            }
            var from = span.from
            for (i, part) in slots.enumerated() {
                let to = from + (span.to - span.from) * Double(part.count) / Double(beads.count)
                var path = Path()
                path.addArc(
                    center: c, radius: DialGeometry.beadTrack * scale, startAngle: .radians(DialLayout.angle(minute: from)),
                    endAngle: .radians(DialLayout.angle(minute: to)), clockwise: false)
                let ends = i == 0 || i == slots.count - 1
                context.stroke(
                    path, with: .color(look.habitFill(slot: part.slot)),
                    style: StrokeStyle(lineWidth: 2 * DialLayout.beadRadius * scale, lineCap: ends && !look.theme.square ? .round : .butt))
                from = to
            }
        }
        .accessibilityHidden(true)
    }
}

private struct LitRim: Shape {
    var minute: Double
    let scale: CGFloat
    var animatableData: Double {
        get { minute }
        set { minute = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addArc(
            center: CGPoint(x: rect.midX, y: rect.midY), radius: DialGeometry.rim * scale, startAngle: .radians(DialLayout.angle(minute: 0)),
            endAngle: .radians(DialLayout.angle(minute: minute)), clockwise: false)
        return path
    }
}

private struct HandTip: Shape {
    var minute: Double
    let scale: CGFloat
    var animatableData: Double {
        get { minute }
        set { minute = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let tip = DialLayout.point(minute: minute, radius: DialGeometry.rim * scale), r = 3.6 * scale
        return Path(ellipseIn: CGRect(x: rect.midX + tip.x - r, y: rect.midY + tip.y - r, width: 2 * r, height: 2 * r))
    }
}

/// Meals as dots on the rim, moods as petals outside it and sessions as arcs along it, each cut out of the ground so it stands off the rim.
private struct RimMarks: View {
    let marks: [RimMark]
    let scale: CGFloat
    let ink: Color
    let ground: Color

    var body: some View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let r = DialGeometry.rim * scale
            let w = RimMark.arcWidth * scale
            let angles = RimPetal.angles(marks)
            for mark in marks {
                if let petals = mark.petals {
                    let middle = angles[mark.id] ?? 0
                    for (i, petal) in petals.enumerated() {
                        let a = middle + (Double(i) - Double(petals.count - 1) / 2) * RimPetal.step
                        let long = petal.length(at: a) * scale, half = RimPetal.halfWidth * scale, base = RimPetal.base * scale
                        var path = Path()
                        path.move(to: .zero)
                        path.addQuadCurve(to: CGPoint(x: long, y: 0), control: CGPoint(x: long * 0.45, y: -half * 1.9))
                        path.addQuadCurve(to: .zero, control: CGPoint(x: long * 0.45, y: half * 1.9))
                        let placed = path.applying(
                            CGAffineTransform(translationX: c.x + base * cos(a), y: c.y + base * sin(a)).rotated(by: a))
                        if let fill = petal.fill {
                            context.fill(placed, with: .color(fill.color))
                        } else {
                            context.stroke(placed, with: .color(ink), lineWidth: 1.25 * scale)
                        }
                    }
                } else if let arc = mark.arc {
                    var path = Path()
                    path.addArc(
                        center: c, radius: r, startAngle: .radians(DialLayout.angle(minute: arc.from)),
                        endAngle: .radians(DialLayout.angle(minute: arc.to)), clockwise: false)
                    let round = StrokeStyle(lineWidth: w + 3 * scale, lineCap: .round)
                    context.stroke(path, with: .color(ground), style: round)
                    context.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: w, lineCap: .round))
                    if !mark.done {
                        context.stroke(path, with: .color(ground), style: StrokeStyle(lineWidth: w - 2.5 * scale, lineCap: .round))
                    }
                } else {
                    let p = DialLayout.point(minute: Double(min(max(mark.minute, 0), 1439)), radius: DialGeometry.rim)
                    let d = RimMark.dotRadius * scale
                    let halo = d + 1.5 * scale
                    let at = CGPoint(x: c.x + p.x * scale, y: c.y + p.y * scale)
                    context.fill(Path(ellipseIn: CGRect(x: at.x - halo, y: at.y - halo, width: 2 * halo, height: 2 * halo)), with: .color(ground))
                    let dot = Path(ellipseIn: CGRect(x: at.x - d, y: at.y - d, width: 2 * d, height: 2 * d))
                    context.fill(dot, with: .color(ink))
                }
            }
        }
    }
}

struct Hand: Shape {
    var minute: Double
    let scale: CGFloat

    var animatableData: Double {
        get { minute }
        set { minute = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let tip = DialLayout.point(minute: minute, radius: Face.hand * scale)
        var path = Path()
        path.move(to: c)
        path.addLine(to: CGPoint(x: c.x + tip.x, y: c.y + tip.y))
        return path
    }
}

/// A bead: filled in its habit's colour, with a rim in light and a glow in dark; a dashed ring while pending.
private struct Bead: View {
    let bead: DialBead
    let scale: CGFloat
    /// True for a bead that arrives after the dial first drew, which gets the landing ripple.
    let lands: Bool
    @Environment(\.look) private var look
    @State private var ripple = false

    var body: some View {
        let d = 2 * DialLayout.radius(bead) * scale
        let hue = HabitMark.hue(slot: bead.slot)
        let dark = look.brightness == .dark
        let filled = HabitMark(slot: bead.slot) == .filled && !bead.pending
        let shape = look.dot
        ZStack {
            HabitBead(slot: bead.slot, line: 2.4 * scale)
                .opacity(bead.pending ? 0 : 1)
                .overlay {
                    if !dark && filled {
                        shape.strokeBorder(
                            look.palette.dataRim[hue].color, lineWidth: BeadTreatment.rimWidth * scale)
                    }
                }
                .shadow(color: dark && filled ? look.palette.dataGlow[hue].color : .clear,
                        radius: BeadTreatment.glowBlur * scale)
            if bead.pending {
                shape.strokeBorder(
                    look.habitInk(slot: bead.slot),
                    style: StrokeStyle(lineWidth: max(1.5 * scale, 1), dash: [2 * scale, 2 * scale]))
            }
            if lands && !look.reduceMotion {
                shape
                    .stroke(look.habitFill(slot: bead.slot), lineWidth: 1)
                    .scaleEffect(ripple ? 2.4 : 1)
                    .opacity(ripple ? 0 : 0.8)
            }
        }
        .frame(width: d * (look.theme.square ? 0.88 : 1), height: d * (look.theme.square ? 0.88 : 1))
        .animation(look.change(Curves.enter, milliseconds: Durations.pendingFill), value: bead.pending)
        .onAppear {
            guard lands, !look.reduceMotion else { return }
            withAnimation(Curves.landing.animation(milliseconds: Durations.landingRipple, reduceMotion: false)) {
                ripple = true
            }
        }
    }
}

/// The skin's own face over the dial's, under the hand and the beads.
struct SkinDialFace: View {
    let diameter: CGFloat
    let beads: [SkinBead]
    @Environment(\.look) private var look

    var body: some View {
        let skin = look.skin
        ZStack {
            skin.dialRest(look: look, diameter: diameter)
            Ambient(rate: skin.ambientRates.dial) { t in skin.dialFace(look: look, t: t, diameter: diameter, beads: beads) }
        }
            .frame(width: diameter, height: diameter)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
