import Engine
import Foundation
import Store

/// The member's own summary, written on the frozen app's trigger (`householdSummaryWriterProvider`): whenever what it
/// would say differs from what is stored. The household's shelves are written only through the actions.
extension JournalModel {
    /// `mealPlansProvider`'s start: last week's Monday.
    static func householdPlansFrom(_ today: DayKey, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let weekday = calendar.component(.weekday, from: DayModel(timeZone: timeZone).start(of: today))
        let fromMonday = (weekday + 5) % 7
        return today.adding(days: -fromMonday - 7).text
    }

    /// The fourth share switch, "Calendar: evening busy times", kept in the app state's `household` beside the
    /// three a person with no training profile keeps there.
    var sharesEvenings: Bool { records[.appState]?.first?.opened?["household"]?.object?["evenings"] == .bool(true) }

    var householdSharing: HouseholdSharing {
        HouseholdSharing.of(profile: trainingProfile, app: appState, evenings: sharesEvenings)
    }

    /// Writes the summary when the household, the training profile, the coach state, the app state and the weigh-ins
    /// have each been heard from the server and it says something new (`HouseholdSummary.toSend`).
    func keepHouseholdSummary() {
        guard let view = household, view.fromServer, let opened = view.opened,
            heardFromServer([.trainingProfiles, .coachState, .appState, .weighIns])
        else { return }
        Task { [weak self] in
            guard let self else { return }
            let weighIns = await allRecords(.weighIns).compactMap(\.weighIn)
            guard let current = household, current.fromServer, current.opened == opened else { return }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = timeZone
            guard
                let next = HouseholdSummary.toSend(
                    profile: trainingProfile, sharing: householdSharing, coachIntake: coachState.intake,
                    appIntake: appState.intake, weighIns: weighIns, plans: current.plans,
                    plansFrom: Self.householdPlansFrom(today, timeZone: timeZone), uid: uid, now: clock(),
                    calendar: calendar, had: current.summaries[uid], sent: householdSent)
            else { return }
            sendHouseholdSummary(next, in: opened, exists: current.ownSummaryExists)
        }
    }
}

/// What a household owes once it opens on this phone, run once a launch: the move to a fresh key first (someone
/// left, or a move was cut short), then bringing this member's own kitchen and children in.
@MainActor
final class HouseholdUpkeep {
    private var ran: Set<String> = []

    func keep(_ view: HouseholdView?, door: (any HouseholdDoor)?) {
        guard let door, let view, view.fromServer, let opened = view.opened, ran.insert(opened.hid).inserted else { return }
        Task {
            if let from = await door.owedMove(in: opened) {
                _ = try? await door.moveToFreshKey(from: from)
                return
            }
            try? await door.bringIn(to: opened)
        }
    }
}
