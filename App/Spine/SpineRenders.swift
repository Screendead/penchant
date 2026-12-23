import Actions
import CoachPhone
import Kit
import SwiftUI

/// The shared pieces drawn on their own: the shell after a +1, the day line, and a flow page with every part.
enum SpineRenders {
    /// Food chosen for the bar, with no Undo bar over it.
    @MainActor static func chooseFood(_ journal: JournalModel) async {
        _ = try? await journal.runner.run(
            AreasSet.self, .init(area: .food, on: true), ctx: journal.context(via: .sheet), confirmed: true)
    }

    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("spine-undo-bar", prepare: { journal in
                if let coffee = journal.activeHabits.first { await journal.logOne(coffee) }
            }) { _ in Placed(.today) { RootView() } },
            // The conversation open over Today.
            RenderCase("spine-shell-coach") { _ in Coached { RootView() } },
            RenderCase("spine-shell-today") { _ in Placed(.today) { RootView() } },
            RenderCase("spine-shell-food", prepare: chooseFood) { _ in Placed(.today) { RootView() } },
            // The engine's list for the needs-due seed: what the walk-through opens with.
            RenderCase("spine-needs", seed: .needsDue) { journal in
                FlowPage(
                    journal.needs.cover ?? "Needs",
                    content: {
                        VStack(alignment: .leading, spacing: Space.s) {
                            ForEach(journal.walkThrough) { need in
                                Text("\(need.kind.rawValue): \(need.title)").type(TypeScale.body)
                            }
                        }
                    })
            },
            // The day line Today reads, alone, at the preview clock.
            RenderCase("spine-day-line") { journal in
                FlowPage("Day line", content: { Text(journal.dayLine).type(TypeScale.body) })
            },
            RenderCase("spine-flow-page") { _ in flowPage },
            // A message kept for the allowance, under the spent card that kept it.
            RenderCase("spine-kept") { journal in
                Threaded(
                    [
                        .person(
                            "why are my Thursdays so heavy?", waitingSince: journal.clock(),
                            keptUntil: journal.clock().addingTimeInterval(5 * 3600)),
                        .coach(.gate(.spent(returns: journal.clock().addingTimeInterval(5 * 3600), messageID: ""))),
                    ], band: AllowanceBand(.spent, returnsAt: journal.clock().addingTimeInterval(5 * 3600))
                ) { CoachShell() }
            },
            // Today's Need slot with a put-off walk-through, in each theme.
            RenderCase("spine-today-need", seed: .needsDue) { _ in Placed(.today) { RootView() } },
            RenderCase("spine-today-need-terminal", seed: .needsDue, theme: .terminal, time: 2.3) { _ in
                Placed(.today) { RootView() }
            },
            RenderCase("spine-today-need-neon", seed: .needsDue, theme: .neon, time: 2.3) { _ in
                Placed(.today) { RootView() }
            },
            // Halfway through a place switch.
            RenderCase("spine-place-switch-terminal", theme: .terminal, time: 2.3) { _ in
                Placed(.today) { RootView() }.skinTransitionFrame(.placeSwitched, progress: 0.5)
            },
            RenderCase("spine-place-switch-neon", theme: .neon, time: 2.3) { _ in
                Placed(.today) { RootView() }.skinTransitionFrame(.placeSwitched, progress: 0.5)
            },
            // The shared veil on a flat grey: its old strengths, then Neon's.
            RenderCase("spine-veil-default") { _ in veilProbe(ThemeVeil(t: 0)) },
            RenderCase("spine-veil-neon-strengths") { _ in
                veilProbe(ThemeVeil(t: 0, lines: 0.07, vignetteStart: 0.55, vignetteAlpha: 0.35))
            },
        ]
    }

    @MainActor static func veilProbe(_ veil: ThemeVeil) -> some View {
        Color(white: 0.6).overlay { veil }.ignoresSafeArea()
    }

    /// A flow page holding every shared control, for each theme's renders.
    @MainActor static var flowPage: some View {
        FlowPage(
            "How much wine?", page: 1, of: 3, back: {}, leave: FlowAction("Close") {},
            primary: FlowAction("Log 2 glasses") {}, secondary: FlowAction("Change the time") {}
        ) {
            VStack(spacing: ChoiceRow.gap) {
                AmountStepper(value: .constant(2), unit: "glasses")
                ChoiceRow("Coffee", habitSlot: 0) {}
                ChoiceRow("Habits", selected: true) {}
                KitField("Email", text: .constant(""))
                Chip("2 today")
                UndoBar("Logged 1 coffee.", undo: {})
            }
        }
    }
}

/// Shows `content` with the bar on `place`, for renders of the shell.
struct Placed<Content: View>: View {
    let place: Place
    let content: Content
    @Environment(Navigator.self) private var navigator

    init(_ place: Place, @ViewBuilder content: () -> Content) {
        self.place = place
        self.content = content()
    }

    var body: some View { content.onAppear { navigator.show(place) } }
}

/// Shows `content` with the conversation already open over it, for renders of the thread.
struct Coached<Content: View>: View {
    let content: Content
    @Environment(Navigator.self) private var navigator

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        content.onAppear {
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { navigator.openCoach() }
        }
    }
}

/// The shell with the conversation open: what a render of a thread draws.
struct CoachShell: View {
    var body: some View { Coached { Shell() } }
}
