import Kit
import SwiftUI
import WidgetKit
import Wire

/// "Next on your list": the top Need in words the Lock Screen may show, and its tap where it has one.
struct NextWidgetView: View {
    let state: SurfaceState?
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            if let next = state?.next {
                Text(next.words).type(TypeScale.displayM)
                if next.more > 0 { Text("and \(next.more) more").type(TypeScale.bodyS, .muted) }
            } else {
                Text("Nothing waiting").type(TypeScale.body, .muted)
            }
            if let checkIn = state?.checkIn, checkIn.open(at: now) { NextCheckInButtons(checkIn: checkIn) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(SurfaceLink.needs.url)
        .surfaceLook(state)
    }
}
