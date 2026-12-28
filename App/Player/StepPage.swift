import Engine
import Kit
import Store
import SwiftUI

/// The step under way: its figure in the ring, what it asks, and the way on.
struct StepPage: View {
    let run: SessionRun
    let open: (PlayerScreen.Page) -> Void
    let end: () -> Void
    @Environment(Navigator.self) private var navigator
    @Environment(SessionHost.self) private var host
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in
            let now = journal.clock()
            let pulse = Pulse(run: run, now: now, link: host.quiet, watched: host.recorder == .watch)
            VStack(spacing: 0) {
                top(now)
                StepStrip(run: run, now: now).padding(.top, Space.xs)
                    .accessibilityElement().accessibilityLabel("Step \(run.step + 1) of \(run.steps.count)")
                if size.isAccessibilitySize {
                    ScrollView {
                        VStack(spacing: Space.m) {
                            stage(now, pulse).frame(height: run.phase == .waiting ? 150 : 240)
                            words(now, pulse)
                        }
                        .padding(.vertical, Space.m)
                    }
                    controls(now)
                } else {
                    // A long step (a warm-up's moves, a set with everything on it) scrolls under a ring that keeps its size.
                    ViewThatFits(in: .vertical) {
                        VStack(spacing: 0) {
                            stage(now, pulse).frame(minHeight: 170, idealHeight: 170, maxHeight: 330).padding(.vertical, Space.s)
                            words(now, pulse)
                        }
                        .frame(maxHeight: .infinity, alignment: .top)
                        ScrollView {
                            VStack(spacing: Space.s) {
                                stage(now, pulse).frame(height: 180).padding(.top, Space.s)
                                words(now, pulse)
                            }
                            .padding(.bottom, Space.s)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                    }
                    controls(now).padding(.top, Space.s)
                }
            }
            .padding(.horizontal, Space.gutter)
            .padding(.bottom, Space.xs)
        }
        .ground(under: .words)
        .task { await LastTimeRun.shared.load(run, journal) }
    }

    // MARK: Top

    private func top(_ now: Date) -> some View {
        HStack(spacing: 0) {
            glyph(.down, "Close", id: "player.close") { navigator.endFlow() }
            VStack(alignment: .leading, spacing: 0) {
                Text(run.plan.title).type(TypeScale.label).lineLimit(1)
                Text(playerClock(run.elapsed(at: now))).type(TypeScale.monoS, .muted)
            }
            .padding(.leading, Space.xxs)
            Spacer(minLength: Space.xs)
            glyph(.mic, "Talk to your coach", id: "player.coach") { open(.coach) }
            Button(action: end) {
                Text("End").type(TypeScale.label, .danger).frame(minWidth: Sizes.hitTarget, minHeight: Sizes.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(SkinPress(.glyph))
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.top, Space.xxs)
    }

    private func glyph(_ glyph: AppGlyph, _ says: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            AppIcon(glyph).frame(width: Sizes.hitTarget, height: Sizes.hitTarget).contentShape(Rectangle())
        }
        .buttonStyle(SkinPress(.glyph))
        .foregroundStyle(look.color(.text))
        .accessibilityLabel(says)
        .accessibilityIdentifier(id)
    }

    // MARK: Stage

    private func stage(_ now: Date, _ pulse: Pulse) -> some View {
        VStack(spacing: Space.xs) {
            if let step = run.current { ring(step, now) }
            if let quiet = pulse.quiet, run.current.map(isCardio) != true || run.phase == .leadIn {
                Text(quiet).type(TypeScale.bodyS, .muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            }
        }
    }

    private func ring(_ step: PlayerStep, _ now: Date) -> some View {
        let resting = step.kind == .rest, lead = run.phase == .leadIn, left = run.remaining(at: now) ?? 0
        return ZStack {
            SessionRing(face: face(step, now), hue: look.hue(step.phase), held: run.paused)
                .animation(look.reduceMotion || run.paused ? nil : .linear(duration: 0.5), value: face(step, now))
            if resting || lead {
                VStack(spacing: -Space.xs) {
                    Text(run.paused ? "Paused" : resting ? "Rest" : "Get ready").type(TrainType.eyebrow, hue: look.hue(step.phase).ink.color)
                        .textCase(.uppercase)
                    Text(resting ? playerClock(left) : "\(max(1, Int(left.rounded(.up))))")
                        .type(TrainType.numeralXL, hue: run.ticking(at: now) == nil ? look.color(.text) : look.hue(step.phase).ink.color)
                        .monospacedDigit().contentTransition(.numericText(countsDown: true)).lineLimit(1).minimumScaleFactor(0.4)
                }
                .padding(.horizontal, SessionRing.width * 5)
                // The ring does not grow with the words.
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(resting ? "Rest, \(Int(left.rounded(.up))) seconds left" : "Get ready")
            } else {
                let move = run.move(at: now)
                let id = move.map { Fig.id(forMove: $0.variant) } ?? Fig.id(for: step.block)
                ExerciseFigure(figure: id, animate: !run.paused).padding(SessionRing.width * 4).opacity(run.paused ? 0.5 : 1).id(id)
            }
        }
        .contentShape(Circle())
        .onTapGesture { if !resting { open(.how) } }
        .accessibilityElement(children: .combine)
    }

    private func face(_ step: PlayerStep, _ now: Date) -> SessionRing.Face {
        switch step.kind {
        case .set: return .sets(done: (step.set ?? 1) - 1, of: step.sets ?? 1)
        case .timed where step.set != nil: return .sets(done: (step.set ?? 1) - 1, of: step.sets ?? 1, held: run.stepDone(at: now))
        case .timed where step.block.moves.count > 1:
            let move = run.move(at: now)
            let gone = move.map { $0.seconds == 0 || run.phase == .leadIn ? 0 : 1 - $0.left / Double($0.seconds) } ?? 1
            return .moves(step.block.moves.map(\.seconds), at: move?.index ?? step.block.moves.count - 1, gone: gone)
        case .rest, .timed: return .clock(1 - run.stepDone(at: now))
        }
    }

    // MARK: Words

    @ViewBuilder private func words(_ now: Date, _ pulse: Pulse) -> some View {
        if let step = run.current {
            VStack(spacing: Space.s) {
                switch step.kind {
                case .rest: rest(step)
                case .set: set(step)
                case .timed: timed(step, now, pulse)
                }
                if !isCardio(step), pulse.bpm != nil { PulseBar(pulse: pulse) }
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// A step asked for by its heart rate opens the rate out instead of docking it.
    private func isCardio(_ step: PlayerStep) -> Bool {
        step.kind == .timed && step.set == nil && step.block.moves.count < 2 && step.block.target.type == .hrPctMax && run.hrMax != nil
            && (run.heart.takenAt != nil || host.recorder == .watch)
    }

    private func head(_ step: PlayerStep, _ words: String, move: MoveNow? = nil, eyebrow: String? = nil, help: Bool = true) -> some View {
        VStack(spacing: 0) {
            Text(eyebrow ?? step.eyebrow(move: move)).type(TrainType.eyebrow, hue: look.hue(step.phase).ink.color).textCase(.uppercase)
                .lineLimit(1).minimumScaleFactor(0.5)
            HStack(spacing: Space.xxs) {
                Text(words).type(TypeScale.displayL).multilineTextAlignment(.center).minimumScaleFactor(0.7).lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                if help, !step.block.howTo(move: move?.variant).isEmpty {
                    glyph(.help, "How to do it", id: "player.how") { open(.how) }
                }
            }
        }
    }

    private func set(_ step: PlayerStep) -> some View {
        let draft = run.draft(run.step)
        let change = { (new: SetLog) in host.apply(.fill(at: run.step, new)) }
        return VStack(spacing: Space.s) {
            VStack(spacing: 0) {
                head(step, SessionRun.name(step.block))
                if let dose = step.dose(hrMax: run.hrMax) { Text(dose).type(TypeScale.body).multilineTextAlignment(.center) }
            }
            if let draft {
                SetTiles(
                    reps: Binding { draft.reps } set: { change(SetLog(step: draft.step, reps: $0, kg: draft.kg)) },
                    kg: Binding { draft.kg } set: { change(SetLog(step: draft.step, reps: draft.reps, kg: $0)) },
                    seconds: .constant(nil), loads: run.weighted(step.block) ? run.steppable(step.block, kg: draft.kg) : nil,
                    pounds: run.inPounds, enabled: !run.paused)
            }
            VStack(spacing: Space.xxs) {
                if let last = run.lastTime { Text("Last time \(last)").type(TypeScale.body) }
                if let cue = step.block.cue { Text(cue).type(TypeScale.body, .muted) }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            allSets(from: 1)
        }
    }

    @ViewBuilder private func allSets(from least: Int) -> some View {
        if run.doneSets.filter({ run.steps[$0.at].kind == .set }).count >= least {
            QuietButton("Sets so far", ink: .text) { open(.sets) }.accessibilityIdentifier("player.sets")
        }
    }

    @ViewBuilder private func timed(_ step: PlayerStep, _ now: Date, _ pulse: Pulse) -> some View {
        let move = run.move(at: now)
        let lead = run.phase == .leadIn, over = run.overBy(at: now), hold = step.set != nil, heart = isCardio(step)
        let cue = move.flatMap { timedMove($0.variant)?.cue } ?? (heart && pulse.bpm != nil ? SessionWords.cueWithHeart(step.block.cue) : step.block.cue)
        VStack(spacing: Space.xs) {
            head(
                step, move?.name ?? SessionRun.name(step.block), move: move,
                eyebrow: over == nil ? nil : "Over time \u{00B7} \(SessionWords.length(step.seconds ?? 0)) planned")
            if let over {
                figure("+\(playerClock(over.rounded(.down)))", down: false).accessibilityLabel("\(Int(over)) seconds over time")
            } else if hold {
                let held = lead ? 0 : Double(step.seconds ?? 0) - (run.remaining(at: now) ?? 0)
                figure(playerClock(held.rounded(.down)), down: false).accessibilityLabel("\(Int(held)) seconds held")
            } else if let left = lead ? Double(move?.seconds ?? step.seconds ?? 0) : move?.left ?? run.remaining(at: now) {
                figure(playerClock(left), down: true, small: move != nil || heart).accessibilityLabel("\(Int(left.rounded(.up))) seconds left")
            }
            if move == nil, !heart || pulse.bpm == nil, let dose = step.dose(hrMax: run.hrMax) {
                Text(dose).type(TypeScale.body).multilineTextAlignment(.center)
            }
            if let cue, !cue.isEmpty {
                Text(cue).type(TypeScale.body, .muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            if heart { PulseCard(pulse: pulse) }
            if !lead, let words = LastTimeRun.shared.read(run, at: now)?.words(now: pulse.bpm) { Text(words).type(TypeScale.label) }
            if let move { MoveList(moves: step.block.moves, now: move, hue: look.hue(step.phase)) }
        }
    }

    /// Smaller where a list or a chart needs the room.
    private func figure(_ words: String, down: Bool, small: Bool = false) -> some View {
        Text(words).type(small ? TrainType.numeralL : TrainType.numeralXL).monospacedDigit().contentTransition(.numericText(countsDown: down)).lineLimit(1)
            .minimumScaleFactor(0.6)
    }

    private func rest(_ step: PlayerStep) -> some View {
        let next = run.steps.indices.contains(run.step + 1) ? run.steps[run.step + 1] : nil
        return VStack(spacing: Space.m) {
            if let next {
                HStack(spacing: Space.m) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(
                            (["Up next", next.section.hasPrefix("Round") ? next.section.lowercased() : nil, next.set.map { "set \($0) of \(next.sets ?? $0)" },
                                next.side.map { "side \($0) of 2" }] as [String?]).compactMap(\.self).joined(separator: " \u{00B7} ")
                        ).type(TrainType.eyebrow, hue: look.hue(next.phase).ink.color).textCase(.uppercase)
                        Text(SessionRun.name(next.block)).type(TypeScale.displayL).accessibilityAddTraits(.isHeader)
                        if let dose = next.kind == .set ? run.target(run.step + 1) : next.dose(hrMax: run.hrMax) {
                            Text(dose).type(TypeScale.displayM)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    ExerciseFigure(figure: next.block.moves.first.map { Fig.id(forMove: $0.variant) } ?? Fig.id(for: next.block), animate: false)
                        .padding(Space.xs).frame(width: 84, height: 84)
                        .background(look.hue(next.phase).wash.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
                }
            }
            if let done = run.doneSets.last(where: { $0.at == run.step - 1 && run.steps[$0.at].kind == .set }) {
                DoneSetRow(run: run, set: done, last: run.lastTime) { open(.fix(done.at)) }
                    .padding(.horizontal, Space.m).padding(.vertical, Space.xs).card(.tile)
            }
            allSets(from: 2)
        }
    }

    // MARK: Controls

    private func controls(_ now: Date) -> some View {
        VStack(spacing: Space.m) {
            if run.phase == .waiting {
                PrimaryButton("Done", enabled: !run.paused) { if let set = run.draft(run.step) { host.apply(.setDone(set)) } }
            } else if run.phase == .over {
                PrimaryButton("Finish") { host.apply(.next) }
            } else if run.current?.set != nil, run.current?.kind == .timed, run.phase == .running {
                PrimaryButton("Stop") { host.apply(.next) }
            } else if run.current?.place == .warmup, let move = run.move(at: now), move.index < move.count - 1 {
                SecondaryPill("Skip the warm-up", says: "Skip the warm-up") { host.skipStep() }
            } else if run.current?.kind == .rest {
                HStack(spacing: Space.s) {
                    SecondaryPill("+\(SessionRun.moreRestSeconds) s", says: "More rest") { host.apply(.addRest) }
                    SecondaryPill("Skip the rest", says: "Skip the rest") { host.apply(.next) }
                }
            }
            HStack(spacing: Space.xxl) {
                round(.previous, "Back a step", 56) { host.apply(.previous) }
                    .disabled(run.step == 0 && (run.move(at: now)?.index ?? 0) == 0)
                round(run.paused ? .play : .pause, run.paused ? "Resume" : "Pause", 72) { host.apply(run.paused ? .resume : .pause) }
                round(.skip, "Next step", 56) { host.apply(.next) }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func round(_ glyph: AppGlyph, _ says: String, _ size: CGFloat, action: @escaping () -> Void) -> some View {
        GlyphButton(says: says, diameter: size, action: action) { AppIcon(glyph, size: size * 0.44) }
    }
}

/// Every move of a warm-up in turn, the ones done ticked, the one under way marked with its time.
private struct MoveList: View {
    let moves: [BlockMove]
    let now: MoveNow
    let hue: TrainHue
    @Environment(\.look) private var look

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(moves.enumerated()), id: \.offset) { i, move in
                let here = i == now.index
                HStack(spacing: Space.s) {
                    ZStack {
                        look.dot.strokeBorder(i <= now.index ? hue.fill.color : look.palette.outline.color, lineWidth: 1.5)
                        if i < now.index { look.dot.fill(hue.fill.color) }
                        if here { look.dot.fill(hue.fill.color).padding(4) }
                    }
                    .frame(width: 14, height: 14)
                    Text(timedMove(move.variant)?.name ?? move.variant.replacing("-", with: " ").capitalized)
                        .type(here ? TypeScale.rowTitle : TypeScale.body, i < now.index ? .muted : .text)
                    Spacer(minLength: Space.xs)
                    Text(playerClock(here ? now.left : Double(move.seconds))).type(TypeScale.monoM, here ? .text : .muted)
                }
                .padding(.horizontal, Space.s).padding(.vertical, Space.xxs + 2)
                .background(here ? hue.wash.color : .clear, in: RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(here ? .isSelected : [])
            }
        }
    }
}
