import Kit
import SwiftUI
import Wire

/// Today's habits with their totals; a tap logs one, Undo for 8 s.
struct WatchHabitList: View {
    @Environment(WatchModel.self) private var model
    @Environment(\.look) private var look
    /// Moved when Undo's window or a waiting mark is due to change, since the model's clock is not observed.
    @State private var tick = 0
    @State private var logs = 0
    @State private var undos = 0
    /// The habit a complication opened on, held after the app clears `model.focus`.
    @State private var lit: String?

    var body: some View {
        let _ = tick
        VStack(alignment: .leading, spacing: Space.xxs) {
            if let notice {
                Text(notice).type(TypeScale.body, .muted).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                if let last = model.undoable, let habit = model.habits.first(where: { $0.id == last.viceID }) {
                    WatchUndoBar(habit: habit) {
                        model.undo()
                        undos += 1
                    }
                }
                if model.phoneDayIsStale {
                    Text("Your iPhone hasn't sent today's totals yet.").type(TypeScale.bodyS, .muted)
                }
                ForEach(model.habits) { habit in
                    Button {
                        model.log(habit)
                        logs += 1
                    } label: {
                        WatchHabitRow(
                            habit: habit, total: model.today(habit), waiting: model.isWaiting(habit),
                            focused: habit.id == (lit ?? model.focus))
                    }
                    .buttonStyle(WatchRowPress())
                    .accessibilityLabel("\(habit.name), \(Self.count(model.today(habit))) \(habit.unit(model.today(habit))) today")
                    .accessibilityHint("Logs 1 \(habit.unitOne)")
                }
            }
        }
        .haptic(.log, trigger: logs)
        .haptic(.undo, trigger: undos)
        .onChange(of: model.focus, initial: true) { _, id in
            if let id { lit = id }
        }
        .task(id: lit) {
            guard lit != nil else { return }
            try? await Task.sleep(for: .seconds(3))
            lit = nil
        }
        .task(id: nextChange) {
            guard let nextChange else { return }
            try? await Task.sleep(for: .seconds(max(0, nextChange.timeIntervalSince(model.clock())) + 0.05))
            tick += 1
        }
    }

    private var notice: String? {
        guard let context = model.context else { return "Open Penchant on your iPhone." }
        if context.uid == nil { return "Sign in to Penchant on your iPhone." }
        if model.habits.isEmpty { return "Add a habit in Penchant on your iPhone." }
        return nil
    }

    /// When Undo goes or the next log turns waiting.
    private var nextChange: Date? {
        let now = model.clock().timeIntervalSince1970
        var times = model.uncounted.map { $0.at + WatchModel.waitingSeconds }.filter { $0 > now }
        if let last = model.undoable { times.append(last.at + WatchModel.undoSeconds) }
        return times.min().map { Date(timeIntervalSince1970: $0) }
    }

    static func count(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...1))) }
}

private struct WatchHabitRow: View {
    let habit: WatchContext.Habit
    let total: Double
    let waiting: Bool
    let focused: Bool
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                // The figure takes its own line, so a name is never broken inside a word.
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: Space.xs) {
                        mark
                        figure
                    }
                    words
                }
            } else {
                HStack(spacing: Space.xs) {
                    mark
                    words
                    Spacer(minLength: Space.xxs)
                    figure
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Space.xs)
        .padding(.vertical, Space.xxs)
        .frame(maxWidth: .infinity, minHeight: 48)
        .background(look.palette.surface2.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
        .overlay {
            if focused {
                RoundedRectangle(cornerRadius: look.corner(Radius.tile)).strokeBorder(look.palette.accent.color, lineWidth: 2)
            }
        }
        .contentShape(Rectangle())
    }

    private var mark: some View { WatchMark(slot: Int(habit.slot), style: habit.style).frame(width: 12, height: 12) }

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(habit.name).type(TypeScale.label).lineLimit(3)
            Text(waiting ? "Waiting for iPhone" : habit.unit(total)).type(TypeScale.bodyS, .muted).lineLimit(2)
        }
    }

    private var figure: some View {
        Text(WatchHabitList.count(total))
            .font(look.font(TypeScale.monoL))
            .foregroundStyle(total > 0 ? look.habitInk(slot: Int(habit.slot)) : look.color(.muted))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

/// A habit's bead: its hue, and its shape, which carries it where the hue is lost.
struct WatchMark: View {
    let slot: Int
    let style: String
    @Environment(\.look) private var look

    var body: some View {
        let hue = look.habitFill(slot: slot)
        switch style {
        case "ring": Circle().strokeBorder(hue, lineWidth: 2.5)
        case "dotted": Circle().strokeBorder(hue, style: StrokeStyle(lineWidth: 2.5, dash: [2, 2.2]))
        default: Circle().fill(hue)
        }
    }
}

private struct WatchUndoBar: View {
    let habit: WatchContext.Habit
    let undo: () -> Void
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: undo) {
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("+1 \(habit.name)").type(TypeScale.bodyS).lineLimit(2)
                        Text("Undo").type(TypeScale.label, .accent).fixedSize()
                    }
                } else {
                    HStack(spacing: Space.xs) {
                        Text("+1 \(habit.name)").type(TypeScale.bodyS).lineLimit(1)
                        Spacer(minLength: Space.xxs)
                        Text("Undo").type(TypeScale.label, .accent).fixedSize()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.xs)
            .padding(.vertical, Space.xxs)
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(
                RoundedRectangle(cornerRadius: look.corner(Radius.tile)).strokeBorder(look.palette.line.color, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(WatchRowPress())
        .accessibilityLabel("Undo 1 \(habit.unitOne) of \(habit.name)")
    }
}

private struct WatchRowPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}
