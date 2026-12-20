import Foundation
import Store
import StoreFirebase

extension LiveSource {
    var householdDoor: (any HouseholdDoor)? { store.householdDoor(journalKey: journalKey) }
}
