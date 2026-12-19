import Kit
import SwiftUI
import WidgetKit
import Wire

/// "Next on your list": the top Need in the engine's Lock Screen words, never a habit, amount, mood or note, and the
/// check-in's answers while one is open. On the Lock Screen it shows the words only.
struct NextWidgetView: View {
    enum Size { case small, medium, lock }

    let state: SurfaceState?
    let size: Size
    let now: Date

    var body: some View {
        Group {
            if size == .lock { lock } else { home }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .widgetURL(SurfaceLink.needs.url)
        .surfaceLook(state)
    }

    private var home: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text("Next").type(TypeScale.label, .muted)
            if let next = state?.next {
                Text(next.words).type(size == .small ? TypeScale.displayM : TypeScale.displayL)
                    .lineLimit(2).minimumScaleFactor(0.7)
                    .widgetAccentable()
                if next.more > 0 { Text(more(next.more)).type(TypeScale.bodyS, .muted).lineLimit(1) }
            } else {
                Text("Nothing waiting").type(TypeScale.displayM, .muted)
            }
            Spacer(minLength: 0)
            if let checkIn = state?.checkIn, checkIn.open(at: now) { NextCheckInButtons(checkIn: checkIn) }
        }
    }

    private var lock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Next").type(TypeScale.label).widgetAccentable()
            if let next = state?.next {
                Text(next.words).type(TypeScale.body).lineLimit(1)
                if next.more > 0 { Text(more(next.more)).type(TypeScale.bodyS).lineLimit(1) }
            } else {
                Text("Nothing waiting").type(TypeScale.body).lineLimit(1)
            }
        }
    }

    private func more(_ count: Int32) -> String { "\(count) more waiting" }
}

extension NextWidgetView.Size {
    init(_ family: WidgetFamily) {
        switch family {
        case .systemSmall: self = .small
        case .systemMedium: self = .medium
        default: self = .lock
        }
    }
}
