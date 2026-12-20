import Engine
import Foundation
import Store

/// The household's shelves are the frozen app's: the other phone keeps it. This build reads them and writes only the
/// member's own summary, on the frozen app's trigger (`householdSummaryWriterProvider`): whenever what it would say
/// differs from what is stored. The kitchen, plans, children, batches and settings are never written here.
extension JournalModel {
    /// The household's buying level and weekly budget. Nothing shows them in this build.
    var householdFood: HouseholdFood? { household?.food }

    /// The other members' summaries, by uid.
    var householdPartners: [String: HouseholdSummary] { (household?.summaries ?? [:]).filter { $0.key != uid } }

    /// `mealPlansProvider`'s start: last week's Monday.
    static func householdPlansFrom(_ today: DayKey, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let weekday = calendar.component(.weekday, from: DayModel(timeZone: timeZone).start(of: today))
        let fromMonday = (weekday + 5) % 7
        return today.adding(days: -fromMonday - 7).text
    }

    /// Writes the summary when the household, the training profile, the coach state, the app state and the weigh-ins
    /// have each been heard from the server and it says something new (`HouseholdSummary.toSend`).
    func keepHouseholdSummary() {
        guard let view = household, view.fromServer, let opened = view.opened, trainingProfile != nil,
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
                    profile: trainingProfile, coachIntake: coachState.intake, appIntake: appState.intake, weighIns: weighIns,
                    plans: current.plans, plansFrom: Self.householdPlansFrom(today, timeZone: timeZone), uid: uid,
                    now: clock(), calendar: calendar, had: current.summaries[uid], sent: householdSent)
            else { return }
            sendHouseholdSummary(next, in: opened, exists: current.ownSummaryExists)
        }
    }
}
