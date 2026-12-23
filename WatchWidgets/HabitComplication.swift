import AppIntents
import Kit
import SwiftUI
import WidgetKit
import Wire

/// One habit's total today, in circular, corner, inline and rectangular. The kind, the intent's name and its
/// `habit` parameter are the old app's, so complications already on a face keep their habit.
struct HabitComplication: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "habit-today", intent: HabitTodayIntent.self, provider: WatchContextProvider()) { entry in
            HabitComplicationFace(entry: entry)
                .dressed(Theme.named(entry.extras.theme))
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Today")
        .description("One habit's total today.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryInline, .accessoryRectangular])
    }
}

struct HabitTodayIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Habit today"
    static let description = IntentDescription("One habit's total today.")

    @Parameter(title: "Habit") var habit: WatchHabitEntity?

    init() {}

    init(habit: WatchHabitEntity) { self.habit = habit }
}

struct WatchContextProvider: AppIntentTimelineProvider {
    static func entry(_ habitID: String?, at date: Date) -> WatchContextEntry {
        let saved = WatchFiles.load()
        let habits = saved.context?.uid == nil ? [] : saved.context?.habits ?? []
        let habit = habits.first { $0.id == habitID } ?? habits.first
        return WatchContextEntry(date: date, context: saved.context, extras: saved.extras, habit: habit, uncounted: WatchFiles.uncounted)
    }

    func placeholder(in context: Context) -> WatchContextEntry { Self.entry(nil, at: Date()) }

    /// None: on watchOS 26 the person configures the complication on the face.
    func recommendations() -> [AppIntentRecommendation<HabitTodayIntent>] { [] }

    func snapshot(for configuration: HabitTodayIntent, in context: Context) async -> WatchContextEntry {
        Self.entry(configuration.habit?.id, at: Date())
    }

    /// Again at local midnight: yesterday's total is not today's.
    func timeline(for configuration: HabitTodayIntent, in context: Context) async -> Timeline<WatchContextEntry> {
        let now = Date()
        let midnight = Calendar.current.startOfDay(for: now.addingTimeInterval(86_400 + 3_600))
        let id = configuration.habit?.id
        return Timeline(entries: [Self.entry(id, at: now), Self.entry(id, at: midnight)], policy: .after(midnight))
    }
}

/// Hands the face its family, which a render outside WidgetKit passes itself.
private struct HabitComplicationFace: View {
    let entry: WatchContextEntry
    @Environment(\.widgetFamily) private var family

    var body: some View { HabitComplicationView(entry: entry, family: family) }
}
