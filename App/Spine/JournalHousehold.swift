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

    /// Writes the summary when the household, the training profile, the coach state and the weigh-ins have each been
    /// heard from the server and it says something new. No profile, no summary, as in the frozen app.
    func keepHouseholdSummary() {
        guard let view = household, view.fromServer, let opened = view.opened, let profile = trainingProfile,
            heardFromServer([.trainingProfiles, .coachState, .weighIns])
        else { return }
        let intake = coachState.intake
        let now = clock()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        Task { [weak self] in
            guard let self else { return }
            let weighIns = await allRecords(.weighIns).compactMap(\.weighIn)
            guard let current = household, current.fromServer, current.opened == opened else { return }
            let had = current.summaries[uid]
            let next = HouseholdSummary.current(
                profile: profile, intake: intake, weighIns: weighIns, plans: current.plans, uid: uid, now: now,
                calendar: calendar, had: had)
            if let had, had.sameAs(next) { return }
            if let sent = householdSent, sent.sameAs(next) { return }
            sendHouseholdSummary(next, in: opened, exists: current.ownSummaryExists)
        }
    }
}
