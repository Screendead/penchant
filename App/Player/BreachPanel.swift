import Engine
import Kit
import Store
import SwiftUI

/// A limit broken, over the held session: what was measured against which range, who is deciding, the decision with its
/// reason, and one button.
struct BreachPanel: View {
    let run: SessionRun
    let held: HeldBreach
    let now: Date
    let act: (SessionOp) -> Void
    let end: () -> Void
    @Environment(\.look) private var look

    private var kind: BreachKind { held.breach.kind }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(run.plan.title).type(TypeScale.label).lineLimit(1).minimumScaleFactor(0.6)
                Spacer()
                Text(playerClock(run.elapsed(at: now))).type(TypeScale.monoM, .muted)
            }
            .frame(minHeight: Sizes.hitTarget)
            ScrollView {
                VStack(alignment: .leading, spacing: Space.xl) {
                    if held.stage == .resting { rest } else { reading }
                    card
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, Space.l)
            }
            .scrollBounceBehavior(.basedOnSize)
            // Centred when it fits; opened at the top, on the reading, when it does not.
            .defaultScrollAnchor(.center, for: .alignment)
            buttons
        }
        .padding(.horizontal, Space.gutter)
        .padding(.bottom, Space.m)
        .background { ground.ignoresSafeArea() }
        .ground(under: .words)
    }

    private var hue: TrainHue {
        if held.stage == .resting { return look.hue(.rest) }
        guard kind.isHeart else { return look.hue(.work) }
        return run.hrMax.map { look.hue(zone: heartZone(Int(held.breach.value), of: $0)) } ?? look.train.flare
    }

    @ViewBuilder private var ground: some View {
        if held.stage == .fixing { Color.clear } else { hue.wash.color.opacity(look.theme.id == Theme.neon.id ? 0.55 : 1) }
    }

    // MARK: What was measured

    private var unit: String { kind.isHeart ? "bpm" : kind == .kgHigh || kind == .kgLow ? (run.inPounds ? "lb" : "kg") : "reps" }

    private func number(_ v: Double) -> String {
        kind == .kgHigh || kind == .kgLow ? SessionWords.loadNumber(v, pounds: run.inPounds) : "\(Int(v.rounded()))"
    }

    private var value: String { "\(number(held.breach.value)) \(unit == "reps" && held.breach.value == 1 ? "rep" : unit)" }

    /// "120–140 bpm", "up to 140 bpm", "at least 6 reps".
    private var range: String {
        switch (held.breach.low, held.breach.high) {
        case (let l?, let h?): "\(number(l))–\(number(h)) \(unit)"
        case (nil, let h?): "up to \(number(h)) \(unit)"
        case (let l?, nil): "at least \(number(l)) \(unit)"
        case (nil, nil): ""
        }
    }

    private var rangeSentence: String {
        switch kind {
        case .hrStop: "Your limit is \(number(held.breach.high ?? 0)) bpm."
        case .hrHigh, .hrLow: "Your range is \(range)."
        default: "This set expected \(range)."
        }
    }

    private var eyebrow: String {
        let place: String? =
            switch kind {
            case .hrHigh: "Above your range"
            case .hrLow: "Below your range"
            case .hrStop: "Over your limit"
            default: nil
            }
        guard let place else { return kind.headline }
        guard let s = held.breach.outsideMs.map({ Int($0 / 1000) }), s > 0 else { return place }
        return "\(place) for \(s < 120 ? "\(s) \(s == 1 ? "second" : "seconds")" : "\(Int((Double(s) / 60).rounded())) minutes")"
    }

    private var reading: some View {
        let b = held.breach, stop = kind == .hrStop
        let line = stop ? b.high : kind.isHeart ? run.watch.stopBpm.map(Double.init) : nil
        let points = [b.value, b.low, b.high, line].compactMap(\.self)
        let lo = points.min()!, hi = points.max()!, spread = max(hi - lo, unit == "bpm" ? 24 : unit == "reps" ? 4 : 5)
        return VStack(alignment: .leading, spacing: Space.xs) {
            Text(eyebrow).type(TrainType.eyebrow, hue: stop ? look.color(.danger) : hue.ink.color).textCase(.uppercase)
            HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                Text(number(b.value)).type(TrainType.numeralXL, stop ? .danger : .text).monospacedDigit().lineLimit(1).minimumScaleFactor(0.4)
                Text(unit).type(TypeScale.displayM, .muted)
            }
            RangeBar(
                value: b.value, low: stop ? nil : b.low, high: stop ? nil : b.high,
                least: max(0, stop ? hi - 3 * spread : lo - spread * 0.2), most: hi + spread * (stop ? 0.4 : 0.2), stop: line,
                hue: kind.isHeart ? hue : look.train.leaf, words: number)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(kind.headline): \(value). \(rangeSentence)")
        .accessibilityAddTraits(.isHeader)
    }

    private var left: TimeInterval { held.until.map { max(0, $0.timeIntervalSince(now)) } ?? 0 }
    private var share: Double { left / Double(max(held.seconds ?? 1, 1)) }

    private var rest: some View {
        VStack(spacing: Space.s) {
            Text("\(kind.headline) \u{00B7} \(value)").type(TrainType.eyebrow, hue: hue.ink.color).textCase(.uppercase)
                .multilineTextAlignment(.center)
            ZStack {
                SessionRing(face: .clock(share), hue: hue)
                Text(playerClock(left)).type(TrainType.numeralXL).monospacedDigit().contentTransition(.numericText(countsDown: true))
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            .frame(height: 250)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: Who decides

    @ViewBuilder private var card: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            switch held.stage {
            case .fixing:
                Text("Is \(value) right?").type(TypeScale.displayL)
                Text(rangeSentence).type(TypeScale.bodyL)
                meter
            case .asking:
                Text("Asking your coach").type(TypeScale.displayL)
                Text(rangeSentence).type(TypeScale.bodyL)
                meter
            case .verdict, .resting, .ended:
                Text(held.by == .coach ? "Your coach says" : "The app’s call").type(TrainType.eyebrow, held.by == .coach ? .accent : .muted)
                    .textCase(.uppercase)
                Text(decision).type(TypeScale.displayL).accessibilityAddTraits(.isHeader)
                if let why = held.why, !why.isEmpty { Text(why).type(TypeScale.bodyL) }
                if held.edited { Text("Your coach changed the steps ahead to match.").type(TypeScale.label, .accent) }
                if held.by == .device, let no = held.noCoach { Text("\(no.words).").type(TypeScale.bodyS, .muted) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(.pane)
        .changes(on: held.stage)
    }

    private var meter: some View {
        GeometryReader { space in
            let shape = RoundedRectangle(cornerRadius: look.corner(3))
            ZStack(alignment: .leading) {
                shape.fill(look.palette.line.color)
                shape.fill(held.stage == .asking ? look.palette.accent.color : look.palette.muted.color).frame(width: space.size.width * share)
            }
        }
        .frame(height: 6)
        .accessibilityLabel("\(Int(left.rounded(.up))) seconds left")
    }

    private var decision: String {
        switch held.verdict {
        case .rest?:
            let s = held.seconds ?? SessionRun.deviceRestSeconds
            return s == 60 ? "Rest for a minute" : s % 60 == 0 ? "Rest for \(s / 60) minutes" : s < 120 ? "Rest for \(s) seconds" : "Rest for \(playerClock(Double(s)))"
        case .end?: return "That’s the session"
        case let verdict?: return verdict.words(run.coolNext)
        case nil: return ""
        }
    }

    @ViewBuilder private var buttons: some View {
        VStack(spacing: Space.xs) {
            switch held.stage {
            case .fixing:
                PrimaryButton("Wrong number? Fix it") { act(.act) }
                SecondaryPill("It’s right", says: "It’s right") { act(.keepNumber) }
            case .asking: EmptyView()
            case .verdict: PrimaryButton(button) { act(.act) }
            case .resting: PrimaryButton("Resume now") { act(.act) }
            case .ended: PrimaryButton("See what you did") { act(.act) }
            }
            if held.stage != .ended, button != "End session" { QuietButton("End session", action: end) }
        }
    }

    private var button: String {
        switch held.verdict {
        case .skip?: "Skip this exercise"
        case .cooldown?:
            switch run.coolNext {
            case .cooldown: "Go to cool-down"
            case .carryOn: "Carry on"
            case .end: "End session"
            }
        default: "Carry on"
        }
    }
}
