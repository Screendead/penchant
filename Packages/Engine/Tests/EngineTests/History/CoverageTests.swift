import Testing
import Engine
import Store

// A chart never draws from half the data: only a server-confirmed read, or a synced-through mark that reaches the
// range's first day, is complete.

private let today = DayKey(year: 2026, month: 12, day: 20)!
private let start = today.adding(days: -364)

@Test func aRangeIsCompleteOnlyWhenTheServerOrTheMarkCoversIt() {
    #expect(Coverage.of(from: start, today: today, .init(serverConfirmed: true, syncedThrough: nil, gaveUp: false)) == .complete)
    #expect(Coverage.of(from: start, today: today, .init(serverConfirmed: false, syncedThrough: start, gaveUp: true)) == .complete)
    #expect(Coverage.of(from: start, today: today, .init(serverConfirmed: false, syncedThrough: nil, gaveUp: false)) == .loading)
    let march = DayKey(year: 2026, month: 3, day: 3)!
    #expect(
        Coverage.of(from: start, today: today, .init(serverConfirmed: false, syncedThrough: march, gaveUp: true))
            == .partial(from: march))
    #expect(
        Coverage.of(from: start, today: today, .init(serverConfirmed: false, syncedThrough: nil, gaveUp: true))
            == .partial(from: today))
}
