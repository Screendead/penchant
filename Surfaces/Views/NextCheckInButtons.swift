import AppIntents
import Kit
import SwiftUI
import WidgetKit
import Wire

/// The Next widget's answer to a due check-in: the in-app scale's six circles, each answering without opening the app.
struct NextCheckInButtons: View {
    let checkIn: DueCheckIn
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if family == .accessoryRectangular {
            row(side: 22)
        } else {
            ViewThatFits(in: .horizontal) {
                row(side: Sizes.hitTarget)
                VStack(alignment: .leading, spacing: Space.xs) {
                    HStack(spacing: Space.xs) { ForEach(0..<3) { circle(Int32($0), side: 36) } }
                    HStack(spacing: Space.xs) { ForEach(3..<6) { circle(Int32($0), side: 36) } }
                }
            }
        }
    }

    private func row(side: CGFloat) -> some View {
        HStack(spacing: Space.xs) { ForEach(Array(DueCheckIn.answers), id: \.self) { circle($0, side: side) } }
    }

    private func circle(_ answer: Int32, side: CGFloat) -> some View {
        Button(intent: CheckInAnswerIntent(promptID: checkIn.id, answer: answer)) {
            AnswerCircle(number: answer, side: side)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(answer == 0 ? "No urge" : answer == 5 ? "5, the strongest" : "\(answer) of 5")
    }
}

private struct AnswerCircle: View {
    let number: Int32
    let side: CGFloat
    @Environment(\.look) private var look

    var body: some View {
        Text("\(number)")
            .type(side < 30 ? TypeScale.monoS : TypeScale.monoM)
            .minimumScaleFactor(0.5)
            .frame(width: side, height: side)
            .overlay(Circle().strokeBorder(look.palette.outline.color, lineWidth: 1.5))
            .contentShape(Circle())
    }
}
