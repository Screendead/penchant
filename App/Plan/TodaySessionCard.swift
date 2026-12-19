import Engine
import Kit
import Store
import SwiftUI

/// Today's session on Today: its name and length, Start from an hour before its time, done once logged.
struct TodaySessionCard: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SessionHost.self) private var host

    var body: some View {
        if journal.day == journal.today {
            let today = journal.today.text
            let logs = journal.sessionLogs.filter { $0.plannedFor == today && $0.outcome != .skipped }
            let planned = journal.scheduled(count: 1)
            if !logs.isEmpty || !planned.isEmpty {
                VStack(spacing: 0) {
                    ForEach(logs, id: \.id) { log in
                        LinkRow(log.served?.spec.title ?? "Session", value: log.outcome == .done ? "Done" : "Part done") {
                            navigator.open(.sessionLog(id: log.id))
                        }
                    }
                    ForEach(Array(planned.enumerated()), id: \.offset) { _, s in
                        let startable = journal.clock() >= s.at.addingTimeInterval(-3600)
                        LinkRow(s.plan.title, lead: journal.timeWords(s.at), value: startable ? "Start" : "\(s.plan.minutes) min") {
                            if startable {
                                try? host.start(s.plan, ref: SessionRef.parse(s.ref.map(JSONValue.string)), from: .phone)
                                navigator.start(.player)
                            } else if let ref = s.ref {
                                navigator.start(.plannedSession(ref: ref))
                            }
                        }
                    }
                }
                .padding(.top, Space.xl)
            }
        }
    }
}
