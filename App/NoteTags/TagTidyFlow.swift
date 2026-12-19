import Actions
import CoachPhone
import Engine
import Kit
import Store
import SwiftUI

// Owner 7. Tidying the person's own tags: every label shown before anything is sent, one suggestion a page, and
// the last page's primary as the flow's only write.

/// Labels into one of them, or labels onto a tag in the tree.
struct TidySuggestion: Equatable, Sendable {
    var from: [String]
    var into: String
}

/// An own-words label and how many entries and day notes carry it.
struct LabelUse: Equatable, Sendable {
    var label: String
    var uses: Int
}

@MainActor enum TagTidyWork {
    /// Own-words labels on unlocked entries and day notes that may be sent, most used first.
    static func labels(_ journal: JournalModel, entries: [Entry]) -> [LabelUse] {
        var uses: [String: Int] = [:]
        let triggers = entries.filter { !$0.locked }.map(\.content.triggers)
            + journal.dayNotes.filter { !$0.locked }.map(\.triggers)
        for set in triggers {
            for label in Set(set) where TriggerTree.isFreeText(label) && NoteChecks.sendableLabel(label) {
                uses[label, default: 0] += 1
            }
        }
        return uses.map { LabelUse(label: $0.key, uses: $0.value) }
            .sorted { $0.uses != $1.uses ? $0.uses > $1.uses : $0.label < $1.label }
            .prefix(NoteChecks.maxLabels).map { $0 }
    }

    /// `triggers` with each accepted label replaced, order kept, each once.
    static func tidied(_ triggers: [String], _ accepted: [TidySuggestion]) -> [String] {
        var map: [String: String] = [:]
        for suggestion in accepted { for label in suggestion.from { map[label] = suggestion.into } }
        var out: [String] = []
        for trigger in triggers {
            let now = map[trigger] ?? trigger
            if !out.contains(now) { out.append(now) }
        }
        return out
    }

    struct Changes {
        var entries: [Entry] = []
        var notes: [DayNote] = []
    }

    static func changes(_ journal: JournalModel, entries: [Entry], _ accepted: [TidySuggestion]) -> Changes {
        Changes(
            entries: entries.filter { !$0.locked && tidied($0.content.triggers, accepted) != $0.content.triggers },
            notes: journal.dayNotes.filter { !$0.locked && tidied($0.triggers, accepted) != $0.triggers })
    }

    /// Rewrites every changed entry and day note through their actions. Returns how many were saved.
    static func apply(_ journal: JournalModel, _ accepted: [TidySuggestion]) async -> Int {
        let changes = changes(journal, entries: await journal.allEntries(), accepted)
        var saved = 0
        for entry in changes.entries {
            let receipt = await journal.run(
                EntrySetContext.self, .init(entryId: entry.id, tags: tidied(entry.content.triggers, accepted)), via: .coach)
            if receipt?.outcome == .applied { saved += 1 }
        }
        for note in changes.notes {
            let receipt = await journal.run(
                DayNoteSet.self, .init(day: note.day, text: note.text, tags: tidied(note.triggers, accepted)), via: .coach)
            if receipt?.outcome == .applied { saved += 1 }
        }
        return saved
    }

    /// "Stress", or the label itself for an own-words one.
    static func words(_ label: String) -> String { TriggerTree.labels(label)?.last ?? label }
}

struct TagTidyFlow: View {
    enum Stage: Equatable {
        case labels
        case sending
        case gate(Gate)
        case failed
        case suggestion(Int)
        case apply
        case none
    }

    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings
    @Environment(CoachCenter.self) private var coach
    @State private var stage: Stage
    @State private var labels: [LabelUse]?
    @State private var suggestions: [TidySuggestion]
    @State private var accepted: Set<Int>
    @State private var applying = false
    /// The whole journal once read; the live window until then.
    @State private var entries: [Entry]?

    init(
        stage: Stage = .labels, labels: [LabelUse]? = nil, suggestions: [TidySuggestion] = [], accepted: Set<Int> = []
    ) {
        _stage = State(initialValue: stage)
        _labels = State(initialValue: labels)
        _suggestions = State(initialValue: suggestions)
        _accepted = State(initialValue: accepted)
    }

    private var close: FlowAction { FlowAction("Close") { navigator.endFlow() } }
    private var shown: [LabelUse] { labels ?? TagTidyWork.labels(journal, entries: allEntries) }
    private var allEntries: [Entry] { entries ?? journal.entries }

    var body: some View {
        page.task { if entries == nil { entries = await journal.allEntries() } }
    }

    @ViewBuilder private var page: some View {
        switch stage {
        case .labels: labelsPage
        case .sending:
            FlowPage("Reading your tags", leave: close) {
                ProgressView().frame(maxWidth: .infinity, alignment: .leading)
            }
        case .gate(let gate): gatePage(gate)
        case .failed:
            FlowPage("That didn't go through", leave: close, primary: FlowAction("Try again") { send() })
        case .none:
            FlowPage("Your tags are already tidy", leave: close)
        case .suggestion(let i): suggestionPage(i)
        case .apply: applyPage
        }
    }

    @ViewBuilder private var labelsPage: some View {
        let shown = shown
        if shown.count < 2 {
            FlowPage("No tags of your own to merge", leave: close)
        } else {
            FlowPage(
                "Merge tags that mean the same?", leave: close,
                primary: FlowAction("Send \(shown.count) tags to Claude") { send() }
            ) {
                LabelList(uses: shown)
            }
        }
    }

    @ViewBuilder private func gatePage(_ gate: Gate) -> some View {
        switch gate {
        case .consent, .area:
            FlowPage(
                "That needs your notes", leave: close,
                primary: FlowAction("Allow notes") {
                    coach.consent.allow([.notes])
                    send()
                })
        case .verify:
            FlowPage("Verify your email first", leave: close)
        case .offline:
            FlowPage("No connection", leave: close, primary: FlowAction("Try again") { send() })
        case .spent(let returns):
            FlowPage(returns.map { "Claude is back at \(journal.timeWords($0))" } ?? "Claude is done for today", leave: close)
        case .open:
            FlowPage("That didn't go through", leave: close, primary: FlowAction("Try again") { send() })
        }
    }

    @ViewBuilder private func suggestionPage(_ i: Int) -> some View {
        let suggestion = suggestions[i]
        let uses = Dictionary(shown.map { ($0.label, $0.uses) }, uniquingKeysWith: { a, _ in a })
        FlowPage(
            "Make these \u{201C}\(TagTidyWork.words(suggestion.into))\u{201D}?", page: i, of: suggestions.count + 1,
            back: i == 0 ? nil : { stage = .suggestion(i - 1) }, leave: close,
            primary: FlowAction("Merge") {
                accepted.insert(i)
                advance(from: i)
            },
            secondary: FlowAction("Skip") {
                accepted.remove(i)
                advance(from: i)
            }
        ) {
            LabelList(uses: suggestion.from.map { LabelUse(label: $0, uses: uses[$0] ?? 0) })
        }
    }

    @ViewBuilder private var applyPage: some View {
        let chosen = accepted.sorted().map { suggestions[$0] }
        let changes = TagTidyWork.changes(journal, entries: allEntries, chosen)
        let title: String = {
            let parts = [
                changes.entries.isEmpty ? nil : changes.entries.count == 1 ? "1 entry" : "\(changes.entries.count) entries",
                changes.notes.isEmpty ? nil : changes.notes.count == 1 ? "1 day note" : "\(changes.notes.count) day notes",
            ].compactMap { $0 }
            return parts.isEmpty ? "Nothing changes" : "Change \(parts.joined(separator: " and "))?"
        }()
        FlowPage(
            title, page: suggestions.count, of: suggestions.count + 1,
            back: { stage = .suggestion(suggestions.count - 1) }, leave: close,
            primary: parts(changes) == 0
                ? nil
                : FlowAction(applying ? "Changing" : "Change them", enabled: !applying) {
                    applying = true
                    Task {
                        _ = await TagTidyWork.apply(journal, chosen)
                        applying = false
                        navigator.endFlow()
                    }
                }
        ) {
            VStack(alignment: .leading, spacing: Space.s) {
                ForEach(Array(chosen.enumerated()), id: \.offset) { _, suggestion in
                    Text(suggestion.from.joined(separator: ", ") + " \u{2192} " + TagTidyWork.words(suggestion.into))
                        .type(TypeScale.bodyL)
                }
            }
        }
    }

    private func parts(_ changes: TagTidyWork.Changes) -> Int { changes.entries.count + changes.notes.count }

    private func advance(from i: Int) {
        if i + 1 < suggestions.count {
            stage = .suggestion(i + 1)
        } else {
            stage = accepted.isEmpty ? .none : .apply
        }
    }

    private func send() {
        let sent = shown.map(\.label)
        stage = .sending
        Task {
            let context = PhoneTierContext(journal: journal, settings: settings, navigator: navigator)
            let (gate, outcome) = await BackgroundTurn.run(
                TagTidy(labels: sent), ability: .tags, trigger: .tidyTags, coach: coach, context: context)
            guard gate == .open else { return stage = .gate(gate) }
            guard let outcome, outcome.reason == .ok else { return stage = .failed }
            suggestions = NoteChecks.tidy(outcome.reply?.actions ?? [], sent: sent)
            accepted = []
            stage = suggestions.isEmpty ? .none : .suggestion(0)
        }
    }
}

/// Labels with how often each is used, as a plain list.
private struct LabelList: View {
    let uses: [LabelUse]
    static let shown = 12

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            ForEach(uses.prefix(Self.shown), id: \.label) { use in
                HStack(alignment: .firstTextBaseline) {
                    Text(use.label).type(TypeScale.bodyL)
                    Spacer(minLength: Space.m)
                    Text("\(use.uses)").type(TypeScale.monoM, .muted)
                }
                .accessibilityElement(children: .combine)
            }
            if uses.count > Self.shown {
                Text("and \(uses.count - Self.shown) more").type(TypeScale.body, .muted)
            }
        }
    }
}
