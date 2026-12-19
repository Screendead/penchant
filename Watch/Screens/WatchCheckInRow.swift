import Kit
import SwiftUI
import Wire

/// The due check-in on the wrist: the phone's question and its 0 to 5, three to a row.
struct WatchCheckInRow: View {
    let checkIn: DueCheckIn
    @Environment(WatchModel.self) private var model
    @Environment(\.look) private var look
    @State private var sending: Int32?
    @State private var unreachable = false

    /// `unreachable` for renders: the row after an answer the phone did not take.
    init(checkIn: DueCheckIn, unreachable: Bool = false) {
        self.checkIn = checkIn
        _unreachable = State(initialValue: unreachable)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text("Any urge right now?").type(TypeScale.label).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: Space.xs) {
                HStack(spacing: Space.xs) { ForEach(0..<3) { circle(Int32($0)) } }
                HStack(spacing: Space.xs) { ForEach(3..<6) { circle(Int32($0)) } }
            }
            if unreachable { Text("Couldn't reach your iPhone.").type(TypeScale.bodyS, .muted).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(.bottom, Space.s)
    }

    private func circle(_ value: Int32) -> some View {
        let on = sending == value
        return Button {
            send(value)
        } label: {
            Text("\(value)")
                .type(TypeScale.monoM, on ? .onAccent : .text)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget)
                .background(on ? look.palette.accent.color : .clear, in: Circle())
                .overlay(Circle().strokeBorder(on ? look.palette.accent.color : look.palette.outline.color, lineWidth: 1.5))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(sending != nil)
        .accessibilityLabel(value == 0 ? "No urge" : value == 5 ? "5, the strongest" : "\(value) of 5")
    }

    private func send(_ value: Int32) {
        sending = value
        unreachable = false
        Task {
            if !(await model.answer(value)) {
                unreachable = true
                sending = nil
            }
        }
    }
}
