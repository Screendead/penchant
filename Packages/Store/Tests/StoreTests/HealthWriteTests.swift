import Foundation
import Testing

@testable import Store

private let now = Date(timeIntervalSince1970: 1_797_000_000)

private func habit(_ id: String, _ strength: HabitStrength?) -> Habit {
    var h = Habit(id: id, ownerID: "u", name: id, unit: .drink, category: .other)
    h.strength = strength
    return h
}

private func entry(_ id: String, _ habit: String, days: Double = 0, amount: Double = 1, caffeineMg: Double? = nil) -> Entry {
    var fields: [String: StoredValue] = [
        "viceID": .string(habit), "quantity": .int(Int64(amount.rounded(.up))), "ownerID": .string("u"),
    ]
    if amount != amount.rounded() { fields["amount"] = .double(amount) }
    let at = Timestamp(date: now.addingTimeInterval(-days * 86_400))
    fields["createdAt"] = .timestamp(seconds: at.seconds, nanoseconds: at.nanoseconds)
    var e = Entry(id: id, document: StoredDocument(id: id, data: fields.map { ($0.key, $0.value) }), opened: JSONObject())
    e.content.caffeineMg = caffeineMg
    return e
}

private let wine = habit("wine", HabitStrength(unit: .ukUnit, servingMl: 175, abv: 13))
private let coffee = habit("coffee", HabitStrength(unit: .mg, caffeineMg: 95))

private func steps(
    _ entries: [Entry], written: HealthWritten = HealthWritten(), habits: [Habit] = [wine, coffee],
    chosen: Set<String> = ["wine", "coffee"], deleted: Set<String> = [], restored: Set<String> = [],
    seen: Set<String> = [], confirmed: Bool = true
) -> [HealthStep] {
    HealthWrite.steps(
        habits: habits, entries: entries, chosen: chosen, written: written, deleted: deleted, restored: restored,
        seen: seen, since: now.addingTimeInterval(-30 * 86_400), held: now.addingTimeInterval(-57 * 86_400),
        confirmed: confirmed)
}

private func sample(_ habit: String, _ kind: HealthWriteKind, _ value: Double, days: Double = 0) -> HealthSample {
    HealthSample(habitID: habit, kind: kind, value: value, atMs: HealthWrite.version(now.addingTimeInterval(-days * 86_400)))
}

/// The older app's samples are on phones already: a changed string here would write each entry a second time.
@Test func healthSamplesCarryTheOlderAppsIdentifiers() {
    #expect(HealthWrite.syncID(entry: "a1") == "penchant.entry.a1")
    #expect(HealthWrite.habitTag("v1") == "penchant.habit.v1")
    #expect(HealthWrite.habitKey == "PenchantHabit")
    #expect(HealthWrite.version(Date(timeIntervalSince1970: 1_797_000_000.5)) == 1_797_000_000_500)
}

@Test func healthFiguresAreServingsOfAlcoholAndMilligramsOfCaffeine() {
    #expect(
        steps([entry("a", "wine", amount: 1.5), entry("b", "coffee", amount: 2), entry("c", "coffee", caffeineMg: 60)]) == [
            .write(entryID: "a", sample("wine", .alcohol, 1.5)), .write(entryID: "b", sample("coffee", .caffeine, 190)),
            .write(entryID: "c", sample("coffee", .caffeine, 60)),
        ])
    let unknown = habit("coffee", HabitStrength(unit: .mg))
    #expect(steps([entry("b", "coffee")], habits: [unknown]).isEmpty)
}

@Test func healthIsWrittenOnlyForChosenHabitsAndTheLastThirtyDays() {
    #expect(steps([entry("a", "wine"), entry("old", "coffee", days: 40)], chosen: ["coffee"]).isEmpty)
    #expect(steps([entry("a", "wine")], habits: [habit("wine", nil)]).isEmpty)
}

@Test func healthIsLeftAloneWhenNothingChangedAndRewrittenAfterAnEdit() {
    let written = HealthWritten(rows: ["a": .init(sample: sample("wine", .alcohol, 1, days: 40))])
    #expect(steps([entry("a", "wine", days: 40)], written: written).isEmpty)
    #expect(
        steps([entry("a", "wine", days: 40, amount: 2)], written: written) == [
            .write(entryID: "a", sample("wine", .alcohol, 2, days: 40))
        ])
    #expect(
        steps([entry("a", "coffee", days: 40)], written: written) == [
            .delete(entryID: "a"), .write(entryID: "a", sample("coffee", .caffeine, 95, days: 40)),
        ])
}

@Test func aDeletedEntryLeavesHealthAndAnUndoPutsItBack() {
    var written = HealthWritten(rows: ["a": .init(sample: sample("wine", .alcohol, 1, days: 90))])
    // Not yet gone from the journal's list: not written back over the delete.
    #expect(steps([entry("a", "wine", days: 90)], written: written, deleted: ["a"]).isEmpty)
    written.rows["a"]?.gone = true
    #expect(
        steps([], written: written, restored: ["a"]) == [.write(entryID: "a", sample("wine", .alcohol, 1, days: 90))])
    #expect(steps([], written: written).isEmpty)
}

/// Gone from the list is a delete only when the list can be trusted: a cache that has not filled, another range, or a
/// journal being erased must take nothing out of Health.
@Test func healthKeepsWhatTheListCannotSpeakFor() {
    let written = HealthWritten(rows: ["a": .init(sample: sample("wine", .alcohol, 1, days: 3))])
    #expect(steps([], written: written) == [.delete(entryID: "a")])
    #expect(steps([], written: written, confirmed: false).isEmpty)
    #expect(steps([], written: written, seen: ["a"], confirmed: false) == [.delete(entryID: "a")])
    #expect(steps([], written: written, habits: []).isEmpty)
    #expect(steps([], written: written, chosen: []).isEmpty)
    let older = HealthWritten(rows: ["a": .init(sample: sample("wine", .alcohol, 1, days: 70))])
    #expect(steps([], written: older).isEmpty)
}
