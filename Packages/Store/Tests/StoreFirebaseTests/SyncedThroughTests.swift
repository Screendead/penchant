import Foundation
import Store
import Testing

import StoreFirebase

// The mark claims the cache holds every entry from it to the present, so it moves back only through ranges joined
// to the present and never moves forward.

private let now = Date(timeIntervalSince1970: 1_800_000_000)
private func daysAgo(_ n: Double) -> Date { now.addingTimeInterval(-n * 86400) }

@Test func theMarkMovesBackOnlyThroughRangesJoinedToThePresent() {
    let mark = SyncedThrough(directory: nil, uid: "u", sealer: JournalKey.generate().sealer)
    mark.confirmed(from: daysAgo(400), to: daysAgo(200), now: now)
    #expect(mark.entries == nil, "a range with a gap before the present")
    mark.confirmed(from: daysAgo(57), to: .distantFuture, now: now)
    #expect(mark.entries == daysAgo(57))
    mark.confirmed(from: daysAgo(200), to: daysAgo(57), now: now)
    #expect(mark.entries == daysAgo(400), "the gap filled joins the older range")
    mark.confirmed(from: daysAgo(10), to: .distantFuture, now: now)
    #expect(mark.entries == daysAgo(400), "a later window never moves it forward")
}
