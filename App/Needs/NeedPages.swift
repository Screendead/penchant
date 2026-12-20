import Actions
import Engine
import Kit
import Store
import SwiftUI
#if canImport(UIKit)
    import UIKit
    import UniformTypeIdentifiers
#endif

// The Need pages this owner draws. Each ends by calling `done`; check-in and "Still there?" pages are their own
// owners' flows.

/// "Anything to add to yesterday?": a +1 row per habit in `need.subjects`, dated yesterday, and "Nothing to add"
/// (`DayMarkClean`). After a +1 the page ends with Done, since "nothing" would then be refused.
struct YesterdaysGapsPage: View {
    let need: Need
    let done: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(\.walkThroughStep) private var step
    @State private var added = 0

    /// The engine's yesterday: the late day before now's, so 00:30 still belongs to the evening before.
    private var yesterday: DayKey { journal.days.lateDay(of: journal.clock()).adding(days: -1) }

    var body: some View {
        FlowPage(
            need.title, eyebrow: journal.longDayWords(yesterday), page: step?.page ?? 0, of: step?.pages ?? 1,
            back: step?.back, leave: WalkThroughStep.leave(step, done: done),
            primary: added > 0 ? FlowAction("Done", action: done) : nil, secondary: step?.more
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(need.subjects.compactMap(journal.habit), id: \.id) { habit in
                    ChoiceRow("+1 \(habit.name)", habitSlot: journal.slot(of: habit.id)) {
                        Task { await log(habit) }
                    }
                }
                if added == 0 {
                    ChoiceRow("Nothing to add", quiet: true) { Task { await markClean() } }
                }
            }
        }
    }

    private func log(_ habit: Habit) async {
        let receipt = await journal.run(
            EntryLog.self, .init(habitId: habit.id, quantity: 1, at: journal.defaultTime(on: yesterday)))
        if receipt?.outcome == .applied { added += 1 }
    }

    private func markClean() async {
        let receipt = await journal.run(DayMarkClean.self, .init(day: yesterday.text, habitIds: need.subjects))
        if receipt?.outcome == .applied { done() }
    }
}

/// Changes the server refused, each with its words and Dismiss. "Fix" waits for the places that fix them.
struct RefusedChangesPage: View {
    let need: Need
    let done: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(\.accountFeed) private var account
    @Environment(\.walkThroughStep) private var step
    @Environment(\.look) private var look

    var body: some View {
        let changes = account?.refused ?? []
        FlowPage(
            need.title, eyebrow: since(changes.map(\.seenAt).min()), page: step?.page ?? 0, of: step?.pages ?? 1,
            back: step?.back, leave: WalkThroughStep.leave(step, done: done),
            primary: FlowAction(changes.count > 1 ? "Dismiss all" : "Dismiss") {
                Task {
                    for change in changes { await account?.dismiss(change) }
                    done()
                }
            },
            secondary: step?.more
        ) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(changes) { change in
                    AdaptiveRow(spacing: Space.s) {
                        Text(change.words).type(TypeScale.bodyL).frame(maxWidth: .infinity, alignment: .leading)
                        if changes.count > 1 {
                            QuietButton("Dismiss") { Task { await account?.dismiss(change) } }
                        }
                    }
                    .padding(.vertical, Space.s)
                    .overlay(alignment: .bottom) { look.palette.line.color.frame(height: 1) }
                }
            }
        }
        .onChange(of: changes.isEmpty) { _, empty in if empty && account?.refusedKnown == true { done() } }
    }

    /// "Since 14:20" today, else "Since Wed 9 Dec".
    private func since(_ oldest: Date?) -> String? {
        guard let oldest else { return nil }
        let day = journal.days.day(containing: oldest)
        return "Since " + (day == journal.today ? journal.timeWords(oldest) : journal.dayWords(day))
    }
}

/// "Log your first one.": +1 for each chosen habit, now; "Something else" opens the Log chooser, which ends the
/// walk-through (a set-up page is always its last).
struct LogFirstOnePage: View {
    let need: Need
    let done: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.walkThroughStep) private var step

    var body: some View {
        FlowPage(
            need.title, page: step?.page ?? 0, of: step?.pages ?? 1, back: step?.back,
            leave: WalkThroughStep.leave(step, done: done)
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(need.subjects.compactMap(journal.habit), id: \.id) { habit in
                    ChoiceRow("+1 \(habit.name)", habitSlot: journal.slot(of: habit.id)) {
                        Task {
                            if await journal.logOne(habit)?.outcome == .applied { done() }
                        }
                    }
                }
                ChoiceRow("Something else", quiet: true) { navigator.start(.log(day: journal.today)) }
            }
        }
    }
}

/// "Send the link again" (`app.sendVerificationEmail()`), and a check each time the app comes back
/// (`app.checkEmailVerified()`); the page leaves once the email is verified.
struct VerifyEmailPage: View {
    let need: Need
    let done: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(JournalModel.self) private var journal
    @Environment(\.walkThroughStep) private var step
    @Environment(\.scenePhase) private var scenePhase
    @State private var sent: Bool?

    var body: some View {
        FlowPage(
            need.title, page: step?.page ?? 0, of: step?.pages ?? 1, back: step?.back,
            leave: WalkThroughStep.leave(step, done: done),
            primary: FlowAction("Send the link again") { Task { sent = await app.sendVerificationEmail() } },
            secondary: FlowAction("Later") {
                journal.putAway(need, until: journal.days.start(of: journal.today.adding(days: 1)))
                done()
            }
        ) {
            if let sent {
                Text(sent ? "Sent. Open the link in the email." : "That didn't send. Try again.")
                    .type(TypeScale.bodyL, sent ? .text : .danger)
            }
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            if await app.checkEmailVerified() { done() }
        }
    }
}

/// The recovery key, typed back to check it was kept, then marked saved on the key record.
struct SaveRecoveryKeyPage: View {
    let need: Need
    let done: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(\.accountFeed) private var account
    @Environment(\.walkThroughStep) private var step
    @Environment(\.look) private var look

    enum Stage { case show, typeBack, saved }

    @State private var stage = Stage.show
    @State private var typed = ""
    @State private var problem: String?
    @State private var copied = false

    /// "Save your recovery key", the engine's first sentence; the rest is the lead.
    private var sentences: (title: String, lead: String?) {
        let parts = need.title.split(separator: ". ", maxSplits: 1).map(String.init)
        return (parts[0], parts.count > 1 ? parts[1] : nil)
    }

    var body: some View {
        Group {
            switch stage {
            case .show: show
            case .typeBack: typeBack
            case .saved:
                FlowPage(
                    "Recovery key saved", page: step?.page ?? 0, of: step?.pages ?? 1, centered: true,
                    primary: FlowAction("Continue", action: done))
            }
        }
        .transition(look.transition(.opacity))
    }

    @ViewBuilder private var show: some View {
        let later = FlowAction("Later") {
            journal.putAway(need, until: journal.days.start(of: journal.today.adding(days: 7)))
            done()
        }
        if let text = account?.key.text {
            FlowPage(
                sentences.title, lead: sentences.lead, page: step?.page ?? 0, of: step?.pages ?? 1, back: step?.back,
                leave: WalkThroughStep.leave(step, done: done),
                primary: FlowAction("I've written it down") { move(to: .typeBack) }, secondary: later
            ) {
                VStack(spacing: Space.s) {
                    Text(text)
                        .type(TypeScale.monoL)
                        .multilineTextAlignment(.center)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity)
                        .padding(Space.xl)
                        .background(look.palette.surface.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.card)))
                        .overlay(
                            RoundedRectangle(cornerRadius: look.corner(Radius.card))
                                .strokeBorder(look.palette.line.color, lineWidth: 1))
                        .accessibilityLabel(text.map { String($0) }.joined(separator: " "))
                    QuietButton(copied ? "Copied" : "Copy") { copy(text) }
                }
            }
        } else {
            FlowPage(
                sentences.title, lead: "This phone doesn't hold it. Make a new one in Settings, Privacy.",
                page: step?.page ?? 0, of: step?.pages ?? 1, back: step?.back,
                leave: WalkThroughStep.leave(step, done: done), secondary: later)
        }
    }

    private var typeBack: some View {
        FlowPage(
            "Type it back", page: step?.page ?? 0, of: step?.pages ?? 1, back: { move(to: .show) },
            leave: WalkThroughStep.leave(step, done: done),
            primary: FlowAction("Check", enabled: !typed.isEmpty) { Task { await check() } }
        ) {
            VStack(alignment: .leading, spacing: Space.s) {
                KitField("Recovery key", text: $typed, kind: .code)
                if let problem { Text(problem).type(TypeScale.body, .danger) }
            }
        }
    }

    private func check() async {
        guard let text = account?.key.text else { return }
        guard RecoveryKeyText.normalise(typed) == RecoveryKeyText.normalise(text) else {
            problem = "That doesn't match the key on the page before."
            return
        }
        guard await account?.markRecoveryKeySaved() == true else {
            problem = "That wasn't saved. Try it again."
            return
        }
        move(to: .saved)
    }

    private func move(to next: Stage) {
        problem = nil
        withAnimation(look.change()) { stage = next }
    }

    private func copy(_ text: String) {
        #if canImport(UIKit)
            // Local only, and gone after five minutes: a recovery key must not reach other devices' clipboards.
            UIPasteboard.general.setItems(
                [[UTType.plainText.identifier: text]],
                options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(300)])
        #endif
        copied = true
    }
}

/// "Guess this week": opens the weekly card's flow at its guess page, where Call it's guesses are made; "Not this
/// week" puts the Need away until the week ends.
struct GuessThisWeekPage: View {
    let need: Need
    let done: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.walkThroughStep) private var step

    var body: some View {
        FlowPage(
            need.title, page: step?.page ?? 0, of: step?.pages ?? 1, back: step?.back,
            leave: WalkThroughStep.leave(step, done: done),
            primary: FlowAction("Guess") {
                done()
                navigator.start(.week(journal.today.monday, at: .guess))
            },
            secondary: FlowAction("Not this week") {
                journal.putAway(need, until: need.expires)
                done()
            })
    }
}

/// "Connect your calendar": the consent's words, `Connect` (the system's full-access sheet), `Not now` until
/// tomorrow, `Don't ask` for good.
struct ConnectCalendarPage: View {
    let need: Need
    let done: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(PatternsModel.self) private var patterns
    @Environment(\.walkThroughStep) private var step

    var body: some View {
        FlowPage(
            need.title, lead: "Reads busy times only, never titles. Adds the meal blocks you choose.",
            page: step?.page ?? 0, of: step?.pages ?? 1, back: step?.back,
            leave: FlowAction("Not now") {
                journal.putAway(need, until: journal.days.start(of: journal.today.adding(days: 1)))
                done()
            },
            primary: FlowAction(patterns.calendarAccess == .allowed ? "Connected" : "Connect", enabled: patterns.calendarAccess == .notAsked) {
                Task {
                    await patterns.askForCalendar(journal)
                    done()
                }
            },
            secondary: FlowAction("Don't ask") {
                journal.putAway(need, until: nil)
                done()
            })
    }
}
