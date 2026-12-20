import Engine
import Kit
import Store
import SwiftUI

/// Mark a date: a name, then the day. The last primary is the only write, with the Undo bar after. Opened from a
/// habit's page, the date is about that habit.
struct MarkDateFlow: View {
    var habitID: String? = nil
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns
    @Environment(\.look) private var look
    @State private var page: Int
    @State private var name = ""
    @State private var day = Date()
    @State private var saving = false

    /// `page` and `name` are for renders of the second page.
    init(habitID: String? = nil, page: Int = 0, name: String = "") {
        self.habitID = habitID
        _page = State(initialValue: page)
        _name = State(initialValue: name)
    }

    private var trimmed: String { String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(DateMarker.nameLimit)) }

    var body: some View {
        ZStack {
            if page == 0 { namePage } else { dayPage }
        }
        .animation(look.change(), value: page)
    }

    private var namePage: some View {
        FlowPage(
            "What happened?", page: 0, of: 2, leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction("Next", enabled: !trimmed.isEmpty) { page = 1 }
        ) {
            KitField("New job", text: $name)
                .onChange(of: name) { _, new in
                    if new.count > DateMarker.nameLimit { name = String(new.prefix(DateMarker.nameLimit)) }
                }
                .onSubmit { if !trimmed.isEmpty { page = 1 } }
        }
        .transition(look.transition(.move(edge: .leading)))
    }

    private var dayPage: some View {
        FlowPage(
            "When?", page: 1, of: 2, back: { page = 0 }, leave: FlowAction("Close") { navigator.endFlow() },
            primary: FlowAction("Mark it", enabled: !saving && !trimmed.isEmpty) { Task { await mark() } }
        ) {
            DatePicker("When", selection: $day, in: ...journal.clock(), displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .environment(\.timeZone, journal.timeZone)
                .environment(\.locale, journal.locale)
                .font(look.font(TypeScale.body))
                .tint(look.palette.accent.color)
        }
        .transition(look.transition(.move(edge: .trailing)))
    }

    /// The picked day in the journal's zone: a calendar day, never moved by the 05:00 evening rule.
    private var dayKey: DayKey? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = journal.timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        guard let y = parts.year, let m = parts.month, let d = parts.day else { return nil }
        return DayKey(year: y, month: m, day: d)
    }

    private func mark() async {
        guard let dayKey else { return }
        saving = true
        defer { saving = false }
        let marker = DateMarker(id: UUID().uuidString, day: dayKey, name: trimmed, habitID: habitID)
        guard await patterns.mark(marker) else { return }
        navigator.endFlow()
        journal.offer(SettingChange(changes: [:], previous: [:]), words: "Marked \(marker.name).") {
            Task { await patterns.unmark(marker.id) }
        }
    }
}
