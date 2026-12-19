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
            HabitComplicationView(entry: entry)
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

struct WatchContextEntry: TimelineEntry {
    let date: Date
    let context: WatchContext?
    let extras: WatchExtras
    /// The chosen habit, else the first; nil with nothing to show.
    let habit: WatchContext.Habit?

    /// The phone's total; 0 once its day has passed and it has not reported the new one.
    var total: Double? {
        guard let habit else { return nil }
        return context?.day == Self.dayKey(date) ? habit.today : 0
    }

    static func dayKey(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

struct WatchContextProvider: AppIntentTimelineProvider {
    static func entry(_ habitID: String?, at date: Date) -> WatchContextEntry {
        let saved = WatchFiles.load()
        let habits = saved.context?.uid == nil ? [] : saved.context?.habits ?? []
        let habit = habits.first { $0.id == habitID } ?? habits.first
        return WatchContextEntry(date: date, context: saved.context, extras: saved.extras, habit: habit)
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

struct HabitComplicationView: View {
    let entry: WatchContextEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.look) private var look

    private var figure: String { entry.total.map { $0.formatted(.number.precision(.fractionLength(0...1))) } ?? "–" }
    private var name: String { entry.habit?.name ?? "Penchant" }
    private var tint: Color { entry.habit.map { look.habitInk(slot: Int($0.slot)) } ?? look.color(.text) }

    var body: some View {
        content
            .widgetURL(entry.habit.flatMap { URL(string: "com.screendead.penchant://log/\($0.id)") })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                entry.habit.map { "\($0.name), \(figure) \($0.unit(entry.total ?? 0)) today" } ?? "Penchant")
    }

    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryInline:
            Text(entry.habit == nil ? "Penchant" : "\(name) \(figure)")
        case .accessoryRectangular:
            HStack(spacing: Space.xs) {
                if let habit = entry.habit {
                    FaceMark(slot: Int(habit.slot), style: habit.style).frame(width: 12, height: 12).widgetAccentable()
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text(name).font(look.font(TypeScale.label)).foregroundStyle(tint).widgetAccentable().lineLimit(1)
                    Text(entry.habit.map { "\(figure) \($0.unit(entry.total ?? 0)) today" } ?? "Open Penchant on your iPhone")
                        .font(look.font(TypeScale.bodyS)).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        case .accessoryCorner:
            Text(figure)
                .font(look.font(TypeScale.monoL))
                .foregroundStyle(tint)
                .widgetAccentable()
                .minimumScaleFactor(0.6)
                .widgetLabel(name)
        default:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: -2) {
                    Text(figure).font(look.font(TypeScale.monoL)).foregroundStyle(tint).widgetAccentable()
                        .minimumScaleFactor(0.6)
                    Text(name).font(.system(size: 10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.9)
                }
                .padding(.horizontal, Space.xxs)
            }
            .widgetLabel(name)
        }
    }
}

/// The habit's shape, which carries it on faces that drop its hue. The app's own rows draw `WatchMark`, which
/// this extension does not compile.
private struct FaceMark: View {
    let slot: Int
    let style: String
    @Environment(\.look) private var look

    var body: some View {
        let hue = look.habitFill(slot: slot)
        switch style {
        case "ring": Circle().strokeBorder(hue, lineWidth: 2)
        case "dotted": Circle().strokeBorder(hue, style: StrokeStyle(lineWidth: 2, dash: [2, 2]))
        default: Circle().fill(hue)
        }
    }
}
