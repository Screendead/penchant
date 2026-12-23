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

/// A workout under way: the step the iPhone's player is on, the clock, the heart rate and the controls.
struct WatchWorkoutScreen: View {
    let face: TrainFace
    @Environment(WatchTrainModel.self) private var train
    @Environment(\.look) private var look

    var body: some View {
        if let stopped = face.stopped {
            WatchStopScreen(bpm: face.bpm ?? stopped)
        } else {
            TimelineView(.periodic(from: .now, by: 0.5)) { _ in
                let now = train.clock()
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.xs) {
                        step(now)
                        HStack(alignment: .firstTextBaseline) {
                            // With no step from the iPhone the large figure is this one.
                            if face.shown(now) != nil {
                                Text(trainClock(face.elapsed(now))).type(TypeScale.monoM, .muted)
                                Spacer(minLength: Space.xxs)
                            }
                            heart
                        }
                        controls(now)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    @ViewBuilder private func step(_ now: Date) -> some View {
        switch face.phase {
        case .starting:
            Text(face.title).type(TypeScale.label).lineLimit(2)
            Text("Starting").type(TypeScale.body, .muted)
        case .saving:
            Text(face.title).type(TypeScale.label).lineLimit(2)
            Text("Saving").type(TypeScale.body, .muted)
        case .running, .paused:
            if let cue = face.shown(now) {
                VStack(alignment: .leading, spacing: 0) {
                    if let label = cue.label { Text(label).type(TypeScale.bodyS, .accent).lineLimit(1) }
                    Text(cue.title).type(TypeScale.label).lineLimit(2)
                    figure(cue, now)
                    if let next = cue.next { Text("Next: \(next)").type(TypeScale.bodyS, .muted).lineLimit(1) }
                }
            } else {
                Text(face.title).type(TypeScale.label).lineLimit(2)
                Text(trainClock(face.elapsed(now))).font(look.font(TypeScale.monoXL)).foregroundStyle(look.color(.text))
                    .minimumScaleFactor(0.6).lineLimit(1)
            }
        }
    }

    @ViewBuilder private func figure(_ cue: TrainCue, _ now: Date) -> some View {
        let big = look.font(TypeScale.monoXL)
        if let end = cue.endDate {
            let left = end.timeIntervalSince(now)
            Text(left >= 0 ? trainClock(left.rounded(.up)) : "+" + trainClock(-left))
                .font(big).foregroundStyle(look.color(left >= 0 ? .text : .danger)).minimumScaleFactor(0.6).lineLimit(1)
        } else if let left = cue.left {
            Text(trainClock(TimeInterval(left))).font(big).foregroundStyle(look.color(.muted))
                .minimumScaleFactor(0.6).lineLimit(1)
        } else if let set = cue.set, let sets = cue.sets {
            Text("Set \(set) of \(sets)").font(look.font(TypeScale.monoL)).foregroundStyle(look.color(.text))
                .minimumScaleFactor(0.6).lineLimit(1)
        }
    }

    private var heart: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(face.bpm.map(String.init) ?? "--").type(TypeScale.monoM, outside ? .danger : .text)
            Text("bpm").type(TypeScale.bodyS, .muted)
            if let zone = face.zone { Text("Z\(zone)").type(TypeScale.bodyS, .accent) }
        }
        .accessibilityElement(children: .combine)
    }

    /// The reading is outside the step's range.
    private var outside: Bool {
        guard let bpm = face.bpm, let cue = face.cue else { return false }
        return (cue.lo.map { bpm < $0 } ?? false) || (cue.hi.map { bpm > $0 } ?? false)
    }

    @ViewBuilder private func controls(_ now: Date) -> some View {
        switch face.phase {
        case .running:
            HStack(spacing: Space.xs) {
                if let cue = face.shown(now) {
                    if cue.timed { button("Next", .surface, train.next) } else { button("Done", .accent, train.done) }
                }
                button("Pause", .surface, train.pause)
            }
            button("End", .danger, train.end)
        case .paused:
            HStack(spacing: Space.xs) {
                button("Resume", .accent, train.resume)
                button("End", .danger, train.end)
            }
        case .starting:
            button("End", .danger, train.end)
        case .saving:
            EmptyView()
        }
    }

    private enum Tone { case accent, surface, danger }

    private func button(_ title: String, _ tone: Tone, _ action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.pill))
        let fill: Color =
            switch tone {
            case .accent: look.palette.accent.color
            case .surface: look.palette.surface2.color
            case .danger: look.palette.dangerContainer.color
            }
        return Button(action: action) {
            Text(title).type(TypeScale.label, tone == .accent ? .onAccent : tone == .danger ? .danger : .text)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget)
                .background(fill, in: shape)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
    }
}

/// The stop ceiling broken: it stays until End or Carry on.
struct WatchStopScreen: View {
    let bpm: Int32
    @Environment(WatchTrainModel.self) private var train
    @Environment(\.look) private var look

    var body: some View {
        ScrollView {
            VStack(spacing: Space.xs) {
                Text("Stop").font(look.font(TypeScale.displayL)).foregroundStyle(look.color(.danger))
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(bpm)").type(TypeScale.monoXL)
                    Text("bpm").type(TypeScale.bodyS, .muted)
                }
                .accessibilityElement(children: .combine)
                action("End", fill: look.palette.danger.color, ink: look.palette.bg.color, train.end)
                action("Carry on", fill: look.palette.surface2.color, ink: look.color(.text), train.carryOn)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func action(_ title: String, fill: Color, ink: Color, _ run: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.pill))
        return Button(action: run) {
            Text(title).font(look.font(TypeScale.label)).foregroundStyle(ink)
                .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget)
                .background(fill, in: shape).contentShape(shape)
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
