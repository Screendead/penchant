import AppIntents
import Kit
import SwiftUI
import WidgetKit
import Wire

/// The Next widget's answer to a due check-in: the in-app scale's six answers as tiles, each answering without
/// opening the app.
struct NextCheckInButtons: View {
    let checkIn: DueCheckIn
    /// Two rows of three, for the small widget; the family is not known when the app draws the face.
    var twoRows = false
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if family == .accessoryRectangular {
            row(height: 22)
        } else if twoRows {
            VStack(spacing: Space.xs) {
                HStack(spacing: Space.xs) { ForEach(0..<3) { tile(Int32($0), height: 36) } }
                HStack(spacing: Space.xs) { ForEach(3..<6) { tile(Int32($0), height: 36) } }
            }
        } else {
            row(height: Sizes.hitTarget)
        }
    }

    private func row(height: CGFloat) -> some View {
        HStack(spacing: Space.xs) { ForEach(Array(DueCheckIn.answers), id: \.self) { tile($0, height: height) } }
    }

    private func tile(_ answer: Int32, height: CGFloat) -> some View {
        Button(intent: CheckInAnswerIntent(promptID: checkIn.id, answer: answer)) {
            AnswerTile(number: answer, height: height)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(answer == 0 ? "No urge" : answer == 5 ? "5, the strongest" : "\(answer) of 5")
    }
}

private struct AnswerTile: View {
    let number: Int32
    let height: CGFloat
    @Environment(\.look) private var look

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: look.corner(min(Radius.tile, height / 2)))
        Text("\(number)")
            .type(height < 30 ? TypeScale.monoS : TypeScale.monoM)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity, minHeight: height, maxHeight: height)
            .background(look.palette.surface2.color, in: shape)
            .overlay(shape.strokeBorder(look.palette.outline.color, lineWidth: 1))
            .contentShape(shape)
    }
}
