import Kit
import SwiftUI

enum PhoneTierRenders {
    @MainActor static var cases: [RenderCase] {
        [
            review("phone-review-zoe", "had 2 coffees this morning and like 3 cigs, plus maybe an hour on tiktok"),
            review("phone-review-earlier", "2 glasses of wine last night"),
            thread("phone-demo", "two coffees and a 7 for mood"),
            thread("phone-coffees", "had two coffees"),
            thread("phone-feeling", "feeling anxious, 3 cigs"),
            thread("phone-unknown", "plan dinners for the week"),
            thread("phone-setting", "check in with me twice a day"),
            thread("phone-reminders", "turn off all reminders"),
            thread("phone-guide", "how do I add a habit?"),
        ]
    }

    @MainActor static func review(_ name: String, _ said: String) -> RenderCase {
        RenderCase(name) { journal in
            let settings = SettingsModel(uid: journal.uid, defaults: nil)
            let result = PhoneTier.parser(journal, settings).read(said, now: journal.clock())
            let items: [ReviewItem] =
                switch result.outcome {
                case .handled(let lines, _): PhoneTier.items(lines, result, hint: nil, journal: journal)
                case .notRoutine(let hint): PhoneTier.items(hint?.read ?? [], result, hint: hint, journal: journal)
                case .clarify: []
                }
            Thread(said: said, blocks: []) { ReviewCard(heard: said, items: items) { _ in } }
        }
    }

    /// The phone's real answer, run on the seeded journal before drawing.
    @MainActor static func thread(_ name: String, _ said: String) -> RenderCase {
        RenderCase(
            name,
            prepare: { journal in
                let context = PhoneTierContext(
                    journal: journal, settings: SettingsModel(uid: journal.uid, defaults: nil), navigator: Navigator())
                answers[name] = await PhoneTier().answer(said, spoken: false, context: context)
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
