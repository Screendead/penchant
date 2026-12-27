import Actions
import Engine
import Kit
import Store
import SwiftUI

/// The session player: a session's page before it starts, then the running session. It shows `SessionHost.run` and sends it
/// ops; closing it ends nothing.
struct PlayerScreen: View {
    @Environment(Navigator.self) private var navigator
    @Environment(SessionHost.self) private var host
    @Environment(JournalModel.self) private var journal
    @State private var page = Page.step
    /// The session that has just closed, its log saved.
    @State private var done: SessionRun?
    /// The panel of a limit that ended the session has been read.
    @State private var readEnd = false
    @State private var ending = false

    enum Page: Hashable { case step, how, sets, fix(Int), coach }

    /// `page` opens on another page than the step's, for renders.
    init(page: Page = .step) { _page = State(initialValue: page) }

    var body: some View {
        content
            // A step that ends by its clock, or on the wrist, takes the player back to where the session is.
            .onChange(of: host.run?.step) { if page == .how { page = .step } }
            .onChange(of: host.run?.fixing) { _, at in if let at { page = .fix(at) } }
            .onChange(of: host.run?.breach == nil) { _, clear in if !clear { page = .step } }
            .onChange(of: host.closed) { _, closed in
                guard let closed else { return }
                host.seenClose()
                switch closed {
                case .saved(let run):
                    // A movement snack is a nudge: nothing asks how it went.
                    if run.plan.kind == .snack { navigator.endFlow() } else { done = run }
                case .dropped: navigator.endFlow()
                }
            }
            .confirmationDialog("End the session?", isPresented: $ending, titleVisibility: .visible) {
                if host.run?.worthSaving(at: journal.clock()) == true { Button("Save it") { finish(save: true) } }
                Button("Discard it", role: .destructive) { finish(save: false) }
            }
            .modifier(StaysAwake(on: host.run?.finished == false))
    }

    @ViewBuilder private var content: some View {
        if let over = host.run ?? done, over.finished || host.run == nil {
            if let held = over.breach, held.stage == .ended, !readEnd {
                BreachPanel(run: over, held: held, now: journal.clock(), act: { _ in readEnd = true }, end: {})
            } else {
                SessionDone(run: over, state: host.run == nil ? .saved : host.unsaved ? .unsaved : .saving) { save in
                    finish(save: save)
                } next: {
                    navigator.start(.sessionFeedback(logID: over.id))
                }
            }
        } else if let run = host.run {
            if let held = run.breach {
                TimelineView(.periodic(from: .now, by: 0.25)) { _ in
                    BreachPanel(run: run, held: held, now: journal.clock(), act: { host.apply($0) }, end: { ending = true })
                }
            } else {
                FlowSteps(page) { page in
                    switch page {
                    case .step: StepPage(run: run, open: { self.page = $0 }, end: { ending = true })
                    case .how: HowToPage(run: run, back: { self.page = .step })
                    case .sets: SetsPage(run: run, back: { self.page = .step }, fix: { self.page = .fix($0) })
                    case .fix(let at): FixPage(run: run, at: at, back: { self.page = .step })
                    case .coach: PlayerCoachPage(back: { self.page = .step })
                    }
                }
            }
        } else if let ready = host.ready {
            FlowSteps(page) { page in
                if page == .coach {
                    PlayerCoachPage(back: { self.page = .step })
                } else {
                    ReadyPage(session: ready, start: { try? host.start(ready, from: .phone) }, coach: { self.page = .coach })
                }
            }
        } else {
            FlowPage("No session running", leave: FlowAction("Close") { navigator.endFlow() })
        }
    }

    private func finish(save: Bool) { Task { await host.end(save: save) } }
}

/// A session before it starts: how long, why, and every part with its figure, sets and loads. Nothing runs until Start.
private struct ReadyPage: View {
    let session: ReadySession
    let start: () -> Void
    let coach: () -> Void
    @Environment(Navigator.self) private var navigator
    @Environment(SessionHost.self) private var host
    @Environment(JournalModel.self) private var journal

    var body: some View {
        FlowPage(
            session.plan.title, eyebrow: "About \(session.plan.minutes) min" + (session.makesUp == nil ? "" : " \u{00B7} Owed"),
            leave: FlowAction("Close") {
                host.unready()
                navigator.endFlow()
            },
            primary: FlowAction("Start", action: start), secondary: FlowAction("Talk to your coach", ink: .text, action: coach)
        ) {
            VStack(alignment: .leading, spacing: Space.xl) {
                ExerciseFigure(figure: Fig.id(for: session.plan)).frame(maxWidth: .infinity).frame(height: 180)
                SessionStrip(plan: session.plan)
                if let why = session.plan.why?.trimmingCharacters(in: .whitespacesAndNewlines), !why.isEmpty {
                    Text(why).type(TypeScale.bodyL)
                }
                SessionGlance(plan: session.plan, person: journal.sessionPerson)
            }
        }
    }
}

/// What a session holds, part by part, each thing with its figure and its dose; `whole` adds how hard, the rests, a step's
/// moves and its cue.
struct SessionGlance: View {
    let plan: SessionPlan
    let person: SessionPerson
    var whole = false
    @Environment(\.look) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: Space.l) {
            ForEach(plan.glance(pounds: person.inPounds)) { part in
                VStack(alignment: .leading, spacing: Space.xs) {
                    Text(part.label).type(TrainType.eyebrow, hue: look.hue(part.phase).ink.color).textCase(.uppercase)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(part.rows) { row in
                        let phase = part.phase == .work && plan.recovers(row.block) ? .rest : part.phase
                        HStack(alignment: whole ? .top : .center, spacing: Space.s) {
                            ExerciseFigure(figure: row.block.moves.first.map { Fig.id(forMove: $0.variant) } ?? Fig.id(for: row.block), animate: false)
                                .padding(Space.xxs)
                                .frame(width: 52, height: 52)
                                .background(look.hue(phase).wash.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
                            if whole { detail(row) } else { line(row) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private func line(_ row: GlancePart.Row) -> some View {
        AdaptiveRow(spacing: Space.s) {
            Text(row.name).type(TypeScale.rowTitle).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            Text(row.dose).type(TypeScale.body, .muted)
        }
    }

    private func detail(_ row: GlancePart.Row) -> some View {
        let b = row.block
        return VStack(alignment: .leading, spacing: 0) {
            Text(row.name).type(TypeScale.rowTitle)
            Text(row.dose).type(TypeScale.bodyL)
            if let how = b.target.words(hrMax: person.hrMax) { Text(how).type(TypeScale.body, .muted) }
            if b.sets != nil, let rest = b.restSeconds, rest > 0 {
                Text("Rest \(SessionWords.length(rest)) between sets").type(TypeScale.body, .muted)
            }
            ForEach(Array(b.moves.enumerated()), id: \.offset) { i, m in
                Text("\(i + 1)  \(timedMove(m.variant)?.name ?? m.variant) \u{00B7} \(SessionWords.length(m.seconds))").type(TypeScale.body)
            }
            if let cue = b.cue { Text(cue).type(TypeScale.body, .muted) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// How the exercise is done: the figure moving, large, over its numbered lines.
private struct HowToPage: View {
    let run: SessionRun
    let back: () -> Void

    var body: some View {
        let block = run.current?.block
        let move = run.move(at: Date())
        FlowPage(move?.name ?? block.map(SessionRun.name) ?? "", back: back) {
            VStack(alignment: .leading, spacing: Space.l) {
                ExerciseFigure(figure: move.map { Fig.id(forMove: $0.variant) } ?? block.map { Fig.id(for: $0) } ?? "generic")
                    .frame(maxWidth: .infinity).frame(height: 280)
                if let cue = move.flatMap({ timedMove($0.variant)?.cue }) ?? block?.cue {
                    Text(cue).type(TypeScale.displayM).fixedSize(horizontal: false, vertical: true)
                }
                ForEach(Array((block?.howTo(move: move?.variant) ?? []).enumerated()), id: \.offset) { i, line in
                    HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                        Text("\(i + 1)").type(TypeScale.monoM, .muted)
                        Text(line).type(TypeScale.bodyL).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

/// Every set done so far, by exercise, each a tap from being put right.
private struct SetsPage: View {
    let run: SessionRun
    let back: () -> Void
    let fix: (Int) -> Void

    private var groups: [(name: String, sets: [DoneSet])] {
        var out: [(name: String, sets: [DoneSet])] = []
        for set in run.doneSets where run.steps[set.at].kind == .set {
            let step = run.steps[set.at]
            let name = SessionRun.name(step.block) + (step.section.hasPrefix("Round") ? ", \(step.section.lowercased())" : "")
            if out.last?.name == name { out[out.count - 1].sets.append(set) } else { out.append((name, [set])) }
        }
        return out
    }

    var body: some View {
        FlowPage("Sets so far", back: back) {
            VStack(alignment: .leading, spacing: Space.xl) {
                ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                    VStack(alignment: .leading, spacing: 0) {
                        GroupLabel(group.name)
                        ForEach(group.sets, id: \.at) { set in DoneSetRow(run: run, set: set) { fix(set.at) } }
                    }
                }
            }
        }
    }
}

/// "Set 2: 10 reps at 12.5 kg" with Fix.
struct DoneSetRow: View {
    let run: SessionRun
    let set: DoneSet
    var last: String? = nil
    let fix: () -> Void

    var body: some View {
        let words = set.struck ? "not done" : SessionWords.set(set.log, pounds: run.inPounds)
        HStack(spacing: Space.s) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Set \(run.steps[set.at].set ?? 1): \(words)").type(TypeScale.rowTitle)
                if let last { Text("Last time \(last)").type(TypeScale.bodyS, .muted) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            QuietButton("Fix", ink: .text, action: fix).accessibilityIdentifier("player.fix")
        }
        .frame(minHeight: Sizes.hitTarget)
    }
}

private struct FixPage: View {
    let run: SessionRun
    let at: Int
    let back: () -> Void
    @Environment(SessionHost.self) private var host

    var body: some View {
        if let done = run.doneSets.first(where: { $0.at == at }), let step = run.steps.indices.contains(at) ? run.steps[at] : nil {
            SetFixPage(
                name: SessionRun.name(step.block), number: step.set ?? 1, set: done.log,
                loads: run.weighted(step.block) ? run.steppable(step.block, kg: done.log.kg) : nil, pounds: run.inPounds,
                canStrike: !done.struck, back: back
            ) { fixed in
                host.apply(fixed.map { .fill(at: at, $0) } ?? .strike(at: at))
                back()
            }
        } else {
            Color.clear.onAppear(perform: back)
        }
    }
}

/// One set put right: its load from what the kit makes, its reps or a hold's seconds, or that it was not done. `save` gets
/// nil for a set not done.
struct SetFixPage: View {
    let name: String
    let number: Int
    let loads: [Double]?
    let pounds: Bool
    let canStrike: Bool
    let back: () -> Void
    let save: (SetLog?) -> Void
    @State private var set: SetLog

    init(
        name: String, number: Int, set: SetLog, loads: [Double]?, pounds: Bool, canStrike: Bool = true, back: @escaping () -> Void,
        save: @escaping (SetLog?) -> Void
    ) {
        self.name = name
        self.number = number
        self.loads = loads
        self.pounds = pounds
        self.canStrike = canStrike
        self.back = back
        self.save = save
        _set = State(initialValue: set)
    }

    var body: some View {
        FlowPage(
            name, eyebrow: "Set \(number)", back: back, primary: FlowAction("Save") { save(set) },
            secondary: canStrike ? FlowAction("I didn’t do this set", ink: .danger) { save(nil) } : nil
        ) {
            SetTiles(reps: $set.reps, kg: $set.kg, seconds: $set.seconds, loads: loads, pounds: pounds).padding(.top, Space.xl)
        }
    }
}

/// A session started on the Watch opens the player here, at once or as soon as what is on the screen is done with.
struct OpensForTheWrist: ViewModifier {
    @Environment(SessionHost.self) private var host
    @Environment(Navigator.self) private var navigator

    func body(content: Content) -> some View {
        content.onChange(of: host.fromWrist && navigator.flow == nil, initial: true) { _, due in
            guard due else { return }
            host.shownWrist()
            navigator.start(.player)
        }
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
            Text(title).type(TypeScale.label).lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, Space.s)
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

