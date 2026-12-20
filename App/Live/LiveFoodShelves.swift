import Engine
import Foundation
import Store
import StoreFirebase

extension LiveSource {
    /// The kitchen, plans, children and what hangs off them on Firestore, plans from last week's Monday as the
    /// household's are read (`JournalModel.householdPlansFrom`, which is main-actor bound).
    func foodShelves() -> AsyncStream<FoodShelvesView>? {
        let zone = TimeZone.current
        let model = DayModel(timeZone: zone)
        let today = model.day(containing: Date())
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let fromMonday = (calendar.component(.weekday, from: model.start(of: today)) + 5) % 7
        return store.foodShelvesView(journalKey: journalKey, sinceWeek: today.adding(days: -fromMonday - 7).text)
    }
}
