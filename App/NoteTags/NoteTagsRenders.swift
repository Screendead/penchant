import Actions
import CoachPhone
import Store
import SwiftUI

enum NoteTagsRenders {
    static let note = "Long day at work, skipped lunch. Wine with dinner to switch off."

    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("notetags-follow-up") { journal in
                let target = NoteTarget(entryID: "render-note", day: journal.today, text: note)
                NoteSuggestions.shared.offer(
                    [CheckedTag(path: "feeling/stressed", quote: "Long day at work"), CheckedTag(path: "body/tired", quote: "Long day")],
                    for: target)
                let quoted = NoteRef(day: journal.today, entryID: "render-note", quote: "switch off")
                return Threaded([
                    .claude(
                        "",
                        blocks: [
                            .note(target.ref), .question(FollowUp(note: quoted, question: "Switch off from what?", answer: nil)),
                        ], read: ReadLine(areas: [.notes], counts: [ReadCount(.notes, "1 note")])),
                ]) { CoachShell() }
            },
            RenderCase("notetags-answered") { journal in
                let target = NoteTarget(entryID: "render-answered", day: journal.today, text: note)
                NoteSuggestions.shared.offer([CheckedTag(path: "feeling/stressed", quote: "Long day at work")], for: target)
                NoteSuggestions.shared.markSaved(target.ref)
                let quoted = NoteRef(day: journal.today, entryID: "render-answered", quote: "switch off")
                return Threaded([
                    .claude(
                        "",
                        blocks: [
                            .note(target.ref),
                            .question(FollowUp(note: quoted, question: "Switch off from what?", answer: "The deadline on Friday")),
                        ], read: ReadLine(areas: [.notes], counts: [ReadCount(.notes, "1 note")])),
                ]) { CoachShell() }
            },
            // The whole path: the gates, the scripted transport's `notes` reply, the phone's checks.
            RenderCase("notetags-read") { journal in
                ReadNote(target: NoteTarget(entryID: nil, day: journal.today, text: "A long day, then drinks with the team."))
            },
            RenderCase("notetags-older") { _ in SettingsPage(title: "Privacy") { OlderNotesRow() } },
            RenderCase("notetags-tidy", prepare: seedLabels) { _ in TagTidyFlow() },
            RenderCase("notetags-tidy-merge", prepare: seedLabels) { _ in
                TagTidyFlow(stage: .suggestion(0), suggestions: suggestions)
            },
            RenderCase("notetags-tidy-apply", prepare: seedLabels) { _ in
                TagTidyFlow(stage: .apply, suggestions: suggestions, accepted: [0, 1])
            },
        ]
    }

    static let suggestions = [
        TidySuggestion(from: ["stressed out", "work stress"], into: "feeling/stressed"),
        TidySuggestion(from: ["knackered"], into: "body/tired"),
    ]

    /// Made-up own-words tags on a handful of entries.
    @MainActor static func seedLabels(_ journal: JournalModel) async {
        guard let habit = journal.habits.first else { return }
        let tags: [[String]] = [
            ["stressed out"], ["stressed out", "late night"], ["work stress"], ["knackered"], ["knackered", "late night"],
            ["after the gym"], ["late night"], ["sunday reset"],
        ]
        for (i, set) in tags.enumerated() {
            let at = journal.clock().addingTimeInterval(-Double(i + 1) * 26 * 3600)
            _ = try? await journal.runner.run(
                EntryLog.self, .init(habitId: habit.id, quantity: 1, at: at, tags: set), ctx: journal.context(via: .sheet),
                confirmed: true)
        }
    }
}

/// Reads one note through the real path once the conversation is on screen.
private struct ReadNote: View {
    let target: NoteTarget
    @Environment(ConversationModel.self) private var conversation
    @Environment(CoachCenter.self) private var coach
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings
    @Environment(Navigator.self) private var navigator

    var body: some View {
        CoachShell().task {
            guard conversation.messages.isEmpty else { return }
            coach.consent.enable()
            await NoteReading.read(
                target, coach: coach, conversation: conversation,
                context: PhoneTierContext(journal: journal, settings: settings, navigator: navigator))
        }
    }
}
