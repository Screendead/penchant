import Engine
import Foundation
import Store
import Testing

@testable import CoachPhone

// fixtures/known-answers/23-words-to-entries.json, case for case, in Europe/London as the generator ran.

enum Vectors {
    static let root: JSONObject = {
        var dir = URL(fileURLWithPath: #filePath)
        while dir.path != "/" {
            dir.deleteLastPathComponent()
            let f = dir.appendingPathComponent("fixtures/known-answers/23-words-to-entries.json")
            if let data = try? Data(contentsOf: f) { return try! JSON.decode(data).object! }
        }
        fatalError("fixtures/known-answers not found above \(#filePath)")
    }()

    static let london = DayModel(timeZone: TimeZone(identifier: "Europe/London")!)

    static func section(_ name: String) -> [JSONObject] { root[name]!.array!.map { $0.object! } }

    static func habit(_ o: JSONObject) -> WordsHabit {
        WordsHabit(
            id: o["id"]!.string!, name: o["name"]!.string!, unit: HabitUnit(rawValue: o["unit"]!.string!)!,
            unitLabel: o["unitLabel"]?.string, unitSingular: o["unitSingular"]?.string,
            createdAtMs: o["createdAtMs"]!.int!, archived: o["archived"]!.bool!, locked: o["locked"]!.bool!)
    }

    /// "yyyy-MM-ddTHH:mm:ss" local to London.
    static func local(_ s: String) -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = london.timeZone
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.date(from: s)!
    }

    static func localText(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = london.timeZone
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.string(from: d)
    }
}

@Test func limitsMatchTheFrozenApp() {
    let l = Vectors.root["limits"]!.object!
    let d = EntryLimits.dart
    #expect(l["maxHabits"]!.int! == Int64(d.maxHabits))
    #expect(l["maxName"]!.int! == Int64(d.maxName))
    #expect(l["maxUnit"]!.int! == Int64(d.maxUnit))
    #expect(l["maxAmount"]!.number! == d.maxAmount)
    #expect(l["maxTags"]!.int! == Int64(d.maxTags))
    #expect(l["maxTextNow"]!.int! == Int64(d.maxTextNow))
    #expect(l["maxTextDays"]!.int! == Int64(d.maxTextDays))
    #expect(l["maxEntriesNow"]!.int! == Int64(d.maxEntriesNow))
    #expect(l["maxEntriesDays"]!.int! == Int64(d.maxEntriesDays))
    #expect(l["maxDays"]!.int! == Int64(d.maxDays))
    #expect(l["catchUpReach"]!.int! == Int64(d.catchUpReach))
}

@Test func habitsAreNumberedAsTheFrozenApp() {
    for c in Vectors.section("habits") {
        let got = EntryChecks.habits(c["habits"]!.array!.map { Vectors.habit($0.object!) })
        let want = c["numbered"]!.array!.map { ($0.object!["id"]!.int!, $0.object!["habit"]!.string!) }
        #expect(got.map { Int64($0.number) } == want.map(\.0), "\(c["name"]!.string!)")
        #expect(got.map(\.habit.id) == want.map(\.1), "\(c["name"]!.string!)")
    }
}

@Test func daysAreTheFrozenAppsDays() {
    for c in Vectors.section("days") {
        let got = EntryChecks.days(
            EntryMode(rawValue: c["mode"]!.string!)!, now: Vectors.local(c["now"]!.string!),
            picked: c["picked"]!.array!.map { Vectors.local($0.string!) }, model: Vectors.london)
        #expect(got.map { $0.text + "T00:00:00" } == c["days"]!.array!.map { $0.string! }, "\(c["name"]!.string!)")
    }
}

@Test func requestsAreTheFrozenAppsRequests() {
    for c in Vectors.section("requests") {
        let mode = EntryMode(rawValue: c["mode"]!.string!)!
        let now = Vectors.local(c["now"]!.string!)
        let days = EntryChecks.days(
            mode, now: now, picked: c["picked"]!.array!.map { Vectors.local($0.string!) }, model: Vectors.london)
        let habits = EntryChecks.habits(c["habits"]!.array!.map { Vectors.habit($0.object!) })
        let got = EntryChecks.request(
            mode, text: c["text"]!.string!, now: now, days: days, habits: habits, model: Vectors.london)
        #expect(got == c["request"]!, "\(c["name"]!.string!)")
    }
}

@Test func repliesAreCheckedAsTheFrozenAppChecksThem() throws {
    for c in Vectors.section("cases") {
        let name = c["name"]!.string!
        let habits = c["habits"]!.array!.map { h in
            let o = h.object!
            return NumberedHabit(number: Int(o["id"]!.int!), habit: WordsHabit(id: "h\(o["id"]!.int!)", name: o["name"]!.string!))
        }
        let days = c["days"]!.array!.map { DayKey(parsing: $0.string!)! }
        let reply = try JSON.decode(Data(c["replyJson"]!.string!.utf8))
        let got = EntryChecks.check(
            reply, mode: EntryMode(rawValue: c["mode"]!.string!)!, text: c["text"]!.string!,
            now: Vectors.local(c["now"]!.string!), days: days, habits: habits, model: Vectors.london)
        let kept = c["kept"]!.array!.map { $0.object! }
        #expect(got.dropped == Int(c["dropped"]!.int!), "\(name): dropped")
        #expect(got.entries.count == kept.count, "\(name): kept")
        for (g, w) in zip(got.entries, kept) {
            #expect(Int64(g.number) == w["habit"]!.int!, "\(name)")
            #expect(g.amount == w["amount"]!.number!, "\(name)")
            #expect(g.amountIsInt == w["amountIsInt"]!.bool!, "\(name)")
            #expect(Vectors.localText(g.at) == w["at"]!.string!, "\(name)")
            #expect(Int64((g.at.timeIntervalSince1970 * 1000).rounded()) == w["atMs"]!.int!, "\(name)")
            #expect(g.note == w["note"]?.string, "\(name)")
            #expect(g.triggers == w["triggers"]!.array!.map { $0.string! }, "\(name)")
        }
    }
}

@Test func habitRefusalsAreTheCoachs() {
    for c in Vectors.section("habitRefusals") {
        let shared = c["shared"]!.array?.map { $0.string! }
        let got = EntryChecks.habitRefusal(c["habit"]!.string!, shared: shared)
        #expect(got?.rawValue == c["refusal"]!.string, "\(c["habit"]!.string!) among \(String(describing: shared))")
    }
}
