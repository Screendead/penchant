import Actions
import Kit
import Store
import SwiftUI

/// "Add a note" after a log.
struct EntryNoteFlow: View {
    let entryID: String
    @Environment(Navigator.self) private var navigator

    var body: some View {
        WhatWasGoingOn(entryID: entryID, done: { navigator.endFlow() })
    }
}

/// What an entry carries besides its amount: a note, and the tags of what was going on.
struct WhatWasGoingOn: View {
    let entryID: String
    let back: (() -> Void)?
    let done: () -> Void
    @State private var typing: Bool
    @State private var typed = ""
    @State private var note: String
    @State private var tags: [String]
    @State private var saving = false
    /// The entry as read by id: one before the live window is not in `journal.entries`.
    @State private var read: Entry?
    /// Set once the entry has filled the page; later updates never overwrite typing.
    @State private var filled = false
    @Environment(JournalModel.self) private var journal

    static let offered = 6
    static let maxTags = 10

    /// `typing` opens on the page for a tag of the person's own, for renders. `opened` is the entry as the flow
    /// holds it, shown until the read by id answers.
    init(
        entryID: String, opened: Entry? = nil, back: (() -> Void)? = nil, typing: Bool = false, done: @escaping () -> Void
    ) {
        self.entryID = entryID
        let entry = opened?.id == entryID ? opened : nil
        _read = State(initialValue: entry)
        _note = State(initialValue: entry?.content.note ?? "")
        _tags = State(initialValue: entry?.content.triggers ?? [])
        _filled = State(initialValue: entry != nil)
        self.back = back
        self.done = done
        _typing = State(initialValue: typing)
    }

    private var entry: Entry? { journal.entry(entryID) ?? read }
    private var left: Int { TextBound.note.limit - note.utf16.count }
    private var changed: Bool { clean(note) != (entry?.content.note ?? "") || tags != (entry?.content.triggers ?? []) }
    private var leave: FlowAction { FlowAction("Close", action: done) }

    var body: some View {
        FlowSteps(typing) { typing in
            if typing { tagPage } else { page }
        }
        .task(id: entryID) {
            if journal.entry(entryID) == nil, let fresh = await journal.entry(byID: entryID) { read = fresh }
            guard !filled, let entry else { return }
            filled = true
            note = entry.content.note ?? ""
            tags = entry.content.triggers
        }
    }

    private var page: some View {
        FlowPage(
            "What was going on?", eyebrow: about, back: back, leave: leave,
            primary: FlowAction("Save", enabled: changed && left >= 0 && !saving) { Task { await save() } }
        ) {
            VStack(alignment: .leading, spacing: Space.xl) {
                VStack(alignment: .trailing, spacing: Space.xs) {
                    KitField("A note", text: $note).submitLabel(.done)
                    if left < 50 {
                        Text(left >= 0 ? "\(left) left" : "\(-left) too many").type(TypeScale.bodyS, left >= 0 ? .muted : .danger)
                    }
                }
                WordFlow(spacing: Space.xs) {
                    ForEach(choices, id: \.self) { tag in
                        let on = tags.contains(tag)
                        WordChip(tag, selected: on) { toggle(tag) }.disabled(!on && tags.count >= Self.maxTags)
                    }
                    WordChip("+ New", selected: false, says: "A tag of your own") { typing = true }
                        .disabled(tags.count >= Self.maxTags)
                }
                .changes(on: tags)
            }
        }
    }

    private var tagPage: some View {
        let tag = String(clean(typed).prefix(TextBound.trigger.limit))
        return FlowPage(
            "What was it?", back: { typing = false }, leave: leave,
            primary: FlowAction("Add", enabled: !tag.isEmpty) { add(tag) }
        ) {
            KitField("Work, a party, a long day", text: $typed).startsTyping()
                .submitLabel(.done)
                .onSubmit { if !tag.isEmpty { add(tag) } }
        }
    }

    /// "1 cup of Coffee, 09:12".
    private var about: String? {
        guard let entry, let habit = journal.habit(entry.viceID) else { return nil }
        return "\(habit.name), \(journal.amountWords(journal.amount(of: entry), of: habit)), \(journal.timeWords(entry.createdAt.date))"
    }

    /// The entry's own tags, the habit's most used, then its kind's usual ones.
    private var choices: [String] {
        guard let entry, let habit = journal.habit(entry.viceID) else { return tags }
        var counts: [String: Int] = [:]
        for e in journal.entries where e.viceID == habit.id && e.id != entryID {
            for tag in e.content.triggers { counts[tag, default: 0] += 1 }
        }
        let used = counts.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map(\.key)
        var list: [String] = []
        for tag in entry.content.triggers + used + Self.starters(habit.category) + tags
        where !list.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) {
            list.append(tag)
        }
        return list.enumerated().filter { $0.offset < Self.offered || tags.contains($0.element) }.map(\.element)
    }

    static func starters(_ category: HabitCategory) -> [String] {
        switch category {
        case .alcohol: ["With dinner", "Out with friends", "Stress", "Habit"]
        case .caffeine: ["Tired", "Work", "With food", "Habit"]
        case .nicotine, .cannabis: ["Stress", "After food", "With friends", "Habit"]
        case .food: ["Hungry", "Bored", "Stress", "Habit"]
        case .gambling, .other: ["Stress", "Bored", "With friends", "Habit"]
        }
    }

    /// One line, as the entry's note is stored.
    private func clean(_ text: String) -> String {
        text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func toggle(_ tag: String) {
        if let i = tags.firstIndex(of: tag) { tags.remove(at: i) } else { tags.append(tag) }
    }

    private func add(_ tag: String) {
        let known = choices.first { $0.caseInsensitiveCompare(tag) == .orderedSame } ?? tag
        if !tags.contains(known) { tags.append(known) }
        typed = ""
        typing = false
    }

    private func save() async {
        saving = true
        defer { saving = false }
        let was = entry?.content
        let input = EntrySetContext.Input(
            entryId: entryID, tags: tags == was?.triggers ? nil : tags, note: clean(note) == (was?.note ?? "") ? nil : clean(note))
        if await journal.run(EntrySetContext.self, input)?.outcome == .applied { done() }
    }
}
