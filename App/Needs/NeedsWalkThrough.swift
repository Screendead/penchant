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

/// The Needs walk-through: `journal.walkThrough`'s pages one at a time, each drawn by `Need.page(done:)`, opening on
/// the first question, or on the one Today's card sent it to; with "Not now" (`journal.notNow()`, then
/// `navigator.endFlow()`). After the last page the app is where the walk-through opened: Today at launch.
struct NeedsWalkThrough: View {
    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.accountFeed) private var account
    @Environment(\.look) private var look

    /// The pages as they were when the walk-through opened: answering a Need takes it out of the live list
    /// mid-page, and a check-in still has its mood page to show after its first answer.
    @State private var pages: [Need]?
    @State private var at = 0
    /// The page it opened on: Back goes no further.
    @State private var first = 0
    /// The page to open on instead of the first; for renders.
    var opensAt: Int? = nil

    var body: some View {
        ZStack {
            if let pages, !pages.isEmpty {
                FlowSteps(at) { at in
                    pages[at].page(done: advance).environment(\.walkThroughStep, step(at, of: pages))
                }
            } else {
                look.palette.bg.color.ignoresSafeArea()
            }
        }
        .onAppear(perform: open)
    }

    private func step(_ at: Int, of pages: [Need]) -> WalkThroughStep {
        let left = at == pages.count - 1 ? rest(after: pages) : []
        return WalkThroughStep(
            page: at, pages: pages.count, back: at > first ? { self.at = at - 1 } : nil, notNow: notNow,
            more: left.isEmpty ? nil : FlowAction("\(left.count) more") { self.pages = pages + left })
    }

    /// The Needs the page cap left out, in the engine's order. Not `needs.more`, which also counts kinds with no
    /// page yet.
    private func rest(after pages: [Need]) -> [Need] {
        let shown = Set(pages.map(\.id))
        return journal.answerable(journal.needs.needs, account).filter { need in
            !shown.contains(need.id) && need.kind.inWalkThrough && need.tier != .setUp
                && JournalModel.builtKinds.contains(need.kind)
        }
    }

    private func open() {
        guard pages == nil else { return }
        let shown = journal.answerable(journal.walkThrough, account)
        guard !shown.isEmpty else {
            navigator.endFlow()
            return
        }
        first = opensAt.map { min($0, shown.count - 1) } ?? shown.firstIndex { $0.id == navigator.needWanted } ?? 0
        navigator.needWanted = nil
        at = first
        pages = shown
    }

    /// The next page whose Need is still due; one answered elsewhere meanwhile is skipped.
    private func advance() {
        guard let pages else { return }
        let live = Set(journal.needs.needs.map(\.id))
        var next = at + 1
        while next < pages.count && !live.contains(pages[next].id) { next += 1 }
        guard next < pages.count else {
            navigator.endFlow()
            return
        }
        at = next
    }

    private func notNow() {
        journal.notNow()
        navigator.endFlow()
    }
}

extension JournalModel {
    /// Of `needs`, those this phone can answer now: until the account has answered, the engine reads "nothing
    /// refused" and "key not saved", and a phone that does not hold the key cannot show it.
    func answerable(_ needs: [Need], _ account: AccountFeed?) -> [Need] {
        needs.filter { need in
            switch need.kind {
            case .saveRecoveryKey: account?.keyKnown == true && account?.key.text != nil
            case .refusedChanges: account != nil
            default: true
            }
        }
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
