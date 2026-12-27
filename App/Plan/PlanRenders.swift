import Actions
import Kit
import SwiftUI

enum PlanRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("training-place", seed: .switchBuild, prepare: sessionToday) { _ in Placed(.training) { Shell() } },
            RenderCase("training-place-neon", seed: .switchBuild, theme: .neon, time: 0.6, prepare: sessionToday) { _ in
                Placed(.training) { Shell() }
            },
            RenderCase("training-place-terminal", seed: .switchBuild, theme: .terminal, time: 0.6, prepare: sessionToday) { _ in
                Placed(.training) { Shell() }
            },
            RenderCase("training-figures", seed: .switchBuild) { _ in FigureSheet() },
            RenderCase("training-figures-neon", seed: .switchBuild, theme: .neon) { _ in FigureSheet() },
            RenderCase("training-figures-terminal", seed: .switchBuild, theme: .terminal) { _ in FigureSheet() },
            RenderCase("training-plan", seed: .switchBuild) { _ in PlanScreen() },
            RenderCase("training-today", seed: .switchBuild) { _ in Placed(.today) { Shell() } },
            RenderCase("training-session-page", seed: .switchBuild) { journal in
                if let ref = journal.scheduled(count: 7).compactMap(\.ref).first { PlannedSessionFlow(ref: ref) }
            },
            RenderCase("training-owed", seed: .switchBuild, prepare: ProgressRenders.seed) { journal in
                PlannedSessionFlow(ref: journal.owedFirst ?? "")
            },
            RenderCase("training-add-session", seed: .switchBuild) { _ in AddSessionFlow() },
            RenderCase("training-add-session-strength", seed: .switchBuild) { _ in
                AddSessionFlow().defaultScrollAnchor(.bottom)
            },
            // A move, then an added exercise.
            RenderCase("training-plan-changed-today", seed: .switchBuild, prepare: { journal in
                guard let ref = journal.scheduled(count: 7).compactMap(\.ref).first,
                    let lift = journal.addableStrength.first
                else { return }
                let to = journal.today.adding(days: 2).text
                await journal.run(SessionMove.self, .init(session: ref, to: to), confirmed: true)
                await journal.run(SessionAdd.self, .init(day: journal.today.adding(days: 3).text, activity: lift.id))
                journal.dismissOffer()
            }) { _ in ScrollToChanged() },
            RenderCase("training-need", seed: .switchBuild, prepare: sessionToday) { journal in
                if let need = journal.needs.needs.first(where: { $0.kind == .todaysSession }) {
                    TodaysSessionPage(need: need, done: {})
                }
            },
        ] + First.cases("training-rest", seed: .switchBuild) { _ in Placed(.training) { Shell() } }
            + First.cases("themed-training", seed: .switchBuild, prepare: ProgressRenders.seed) { _ in Placed(.training) { Shell() } }
            + First.cases("first-plan", seed: .switchBuild, prepare: ProgressRenders.seed) { _ in PlanScreen() }
    }
}

/// The next session brought to today, so Training opens on it.
@MainActor private func sessionToday(_ journal: JournalModel) async {
    guard let ref = journal.scheduled(count: 7).compactMap(\.ref).first else { return }
    await journal.run(SessionDoToday.self, .init(session: ref), confirmed: true)
    journal.dismissOffer()
}

/// The plan page scrolled to its foot, where "Changed today" sits.
private struct ScrollToChanged: View {
    var body: some View {
        PlanScreen().defaultScrollAnchor(.bottom)
    }
}

/// Every figure held at its telling pose, for checking the drawings by eye.
private struct FigureSheet: View {
    var body: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Space.xs), count: 5), spacing: Space.xs) {
                ForEach(Fig.figureDefs.keys.sorted(), id: \.self) { id in
                    VStack(spacing: 0) {
                        ExerciseFigure(figure: id, animate: false).frame(height: 64)
                        Text(id).type(TypeScale.label, .muted).lineLimit(1).minimumScaleFactor(0.5)
                    }
                }
            }
            .padding(Space.s)
        }
        .ground()
    }
}
