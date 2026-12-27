import Kit
import SwiftUI
import Wire

/// Today's sessions from the iPhone; a tap starts one as a workout on the wrist.
struct WatchTrainList: View {
    @Environment(WatchTrainModel.self) private var train
    @Environment(\.look) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            Text("Training").type(TypeScale.label, .muted)
            if let problem = train.problem {
                Text(problem == .health ? "Penchant isn't allowed to record workouts. Turn it on in Health settings."
                    : "The workout didn't start.")
                    .type(TypeScale.bodyS, .danger).fixedSize(horizontal: false, vertical: true)
            }
            if !train.heard {
                Text("Open Penchant on your iPhone.").type(TypeScale.body, .muted)
            } else if train.sessions.isEmpty {
                Text("No sessions today.").type(TypeScale.body, .muted)
            } else {
                ForEach(train.sessions) { session in
                    Button { train.start(session) } label: { row(session) }
                        .buttonStyle(.plain)
                        .accessibilityHint("Starts the workout")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func row(_ session: TrainToday.Session) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(session.title).type(TypeScale.label).lineLimit(3)
            Text(detail(session)).type(TypeScale.bodyS, .muted).lineLimit(2)
        }
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
        .padding(.horizontal, Space.xs)
        .padding(.vertical, Space.xxs)
        .background(look.palette.surface2.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
        .contentShape(Rectangle())
    }

    private func detail(_ session: TrainToday.Session) -> String {
        let length = "\(session.minutes) min"
        guard let at = session.at else { return length }
        return "\(trainTime(at, on: train.clock(), calendar: train.calendar)) · \(length)"
    }
}

/// A workout under way. The step, its countdown and the heart rate against the step's range fill the face, with a button only
/// when the step waits for one; End, Pause and Skip are a swipe away.
struct WatchWorkoutScreen: View {
    let face: TrainFace
    @Environment(WatchTrainModel.self) private var train
    @State private var page = 0

    var body: some View {
        if let stopped = face.stopped {
            WatchStopScreen(bpm: face.bpm ?? stopped, limit: face.ceiling)
        } else {
            TabView(selection: $page) {
                WatchMetrics(face: face).tag(0)
                WatchControls(face: face) { page = 0 }.tag(1)
            }
            .tabViewStyle(.page)
        }
    }
}

private struct WatchMetrics: View {
    let face: TrainFace
    @Environment(WatchTrainModel.self) private var train
    @Environment(\.look) private var look

    private var paused: Bool { face.phase == .paused }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let now = train.clock(), cue = face.phase == .running || paused ? face.shown(now) : nil
            GeometryReader { box in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(cue?.title ?? face.title).type(TypeScale.label).lineLimit(2).minimumScaleFactor(0.8)
                        if let label = label(cue, now) { Text(label).type(TypeScale.bodyS, .muted).lineLimit(1).minimumScaleFactor(0.75) }
                        clock(cue, now).font(look.font(TypeScale.monoXL)).foregroundStyle(look.color(paused ? .muted : .text))
                            .lineLimit(1).minimumScaleFactor(0.5)
                        timeBar(share(cue, now))
                        if let next = cue?.next, !overTime(cue, now) {
                            (Text("Next ").foregroundStyle(look.color(.muted)) + Text(next)).font(look.font(TypeScale.bodyS))
                                .foregroundStyle(look.color(.text)).lineLimit(2).padding(.top, Space.xxs)
                        }
                        Spacer(minLength: Space.xs)
                        HeartRow(face: face, cue: cue, gauge: !paused)
                        if paused {
                            WatchTrainButton("Resume", .accent, train.resume).padding(.top, Space.xs)
                        } else if let cue, !cue.timed || overTime(cue, now) {
                            WatchTrainButton("Done", .accent, train.done).padding(.top, Space.xs)
                        }
                    }
                    // Clear of the page dots.
                    .padding(.bottom, Space.s)
                    .frame(maxWidth: .infinity, minHeight: box.size.height, alignment: .topLeading)
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// The last step past its end: it runs on until the wearer finishes.
    private func overTime(_ cue: TrainCue?, _ now: Date) -> Bool { cue?.next == nil && cue?.more != true && face.overdue(now) }

    private func label(_ cue: TrainCue?, _ now: Date) -> String? {
        switch face.phase {
        case .starting: return "Starting"
        case .saving: return "Saving"
        case .paused: return "Paused"
        case .running: break
        }
        guard let cue else { return "Steps show from your iPhone" }
        if overTime(cue, now) { return "Over time" }
        return face.overdue(now) ? "Open Penchant on your iPhone" : cue.label
    }

    private func clock(_ cue: TrainCue?, _ now: Date) -> Text {
        if let left = cue?.left { return Text(trainClock(TimeInterval(left))) }
        if let end = cue?.endDate {
            let left = end.timeIntervalSince(now)
            return Text(overTime(cue, now) ? "+" + trainClock(-left) : trainClock(max(0, left).rounded(.up)))
        }
        if let set = cue?.set, let sets = cue?.sets { return Text("\(set)") + Text("/\(sets)").foregroundStyle(look.color(.muted)) }
        return Text(trainClock(face.elapsed(now)))
    }

    private func share(_ cue: TrainCue?, _ now: Date) -> Double? {
        guard let cue, let total = cue.total, total > 0, let left = cue.left.map(Double.init) ?? cue.endDate?.timeIntervalSince(now) else { return nil }
        return min(1, max(0, left / Double(total)))
    }

    private func timeBar(_ share: Double?) -> some View {
        GeometryReader { box in
            let shape = RoundedRectangle(cornerRadius: look.corner(2))
            ZStack(alignment: .leading) {
                shape.fill(look.palette.surface2.color)
                shape.fill(look.color(.text)).frame(width: max(3, box.size.width * (share ?? 0)))
            }
        }
        .frame(height: 4)
        .opacity(share == nil ? 0 : 1)
        .accessibilityHidden(true)
    }
}

/// The heart rate in its zone's colour, with the step's range and where the rate sits against it.
private struct HeartRow: View {
    let face: TrainFace
    let cue: TrainCue?
    let gauge: Bool
    @Environment(\.look) private var look

    private var ink: Color {
        guard face.bpm != nil, let zone = face.zone else { return look.color(face.bpm == nil ? .muted : .text) }
        let train = look.theme.trainPalette(look.brightness)
        return [train.dusk, train.tide, train.leaf, train.sun, train.flare][zone - 1].ink.color
    }

    private var range: String? {
        switch (cue?.lo, cue?.hi) {
        case (let lo?, let hi?): "\(lo)–\(hi)"
        case (let lo?, nil): "\(lo)+"
        case (nil, let hi?): "to \(hi)"
        default: nil
        }
    }

    var body: some View {
        VStack(spacing: Space.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: Space.xxs) {
                Image(systemName: "heart.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(ink)
                Text(face.bpm.map(String.init) ?? "--").font(look.font(TypeScale.monoL)).foregroundStyle(ink)
                    .contentTransition(.numericText()).lineLimit(1)
                Spacer(minLength: 2)
                if let range { Text(range).type(TypeScale.monoS, .muted) } else if let zone = face.zone { Text("Zone \(zone)").type(TypeScale.bodyS, .muted) }
            }
            if gauge, let lo = cue?.lo, let hi = cue?.hi, hi > lo { bar(Double(lo), Double(hi)) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(face.bpm.map { "Heart rate \($0)" } ?? "No heart rate yet")
        .accessibilityValue(range ?? face.zone.map { "Zone \($0)" } ?? "")
    }

    /// The range as a band with as much again either side, and the rate as a dot that stops at the ends.
    private func bar(_ lo: Double, _ hi: Double) -> some View {
        GeometryReader { box in
            let span = max(hi - lo, 10), width = box.size.width, shape = RoundedRectangle(cornerRadius: look.corner(5.5))
            let at = { (v: Double) in width * min(1, max(0, (v - lo + span) / (3 * span))) }
            ZStack(alignment: .leading) {
                shape.fill(look.palette.surface2.color)
                shape.fill(look.color(.text).opacity(0.4)).frame(width: at(hi) - at(lo)).offset(x: at(lo))
                if let bpm = face.bpm {
                    look.dot.fill(ink).overlay(look.dot.strokeBorder(look.palette.bg.color, lineWidth: 1.5)).frame(width: 11, height: 11)
                        .offset(x: min(width - 11, max(0, at(Double(bpm)) - 5.5)))
                }
            }
        }
        .frame(height: 11)
        .accessibilityHidden(true)
    }
}

/// A swipe from the step: end, pause, and past this step.
private struct WatchControls: View {
    let face: TrainFace
    let back: () -> Void
    @Environment(WatchTrainModel.self) private var train

    var body: some View {
        ScrollView {
            VStack(spacing: Space.xs) {
                if face.phase != .saving { WatchTrainButton("End", .danger, train.end) }
                if face.phase == .paused {
                    WatchTrainButton("Resume", .accent) { train.resume(); back() }
                } else if face.phase == .running {
                    WatchTrainButton("Pause", .surface) { train.pause(); back() }
                    if face.cue != nil { WatchTrainButton("Skip step", .surface) { train.next(); back() } }
                }
                if !face.linked {
                    Text("Not reaching your iPhone. The workout is still recording.").type(TypeScale.bodyS, .muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.bottom, Space.s)
        }
    }
}

private struct WatchTrainButton: View {
    enum Tone { case accent, surface, danger }
    let title: String
    let tone: Tone
    let action: () -> Void
    @Environment(\.look) private var look

    init(_ title: String, _ tone: Tone, _ action: @escaping () -> Void) { (self.title, self.tone, self.action) = (title, tone, action) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.pill))
        let fill = tone == .accent ? look.palette.accent.color : tone == .surface ? look.palette.surface2.color : look.palette.dangerContainer.color
        Button(action: action) {
            Text(title).type(TypeScale.label, tone == .accent ? .onAccent : tone == .danger ? .danger : .text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget).background(fill, in: shape).contentShape(shape)
        }
        .buttonStyle(.plain)
    }
}

/// The stop ceiling broken: it fills the screen until the wearer answers it, or the iPhone does.
struct WatchStopScreen: View {
    let bpm: Int32
    let limit: Int32?
    @Environment(WatchTrainModel.self) private var train
    @Environment(\.look) private var look

    var body: some View {
        let on = look.palette.bg.color
        VStack(spacing: Space.xxs) {
            Text("STOP").font(look.font(TypeScale.displayL))
            HStack(alignment: .firstTextBaseline, spacing: Space.xxs) {
                Text("\(bpm)").font(look.font(TypeScale.monoXL)).contentTransition(.numericText())
                Text("bpm").font(look.font(TypeScale.bodyS))
            }
            Text(limit.map { "Over your limit of \($0). Slow right down." } ?? "Slow right down.").font(look.font(TypeScale.label))
                .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.7)
            Spacer(minLength: Space.xxs)
            HStack(spacing: Space.xs) {
                action("End", ink: look.palette.danger.color, train.end) { $0.fill(on) }
                action("Carry on", ink: on, train.carryOn) { $0.strokeBorder(on, lineWidth: 1.5) }.layoutPriority(1)
            }
        }
        .foregroundStyle(on)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .background { look.palette.danger.color.ignoresSafeArea() }
    }

    private func action(_ title: String, ink: Color, _ run: @escaping () -> Void, _ ground: (RoundedRectangle) -> some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.pill))
        return Button(action: run) {
            Text(title).font(look.font(TypeScale.label)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(ink)
                .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget).background { ground(shape) }.contentShape(shape)
        }
        .buttonStyle(.plain)
    }
}

/// A workout just ended.
struct WatchTrainSummary: View {
    let summary: TrainSummary
    @Environment(WatchTrainModel.self) private var train
    @Environment(\.look) private var look

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xs) {
                Text(summary.title).type(TypeScale.label).lineLimit(3)
                Text(outcome).type(TypeScale.bodyS, summary.outcome == .failed ? .danger : .muted)
                    .fixedSize(horizontal: false, vertical: true)
                Text(trainClock(summary.seconds)).font(look.font(TypeScale.monoXL)).foregroundStyle(look.color(.text))
                    .minimumScaleFactor(0.6).lineLimit(1)
                if let avg = summary.avg {
                    line("Average", "\(avg) bpm")
                }
                if let peak = summary.peak { line("Peak", "\(peak) bpm") }
                if let kcal = summary.kcal, kcal > 0 { line("Active", "\(Int(kcal.rounded())) kcal") }
                let shape = RoundedRectangle(cornerRadius: look.corner(Radius.pill))
                Button(action: train.dismissSummary) {
                    Text("Done").type(TypeScale.label, .onAccent)
                        .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget)
                        .background(look.palette.accent.color, in: shape).contentShape(shape)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var outcome: String {
        switch summary.outcome {
        case .saved: "Saved to Health"
        case .short: "Under a minute, not saved"
        case .discarded: "Not saved"
        case .failed: "Couldn't save to Health"
        }
    }

    private func line(_ name: String, _ value: String) -> some View {
        HStack {
            Text(name).type(TypeScale.bodyS, .muted)
            Spacer(minLength: Space.xxs)
            Text(value).type(TypeScale.monoS)
        }
        .accessibilityElement(children: .combine)
    }
}
