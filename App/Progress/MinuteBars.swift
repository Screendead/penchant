import Kit
import SwiftUI

/// A bar a week, oldest first, the last in the accent; an empty week keeps a hairline so the run of weeks reads.
struct MinuteBars: View {
    let values: [Int]
    @Environment(\.look) private var look

    var body: some View {
        let top = max(values.max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: Space.xs) {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                let last = i == values.count - 1
                UnevenRoundedRectangle(
                    topLeadingRadius: look.corner(4), topTrailingRadius: look.corner(4), style: .continuous
                )
                .fill(last ? look.palette.accent.color : look.palette.outline.color.opacity(0.45))
                .frame(maxWidth: .infinity)
                .frame(height: v == 0 ? 2 : max(4, CGFloat(v) / CGFloat(top) * 64))
            }
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
        .accessibilityHidden(true)
    }
}
