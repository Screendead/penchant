import Engine
import Kit
import Actions
import Store
import SwiftUI

/// The running session. It shows `SessionHost.run` and sends it ops; closing it ends nothing.
struct PlayerScreen: View {
    @Environment(Navigator.self) private var navigator
    @Environment(SessionHost.self) private var host
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look
    @State private var ending = false
    @State private var reps = 8
    @State private var kg: Double = 0

    var body: some View {
        if let run = host.run {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                let now = journal.clock()
                VStack(alignment: .leading, spacing: 0) {
                    header(run)
                    // The figure takes the room the words leave; where large text leaves too little, it all scrolls.
                    ViewThatFits(in: .vertical) {
                        VStack(alignment: .leading, spacing: 0) {
                            figure(run).frame(minHeight: 160, idealHeight: 160, maxHeight: 360)
                            step(run, now: now).padding(.top, Space.l).fixedSize(horizontal: false, vertical: true)
                        }
                        ScrollView {
                            VStack(alignment: .leading, spacing: 0) {
                                figure(run).frame(height: 160)
                                step(run, now: now).padding(.top, Space.l)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                    }
                    .frame(maxHeight: .infinity, alignment: .top)
                    controls(run).padding(.top, Space.m)
                }
                .padding(.horizontal, Space.gutter)
                .padding(.bottom, Space.m)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .ground()
            .confirmationDialog("End the session?", isPresented: $ending, titleVisibility: .visible) {
                if run.worthSaving(at: journal.clock()) { Button("Save it") { finish(save: true) } }
                Button("Discard it", role: .destructive) { finish(save: false) }
            } message: {
                if !run.worthSaving(at: journal.clock()) { Text("Under a minute done.") }
            }
        } else {
            FlowPage("No session running", leave: FlowAction("Close") { navigator.endFlow() })
        }
    }

    private func header(_ run: SessionRun) -> some View {
        HStack(alignment: .center, spacing: Space.s) {
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(run.plan.title).type(TypeScale.rowTitle)
                if !run.finished {
                    Text("Step \(min(run.step + 1, run.steps.count)) of \(run.steps.count)").type(TypeScale.label, .muted)
                }
            }
            Spacer(minLength: 0)
            Button { navigator.endFlow() } label: {
                AppIcon(.close).frame(width: Sizes.hitTarget, height: Sizes.hitTarget).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(look.color(.text))
            .accessibilityLabel("Close")
        }
        .frame(minHeight: Sizes.hitTarget)
        .padding(.top, Space.xs)
    }

    /// The step's exercise, still while paused, resting or done.
    @ViewBuilder private func figure(_ run: SessionRun) -> some View {
        let current = run.current
        let id = current.map { Fig.id(for: $0.block) } ?? Fig.id(for: run.plan)
        let moving = !run.finished && !run.paused && current?.kind != .rest && run.phase != .leadIn
        ExerciseFigure(figure: current?.kind == .rest ? "breathe" : id, animate: moving)
            .frame(maxWidth: .infinity)
            .opacity(run.finished || current?.kind == .rest ? 0.55 : 1)
            .id(id)
            .padding(.top, Space.m)
    }

    @ViewBuilder private func step(_ run: SessionRun, now: Date) -> some View {
        if run.finished {
            Text(run.worthSaving(at: now) ? "Done" : "Too short to save").type(TypeScale.displayXL)
                .fixedSize(horizontal: false, vertical: true)
        } else if let cue = run.cue(at: now) {
            VStack(alignment: .leading, spacing: Space.xs) {
                if let label = cue.label { Text(label).type(TrainType.eyebrow, .muted).textCase(.uppercase) }
                Text(cue.title).type(TypeScale.displayL).fixedSize(horizontal: false, vertical: true)
                if let set = cue.set, let sets = cue.sets { Text("Set \(set) of \(sets)").type(TypeScale.bodyL, .muted) }
                if let left = run.remaining(at: now) {
                    Text(clock(left)).type(TypeScale.countXL).monospacedDigit().padding(.top, Space.s)
                        .accessibilityLabel("\(Int(left.rounded(.up))) seconds left")
                } else if run.phase == .over {
                    Text("Over time").type(TypeScale.bodyL, .muted)
                }
                if let next = cue.next { Text("Next: \(next)").type(TypeScale.body, .muted).padding(.top, Space.s) }
                if run.phase == .waiting, run.current?.recordable == true, run.current?.kind == .set {
                    setEntry(run)
                }
            }
        }
    }

    private func setEntry(_ run: SessionRun) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Stepper("\(reps) reps", value: $reps, in: 0...100).type(TypeScale.bodyL)
            if run.current?.block.kg != nil || kg > 0 {
                Stepper(String(format: "%g kg", kg), value: $kg, in: 0...300, step: 1).type(TypeScale.bodyL)
            }
        }
        .padding(.top, Space.m)
        .onAppear { kg = run.current?.block.kg ?? 0 }
    }

    @ViewBuilder private func controls(_ run: SessionRun) -> some View {
        VStack(spacing: Space.s) {
            if run.finished && !run.worthSaving(at: journal.clock()) {
                PrimaryButton("Close") { finish(save: false) }
            } else if run.finished {
                PrimaryButton("Save") { finish(save: true) }
                QuietButton("Discard", ink: .danger) { finish(save: false) }.frame(maxWidth: .infinity)
            } else {
                if run.phase == .waiting || run.phase == .over, let current = run.current {
                    PrimaryButton("Done") {
                        let set = SetLog(
                            step: current.specStep, reps: current.kind == .set ? reps : nil,
                            kg: current.kind == .set && kg > 0 ? kg : nil,
                            seconds: current.kind == .timed ? current.seconds : nil)
                        host.apply(.setDone(set))
                    }
                }
                HStack(spacing: Space.m) {
                    Button(run.paused ? "Resume" : "Pause") { host.apply(run.paused ? .resume : .pause) }
                    Spacer()
                    Button("Next") { host.apply(.next) }.disabled(run.breach != nil)
                    Spacer()
                    Button("End", role: .destructive) { ending = true }
                }
                .type(TypeScale.bodyL, .accent)
                .frame(minHeight: Sizes.hitTarget)
            }
        }
    }

    private func finish(save: Bool) {
        let id = host.run?.id
        Task {
            let saved = await host.end(save: save)
            if saved, let id { navigator.start(.sessionFeedback(logID: id)) } else { navigator.endFlow() }
        }
    }

    private func clock(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded(.up))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

struct SessionPreviewFlow: View {
    let ref: String
    @Environment(Navigator.self) private var navigator

    var body: some View {
        FlowPage("This session isn't in your plan any more", leave: FlowAction("Close") { navigator.endFlow() })
    }
}

/// How it went, straight after: a feeling, or nothing to report.
struct SessionFeedbackFlow: View {
    let logID: String
    var done: (() -> Void)? = nil
    @Environment(Navigator.self) private var navigator
    @Environment(\.walkThroughStep) private var step
    @Environment(JournalModel.self) private var journal

    private static let choices: [(Felt, String)] = [
        (.good, "Good"), (.fine, "Fine"), (.drained, "Drained"), (.worse, "Worse than before"),
    ]

    var body: some View {
        FlowPage(
            "How was it?", page: step?.page ?? 0, of: step?.pages ?? 1, back: step?.back,
            leave: WalkThroughStep.leave(step, done: close),
            secondary: FlowAction("Nothing to report") { save(.init(logID: logID)) }
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(Self.choices, id: \.0) { felt, words in
                    ChoiceRow(words) { save(.init(logID: logID, felt: felt)) }
                }
            }
        }
    }

    private func save(_ input: SessionFeedbackSave.Input) {
        Task {
            await journal.run(SessionFeedbackSave.self, input)
            close()
        }
    }

    private func close() { (done ?? { navigator.endFlow() })() }
}

/// The morning after: how the body feels.
struct MorningCheckFlow: View {
    let logID: String
    var done: (() -> Void)? = nil
    @Environment(Navigator.self) private var navigator
    @Environment(\.walkThroughStep) private var step
    @Environment(JournalModel.self) private var journal

    private static let choices: [(Felt, String)] = [
        (.good, "Good"), (.fine, "Fine"), (.drained, "Tired or sore"), (.worse, "Hurting"),
    ]

    var body: some View {
        FlowPage(
            "How do you feel today?", page: step?.page ?? 0, of: step?.pages ?? 1, back: step?.back,
            leave: WalkThroughStep.leave(step, done: close)
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(Self.choices, id: \.0) { felt, words in
                    ChoiceRow(words) {
                        Task {
                            await journal.run(SessionMorningCheck.self, .init(logID: logID, felt: felt))
                            close()
                        }
                    }
                }
            }
        }
    }

    private func close() { (done ?? { navigator.endFlow() })() }
}

/// A session in the conversation, with Start.
struct SessionPreviewCard: View {
    let ref: String

    var body: some View { EmptyView() }
}
