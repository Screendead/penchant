import CoachPhone
import Engine
import Store
import SwiftUI

/// The train variant's replies as the conversation draws them, from the switch seed (a training profile).
enum CoachTrainingRenders {
    static let read = ReadLine(
        areas: [.training], counts: [ReadCount(.training, "14 planned sessions"), ReadCount(.training, "3 sessions")])

    static var monday: DayKey {
        let today = PreviewJournal.today
        return today.adding(days: 1 - DayModel(timeZone: PreviewJournal.timeZone).weekday(today))
    }

    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("coach-train-week", seed: .switchBuild) { _ in
                TrainReplied(
                    "I can only train three days this week",
                    Reply(
                        text: "Three days it is: Monday, Wednesday and Saturday, with the long walk on Saturday.",
                        blocks: [
                            WireBlock(
                                type: "planPreview", id: "b1", alt: "This week's plan",
                                fields: .object(["weekStart": .string(monday.text)]))
                        ]),
                    done: [.applied(words: "This week rewritten", undo: "undo-week", week: monday)]
                ) { CoachShell() }
            },
            RenderCase("coach-train-confirm", seed: .switchBuild) { _ in
                TrainReplied(
                    "move tomorrow's session to Friday",
                    Reply(text: "Friday works. Tomorrow is free."),
                    done: [.confirm(week: nil, ref: "\(PreviewJournal.today.adding(days: 1).text)/1")]
                ) { CoachShell() }
            },
            RenderCase("coach-train-progress", seed: .switchBuild) { _ in
                TrainReplied(
                    "how am I doing?",
                    Reply(
                        text: "Four weeks without a miss.",
                        blocks: [WireBlock(type: "progress", id: "b1", alt: "Your progress", fields: .object([:]))]),
                    done: []
                ) { CoachShell() }
            },
            RenderCase("coach-train-refused", seed: .switchBuild) { _ in
                TrainReplied(
                    "skip today",
                    Reply(text: ""),
                    done: [.refused("That isn't something Penchant can do yet.")]
                ) { CoachShell() }
            },
        ]
    }
}

private struct TrainReplied<Content: View>: View {
    let words: String
    let reply: Reply
    let done: [TrainingCoach.ProposedOutcome]
    let content: Content
    @Environment(ConversationModel.self) private var conversation
    @Environment(CoachCenter.self) private var coach
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings

    init(_ words: String, _ reply: Reply, done: [TrainingCoach.ProposedOutcome], @ViewBuilder content: () -> Content) {
        self.words = words
        self.reply = reply
        self.done = done
        self.content = content()
    }

    var body: some View {
        content.onAppear {
            guard conversation.messages.isEmpty else { return }
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) {
                coach.consent.enable()
                let asked = conversation.append(.person, [CoachBlock(.text(words))])
                let blocks = TrainingCoach.blocks(
                    reply, done: done, messageID: asked, journal: journal, settings: settings)
                conversation.append(
                    .coach, blocks, answeredBy: .claude(.talk), read: CoachTrainingRenders.read, answers: asked)
            }
        }
    }
}
