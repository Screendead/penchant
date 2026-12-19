import AppIntents
import Kit
import RelevanceKit
import SwiftUI
import WidgetKit
import Wire

/// In the Smart Stack only while a check-in is due and the phone takes answers from the Watch. A tap opens the app
/// on it. Ids and times only.
struct CheckInRelevantWidget: Widget {
    var body: some WidgetConfiguration {
        RelevanceConfiguration(kind: "CheckInDue", provider: CheckInRelevance()) { entry in
            CheckInRelevantView(entry: entry)
                .dressed(Theme.named(entry.theme))
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Check-in")
        .description("While a check-in is due.")
    }
}

struct CheckInDue: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Check-in"

    @Parameter(title: "Check-in") var id: String?

    init() {}

    init(id: String) { self.id = id }
}

struct CheckInEntry: RelevanceEntry {
    let date: Date
    let theme: String
}

struct CheckInRelevance: RelevanceEntriesProvider {
    func relevance() async -> WidgetRelevance<CheckInDue> {
        let extras = WatchFiles.load().extras
        guard extras.caps.contains(WatchExtras.checkInCap), let due = extras.checkIn, due.open(at: Date()) else {
            return WidgetRelevance([])
        }
        let window = DateInterval(
            start: Date(timeIntervalSince1970: due.promptedAt), end: Date(timeIntervalSince1970: due.closesAt))
        return WidgetRelevance([
            WidgetRelevanceAttribute(configuration: CheckInDue(id: due.id), context: .date(interval: window, kind: .default))
        ])
    }

    func entry(configuration: CheckInDue, context: Context) async throws -> CheckInEntry {
        CheckInEntry(date: Date(), theme: WatchFiles.load().extras.theme)
    }

    func placeholder(context: Context) -> CheckInEntry { CheckInEntry(date: Date(), theme: "paper") }
}

struct CheckInRelevantView: View {
    let entry: CheckInEntry

    var body: some View {
        Text("Check-in due").type(TypeScale.label).widgetAccentable()
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
