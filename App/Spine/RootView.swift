import Kit
import SwiftUI

/// The window: one screen per session phase. Needs `AppModel` and its `Navigator` in the environment.
struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    var body: some View {
        @Bindable var navigator = navigator
        Group {
            switch app.phase {
            case .starting: look.palette.bg.color.ignoresSafeArea()
            case .signedOut: SignInScreen()
            case .waitingForKey: KeyWaitScreen()
            case .needsRecoveryKey(let otherKeyHere): RecoveryKeyScreen(otherKeyHere: otherKeyHere)
            case .secondAccount: SecondAccountScreen()
            case .firstRun:
                if let journal = app.journal { FirstRunFlow().undoHost().environment(journal) }
            case .ready:
                if let journal = app.journal { Shell().environment(journal) }
            }
        }
        .changes(on: app.phase)
        // Here, not in the shell, so first run can open a flow too.
        .fullScreenCover(item: $navigator.flow) { flow in
            if let journal = app.journal {
                flow.page.undoHost().environment(journal).environment(navigator).environment(app).themed(look.theme)
            }
        }
    }
}

/// Today, the pages pushed inside it and the bar under them; a flow covers all of it.
struct Shell: View {
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        @Bindable var navigator = navigator
        NavigationStack(path: $navigator.path) {
            TodayScreen()
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: Route.self) { route in
                    route.page.toolbar(.hidden, for: .navigationBar)
                }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: Space.xs) {
                UndoSlot()
                AppBar()
            }
        }
    }
}

/// M1's bar: Today, and the Log button.
struct AppBar: View {
    @Environment(AppModel.self) private var app
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        HStack {
            Button { app.home() } label: {
                Text("Today").type(TypeScale.label).frame(minWidth: Sizes.hitTarget, minHeight: Sizes.hitTarget)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isSelected)
            .accessibilityIdentifier("bar.today")
            Spacer()
            LogButton { navigator.start(.log(day: journal.day)) }
        }
        .padding(.horizontal, Space.xl)
        .padding(.top, Space.xs)
        .padding(.bottom, Space.xxs)
        .background(look.palette.bg.color.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { look.palette.line.color.frame(height: 1) }
    }
}

/// The one Undo bar, wherever the journal has something to say.
struct UndoSlot: View {
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        ZStack {
            if let offer = journal.offer {
                UndoBar(offer.words, undo: offer.token == nil ? nil : { Task { await journal.takeBack() } })
                    .padding(.horizontal, Space.gutter)
                    .transition(look.transition(.move(edge: .bottom).combined(with: .opacity)))
                    .id(offer.id)
            }
        }
        .changes(on: journal.offer, Curves.enter, milliseconds: Durations.bannerDrop)
        .haptic(.log, trigger: journal.flash)
        .haptic(.undo, trigger: journal.undone)
        .haptic(.error, trigger: journal.refusals)
    }
}

extension View {
    /// Shows the Undo bar at the foot of a full-window screen. The shell and every flow already have it.
    func undoHost() -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) { UndoSlot().padding(.bottom, Space.xs) }
    }
}

extension Route {
    @MainActor @ViewBuilder var page: some View {
        switch self {
        case .habit(let id): HabitScreen(habitID: id)
        case .settings: SettingsScreen()
        }
    }
}

extension FlowRoute {
    @MainActor @ViewBuilder var page: some View {
        switch self {
        case .log(let day): LogChooser(day: day)
        case .logHabit(let id, let day): LogHabitFlow(habitID: id, day: day)
        case .entryEdit(let id): EntryEditFlow(entryID: id)
        case .habitNew: HabitEditFlow(habitID: nil)
        case .habitEdit(let id): HabitEditFlow(habitID: id)
        case .habitLine(let id): HabitLineFlow(habitID: id)
        }
    }
}

/// A screen not built yet: its name, and a way out where it covers the window.
struct Stub: View {
    let name: String
    var close: (() -> Void)?

    var body: some View {
        FlowPage(name, centered: true, leave: close.map { FlowAction("Close", action: $0) })
    }
}
