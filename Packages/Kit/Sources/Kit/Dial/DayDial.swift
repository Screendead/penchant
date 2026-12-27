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
    @Environment(\.look) private var look
    @State private var shown = false

    /// `centre` is the small line under the time in the hub; `diameter` is the drawn size in points; `now` is the
    /// present minute after local midnight, or nil on a day that is over, which draws no hand and no time. `hours`
    /// draws 00, 06, 12 and 18 outside the rim on spokes that reach them, for a dial large enough to read them.
    public init(
        beads: [DialBead], centre: String = "", diameter: CGFloat = DialGeometry.diameter, now: Int? = nil,
        marks: [RimMark] = [], hours: Bool = false
    ) {
        self.beads = beads
        self.marks = marks
        self.hours = hours
        self.centre = centre
        self.diameter = diameter
        self.now = now
    }

    private var scale: CGFloat { diameter / DialGeometry.diameter }

    public var body: some View {
        let positions = DialLayout.positions(beads)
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
            SkinDialFace(diameter: diameter, beads: positions.compactMap { p in
                byID[p.id].map { SkinBead(center: CGPoint(x: p.center.x * scale, y: p.center.y * scale), slot: $0.slot) }
            })
            if !marks.isEmpty {
                RimMarks(marks: marks, scale: scale, ink: look.palette.text.color, ground: look.palette.bg.color)
                    .accessibilityHidden(true)
                ForEach(marks.filter { $0.label != nil }) { mark in
                    let p = DialLayout.point(minute: mark.arc.map { ($0.from + $0.to) / 2 } ?? Double(mark.minute), radius: DialGeometry.rim)
                    Color.clear
                        .frame(width: 12 * scale, height: 12 * scale)
                        .accessibilityElement()
                        .accessibilityLabel(mark.label ?? "")
                        .offset(x: p.x * scale, y: p.y * scale)
                }
            }
            if let now {
                Hand(minute: Double(now), scale: scale)
                    .stroke(look.palette.text.color, style: StrokeStyle(lineWidth: Face.stroke * scale, lineCap: .butt))
                    .changes(on: now, Curves.travel, milliseconds: Durations.beadTravel)
                    .accessibilityHidden(true)
            }
            ZStack {
                ForEach(positions) { position in
                    if let bead = byID[position.id] {
                        Bead(bead: bead, scale: scale, lands: shown)
                            .beadAccessibility(bead.label)
                            .offset(x: position.center.x * scale, y: position.center.y * scale)
                            .transition(look.transition(.scale(scale: 0.2).combined(with: .opacity)))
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
        .skinAnchor(.dialRing)
        .modifier(DialAccessibility(
            perBead: beads.contains { $0.label != nil } || marks.contains { $0.label != nil }, summary: summary))
        .onAppear { shown = true }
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
        .lineLimit(1)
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

/// Meals as dots on the rim, moods as rings and sessions as arcs along it, each cut out of the ground so it stands off the rim.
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
            for mark in marks {
                if let arc = mark.arc {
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
                    if mark.mood {
                        context.stroke(dot, with: .color(ink), lineWidth: 1.75 * scale)
                    } else {
                        context.fill(dot, with: .color(ink))
                    }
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
        let d = 2 * DialLayout.beadRadius * scale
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
