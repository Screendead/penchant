import AppIntents
import Kit
import SwiftUI
import Wire

/// The Next widget's answer to a due check-in.
struct NextCheckInButtons: View {
    let checkIn: DueCheckIn

    var body: some View {
        HStack(spacing: Space.xxs) {
            ForEach(Array(DueCheckIn.answers), id: \.self) { answer in
                Button(intent: CheckInAnswerIntent(promptID: checkIn.id, answer: answer)) {
                    Text("\(answer)").type(TypeScale.label)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
