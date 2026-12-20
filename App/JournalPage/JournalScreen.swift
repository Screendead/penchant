import Engine
import Kit
import Store
import SwiftUI

/// History › Journal: everything the person wrote, newest first, with the one search at its top.
struct JournalScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var index: JournalIndex?
    @State private var query = ""
    @State private var kind: JournalItem.Kind?

    var body: some View {
        Page("History", back: { navigator.back() }) {
            Text("Journal").type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            KitField("Search", text: $query).padding(.top, Space.xl)
            if let index {
                let searching = !query.trimmingCharacters(in: .whitespaces).isEmpty
                let results = searching ? index.search(query, today: journal.today, locale: journal.locale) : nil
                let days = results?.days ?? index.listed(kind)
                if let results {
                    found(results)
                }
                if days.isEmpty, results?.isEmpty ?? true {
                    Text(searching ? "Nothing found" : "Nothing written yet").type(TypeScale.bodyL, .muted).padding(.top, Space.xl)
                }
                ForEach(days, id: \.day) { day in
                    Text(journal.dayWords(day.day)).type(TypeScale.label, .muted).padding(.top, Space.xl)
                    ForEach(day.hits, id: \.item.id) { hit in
                        Button {
                            open(hit.item)
                        } label: {
                            VStack(alignment: .leading, spacing: Space.xxs) {
                                Text(hit.item.text.isEmpty ? hit.item.moodWords.joined(separator: ", ") : hit.item.text)
                                    .type(TypeScale.bodyL)
                                    .multilineTextAlignment(.leading)
                                if !hit.item.text.isEmpty, !hit.item.moodWords.isEmpty {
                                    Text(hit.item.moodWords.joined(separator: ", ")).type(TypeScale.bodyS, .muted)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        .padding(.top, Space.xs)
                    }
                }
                if index.locked > 0 {
                    Text(index.locked == 1 ? "1 item is locked on this phone." : "\(index.locked) items are locked on this phone.")
                        .type(TypeScale.bodyS, .muted)
                        .padding(.top, Space.xl)
                }
            }
        }
        .task { index = await journal.journalIndex() }
    }

    @ViewBuilder private func found(_ results: SearchResults) -> some View {
        VStack(spacing: 0) {
            ForEach(results.habitIDs, id: \.self) { id in
                if let habit = journal.habit(id) { LinkRow(habit.name) { navigator.open(.habit(id: id)) } }
            }
            if let day = results.day {
                LinkRow(journal.dayWords(day)) { navigator.open(.historyDay(day, habitID: nil)) }
            }
        }
        .padding(.top, Space.l)
    }

    private func open(_ item: JournalItem) {
        switch item.kind {
        case .entryNote: if journal.entry(item.recordID) != nil { navigator.start(.entryEdit(id: item.recordID)) }
        case .dayNote, .followUp: navigator.start(.dayNote(day: item.day))
        case .moodNote: if journal.mood(item.recordID) != nil { navigator.start(.moodEdit(id: item.recordID)) }
        case .urgeWords: break
        }
    }
}
