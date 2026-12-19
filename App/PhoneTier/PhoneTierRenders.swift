import Kit
import SwiftUI

enum PhoneTierRenders {
    @MainActor static var cases: [RenderCase] {
        [
            review("phone-review-zoe", "had 2 coffees this morning and like 3 cigs, plus maybe an hour on tiktok"),
            review("phone-review-earlier", "2 glasses of wine last night"),
            review("phone-review-pick", "2 coffees and a babycham"),
            review("phone-review-picked", "2 coffees and a babycham", picking: ("babycham", "Wine")),
            learned("phone-review-learned", "2 coffees and a babycham", picking: ("babycham", "Wine")),
            thread("phone-demo", "two coffees and a 7 for mood"),
            picked("phone-demo-picked", "two coffees and a 7 for mood", word: "content"),
            thread("phone-mood-middle", "mood 5"),
            thread("phone-mood-low", "a 3 for mood"),
            thread("phone-coffees", "had two coffees"),
            thread("phone-feeling", "feeling anxious, 3 cigs"),
            thread("phone-unknown", "plan dinners for the week"),
            thread("phone-setting", "check in with me twice a day"),
            thread("phone-reminders", "turn off all reminders"),
            thread("phone-guide", "how do I add a habit?"),
        ]
    }

    /// `picking`: the word and the name of the habit the person picks for it, already tapped.
    @MainActor static func review(_ name: String, _ said: String, picking: (String, String)? = nil) -> RenderCase {
        RenderCase(name) { journal in
            let settings = SettingsModel(uid: journal.uid, defaults: nil)
            let items = rows(said, picking: picking, journal: journal, settings: settings)
            Thread(said: said, blocks: []) {
                ReviewCard(
                    heard: said, items: items,
                    pick: { rows, word, id in
                        PhoneTier.repick(said, rows, word: word, habitID: id, journal: journal, settings: settings)
                    },
                    save: { _ in })
            }
        }
    }

    /// The thread after "Save ticked" on a card where the person picked a habit.
    @MainActor static func learned(_ name: String, _ said: String, picking: (String, String)) -> RenderCase {
        RenderCase(
            name,
            prepare: { journal in
                let settings = SettingsModel(uid: journal.uid, defaults: nil)
                let items = rows(said, picking: picking, journal: journal, settings: settings)
                answers[name] = await PhoneTier.save(items, spoken: false, journal: journal)
                journal.dismissOffer()
            }
        ) { _ in
            Thread(said: said, blocks: answers[name] ?? []) { EmptyView() }
        }
    }

    @MainActor static func rows(
        _ said: String, picking: (String, String)?, journal: JournalModel, settings: SettingsModel
    ) -> [ReviewItem] {
        let result = PhoneTier.parser(journal, settings).read(said, now: journal.clock())
        let items: [ReviewItem] =
            switch result.outcome {
            case .handled(let lines, _): PhoneTier.items(lines, result, hint: nil, journal: journal)
            case .notRoutine(let hint): PhoneTier.items(hint?.read ?? [], result, hint: hint, journal: journal)
            case .clarify: []
            }
        guard let (word, habitName) = picking, let habit = journal.habits.first(where: { $0.name == habitName }) else {
            return items
        }
        return PhoneTier.repick(said, items, word: word, habitID: habit.id, journal: journal, settings: settings)
    }

    /// The phone's real answer, run on the seeded journal before drawing.
    @MainActor static func thread(_ name: String, _ said: String) -> RenderCase {
        RenderCase(
            name,
            prepare: { journal in
                let context = PhoneTierContext(
                    journal: journal, settings: SettingsModel(uid: journal.uid, defaults: nil), navigator: Navigator())
                answers[name] = await PhoneTier().answer(said, spoken: false, context: context).blocks
            }
        ) { _ in
            Thread(said: said, blocks: answers[name] ?? []) { EmptyView() }
        }
    }

    /// The phone's answer with `word` already picked on its wheel.
    @MainActor static func picked(_ name: String, _ said: String, word: String) -> RenderCase {
        RenderCase(
            name,
            prepare: { journal in
                let context = PhoneTierContext(
                    journal: journal, settings: SettingsModel(uid: journal.uid, defaults: nil), navigator: Navigator())
                var blocks = await PhoneTier().answer(said, spoken: false, context: context).blocks
                if let i = blocks.firstIndex(where: { if case .moodWheel = $0.kind { true } else { false } }),
                    case .moodWheel(let n, let outOf) = blocks[i].kind, let w = MoodVocabulary.shared.word(word)
                {
                    let receipt = await PhoneTier.pickMood(w, said: n, outOf: outOf, spoken: false, journal: journal)
                    blocks.replaceSubrange(i...i, with: receipt)
                }
                answers[name] = blocks
            }
        ) { _ in
            Thread(said: said, blocks: answers[name] ?? []) { EmptyView() }
        }
    }

    @MainActor static var answers: [String: [CoachBlock]] = [:]

    struct Thread<Extra: View>: View {
        let said: String
        let blocks: [CoachBlock]
        @ViewBuilder let extra: () -> Extra
        @Environment(\.look) private var look

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.m) {
                    HStack {
                        Spacer(minLength: Space.xxl)
                        Text(said).type(TypeScale.body)
                            .padding(.horizontal, Space.l).padding(.vertical, Space.s)
                            .background(look.palette.surface2.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.tile)))
                    }
                    ForEach(blocks) { block in
                        if case .review(let heard, let items) = block.kind {
                            ReviewCard(heard: heard, items: items) { _ in }
                        } else {
                            BlockView(block: block)
                        }
                    }
                    extra()
                }
                .padding(Space.l)
            }
            .background(look.palette.bg.color)
        }
    }
}
