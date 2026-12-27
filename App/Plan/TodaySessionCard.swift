import Engine
import Kit
import Store
import SwiftUI

/// Today's session, when there is one: still to do (Start from an hour before its time), else done.
enum TodaySession {
    case planned(ScheduledSession)
    case logged(SessionLog)

    @MainActor static func find(_ journal: JournalModel) -> TodaySession? {
        guard journal.day == journal.today else { return nil }
        if let next = journal.scheduled(count: 1).first, journal.days.day(containing: next.at) == journal.today {
            return .planned(next)
        }
        return journal.sessionLogs.last { journal.doneOn($0) == journal.today && $0.outcome != .skipped }.map(TodaySession.logged)
    }
}

extension JournalModel {
    /// The day a session shows on: a make-up's log names the day it was owed, and it belongs to the day it was done.
    func doneOn(_ log: SessionLog) -> DayKey { doneDay(log, days: days, today: today) }
}

/// Today's session as a tile: when, what, and Start or how long; a logged one says Done.
struct TodaySessionCard: View {
    let session: TodaySession
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SessionHost.self) private var host
    @Environment(\.look) private var look

    var body: some View {
        Button(action: act) {
            VStack(alignment: .leading, spacing: Space.xs) {
                HStack(alignment: .firstTextBaseline) {
                    AppIcon(.training, size: Sizes.tabIcon).foregroundStyle(look.color(.muted))
                    Spacer(minLength: Space.xs)
                    if let time { Text(time).type(TypeScale.monoM, .muted) }
                }
                Text(title).type(TypeScale.rowTitle).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                status
            }
            .todayTile()
        }
        .buttonStyle(SkinPress(.card))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(([title, time] + [spoken]).compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("today.session")
    }

    @ViewBuilder private var status: some View {
        switch session {
        case .planned(let s) where startable(s) || running:
            Text(running ? "Open" : "Start")
                .type(TypeScale.label, .onAccent)
                .padding(.horizontal, Space.l)
                .padding(.vertical, Space.xs)
                .background(look.palette.accent.color, in: RoundedRectangle(cornerRadius: look.corner(Radius.pill)))
        case .planned(let s):
            Text("\(s.plan.minutes) min").type(TypeScale.monoM)
        case .logged(let log):
            Text(log.outcome == .done ? "Done" : "Part done").type(TypeScale.label)
        }
    }

    private var title: String {
        switch session {
        case .planned(let s): s.plan.title
        case .logged(let log): log.served?.spec.title ?? "Session"
        }
    }

    private var time: String? {
        if case .planned(let s) = session { return journal.timeWords(s.at) }
        return nil
    }

    private var spoken: String {
        switch session {
        case .planned(let s) where startable(s) || running: running ? "Open" : "Start"
        case .planned(let s): "\(s.plan.minutes) minutes"
        case .logged(let log): log.outcome == .done ? "Done" : "Part done"
        }
    }

    /// A session is under way: today's tile leads back to it.
    private var running: Bool { host.run != nil }

    private func startable(_ s: ScheduledSession) -> Bool { journal.clock() >= s.at.addingTimeInterval(-3600) }

    private func act() {
        switch session {
        case .planned where running:
            navigator.start(.player)
        case .planned(let s) where startable(s):
            host.prepare(s)
            navigator.start(.player)
        case .planned(let s):
            if let ref = s.ref { navigator.start(.plannedSession(ref: ref)) }
        case .logged(let log):
            navigator.open(.sessionLog(id: log.id))
        }
    }
}
