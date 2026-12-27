import Engine
import Kit
import Store
import SwiftUI

/// A session of the day shown: still to do (Start from an hour before its time), done, or missed; on a day of rest, the
/// next one.
enum TodaySession {
    case planned(ScheduledSession)
    case logged(SessionLog)
    case missed(title: String)
    case next(ScheduledSession)

    /// Every session of the day shown, in time order; on a rest day that is today, what comes next.
    @MainActor static func all(_ journal: JournalModel) -> [TodaySession] {
        let day = journal.day
        var out = journal.sessionLogs.filter { $0.plannedFor == day.text && $0.outcome != .skipped && !$0.isSnack }.map(TodaySession.logged)
        guard day == journal.today else {
            let missed = journal.coachState.ledger.filter {
                $0.ref.day == day.text && [.missed, .owed, .writtenOff].contains(journal.derived.ledgerStatus.value[$0.ref] ?? .kept)
            }
            return out + missed.map { .missed(title: $0.snapshot?.spec.title ?? "Session") }
        }
        let coming = journal.scheduled().filter { $0.plan.kind != .snack }
        out += coming.filter { journal.days.day(containing: $0.at) == day }.map(TodaySession.planned)
        if out.isEmpty, let next = coming.first { out.append(.next(next)) }
        return out
    }

    @MainActor static func find(_ journal: JournalModel) -> TodaySession? {
        guard journal.day == journal.today else { return nil }
        if let next = journal.scheduled(count: 1).first, journal.days.day(containing: next.at) == journal.today {
            return .planned(next)
        }
        let today = journal.today.text
        return journal.sessionLogs.last { $0.plannedFor == today && $0.outcome != .skipped }.map(TodaySession.logged)
    }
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
            Text([log.outcome == .done ? "Done" : "Part done", detail(log)].compactMap { $0 }.joined(separator: ", ")).type(TypeScale.label)
        case .missed: Text("Missed").type(TypeScale.label, .muted)
        case .next: Text("Rest day").type(TypeScale.label, .muted)
        }
        ForEach(eased, id: \.self) { Text($0).type(TypeScale.bodyS, .muted).fixedSize(horizontal: false, vertical: true) }
    }

    /// "32 min, 12 sets".
    private func detail(_ log: SessionLog) -> String? {
        let minutes = countedMinutes(log)
        return minutes > 0 ? "\(minutes) min" : nil
    }

    /// Why today's was eased, every reason.
    private var eased: [String] {
        guard case .planned(let s) = session, s.swappedFrom != nil else { return [] }
        let reasons = journal.readiness.reasons
        return reasons.isEmpty ? [] : ["Eased. " + reasons.joined(separator: " ")]
    }

    private var title: String {
        switch session {
        case .planned(let s): s.plan.title
        case .logged(let log): log.served?.spec.title ?? "Session"
        case .missed(let title): title
        case .next(let s): "Next: \(s.plan.title)"
        }
    }

    private var time: String? {
        if case .planned(let s) = session { return journal.timeWords(s.at) }
        if case .next(let s) = session { return "\(journal.nearDayWords(journal.days.day(containing: s.at))) \(journal.timeWords(s.at))" }
        return nil
    }

    private var spoken: String {
        switch session {
        case .planned(let s) where startable(s) || running: running ? "Open" : "Start"
        case .planned(let s): "\(s.plan.minutes) minutes"
        case .logged(let log): log.outcome == .done ? "Done" : "Part done"
        case .missed: "Missed"
        case .next: "Rest day"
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
            try? host.start(s.plan, ref: SessionRef.parse(s.ref.map(JSONValue.string)), from: .phone)
            navigator.start(.player)
        case .planned(let s):
            if let ref = s.ref { navigator.start(.plannedSession(ref: ref)) }
        case .logged(let log):
            navigator.open(.sessionLog(id: log.id))
        case .missed: navigator.show(.training)
        case .next(let s): if let ref = s.ref { navigator.start(.plannedSession(ref: ref)) }
        }
    }
}
