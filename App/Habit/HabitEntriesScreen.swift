import Actions
import Engine
import Kit
import Store
import SwiftUI

/// Every entry of one habit under its day, newest first, a page of the store's history query at a time.
struct HabitEntriesScreen: View {
    static let pageSize = 200

    let habitID: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var entries: [Entry] = []
    /// The last row the store gave, where the next page starts; an edit that moves a row never moves it.
    @State private var cursor: Timestamp?
    @State private var loaded = false
    @State private var loading = false
    @State private var more = true
    /// The pages read so far: partial once any page was, until the screen is read again.
    @State private var coverage: Coverage = .complete
    /// The entry whose edit flow is open, read again when it closes: one before the live window has no listener.
    @State private var opened: String?

    var body: some View {
        Page(journal.habit(habitID)?.name ?? "Habit", back: { navigator.back() }) {
            Text("Every entry").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            if let habit = journal.habit(habitID) {
                if !coverage.isComplete {
                    CoverageLine(coverage: coverage, range: "all of it").padding(.top, Space.s)
                }
                if !loaded {
                    Text("Loading all of it").type(TypeScale.bodyL, .muted).padding(.top, Space.xl)
                } else if shown.isEmpty {
                    Text("Nothing logged yet.").type(TypeScale.bodyL, .muted).padding(.top, Space.xl)
                } else {
                    list(habit).padding(.top, Space.xl)
                    if more {
                        QuietButton("Show older") { Task { await load() } }
                            .disabled(loading)
                            .padding(.top, Space.l)
                    }
                }
            }
        }
        .task { if !loaded { await load() } }
        .onChange(of: navigator.flow == nil) { _, closed in
            guard closed, let id = opened else { return }
            opened = nil
            Task { await reread(id) }
        }
    }

    /// The paged rows, each in the live window taking the window's copy, so an edit or a delete there shows at once.
    /// A window entry logged since the read joins it when it lies within the pages read.
    private var shown: [Entry] {
        let held = Set(entries.map(\.id))
        let since = journal.entries.filter { e in
            e.viceID == habitID && !held.contains(e.id) && (!more || cursor.map { e.createdAt.date >= $0.date } ?? false)
        }
        let rows = entries.compactMap { row -> Entry? in
            if let live = journal.entry(row.id) { return live.viceID == habitID ? live : nil }
            return journal.windowHolds(day(row)) ? nil : row
        }
        return (rows + since).sorted { $0.createdAt.date > $1.createdAt.date }
    }

    private func list(_ habit: Habit) -> some View {
        let groups = Dictionary(grouping: shown, by: day)
        return VStack(alignment: .leading, spacing: Space.xl) {
            ForEach(groups.keys.sorted(by: >), id: \.self) { d in
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(dayWords(d)).type(TypeScale.bodyS, .muted)
                        Spacer(minLength: Space.s)
                        Text(journal.amountWords((groups[d] ?? []).reduce(0) { $0 + journal.amount(of: $1) }, of: habit)).type(TypeScale.bodyS, .muted)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isHeader)
                    ForEach(groups[d] ?? [], id: \.id) { entry in
                        SwipeToDelete { Task { await remove(entry) } } content: {
                            VStack(alignment: .leading, spacing: 0) {
                                LinkRow(
                                    journal.amountWords(journal.amount(of: entry), of: habit),
                                    lead: journal.timeWords(entry.createdAt.date), value: journal.pending.contains(entry.id) && journal.offline ? "Not yet synced" : nil
                                ) {
                                    opened = entry.id
                                    navigator.start(.entryEdit(id: entry.id))
                                }
                                if !entry.content.triggers.isEmpty {
                                    Text(entry.content.triggers.map(TriggerTree.short).joined(separator: ", ")).type(TypeScale.bodyS, .muted)
                                        .padding(.bottom, Space.xs)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func day(_ entry: Entry) -> DayKey { journal.days.day(containing: entry.createdAt.date) }

    /// "Wed 9 Dec", with the year once it is not this one: "Tue 9 Dec 2025".
    private func dayWords(_ d: DayKey) -> String {
        let words = journal.dayWords(d)
        return d.year == journal.today.year ? words : "\(words) \(d.year)"
    }

    private func load() async {
        loading = true
        defer { loading = false }
        let page = await journal.habitEntries(habitID: habitID, through: cursor, limit: Self.pageSize)
        let held = Set(entries.map(\.id))
        let fresh = page.rows.filter { !held.contains($0.id) }
        entries += fresh
        cursor = page.rows.last?.createdAt ?? cursor
        more = page.rows.count == Self.pageSize && !fresh.isEmpty
        let pageCoverage = await journal.pageCoverage(page, limit: Self.pageSize)
        if case .partial(let from) = pageCoverage {
            coverage = .partial(from: max(from, coverage.heldFrom ?? from))
        } else if pageCoverage == .loading {
            coverage = .loading
        }
        loaded = true
    }

    private func remove(_ entry: Entry) async {
        guard await journal.run(EntryDelete.self, .init(entryId: entry.id), confirmed: true)?.outcome == .applied else { return }
        // Read again when Undo gives it back.
        opened = entry.id
        entries.removeAll { $0.id == entry.id }
    }

    private func reread(_ id: String) async {
        let now = await journal.entry(byID: id)
        if let now, now.viceID == habitID {
            if let i = entries.firstIndex(where: { $0.id == id }) { entries[i] = now } else { entries.append(now) }
        } else {
            entries.removeAll { $0.id == id }
        }
    }
}
