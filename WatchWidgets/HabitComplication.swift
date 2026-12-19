import Kit
import SwiftUI
import WidgetKit
import Wire

/// One habit's total today, in circular, corner, inline and rectangular. The kind is the old app's.
struct HabitComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "habit-today", provider: WatchContextProvider()) { entry in
            Text(entry.context?.habits.first.map { $0.today.formatted() } ?? "–")
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Today")
        .description("One habit's total today.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryInline, .accessoryRectangular])
    }
}

struct WatchContextEntry: TimelineEntry {
    let date: Date
    let context: WatchContext?
    let extras: WatchExtras
}

struct WatchContextProvider: TimelineProvider {
    private func entry() -> WatchContextEntry {
        let saved = WatchFiles.load()
        return WatchContextEntry(date: Date(), context: saved.context, extras: saved.extras)
    }

    func placeholder(in context: Context) -> WatchContextEntry { entry() }
    func getSnapshot(in context: Context, completion: @escaping @Sendable (WatchContextEntry) -> Void) { completion(entry()) }
    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<WatchContextEntry>) -> Void) {
        completion(Timeline(entries: [entry()], policy: .never))
    }
}
