import SwiftUI
import WidgetKit

struct NextWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Next", provider: SurfaceProvider()) { entry in
            NextWidgetBody(entry: entry).containerBackground(for: .widget) { WidgetGround(state: entry.state) }
        }
        .configurationDisplayName("Next on your list")
        .description("What's next in Penchant.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

private struct NextWidgetBody: View {
    let entry: SurfaceEntry
    @Environment(\.widgetFamily) private var family

    var body: some View { NextWidgetView(state: entry.state, size: .init(family), now: entry.date) }
}
