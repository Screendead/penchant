import Actions
import Engine
import Kit
import Store
import SwiftUI

/// The running session. It shows `SessionHost.run` and sends it ops; closing it ends nothing.
struct PlayerScreen: View {
    @Environment(Navigator.self) private var navigator
    @Environment(SessionHost.self) private var host
    @State private var page = Page.step
    /// The session that has just closed, its log saved: what it came to, before how it was.
    @State private var done: SessionRun?

    enum Page: Hashable { case step, how, figures }

    /// `page` opens on another page than the step's, for renders.
    init(page: Page = .step) { _page = State(initialValue: page) }

    var body: some View {
        FlowSteps(page) { page in
            if let run = host.run {
                switch page {
                case .step: StepPage(run: run, open: { self.page = $0 })
                case .how: HowToPage(run: run, back: { self.page = .step })
                case .figures: SetFiguresPage(run: run, back: { self.page = .step })
                }
            } else if let done {
                VStack(spacing: 0) {
                    SessionDone(run: done, now: Date()) {
                        PrimaryButton("Next") { navigator.start(.sessionFeedback(logID: done.id)) }
                    }
                }
                .padding(.horizontal, Space.gutter).padding(.bottom, Space.xs).ground()
            } else {
                FlowPage("No session running", leave: FlowAction("Close") { navigator.endFlow() })
            }
        }
        // A step that ends by its clock, or on the wrist, takes the player back to where the session is.
        .onChange(of: host.run?.step) { page = .step }
        .onChange(of: host.closed) { _, closed in
            guard let closed else { return }
            host.seenClose()
            switch closed {
            case .saved(let run): done = run
            case .dropped: navigator.endFlow()
            }
        }
        .modifier(StaysAwake(on: host.run?.finished == false))
    }
}

/// The step under way: its figure in the ring, what it asks, and the way on.
private struct StepPage: View {
    let run: SessionRun
    let open: (PlayerScreen.Page) -> Void
    @Environment(Navigator.self) private var navigator
    @Environment(SessionHost.self) private var host
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var size
    @State private var ending = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let now = journal.clock()
            VStack(spacing: 0) {
                top(now)
                SessionBar(run: run, now: now).padding(.top, Space.xs)
                if let notice = host.notice, !run.finished { Text(notice).type(TypeScale.bodyS, .muted).padding(.top, Space.xs) }
                if run.finished {
                    if host.unsaved {
                        SessionDone(run: run, now: now) {
                            PrimaryButton("Save") { finish(save: true) }
                            QuietButton("Discard", ink: .danger) { finish(save: false) }
                        }
                    } else {
                        Spacer(minLength: 0)
                    }
                } else if size.isAccessibilitySize {
                    ScrollView {
                        VStack(spacing: Space.m) {
                            stage(now).frame(height: 240)
                            words(now)
                        }
                        .padding(.vertical, Space.m)
                    }
                    controls(now)
                } else {
                    stage(now).frame(maxHeight: .infinity).padding(.vertical, Space.m)
                    words(now)
                    controls(now).padding(.top, Space.l)
                }
            }
            .padding(.horizontal, Space.gutter)
            .padding(.bottom, Space.xs)
        }
        .ground()
        .confirmationDialog("End the session?", isPresented: $ending, titleVisibility: .visible) {
            if run.worthSaving(at: journal.clock()) { Button("Save it") { finish(save: true) } }
            Button("Discard it", role: .destructive) { finish(save: false) }
        }
    }

    // MARK: Top

    private func top(_ now: Date) -> some View {
        HStack(spacing: Space.xs) {
            glyph(.down, "Close", id: "player.close") { navigator.endFlow() }
            Spacer(minLength: 0)
            VStack(spacing: 0) {
                Text(run.plan.title).type(TypeScale.label).lineLimit(1)
                HStack(spacing: Space.s) {
                    Text(playerClock(run.elapsed(at: now))).type(TypeScale.monoS, .muted)
                    if let bpm = run.heart.reading(at: now) {
                        HStack(spacing: Space.xxs) {
                            AppIcon(.heart, on: true, size: 14)
                            Text("\(bpm)").type(TypeScale.monoS)
                        }
                        .foregroundStyle(look.color(.accent))
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Heart rate \(bpm)")
                    }
                }
            }
            Spacer(minLength: 0)
            Button { ending = true } label: {
                Text("End").type(TypeScale.label, .danger).frame(minWidth: Sizes.hitTarget, minHeight: Sizes.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(run.finished ? 0 : 1)
            .disabled(run.finished)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.top, Space.xxs)
    }

    private func glyph(_ glyph: AppGlyph, _ says: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            AppIcon(glyph).frame(width: Sizes.hitTarget, height: Sizes.hitTarget).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(look.color(.text))
        .accessibilityLabel(says)
        .accessibilityIdentifier(id)
    }

    // MARK: Stage

    @ViewBuilder private func stage(_ now: Date) -> some View {
        if let step = run.current {
            let resting = step.kind == .rest || run.breach?.restUntil != nil
            ZStack {
                SessionRing(face: face(step, now), held: run.paused)
                    .animation(look.reduceMotion || run.paused ? nil : .linear(duration: 0.5), value: face(step, now))
                if resting {
                    Text(playerClock(restLeft(now) ?? 0)).type(TrainType.numeralXL).monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                } else {
                    let move = run.move(at: now)
                    let id = move.map { Fig.id(forMove: $0.variant) } ?? Fig.id(for: step.block)
                    ExerciseFigure(figure: id, animate: !run.paused && run.breach == nil && run.phase != .leadIn)
                        .padding(SessionRing.width * 4)
                        .opacity(run.paused ? 0.5 : 1)
                        .id(id)
                }
            }
            .contentShape(Circle())
            .onTapGesture { if !resting { open(.how) } }
            .accessibilityElement(children: .combine)
        }
    }

    private func restLeft(_ now: Date) -> TimeInterval? {
        if let until = run.breach?.restUntil { return max(0, until.timeIntervalSince(now)) }
        return run.remaining(at: now)
    }

    private func face(_ step: PlayerStep, _ now: Date) -> SessionRing.Face {
        if let until = run.breach?.restUntil {
            return .clock(until.timeIntervalSince(now) / Double(SessionRun.deviceRestSeconds))
        }
        switch step.kind {
        case .set: return .sets(done: (step.set ?? 1) - 1, of: step.sets ?? 1)
        case .rest, .timed:
            guard run.phase != .over else { return .clock(0) }
            guard run.phase == .running, let left = run.remaining(at: now), let total = step.seconds else { return .clock(1) }
            return .clock(left / Double(max(total, 1)))
        }
    }

    // MARK: Words

    @ViewBuilder private func words(_ now: Date) -> some View {
        if let held = run.breach {
            BreachPanel(run: run, held: held, now: now)
        } else if let step = run.current {
            VStack(spacing: Space.xs) {
                if let words = host.coachSays { Text(words).type(TypeScale.bodyL).multilineTextAlignment(.center) }
                switch step.kind {
                case .rest: rest(step)
                case .set: set(step)
                case .timed: timed(step, now)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func name(_ words: String, help: Bool = true) -> some View {
        HStack(spacing: Space.xxs) {
            Text(words).type(TypeScale.displayL).multilineTextAlignment(.center).minimumScaleFactor(0.7).lineLimit(2)
                .accessibilityAddTraits(.isHeader)
            if help { glyph(.help, "How to do it", id: "player.how") { open(.how) } }
        }
    }

    private func set(_ step: PlayerStep) -> some View {
        let draft = run.draft(run.step)
        return VStack(spacing: Space.s) {
            name(run.cue(at: journal.clock())?.title ?? step.block.name)
            Button { open(.figures) } label: {
                HStack(spacing: Space.s) {
                    figure(draft?.reps.map(String.init) ?? "–", "reps")
                    if let kg = draft?.kg {
                        let words = SessionWords.load(kg, pounds: run.inPounds).split(separator: " ")
                        figure(String(words[0]), String(words[1]))
                    } else if step.block.load != nil {
                        figure("–", run.inPounds ? "lb" : "kg")
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint("Change the reps or the weight")
            .accessibilityIdentifier("player.figures")
            VStack(spacing: 0) {
                Text(aim(step)).type(TypeScale.body)
                if let last = run.lastTime { Text("Last time \(last)").type(TypeScale.body, .muted) }
            }
            .multilineTextAlignment(.center)
        }
    }

    /// "Set 2 of 3, aim 8–12 reps".
    private func aim(_ step: PlayerStep) -> String {
        [step.set.map { "Set \($0) of \(step.sets ?? $0)" }, SessionWords.reps(step.block.reps).map { "aim \($0)" }]
            .compactMap { $0 }.joined(separator: ", ")
    }

    private func figure(_ value: String, _ unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.xxs) {
            Text(value).type(TrainType.numeralL).monospacedDigit()
            Text(unit).type(TypeScale.bodyL, .muted)
        }
        .padding(.horizontal, Space.l)
        .padding(.vertical, Space.xs)
        .frame(maxWidth: .infinity)
        .card(.tile)
    }

    private func timed(_ step: PlayerStep, _ now: Date) -> some View {
        let cue = run.cue(at: now)
        let move = run.move(at: now)
        let hr = run.watch.bounds?.hr
        return VStack(spacing: Space.xs) {
            name(cue?.title ?? step.block.name)
            if run.phase == .leadIn {
                Text("\(max(1, Int((run.remaining(at: now) ?? 1).rounded(.up))))").type(TrainType.numeralXL).monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
            } else if run.phase == .over {
                Text("Over time").type(TypeScale.displayM, .muted)
            } else if let left = move?.left ?? run.remaining(at: now) {
                Text(playerClock(left)).type(TrainType.numeralXL).monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
                    .accessibilityLabel("\(Int(left.rounded(.up))) seconds left")
            }
            if let hr, hr.low != nil || hr.high != nil, let most = run.hrMax, step.cardio {
                HeartBand(bpm: run.heart.reading(at: now), low: hr.low.map { Int($0) }, high: hr.high.map { Int($0) }, most: most)
            }
            if let label = [cue?.label, cue?.next.map { "Next: \($0)" }].compactMap({ $0 }).joined(separator: " \u{00B7} ").nonEmpty {
                Text(label).type(TypeScale.body, .muted).multilineTextAlignment(.center)
            }
        }
    }

    private func rest(_ step: PlayerStep) -> some View {
        let next = run.step + 1 < run.steps.count ? run.steps[run.step + 1] : nil
        return VStack(spacing: Space.xs) {
            Text("Rest").type(TypeScale.displayL).accessibilityAddTraits(.isHeader)
            if let next {
                Text(
                    (["Next: \(SessionRun.name(next.block))", next.set.map { "set \($0) of \(next.sets ?? $0)" }] as [String?])
                        .compactMap { $0 }.joined(separator: ", ")
                ).type(TypeScale.bodyL, .muted).multilineTextAlignment(.center)
                if let target = run.target(run.step + 1) { Text(target).type(TypeScale.displayM) }
            }
            if let bpm = run.heart.reading(at: journal.clock()), let most = run.hrMax {
                HeartBand(bpm: bpm, low: nil, high: nil, most: most)
            }
        }
    }

    // MARK: Controls

    private func controls(_ now: Date) -> some View {
        VStack(spacing: Space.l) {
            if run.breach == nil {
                if run.phase == .waiting {
                    PrimaryButton("Done") { if let set = run.draft(run.step) { host.apply(.setDone(set)) } }
                } else if run.phase == .over {
                    PrimaryButton("Finish") { host.apply(.next) }
                } else if run.current?.place == .warmup, let move = run.move(at: now), move.index < move.count - 1 {
                    SecondaryPill("Skip the warm-up", says: "Skip the warm-up") { host.skipStep() }
                } else if run.current?.kind == .rest {
                    HStack(spacing: Space.s) {
                        SecondaryPill("+\(SessionRun.moreRestSeconds) s", says: "More rest") { host.apply(.addRest) }
                        SecondaryPill("Skip the rest", says: "Skip the rest") { host.apply(.next) }
                    }
                }
            }
            HStack(spacing: Space.xxl) {
                round(.previous, "Back a step", 56) { host.apply(.previous) }
                    .disabled((run.step == 0 && (run.move(at: now)?.index ?? 0) == 0) || run.breach != nil)
                round(run.paused ? .play : .pause, run.paused ? "Go on" : "Pause", 72) { host.apply(run.paused ? .resume : .pause) }
                    .disabled(run.breach != nil)
                round(.skip, "Next step", 56) { host.apply(.next) }.disabled(run.breach != nil)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func round(_ glyph: AppGlyph, _ says: String, _ size: CGFloat, action: @escaping () -> Void) -> some View {
        GlyphButton(says: says, diameter: size, action: action) { AppIcon(glyph, size: size * 0.44) }
    }

    private func finish(save: Bool) { Task { await host.end(save: save) } }
}

/// A limit broken: what broke, who is deciding, and the person's own say at once.
private struct BreachPanel: View {
    let run: SessionRun
    let held: HeldBreach
    let now: Date
    @Environment(SessionHost.self) private var host

    var body: some View {
        VStack(spacing: Space.s) {
            Text(title).type(TypeScale.displayL).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            Text(value).type(TrainType.numeralL).monospacedDigit()
            if held.askUntil != nil, held.restUntil == nil { Text("Asking your coach").type(TypeScale.bodyL, .muted) }
            if let words = host.coachSays { Text(words).type(TypeScale.bodyL).multilineTextAlignment(.center) }
            PrimaryButton("Carry on") { host.apply(.answer(.carryOn)) }
            HStack(spacing: Space.s) {
                if held.restUntil == nil { SecondaryPill("Rest a minute", says: "Rest a minute") { host.apply(.answer(.rest)) } }
                SecondaryPill("Cool down", says: "Go to the cool-down") { host.apply(.answer(.cooldown)) }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var title: String { SessionRun.words(held.breach.kind) }

    private var value: String {
        let n = held.breach.value
        switch held.breach.kind {
        case .hrHigh, .hrLow, .hrStop: return "\(Int(n)) bpm"
        case .kgHigh, .kgLow: return SessionWords.load(n, pounds: run.inPounds)
        case .repsHigh, .repsLow: return "\(Int(n)) reps"
        }
    }
}

/// The set's reps and weight, dragged; Done logs what they say.
private struct SetFiguresPage: View {
    let run: SessionRun
    let back: () -> Void
    @Environment(SessionHost.self) private var host
    @State private var reps: Double
    @State private var load: Double

    private static let pound = 0.45359237

    init(run: SessionRun, back: @escaping () -> Void) {
        self.run = run
        self.back = back
        let draft = run.draft(run.step)
        _reps = State(initialValue: Double(draft?.reps ?? 10))
        let kg = draft?.kg ?? 0
        _load = State(initialValue: run.inPounds ? (kg / Self.pound).rounded() : kg)
    }

    var body: some View {
        FlowPage(
            run.current.map { SessionRun.name($0.block) } ?? "", eyebrow: run.current?.set.map { "Set \($0)" }, back: back,
            primary: FlowAction("Done", enabled: run.phase == .waiting) { done() }
        ) {
            VStack(spacing: Space.xxl) {
                AmountStepper(value: $reps, unit: "reps", in: 0...100, whole: true)
                AmountStepper(
                    value: $load, unit: run.inPounds ? "lb" : "kg", in: 0...(run.inPounds ? 660 : 300),
                    step: run.inPounds ? 1 : 0.5, text: { $0 == 0 ? "None" : $0.formatted(.number.precision(.fractionLength(0...2))) })
            }
        }
    }

    private func done() {
        guard let step = run.current?.stepIndex else { return }
        let kg = run.inPounds ? load * Self.pound : load
        host.apply(.setDone(SetLog(step: step, reps: Int(reps), kg: kg > 0 ? (kg * 100).rounded() / 100 : nil)))
        back()
    }
}

/// How the exercise is done: the figure moving, large, over its few lines.
private struct HowToPage: View {
    let run: SessionRun
    let back: () -> Void

    var body: some View {
        let now = Date()
        let block = run.current?.block
        let move = run.move(at: now)
        FlowPage(move?.name ?? block.map(SessionRun.name) ?? "", back: back) {
            VStack(alignment: .leading, spacing: Space.l) {
                ExerciseFigure(figure: move.map { Fig.id(forMove: $0.variant) } ?? block.map { Fig.id(for: $0) } ?? "generic")
                    .frame(maxWidth: .infinity).frame(height: 280)
                if move == nil, let cue = block?.cue { Text(cue).type(TypeScale.displayM).fixedSize(horizontal: false, vertical: true) }
                if move == nil {
                    ForEach(Array((block?.howTo ?? []).enumerated()), id: \.offset) { i, line in
                        HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                            Text("\(i + 1)").type(TypeScale.monoM, .muted)
                            Text(line).type(TypeScale.bodyL).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }
}

/// A session that is over: its time and heart, each lift against last time, and what to do next.
private struct SessionDone<Buttons: View>: View {
    let run: SessionRun
    let now: Date
    @ViewBuilder let buttons: () -> Buttons
    @Environment(\.look) private var look

    private struct Lift: Identifiable {
        let id: Int
        let name: String
        let sets: String
        let gain: String?
    }

    private var lifts: [Lift] {
        var out: [Lift] = []
        for (index, sets) in Dictionary(grouping: run.sets.filter { $0.reps != nil }, by: \.step).sorted(by: { $0.key < $1.key }) {
            guard let block = run.steps.first(where: { $0.stepIndex == index })?.block else { continue }
            let kg = sets.compactMap(\.kg).max()
            let reps = sets.compactMap(\.reps)
            let words = reps.map(String.init).joined(separator: ", ") + (kg.map { " at \(SessionWords.load($0, pounds: run.inPounds))" } ?? "")
            let last = block.variant.flatMap { run.lastDone[$0] }
            let gain: String? =
                if let kg, let before = last?.kg, kg > before { "+\(SessionWords.load(kg - before, pounds: run.inPounds))" }
                else if let last, kg == last.kg, reps.reduce(0, +) > last.reps.reduce(0, +) {
                    "+\(reps.reduce(0, +) - last.reps.reduce(0, +)) reps"
                } else { nil }
            out.append(Lift(id: index, name: SessionRun.name(block), sets: words, gain: gain))
        }
        return out
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                Text(run.outcome == .done ? "Done" : "Ended early").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
                AdaptiveRow(spacing: Space.s) {
                    tile(playerClock(run.elapsed(at: now)), "time")
                    if !run.sets.isEmpty { tile("\(run.sets.count)", run.sets.count == 1 ? "set" : "sets") }
                    if let heart = run.heart.summary { tile("\(heart.avgBpm)", "average bpm") }
                }
                if !lifts.isEmpty {
                    VStack(spacing: Space.m) {
                        ForEach(lifts) { lift in
                            AdaptiveRow {
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(lift.name).type(TypeScale.rowTitle)
                                    Text(lift.sets).type(TypeScale.body, .muted)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                if let gain = lift.gain { Text(gain).type(TypeScale.label, .accent) }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Space.xxl)
        }
        .scrollBounceBehavior(.basedOnSize)
        VStack(spacing: Space.xs, content: buttons)
    }

    private func tile(_ value: String, _ unit: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).type(TrainType.numeralM).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
            Text(unit).type(TypeScale.bodyS, .muted)
        }
        .padding(Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(.tile)
    }
}

/// The session going on under everything else: tap it to go back in.
struct RunningSessionBar: View {
    @Environment(SessionHost.self) private var host
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal

    var body: some View {
        if let run = host.run {
            Button { navigator.start(.player) } label: {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    let now = journal.clock()
                    let cue = run.cue(at: now)
                    HStack(spacing: Space.s) {
                        AppIcon(run.paused ? .pause : .training, on: true, size: 20)
                        Text(cue?.title ?? run.plan.title).type(TypeScale.label).lineLimit(1)
                        Spacer(minLength: 0)
                        if let left = run.remaining(at: now) {
                            Text(playerClock(left)).type(TypeScale.monoM)
                        } else if let n = cue?.set, let of = cue?.sets {
                            Text("Set \(n) of \(of)").type(TypeScale.label, .muted)
                        } else if run.finished {
                            Text("Save").type(TypeScale.label, .accent)
                        }
                    }
                    .padding(.horizontal, Space.m)
                    .frame(minHeight: Sizes.hitTarget)
                    .card(.tile)
                }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("session.running")
            .accessibilityHint("Opens the session")
        }
    }
}

/// Two equal choices beside each other, quieter than the page's one primary.
struct SecondaryPill: View {
    let title: String
    let says: String
    let action: () -> Void
    @Environment(\.look) private var look

    init(_ title: String, says: String, action: @escaping () -> Void) {
        self.title = title
        self.says = says
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title).type(TypeScale.label).lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: Sizes.pillHeight)
                .background(look.palette.surface.color, in: shape)
                .overlay { if !look.skin.drawsEdge(.choiceRow) { shape.strokeBorder(look.palette.outline.color, lineWidth: 1) } }
        }
        .buttonStyle(SkinPress(.choiceRow))
        .accessibilityLabel(says)
    }

    /// A skin that draws the edge draws a choice row's, so the ground under it takes that corner.
    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: look.corner(look.skin.drawsEdge(.choiceRow) ? Radius.tile : Radius.pill))
    }
}

/// Holds the screen on while a session runs and the player is up.
private struct StaysAwake: ViewModifier {
    let on: Bool

    func body(content: Content) -> some View {
        content
            .onChange(of: on, initial: true) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}

/// "0:42", "12:05", "1:02:10", rounded up as a countdown reads.
func playerClock(_ seconds: TimeInterval) -> String {
    let s = max(0, Int(seconds.rounded(.up)))
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
}

extension String {
    fileprivate var nonEmpty: String? { isEmpty ? nil : self }
}
