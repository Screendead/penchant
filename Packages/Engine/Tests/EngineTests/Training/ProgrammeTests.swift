import Foundation
import Store
import Testing

@testable import Engine

@Test func programmeTableMatchesTheFrozenApp() throws {
    let cases = TrainingVectors.programme
    #expect(cases.count == 32)
    #expect(programmeWeeks() == 16)
    for c in cases {
        let o = try #require(c.object)
        let name = o["name"]!.string!
        let week = Int(o["week"]!.int!)
        let kit = try equipment(o["equipment"])
        let cardio = try #require(CardioActivity(rawValue: o["cardio"]!.string!))
        #expect(isLighterWeek(week) == o["lighterWeek"]!.bool!, "\(name): lighter")
        #expect(isDailyWeek(week) == o["dailyWeek"]!.bool!, "\(name): daily")
        #expect(snacksPerDay(week) == Int(o["snacksPerDay"]!.int!), "\(name): snacks")
        let got = JSONValue.array(weekSessions(week, equipment: kit, cardio: cardio).map { .object(planJSON($0)) })
        let diff = firstDifference(got, o["sessions"]!)
        #expect(diff == nil, "\(name)\(diff ?? "")")
    }
}

@Test func readinessMatchesTheFrozenApp() throws {
    let cases = try TrainingVectors.load("16-training-readiness")
    #expect(cases.count == 14)
    var signals = 0
    var applied = 0
    for c in cases {
        let o = try #require(c.object)
        let name = o["name"]!.string!
        if let today = o["today"]?.string {
            let i = try #require(o["inputs"]?.object)
            func days<T>(_ key: String, _ field: String, _ make: (DayKey, Double) -> T) throws -> [T] {
                try (i[key]?.array ?? []).map {
                    let s = try #require($0.object)
                    return make(try #require(DayKey(parsing: s["day"]!.string!)), try #require(s[field]?.number))
                }
            }
            let inputs = RecoveryInputs(
                hrv: try days("hrv", "sdnnMs") { (day: $0, sdnnMs: $1) },
                restingHr: try days("restingHr", "bpm") { (day: $0, bpm: $1) },
                sleepHoursLastNight: i["sleepHoursLastNight"]?.number,
                alcoholGramsLastEvening: i["alcoholGramsLastEvening"]?.number, bodyKg: i["bodyKg"]?.number)
            let got = readinessFrom(inputs, today: try #require(DayKey(parsing: today)))
            #expect(got.level.rawValue == o["level"]!.string!, "\(name): level")
            #expect(got.reasons == o["reasons"]!.array!.map { $0.string! }, "\(name): reasons")
            signals += 1
        } else {
            let level = try #require(ReadinessLevel(rawValue: o["level"]!.string!))
            let plans =
                weekSessions(3, equipment: [], cardio: .walking)
                + weekSessions(9, equipment: [.dumbbells], cardio: .walking)
            let got = JSONValue.array(
                plans.map { p in
                    var j = JSONObject()
                    j["from"] = .string(p.key)
                    for (k, v) in planJSON(applyReadiness(p, Readiness(level))) { j[k] = v }
                    return .object(j)
                })
            let diff = firstDifference(got, o["eased"]!)
            #expect(diff == nil, "\(name)\(diff ?? "")")
            applied += 1
        }
    }
    #expect(signals == 11 && applied == 3)
}

@Test func everyKitsStrengthMenuAddsEachExerciseOnceWithAWarmUp() {
    for kit in [Set<Equipment>(), [.dumbbells], [.kettlebell, .band], Set(Equipment.allCases)] {
        let menu = strengthMenu(kit: kit)
        #expect(Set(menu.map(\.id)).count == menu.count, "\(kit): an exercise twice")
        #expect(!menu.isEmpty)
        for week in 1...20 {
            for m in menu {
                let spec = strengthSession(m.id, week: week, kit: kit)
                #expect(spec?.warmup.first?.seconds == 300, "\(m.id) week \(week)")
                #expect(spec?.groups.first?.steps.map(\.variant) == [m.id])
                #expect(spec?.groups.first?.steps.first?.sets != nil)
            }
        }
    }
    #expect(strengthSession("goblet-squat-db", week: 5, kit: []) == nil, "the kit can't do it")
}
