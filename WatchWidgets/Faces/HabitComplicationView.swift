import Kit
import SwiftUI
import WidgetKit
import Wire

// Compiled into the iPhone app too, for renders: no Widget, intent or RelevanceKit type here.

struct WatchContextEntry: TimelineEntry {
    let date: Date
    let context: WatchContext?
    let extras: WatchExtras
    /// The chosen habit, else the first; nil with nothing to show.
    let habit: WatchContext.Habit?
    /// This watch's logs that the phone's total does not count.
    var uncounted: [WatchMessage] = []

    /// The phone's total, 0 once its day has passed and it has not reported the new one, and this watch's own logs of
    /// the day.
    var total: Double? {
        guard let habit else { return nil }
        let day = Self.dayKey(date)
        let mine = uncounted.filter {
            $0.op == .log && $0.viceID == habit.id && $0.uid == context?.uid && Self.dayKey($0.date) == day
        }.count
        return (context?.day == day ? habit.today : 0) + Double(mine)
    }

    static func dayKey(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
}

struct HabitComplicationView: View {
    let entry: WatchContextEntry
    let family: WidgetFamily
    @Environment(\.look) private var look

    private var figure: String { entry.total.map { $0.formatted(.number.precision(.fractionLength(0...1))) } ?? "–" }
    private var name: String { entry.habit?.name ?? "Penchant" }
    private var tint: Color { entry.habit.map { look.habitInk(slot: Int($0.slot)) } ?? look.color(.text) }

    var body: some View {
        content
            // A complication has a fixed slot on the face; past this size its words no longer fit it.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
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
                        .minimumScaleFactor(0.8)
                    Text(entry.habit.map { "\(figure) \($0.unit(entry.total ?? 0)) today" } ?? "Open Penchant on your iPhone")
                        .font(look.font(TypeScale.bodyS)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            }
        #if os(watchOS)
        case .accessoryCorner:
            Text(figure)
                .font(look.font(TypeScale.monoL))
                .foregroundStyle(tint)
                .widgetAccentable()
                .minimumScaleFactor(0.6)
                .widgetLabel(name)
        #endif
        default:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: -2) {
                    Text(figure).font(look.font(TypeScale.monoL)).foregroundStyle(tint).widgetAccentable()
                        .minimumScaleFactor(0.6)
                    Text(name).font(.system(size: 10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                }
                .padding(.horizontal, Space.xxs)
            }
            .widgetLabel(name)
        }
    }
}

/// The habit's shape, which carries it on faces that drop its hue. The app's own rows draw `WatchMark`, which
/// this extension does not compile.
struct FaceMark: View {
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
