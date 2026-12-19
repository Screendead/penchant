import Engine
import Kit
import Store
import SwiftUI

/// Where a Need page sits in the walk-through. Every Need page, its own owner's included, draws its `FlowPage` from
/// it: `page` and `pages` for the progress mark, `back`, "Not now" as the way out, and on the last page "N more" as
/// its secondary action.
struct WalkThroughStep {
    let page: Int
    let pages: Int
    let back: (() -> Void)?
    let notNow: () -> Void
    var more: FlowAction? = nil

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
    /// The page to open on instead of the cover or the first page; for renders.
    var opensAt: Int? = nil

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
            "\(count) things today", eyebrow: journal.longDayWords(journal.today), page: -1, of: count, centered: true,
            leave: FlowAction("Not now", action: notNow), primary: FlowAction("Start") { move(to: 0) })
    }

    private func step(_ pages: [Need]) -> WalkThroughStep {
        let first = pages.count >= 2 ? -1 : 0
        let left = at == pages.count - 1 ? rest(after: pages) : []
        return WalkThroughStep(
            page: at, pages: pages.count, back: at > first ? { move(to: at - 1) } : nil, notNow: notNow,
            more: left.isEmpty ? nil : FlowAction("\(left.count) more") { self.pages = pages + left })
    }

    /// Until the account has answered, the engine reads "nothing refused" and "key not saved".
    private func answerable(_ need: Need) -> Bool {
        switch need.kind {
        case .saveRecoveryKey: account?.keyKnown == true
        case .refusedChanges: account != nil
        default: true
        }
    }

    /// The Needs the page cap left out, in the engine's order. Not `needs.more`, which also counts kinds with no
    /// page yet.
    private func rest(after pages: [Need]) -> [Need] {
        let shown = Set(pages.map(\.id))
        return journal.needs.needs.filter { need in
            !shown.contains(need.id) && need.kind.inWalkThrough && need.tier != .setUp
                && JournalModel.builtKinds.contains(need.kind) && answerable(need)
        }
    }

    private func open() {
        guard pages == nil else { return }
        let shown = journal.walkThrough.filter(answerable)
        guard !shown.isEmpty else {
            navigator.endFlow()
            return
        }
        pages = shown
        at = opensAt.map { min($0, shown.count - 1) } ?? (shown.count >= 2 ? -1 : 0)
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

extension JournalModel {
    /// "Thursday 10 December": a day, written out.
    func longDayWords(_ day: DayKey) -> String {
        var style = Date.FormatStyle(locale: locale, timeZone: timeZone).weekday(.wide).day().month(.wide)
        style.calendar = Calendar(identifier: .gregorian)
        return days.start(of: day).addingTimeInterval(12 * 3600).formatted(style).replacingOccurrences(of: ",", with: "")
    }
}
