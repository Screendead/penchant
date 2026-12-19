import Actions
import CoachPhone
import Engine
import Foundation
import Kit
import Store
import SwiftUI

/// The coach's proposed weeks and blocks waiting for the person's tap, by id. They last as long as the app runs;
/// after that the card's link says the change is no longer waiting.
@MainActor enum PlanProposals {
    static var waiting: [String: ProposedAction] = [:]

    static func hold(_ action: ProposedAction) -> String {
        let id = UUID().uuidString
        waiting[id] = action
        return id
    }

    static func label(_ tool: String) -> String {
        switch tool {
        case PlanSetWeek.id.rawValue: "Look at the week"
        case PlanSetBlock.id.rawValue: "Look at the block"
        default: "Look at the change"
        }
    }
}

/// A week or a block the coach proposed, laid out as it would be, with Use it.
struct PlanProposalFlow: View {
    let id: String
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var busy = false

    var body: some View {
        let close = FlowAction("Close") { navigator.endFlow() }
        if let action = PlanProposals.waiting[id], let data = try? JSONEncoder().encode(action.input) {
            switch action.tool {
            case PlanSetWeek.id.rawValue:
                if let input = try? JSONDecoder().decode(PlanSetWeek.Input.self, from: data) {
                    week(input, close: close)
                }
            case PlanSetBlock.id.rawValue:
                if let input = try? JSONDecoder().decode(PlanSetBlock.Input.self, from: data) {
                    block(input, close: close)
                }
            case TrainingSetStartWeek.id.rawValue:
                if let input = try? JSONDecoder().decode(TrainingSetStartWeek.Input.self, from: data) {
                    FlowPage(
                        "Start afresh at programme week \(input.week)?", leave: close,
                        primary: use { await journal.run(TrainingSetStartWeek.self, input, via: .coach, confirmed: true) })
                }
            default:
                FlowPage("This change isn't waiting any more", leave: close)
            }
        } else {
            FlowPage("This change isn't waiting any more", leave: close)
        }
    }

    private func week(_ input: PlanSetWeek.Input, close: FlowAction) -> some View {
        let start = DayKey(parsing: input.weekStart)
        return FlowPage(
            start.map { "Week of \(journal.dayWords($0))" } ?? "A new week", leave: close,
            primary: use { await journal.run(PlanSetWeek.self, input, via: .coach, confirmed: true) }
        ) {
            VStack(spacing: 0) {
                ForEach(Array(input.sessions.enumerated()), id: \.offset) { _, p in
                    let spec = SessionSpec.read(p.session.value)
                    LinkRow(
                        spec?.title ?? "Session", lead: DayKey(parsing: p.day).map(journal.dayWords),
                        value: spec.map { "\(sessionMinutes($0)) min" }, chevron: false
                    ) {}
                    .disabled(true)
                }
                if input.sessions.isEmpty {
                    Text("No sessions").type(TypeScale.body, .muted).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func block(_ input: PlanSetBlock.Input, close: FlowAction) -> some View {
        FlowPage(
            input.goal, eyebrow: "\(input.weeks) weeks", leave: close,
            primary: use { await journal.run(PlanSetBlock.self, input, via: .coach, confirmed: true) }
        ) {
            VStack(spacing: 0) {
                ForEach(Array(input.phases.enumerated()), id: \.offset) { _, phase in
                    LinkRow(phase.name, value: phase.weeks == 1 ? "1 week" : "\(phase.weeks) weeks", chevron: false) {}
                        .disabled(true)
                }
                ForEach(Array((input.retests ?? []).enumerated()), id: \.offset) { _, test in
                    LinkRow(test.title, lead: DayKey(parsing: test.day).map(journal.dayWords), value: "Re-test", chevron: false) {}
                        .disabled(true)
                }
            }
        }
    }

    private func use(_ run: @escaping () async -> ActionReceipt?) -> FlowAction {
        FlowAction("Use it", enabled: !busy) {
            busy = true
            Task {
                let receipt = await run()
                busy = false
                if receipt?.outcome == .applied {
                    PlanProposals.waiting[id] = nil
                    navigator.endFlow()
                }
            }
        }
    }
}
