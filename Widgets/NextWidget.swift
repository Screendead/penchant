import SwiftUI
import WidgetKit

struct NextWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Next", provider: SurfaceProvider()) { entry in
            NextWidgetView(state: entry.state, now: entry.date).containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Next on your list")
        .description("What's waiting in Penchant.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}
