import SwiftUI
import WidgetKit

/// The kind is the old app's, so a Log widget already on a Home Screen stays.
struct LogWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Log", provider: SurfaceProvider()) { entry in
            LogWidgetBody(entry: entry).containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Log")
        .description("Log one with a tap.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

private struct LogWidgetBody: View {
    let entry: SurfaceEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        LogWidgetView(
            snapshot: entry.snapshot, state: entry.state, count: family == .systemSmall ? 1 : family == .systemMedium ? 3 : 8,
            now: entry.date)
    }
}
