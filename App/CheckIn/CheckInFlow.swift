import Actions
import Kit
import SwiftUI

/// The one check-in: how strong an urge is, 0 to 5 (`CheckInAnswer`), then how the person feels, while its day lasts. It
/// can be answered however long after it was asked. `done` is set inside the Needs walk-through.
struct CheckInFlow: View {
    let promptID: String
    let done: (() -> Void)?
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings
    @Environment(\.notifier) private var notifier
    @Environment(\.walkThroughStep) private var step
    @State private var chosen: Int?
    @State private var answered = false

    /// `answered` opens on how they feel.
    init(promptID: String, done: (() -> Void)? = nil, answered: Bool = false) {
        self.promptID = promptID
        self.done = done
        _answered = State(initialValue: answered)
    }

    var body: some View {
        FlowSteps(answered) { answered in
            if answered {
                MoodPages(
                    .log(via: .checkIn, entryID: nil, at: nil), ask: MoodAsks.waiting(journal) { $0.checkInID == promptID },
                    leave: step == nil ? "Close" : "Not now", page: step?.page ?? 1, of: step?.pages ?? 2, done: finish)
            } else {
                urge
            }
        }
        .changes(on: chosen)
        .task { answerFromNotification() }
    }

    /// When it was asked: as this phone drew it, else as its notification says.
    private var asked: Date {
        CheckInSchedule.moments(journal).first { $0.id == promptID }?.at ?? tap?.askedAt ?? journal.clock()
    }
    private var tap: NotificationTap? { navigator.lastTap.flatMap { $0.id == promptID ? $0 : nil } }

    private var leave: FlowAction { WalkThroughStep.leave(step, done: finish) }

    private func finish() {
        if let done { done() } else { navigator.endFlow() }
    }

    /// The notification's own 0 to 5 open the app here; the answer they carry is saved as if tapped.
    private func answerFromNotification() {
        guard chosen == nil, !answered, let n = tap?.answer, (0...5).contains(n) else { return }
        answer(n)
    }

    private var urge: some View {
        let day = journal.days.day(containing: asked), time = journal.timeWords(asked)
        return FlowPage(
            "Any urge right now?", eyebrow: "Asked at \(time)" + (day == journal.today ? "" : ", \(journal.nearDayWords(day))"),
            page: step?.page ?? 0, of: step?.pages ?? (journal.tracksMood ? 2 : 1), back: step?.back, leave: leave,
            secondary: settings.checkInPace == .off ? nil : FlowAction("Turn off check-ins", action: turnOff)
        ) {
            UrgeScale(chosen: chosen) { answer($0) }.disabled(chosen != nil)
        }
    }

    private func turnOff() {
        settings.set([.checkInPace: .name(CheckInPace.off.rawValue)], words: "Check-ins are off.", offerIn: journal)
        finish()
    }

    private func answer(_ n: Int) {
        chosen = n
        Task {
            guard await Self.save(n, promptID: promptID, at: asked, journal: journal, notifier: notifier) else { return chosen = nil }
            // One the older app drew has no ask of its own here.
            if tap?.askedAt != nil, !promptID.hasPrefix(CheckInSchedule.idPrefix) { MoodAsks.enter(promptID, asked, CheckInSchedule.odds(.init(settings)), journal) }
            if Self.asksMood(promptID, journal) { answered = true } else { finish() }
        }
    }

    /// Whether how they feel is still to be asked for this check-in.
    static func asksMood(_ promptID: String, _ journal: JournalModel) -> Bool {
        guard journal.tracksMood, let ask = MoodAsks.waiting(journal, { $0.checkInID == promptID }) else { return false }
        return !ask.opened && journal.clock() < ask.until
    }

    /// Saves the urge and drops the prompt's notification. False when nothing was saved.
    static func save(_ n: Int, promptID: String, at moment: Date, journal: JournalModel, notifier: any Notifying) async -> Bool {
        let receipt = await journal.run(
            CheckInAnswer.self, .init(promptId: promptID, promptedAt: moment, closesAt: CheckInSchedule.open(journal), urge: Int64(n)))
        guard receipt?.outcome == .applied else { return false }
        await notifier.cancel(ids: [promptID])
        return true
    }
}

/// How strong an urge is or was, a tap a number, the ground deepening with it: 0 to 5 for a check-in, 1 to 5 for an
/// urge already there. Its ends say what they mean.
struct UrgeScale: View {
    let from: Int
    let chosen: Int?
    /// Under the scale, what its ends mean.
    let ends: Bool
    let answer: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var size

    static let most = "Couldn\u{2019}t not"

    init(from: Int = 0, chosen: Int?, ends: Bool = true, answer: @escaping (Int) -> Void) {
        self.from = from
        self.chosen = chosen
        self.ends = ends
        self.answer = answer
    }

    private var least: String { from == 0 ? "None" : "Barely" }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            if size.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Space.s) {
                    HStack(spacing: Space.s) { ForEach(from..<3, id: \.self) { circle($0) } }
                    HStack(spacing: Space.s) { ForEach(3..<6) { circle($0) } }
                }
                if ends { Text("\(from): \(least). 5: \(Self.most).").type(TypeScale.body, .muted).accessibilityHidden(true) }
            } else {
                HStack(spacing: 0) {
                    ForEach(from..<6, id: \.self) { n in
                        if n > from { Spacer(minLength: Space.xxs) }
                        circle(n)
                    }
                }
                if ends {
                    HStack {
                        Text(least)
                        Spacer()
                        Text(Self.most)
                    }
                    .type(TypeScale.body, .muted)
                    .accessibilityHidden(true)
                }
            }
        }
    }

    private func circle(_ n: Int) -> some View {
        NumberCircle(number: n, depth: Double(n) / 5, on: chosen == n) { answer(n) }
            .accessibilityLabel(n == from ? "\(n), \(least.lowercased())" : n == 5 ? "5, \(Self.most.lowercased())" : "\(n) of 5")
    }
}

/// A number out of a few, a tap each, the ground deepening as they rise.
struct NumberScale: View {
    let range: ClosedRange<Int>
    let chosen: Int?
    let answer: (Int) -> Void
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let across = size.isAccessibilitySize ? 3 : range.count <= 6 ? range.count : range.count > 10 ? 6 : 5
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.s), count: across), spacing: Space.m) {
            ForEach(range, id: \.self) { n in
                NumberCircle(number: n, depth: Double(n - range.lowerBound) / Double(max(range.count - 1, 1)), on: chosen == n) { answer(n) }
                    .accessibilityLabel("\(n) of \(range.upperBound)")
            }
        }
    }
}

/// One answer on a scale: a digit in an outlined circle that fills when chosen, its ground deeper the higher it is.
private struct NumberCircle: View {
    let number: Int
    let depth: Double
    let on: Bool
    let action: () -> Void
    @Environment(\.look) private var look
    @ScaledMetric(relativeTo: .body) private var diameter: CGFloat = 44

    /// Three to a row must fit the narrowest phone at the largest text size.
    private var side: CGFloat { min(max(diameter, Sizes.hitTarget), 84) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(Radius.pill))
        Button(action: action) {
            Text("\(number)")
                .type(TypeScale.monoM, on ? .onAccent : .text)
                .minimumScaleFactor(0.5)
                .frame(width: side, height: side)
                .background(look.palette.accent.color.opacity(on ? 1 : depth * 0.25), in: shape)
                .overlay(shape.strokeBorder(on ? look.palette.accent.color : look.palette.outline.color, lineWidth: 1.5))
                .contentShape(shape)
        }
        .buttonStyle(SkinPress(.linkRow))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
