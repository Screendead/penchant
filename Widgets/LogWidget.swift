import AppIntents
import SwiftUI
import WidgetKit

/// The kind, the intent's name and its parameter are the old app's, so a Log widget already on a Home Screen
/// stays, with the habits chosen for it.
struct LogWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "Log", intent: LogWidgetIntent.self, provider: LogProvider()) { entry in
            LogWidgetBody(entry: entry).containerBackground(for: .widget) { WidgetGround(state: entry.surface.state) }
        }
        .configurationDisplayName("Log")
        .description("Your top habits, or the ones you pick.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct LogWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Habits"
    static let description = IntentDescription("Leave empty for your most logged habits of the last 30 days.")

    @Parameter(title: "Habits", size: [.systemSmall: 1, .systemMedium: 3, .systemLarge: 8])
    var habits: [HabitEntity]?
}

struct LogEntry: TimelineEntry {
    let surface: SurfaceEntry
    let chosen: [String]

    var date: Date { surface.date }
}

/// `SurfaceProvider`'s entries, each carrying the habits chosen in the widget's settings.
struct LogProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> LogEntry { LogEntry(surface: .placeholder, chosen: []) }

    func snapshot(for configuration: LogWidgetIntent, in context: Context) async -> LogEntry {
        LogEntry(surface: context.isPreview ? .placeholder : .now(), chosen: ids(configuration))
    }

    func timeline(for configuration: LogWidgetIntent, in context: Context) async -> Timeline<LogEntry> {
        let chosen = ids(configuration)
        let surface = await withCheckedContinuation { done in
            SurfaceProvider().getTimeline(in: context) { done.resume(returning: HandedOver(timeline: $0)) }
        }.timeline
        return Timeline(entries: surface.entries.map { LogEntry(surface: $0, chosen: chosen) }, policy: surface.policy)
    }

    /// WidgetKit's `Timeline` is not `Sendable`; this one is made, handed across once and never touched again.
    private struct HandedOver: @unchecked Sendable { let timeline: Timeline<SurfaceEntry> }

    private func ids(_ configuration: LogWidgetIntent) -> [String] { (configuration.habits ?? []).map(\.id) }
}

private struct LogWidgetBody: View {
    let entry: LogEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        LogWidgetView(
            snapshot: entry.surface.snapshot, state: entry.surface.state, chosen: entry.chosen, size: .init(family),
            now: entry.date)
    }
}
