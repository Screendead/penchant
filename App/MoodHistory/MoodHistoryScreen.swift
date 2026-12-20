import Engine
import Kit
import Store
import SwiftUI

/// History › Mood: the last two weeks in a sentence, the map, a month as a calendar, then each day's logs.
struct MoodHistoryScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look
    @State private var points: [MoodPoint]?

    var body: some View {
        Page("History", back: { navigator.back() }) {
            Text("Mood").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            let points = points ?? journal.moodPoints(journal.records[.moods] ?? [])
            if points.isEmpty {
                Text("Tap Log, then Mood, to log how you feel.").type(TypeScale.bodyL, .muted).padding(.top, Space.xl)
            } else {
                if let summary = MoodSummary.make(points, today: journal.today, dayModel: journal.days) {
                    Text(summary.sentence).type(TypeScale.bodyL).padding(.top, Space.xl)
                }
                map(points).padding(.top, Space.xxl)
                calendar(points).padding(.top, Space.xxl)
                logs(points).padding(.top, Space.xxl)
            }
        }
        .task { points = journal.moodPoints(await journal.allRecords(.moods)) }
    }

    /// Energy up, pleasantness across. Its owner draws the families' hues, the key and a tap that names a dot.
    private func map(_ points: [MoodPoint]) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text("Energy and pleasantness").type(TypeScale.label, .muted)
            GeometryReader { box in
                ZStack(alignment: .topLeading) {
                    look.palette.line.color.frame(width: 1).frame(maxWidth: .infinity)
                    look.palette.line.color.frame(height: 1).frame(maxHeight: .infinity)
                    ForEach(points) { point in
                        Circle().fill(look.palette.text.color).frame(width: 10, height: 10)
                            .position(
                                x: box.size.width * (point.pleasantness + 1) / 2,
                                y: box.size.height * (1 - (point.energy + 1) / 2))
                    }
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .accessibilityHidden(true)
        }
    }

    private func calendar(_ points: [MoodPoint]) -> some View {
        let days = MoodCalendar.month(holding: journal.today, points, today: journal.today)
        let lead = days.first?.day.weekdayIndex ?? 0
        return VStack(alignment: .leading, spacing: Space.s) {
            Text("This month").type(TypeScale.label, .muted)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.xxs), count: 7), spacing: Space.xxs) {
                ForEach(0..<lead, id: \.self) { _ in Color.clear.frame(height: Sizes.hitTarget) }
                ForEach(days) { day in
                    Button {
                        navigator.open(.historyDay(day.day, habitID: nil))
                    } label: {
                        Text("\(day.day.day)").type(TypeScale.body, day.logs > 0 ? .text : .muted)
                            .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget)
                            .overlay(alignment: .bottom) {
                                if day.logs > 0 { Circle().fill(look.palette.text.color).frame(width: 5, height: 5) }
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func logs(_ points: [MoodPoint]) -> some View {
        VStack(spacing: 0) {
            ForEach(points.reversed().prefix(30)) { point in
                let editable = journal.mood(point.id) != nil
                LinkRow(
                    point.name.prefix(1).uppercased() + point.name.dropFirst(),
                    lead: journal.chartDay(point.day), value: journal.timeWords(point.at), chevron: editable
                ) { if editable { navigator.start(.moodEdit(id: point.id)) } }
            }
        }
    }
}
