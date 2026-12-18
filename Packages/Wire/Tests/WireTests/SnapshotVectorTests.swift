import Foundation
import Testing
import Wire

// 24-app-group-snapshots.json: the widgets' snapshot built from habits and entries, and both App Group snapshots as
// their readers take the frozen app's text.

private func source(_ h: WireJSON) throws -> WidgetSnapshot.Source {
    let unit = try #require(h["unit"]?.string)
    // The habit's own unit words, else its unit's (the store resolves these; the vector's units are all regular).
    return WidgetSnapshot.Source(
        id: try #require(h["id"]?.string), name: try #require(h["name"]?.string),
        unitOne: h["unitSingular"]?.string ?? unit, unitOther: h["unitLabel"]?.string ?? unit + "s",
        createdAt: try local(h["createdAt"]?.string), archived: h["archived"]?.bool ?? false,
        locked: h["locked"]?.bool ?? false)
}

private func entry(_ e: WireJSON) throws -> WidgetSnapshot.Entry {
    let quantity = try #require(e["quantity"]?.number)
    // The store's measureOf: the amount counts only when the quantity is its whole-number ceiling.
    let measure = e["amount"]?.number.flatMap { quantity == Swift.max(1, $0.rounded(.up)) ? $0 : nil } ?? quantity
    return WidgetSnapshot.Entry(
        viceID: try #require(e["viceID"]?.string), measure: measure, at: try local(e["at"]?.string))
}

@Test func appGroupSnapshotVectors() throws {
    let cases = try vectors("24-app-group-snapshots.json")
    #expect(cases.count == 11)
    for c in cases {
        let name = c["name"]?.string ?? "?"
        let input = try #require(c["input"])
        let snapshot = try #require(c["snapshot"])
        let value = snapshot["value"]
        switch c["kind"]?.string {
        case "widgets.snapshot":
            let built = WidgetSnapshot.build(
                uid: try #require(input["uid"]?.string), habits: try (input["habits"]?.list ?? []).map(source),
                entries: try (input["entries"]?.list ?? []).map(entry), today: try local(input["today"]?.string),
                calendar: london)
            let read = try #require(WidgetSnapshot(data: try text(snapshot["text"])), "\(name)")
            #expect(read == built, "\(name)")
            #expect(same(try tree(built), value), "\(name)")
        case "train.standing":
            let read = try #require(TrainStanding(data: try text(snapshot["text"])), "\(name)")
            #expect(read.level == value?["level"]?.string, "\(name)")
            #expect(read.progress == value?["progress"]?.number, "\(name)")
            #expect(read.toNext == value?["toNext"]?.string, "\(name)")
            #expect(read.streak == value?["streak"]?.int32 && read.owed == value?["owed"]?.int32, "\(name)")
            let next = value?["next"]
            #expect(read.next?.title == next?["title"]?.string, "\(name)")
            #expect(read.next?.at == next?["at"]?.number, "\(name)")
            #expect(read.next?.minutes == next?["minutes"]?.int32, "\(name)")
        default:
            Issue.record("unknown kind in \(name)")
        }
    }
}
