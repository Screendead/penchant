import Actions
import Kit
import Store
import SwiftUI

/// The optional page after a log: one-tap answers that amend the entry.
struct WhatWasGoingOn: View {
    let entryID: String
    let page: Int
    let pages: Int
    let back: (() -> Void)?
    let done: () -> Void
    @State private var typing: Bool
    @State private var typed = ""
    @State private var saving = false
    /// The entry as read by id: one before the live window is not in `journal.entries`.
    @State private var read: Entry?
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    static let answers = 4
    static let nothing = "Nothing to add"

    /// `typing` opens on the page for an answer of the person's own, for renders. `opened` is the entry as the flow
    /// holds it, shown until the read by id answers.
    init(
        entryID: String, opened: Entry? = nil, page: Int = 1, of pages: Int = 2, back: (() -> Void)? = nil,
        typing: Bool = false, done: @escaping () -> Void
    ) {
        self.entryID = entryID
        _read = State(initialValue: opened?.id == entryID ? opened : nil)
        self.page = page
        self.pages = pages
        self.back = back
        self.done = done
        _typing = State(initialValue: typing)
    }

    private var entry: Entry? { journal.entry(entryID) ?? read }

    var body: some View {
        ZStack {
            if typing {
                FlowPage(
                    "What was it?", page: page, of: pages, back: { typing = false },
                    leave: FlowAction("Close", action: done),
                    primary: FlowAction("Save", enabled: !clean(typed).isEmpty && !saving) {
                        Task { await answer(clean(typed)) }
                    }
                ) {
                    KitField("Work, a party, a long day", text: $typed)
                        .submitLabel(.done)
                        .onSubmit { if !clean(typed).isEmpty { Task { await answer(clean(typed)) } } }
                }
                .transition(look.transition(.move(edge: .trailing)))
            } else {
                FlowPage(
                    "What was going on?", page: page, of: pages, back: back,
                    leave: FlowAction("Close", action: done),
                    secondary: FlowAction("Something else") { typing = true }
                ) {
                    VStack(spacing: ChoiceRow.gap) {
                        ForEach(choices, id: \.self) { tag in
                            ChoiceRow(tag, selected: current.contains(tag) ? true : nil) {
                                Task { await answer(tag) }
                            }
                            .disabled(saving)
                        }
                        ChoiceRow(Self.nothing, quiet: true) { Task { await answer(nil) } }.disabled(saving)
                    }
                }
                .transition(look.transition(.move(edge: .leading)))
            }
        }
        .changes(on: typing)
        .task(id: entryID) {
            guard journal.entry(entryID) == nil, let fresh = await journal.entry(byID: entryID) else { return }
            read = fresh
        }
    }

    private var current: [String] { entry?.content.triggers ?? [] }

    /// The habit's most used tags, then its kind's usual ones, then whatever the entry already carries.
    private var choices: [String] {
        guard let entry, let habit = journal.habit(entry.viceID) else { return [] }
        var counts: [String: Int] = [:]
        for e in journal.entries where e.viceID == habit.id && e.id != entryID {
            for tag in e.content.triggers { counts[tag, default: 0] += 1 }
        }
        let used = counts.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map(\.key)
        var list: [String] = []
        for tag in current + used + Self.starters(habit.category)
        where !list.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) {
            list.append(tag)
        }
        return Array(list.prefix(max(Self.answers, current.count)))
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

    private func clean(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
    }

    /// Nil is "Nothing to add": an entry with no tags already says that, so nothing is written and the log's own
    /// Undo stays on the bar.
    private func answer(_ tag: String?) async {
        let tags = tag.map { [$0] } ?? []
        if tags == current { return done() }
        saving = true
        defer { saving = false }
        let receipt = await journal.run(EntrySetContext.self, .init(entryId: entryID, tags: tags))
        if receipt?.outcome == .applied { done() }
    }
}
