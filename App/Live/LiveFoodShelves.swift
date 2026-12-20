import Engine
import Foundation
import Store
import StoreFirebase

extension LiveSource {
    /// The kitchen, plans, children and what hangs off them on Firestore, plans from last week's Monday as the
    /// household's are read.
    func foodShelves() -> AsyncStream<FoodShelvesView>? {
        let zone = TimeZone.current
        let today = DayModel(timeZone: zone).day(containing: Date())
        return store.foodShelvesView(journalKey: journalKey, sinceWeek: JournalModel.householdPlansFrom(today, timeZone: zone))
    }
}
