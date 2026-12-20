import Engine
import Kit
import Store
import SwiftUI

/// Every entry of one habit, newest first, a page of the store's history query at a time.
struct HabitEntriesScreen: View {
    static let pageSize = 200

    let habitID: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var entries: [Entry] = []
    @State private var more = true
    @State private var fromCache = false

    var body: some View {
        Page("Habit", back: { navigator.back() }) {
            Text(journal.habit(habitID).map { "\($0.name): every entry" } ?? "Entries")
                .type(TypeScale.displayXL)
                .accessibilityAddTraits(.isHeader)
            if fromCache {
                CoverageLine(
                    coverage: .partial(from: entries.last.map { journal.days.day(containing: $0.createdAt.date) } ?? journal.today),
                    range: "all of it"
                )
                .padding(.top, Space.s)
            }
            if let habit = journal.habit(habitID) {
                VStack(spacing: 0) {
                    ForEach(entries, id: \.id) { entry in
                        // The edit flow reads the live window; an older entry opens once its owner reads it by id.
                        let editable = journal.entry(entry.id) != nil
                        LinkRow(
                            journal.amountWords(journal.amount(of: entry), of: habit),
                            lead: "\(journal.chartDay(journal.days.day(containing: entry.createdAt.date))) \(journal.timeWords(entry.createdAt.date))",
                            chevron: editable
                        ) { if editable { navigator.start(.entryEdit(id: entry.id)) } }
                    }
                }
                .padding(.top, Space.xxl)
                if more, !entries.isEmpty {
                    QuietButton("Show older") { Task { await load() } }.padding(.top, Space.l)
                }
            }
        }
        .task { if entries.isEmpty { await load() } }
    }

    private func load() async {
        let page = await journal.habitEntries(habitID: habitID, through: entries.last?.createdAt, limit: Self.pageSize)
        let held = Set(entries.map(\.id))
        let fresh = page.rows.filter { !held.contains($0.id) }
        entries += fresh
        more = page.rows.count == Self.pageSize && !fresh.isEmpty
        fromCache = page.fromCache
    }
}
