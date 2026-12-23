import SwiftUI

/// A time of day set on the Day Dial's own face: one hand, dragged round 24 hours from anywhere on the face, in
/// 5-minute steps. The time in the hub is typed at a tap.
public struct TimeDial: View {
    @Binding var minutes: Int
    let limit: Int?
    let now: Int?
    let beads: [DialBead]
    /// The hand under the finger, between steps.
    @State private var turn: Turn?
    @State private var typed: String?
    @FocusState private var typing: Bool
    @Environment(\.look) private var look

    /// `limit` is the last minute the hand reaches, as now's on today; nil turns freely past midnight. `now` offers a
    /// Now button. `beads` are the day's entries, drawn faint to place the time among.
    public init(minutes: Binding<Int>, limit: Int? = nil, now: Int? = nil, beads: [DialBead] = []) {
        _minutes = minutes
        self.limit = limit
        self.now = now
        self.beads = beads
    }

    private struct Turn {
        /// Minutes turned to, past the ends too, so a finger that overshoots must come back to pick the hand up.
        var minute: Double
        var angle: Double
    }

    static let step = 5
    static let largest: CGFloat = 340
    private static let knob: CGFloat = 30

    public var body: some View {
        VStack(spacing: Space.m) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .frame(maxWidth: Self.largest)
                .overlay { GeometryReader { box in dial(box.size.width) } }
            if let now {
                QuietButton("Now") { go(to: now) }
                    .opacity(minutes == now ? 0 : 1)
                    .disabled(minutes == now)
                    .accessibilityHidden(minutes == now)
                    .changes(on: minutes == now)
            }
        }
        .frame(maxWidth: .infinity)
        .haptic(.pageTurn, trigger: minutes)
        .sensoryFeedback(.impact(weight: .medium), trigger: turn != nil && minutes == limit) { _, hit in hit }
    }

    private func dial(_ diameter: CGFloat) -> some View {
        let scale = diameter / DialGeometry.diameter
        let hand = turn.map { held($0.minute) } ?? Double(minutes)
        return ZStack {
            ZStack {
                Face(scale: scale, ring: look.palette.outline.color, tick: look.palette.line.color, spokes: true)
                SkinDialFace(diameter: diameter, beads: [])
            }
            .mask {
                Rectangle().padding(-40)
                    .overlay { if let limit { Later(limit: Double(limit)).fill(.black.opacity(0.65)).blendMode(.destinationOut) } }
                    .compositingGroup()
            }
            ForEach([0, 6, 12, 18], id: \.self) { hour in
                let p = DialLayout.point(minute: Double(hour * 60), radius: Face.numeral)
                Text(String(format: "%02d", hour))
                    .font(look.font(Face.numeralStyle(scale)))
                    .foregroundStyle(look.color(.muted))
                    .fixedSize()
                    .offset(x: p.x * scale, y: p.y * scale)
            }
            ForEach(DialLayout.positions(beads)) { p in
                if let slot = beads.first(where: { $0.id == p.id })?.slot {
                    HabitDot(slot: slot, diameter: 2 * DialLayout.beadRadius * scale)
                        .opacity(0.45)
                        .offset(x: p.center.x * scale, y: p.center.y * scale)
                }
            }
            Hand(minute: hand, scale: scale)
                .stroke(look.palette.text.color, style: StrokeStyle(lineWidth: 3 * scale, lineCap: .butt))
            Circle().fill(look.palette.bg.color).frame(width: 2 * Face.hub * scale, height: 2 * Face.hub * scale)
            LineHandle(diameter: Self.knob, held: turn != nil)
                .modifier(OnRim(minute: hand, radius: DialGeometry.rim * scale))
            Color.clear
                .contentShape(Rim(hub: Face.hub * scale), eoFill: true)
                .gesture(drag(diameter))
            hub(scale)
        }
        .frame(width: diameter, height: diameter)
        .animation(turn == nil ? look.change(milliseconds: Durations.tallyRoll) : nil, value: hand)
        .accessibilityElement(children: typed == nil ? .ignore : .contain)
        .accessibilityLabel("Time")
        .accessibilityValue(Self.clock(minutes))
        .accessibilityAdjustableAction { direction in
            if direction == .increment { set((minutes / Self.step + 1) * Self.step) }
            if direction == .decrement { set((minutes - 1) / Self.step * Self.step) }
        }
        .accessibilityAction { typed = "" }
    }

    @ViewBuilder private func hub(_ scale: CGFloat) -> some View {
        let style = Face.timeStyle(scale)
        if typed != nil {
            TextField("", text: Binding(get: { typed ?? "" }, set: { take($0) }), prompt: Text(Self.clock(minutes)))
                .textFieldStyle(.plain)
                .font(look.font(style))
                .multilineTextAlignment(.center)
                .frame(width: 2 * Face.hub * scale)
                .focused($typing)
                #if os(iOS)
                    .keyboardType(.numberPad)
                #endif
                .onAppear { typing = true }
                .onChange(of: typing) { _, on in if !on { typed = nil } }
        } else {
            Text(Self.clock(minutes))
                .font(look.font(style))
                .foregroundStyle(look.color(.text))
                .frame(width: 2 * Face.hub * scale, height: 2 * Face.hub * scale)
                .contentShape(Circle())
                .onTapGesture { typed = "" }
        }
    }

    static func clock(_ minute: Int) -> String { String(format: "%02d:%02d", minute / 60, minute % 60) }

    // MARK: Turning

    private func drag(_ diameter: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { drag in
                let middle = diameter / 2
                let angle = atan2(drag.location.y - middle, drag.location.x - middle)
                if let was = turn {
                    var by = angle - was.angle
                    if by > .pi { by -= 2 * .pi } else if by < -.pi { by += 2 * .pi }
                    turn = Turn(minute: was.minute + by / (2 * .pi) * 1440, angle: angle)
                } else {
                    typing = false
                    turn = Turn(minute: picked(angle), angle: angle)
                }
                if let turn { set(stop(near: held(turn.minute))) }
            }
            .onEnded { _ in turn = nil }
    }

    /// Where a finger put down at `angle` takes the hand: along with it from its own knob, else to the finger.
    private func picked(_ angle: Double) -> Double {
        var at = (angle + .pi / 2) / (2 * .pi) * 1440
        if at < 0 { at += 1440 }
        let off = abs(at - Double(minutes))
        if min(off, 1440 - off) < 50 { return Double(minutes) }
        guard let limit, at > Double(limit) else { return at }
        return at - Double(limit) < 1440 - at ? Double(limit) : 0
    }

    /// The hand's own minute for a turn: stopped at midnight and `limit` where there is one, else round and round.
    private func held(_ minute: Double) -> Double {
        if let limit { return min(max(minute, 0), Double(limit)) }
        let m = minute.truncatingRemainder(dividingBy: 1440)
        return m < 0 ? m + 1440 : m
    }

    /// The nearest 5 minutes, or the limit itself once nearer.
    private func stop(near minute: Double) -> Int {
        let step = Int((minute / Double(Self.step)).rounded()) * Self.step
        guard let limit, abs(minute - Double(limit)) < abs(minute - Double(step)) else { return step }
        return limit
    }

    private func set(_ minute: Int) {
        var next = limit.map { min(max(minute, 0), $0) } ?? ((minute % 1440) + 1440) % 1440
        next = min(next, 1439)
        if next != minutes { minutes = next }
    }

    private func go(to minute: Int) {
        typing = false
        set(minute)
    }

    // MARK: Typing

    /// "9", "912" and "0912" are 09:00, 09:12 and 09:12.
    private func take(_ next: String) {
        let digits = String(next.filter(\.isNumber).prefix(4))
        typed = digits.count > 2 ? "\(digits.dropLast(2)):\(digits.suffix(2))" : digits
        guard let minute = Self.minute(digits) else { return }
        set(minute)
        if digits.count == 4 { typing = false }
    }

    static func minute(_ digits: String) -> Int? {
        guard let n = Int(digits) else { return nil }
        let (hour, minute) = digits.count > 2 ? (n / 100, n % 100) : (n, 0)
        return hour < 24 && minute < 60 ? hour * 60 + minute : nil
    }
}

/// The face without its hub, which is a button of its own.
private struct Rim: Shape {
    let hub: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path(ellipseIn: rect)
        path.addEllipse(in: CGRect(x: rect.midX - hub, y: rect.midY - hub, width: 2 * hub, height: 2 * hub))
        return path
    }
}

/// The hours past `limit`.
private struct Later: Shape {
    let limit: Double

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.move(to: c)
        path.addArc(
            center: c, radius: rect.width / 2 + 40, startAngle: .radians(DialLayout.angle(minute: limit)),
            endAngle: .radians(DialLayout.angle(minute: 1440)), clockwise: false)
        path.closeSubpath()
        return path
    }
}

/// On the rim at `minute`, and along the rim as it changes.
private struct OnRim: ViewModifier, Animatable {
    var minute: Double
    let radius: CGFloat

    nonisolated var animatableData: Double {
        get { minute }
        set { minute = newValue }
    }

    func body(content: Content) -> some View {
        let p = DialLayout.point(minute: minute, radius: radius)
        content.offset(x: p.x, y: p.y)
    }
}
