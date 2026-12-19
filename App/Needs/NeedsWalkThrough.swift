import Engine
import Kit
import SwiftUI

/// Where a Need page sits in the walk-through. Every Need page, its own owner's included, draws its `FlowPage` from
/// it: `page` and `pages` for the progress mark, `back`, and "Not now" as the way out.
struct WalkThroughStep {
    let page: Int
    let pages: Int
    let back: (() -> Void)?
    let notNow: () -> Void

    /// The way out of a Need page: "Not now" inside the walk-through, else "Close" to `done`.
    static func leave(_ step: WalkThroughStep?, done: @escaping () -> Void) -> FlowAction {
        step.map { FlowAction("Not now", action: $0.notNow) } ?? FlowAction("Close", action: done)
    }
}

extension EnvironmentValues {
    @Entry var walkThroughStep: WalkThroughStep? = nil
}

/// The Needs walk-through: `journal.walkThrough`'s pages one at a time, each drawn by `Need.page(done:)`, with
/// "Not now" (`journal.notNow()`, then `navigator.endFlow()`); after the last page the app is in the conversation.
struct NeedsWalkThrough: View {
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.accountFeed) private var account
    @Environment(\.look) private var look

    /// The pages as they were when the walk-through opened: answering a Need takes it out of the live list
    /// mid-page, and a check-in still has its mood page to show after its first answer.
    @State private var pages: [Need]?
    /// -1 is the cover.
    @State private var at = 0

    var body: some View {
        ZStack {
            if let pages {
                if at < 0 {
                    cover(pages.count)
                } else if at < pages.count {
                    pages[at].page(done: advance)
                        .environment(\.walkThroughStep, step(pages))
                        .id(pages[at].id)
                        .transition(look.transition(.opacity))
                }
            } else {
                look.palette.bg.color.ignoresSafeArea()
            }
        }
        .onAppear(perform: open)
    }

    private func cover(_ count: Int) -> some View {
        FlowPage(
            "\(count) things today", page: -1, of: count, centered: true, leave: FlowAction("Not now", action: notNow),
            primary: FlowAction("Start") { move(to: 0) })
    }

    private func step(_ pages: [Need]) -> WalkThroughStep {
        let first = pages.count >= 2 ? -1 : 0
        return WalkThroughStep(
            page: at, pages: pages.count, back: at > first ? { move(to: at - 1) } : nil, notNow: notNow)
    }

    private func open() {
        guard pages == nil else { return }
        // Until the account has answered, the engine reads "nothing refused" and "key not saved".
        let shown = journal.walkThrough.filter { need in
            switch need.kind {
            case .saveRecoveryKey: account?.keyKnown == true
            case .refusedChanges: account != nil
            default: true
            }
        }
        guard !shown.isEmpty else {
            navigator.endFlow()
            return
        }
        pages = shown
        at = shown.count >= 2 ? -1 : 0
    }

    /// The next page whose Need is still due; one answered elsewhere meanwhile is skipped.
    private func advance() {
        guard let pages else { return }
        let live = Set(journal.needs.needs.map(\.id))
        var next = at + 1
        while next < pages.count && !live.contains(pages[next].id) { next += 1 }
        guard next < pages.count else {
            navigator.show(.coach)
            navigator.endFlow()
            return
        }
        move(to: next)
    }

    private func move(to page: Int) {
        withAnimation(look.change()) { at = page }
    }

    private func notNow() {
        journal.notNow()
        navigator.show(.coach)
        navigator.endFlow()
    }
}

/// The put-off walk-through in place: "2 things left" and Start. For the conversation's first card and Today's
/// Need slot; draws nothing when nothing is left.
struct NeedsCard: View {
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        let count = journal.walkThrough.count
        if count > 0 {
            VStack(alignment: .leading, spacing: Space.m) {
                Text(words(count)).type(TypeScale.displayM).accessibilityAddTraits(.isHeader)
                PrimaryButton("Start") { navigator.start(.needs) }.fixedSize()
            }
            .padding(Space.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(look.palette.surface.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.card)))
            .overlay(
                RoundedRectangle(cornerRadius: look.corner(Radius.card)).strokeBorder(look.palette.line.color, lineWidth: 1))
        }
    }

    private func words(_ count: Int) -> String {
        let thing = count == 1 ? "thing" : "things"
        return journal.needState.notNow == nil ? "\(count) \(thing) today" : "\(count) \(thing) left"
    }
}
