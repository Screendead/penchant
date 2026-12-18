import AppIntents
import SwiftUI
import WidgetKit

struct Entry: TimelineEntry { let date: Date }

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(Entry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [Entry(date: .now)], policy: .never))
    }
}

struct ProbeWidgetView: View {
    var entry: Entry
    var body: some View {
        VStack(spacing: 8) {
            Button(intent: MarkInAppIntent()) { Text("LiveActivity").font(.caption) }
            Button(intent: MarkPlainIntent()) { Text("Plain").font(.caption) }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

@main
struct ProbeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "M0ProbeWidget", provider: Provider()) { ProbeWidgetView(entry: $0) }
            .configurationDisplayName("M0 probe")
            .supportedFamilies([.systemSmall])
    }
}
