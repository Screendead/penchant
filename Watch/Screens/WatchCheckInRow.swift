import Kit
import SwiftUI
import Wire

/// The due check-in on the wrist: the phone's 0 to 5.
struct WatchCheckInRow: View {
    let checkIn: DueCheckIn
    @Environment(WatchModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            Text("Check-in").type(TypeScale.label)
            HStack(spacing: Space.xxs) {
                ForEach(Array(DueCheckIn.answers), id: \.self) { value in
                    Button("\(value)") { Task { _ = await model.answer(value) } }.buttonStyle(.plain)
                }
            }
        }
    }
}
