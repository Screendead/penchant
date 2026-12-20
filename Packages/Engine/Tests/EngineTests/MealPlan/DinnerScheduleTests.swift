import Foundation
import Store
import Testing

@testable import Engine

@Suite struct DinnerScheduleTests {
    let london = TimeZone(identifier: "Europe/London")!

    func at(_ day: String, _ hour: Int, _ minute: Int = 0) -> Int64 {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = london
        let p = day.split(separator: "-").map { Int($0)! }
        return Int64(c.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: hour, minute: minute))!.timeIntervalSince1970 * 1000)
    }

    func week(_ plan: MealPlan, busy: [String: [BusySpan]] = [:], extras: MealExtras? = nil, members: [String] = ["b", "a"]) -> [DinnerDay] {
        DinnerSchedule.week(
            .init(plan: plan, extras: extras, dinnerMinute: 19 * 60, members: members, children: ["kid"], busy: busy, zone: london))
    }

    @Test func aRecipeLinkCarriesIdsOnlyAndReadsBack() throws {
        let link = RecipeLink(householdID: "h1", planID: "2026-12-07", mealID: "2026-12-10.dinner.0a1b2c3d", kind: .prep)
        let url = try #require(link.url)
        #expect(url.absoluteString == "penchant://recipe/h1/2026-12-07/2026-12-10.dinner.0a1b2c3d/prep")
        #expect(RecipeLink(url) == link)
        let own = RecipeLink(householdID: nil, planID: "p", mealID: "m", kind: .eat)
        #expect(own.url?.absoluteString == "penchant://recipe/me/p/m/eat")
        #expect(RecipeLink(try #require(own.url))?.householdID == nil)
        #expect(RecipeLink(URL(string: "penchant://recipe/h1/p/m/cook")!) == nil)
        #expect(RecipeLink(URL(string: "penchant://today")!) == nil)
    }

    @Test func cooksAlternateBySortedUidSoBothPhonesAgree() {
        let plan = PlanFixtures.plan(dinners: [("2026-12-07", "Dal"), ("2026-12-08", "Pie"), ("2026-12-09", "Tacos")])
        let one = week(plan, members: ["b", "a"]), other = week(plan, members: ["a", "b"])
        #expect(one.map(\.cook) == ["a", "b", "a"])
        #expect(one == other)
        let monday = one[0]
        #expect(monday.prep == BusySpan(startMs: at("2026-12-07", 18, 30), endMs: at("2026-12-07", 19)))
        #expect(monday.eating.map(\.eater.id) == ["a", "b", "kid"])
        #expect(monday.conflicts.isEmpty)
    }

    @Test func aStoredCookIsKept() {
        var plan = PlanFixtures.plan(dinners: [("2026-12-07", "Dal")])
        plan.days[0].meals[0].cooks = ["b"]
        #expect(week(plan)[0].cook == "b")
    }

    @Test func aBusyCookHandsOverThenPrepMovesEarlierThenTheDayIsHighlighted() {
        let plan = PlanFixtures.plan(dinners: [("2026-12-07", "Dal")])
        let aBusy = BusySpan(startMs: at("2026-12-07", 18), endMs: at("2026-12-07", 18, 45))
        #expect(week(plan, busy: ["a": [aBusy]])[0].cook == "b")

        let bBusy = BusySpan(startMs: at("2026-12-07", 17, 30), endMs: at("2026-12-07", 18, 50))
        let earlier = week(plan, busy: ["a": [aBusy], "b": [bBusy]])[0]
        #expect(earlier.cook == "a")
        #expect(earlier.prep == BusySpan(startMs: at("2026-12-07", 17, 30), endMs: at("2026-12-07", 18)))
        #expect(earlier.conflicts.isEmpty)

        let afternoon = BusySpan(startMs: at("2026-12-07", 12), endMs: at("2026-12-07", 18, 55))
        let none = week(plan, busy: ["a": [afternoon], "b": [afternoon]])[0]
        #expect(none.cook == nil && none.prep == nil)
        #expect(none.conflicts == [.noPrepTime])
    }

    @Test func someoneOutIsHighlightedUntilTheyAskForAPortion() {
        let plan = PlanFixtures.plan(dinners: [("2026-12-07", "Dal")])
        let out = BusySpan(startMs: at("2026-12-07", 18), endMs: at("2026-12-07", 20, 15))
        let day = week(plan, busy: ["b": [out]])[0]
        #expect(day.cook == "a")
        #expect(day.conflicts == [.out(uid: "b")])
        #expect(!day.eating.contains { $0.eater.id == "b" })

        var extra = MealExtra()
        extra.saved = ["b"]
        let saved = week(plan, busy: ["b": [out]], extras: MealExtras(meals: [(day.ref.id, extra)]))[0]
        #expect(saved.conflicts.isEmpty)
        let late = saved.eating.first { $0.eater.id == "b" }?.block
        #expect(late == BusySpan(startMs: at("2026-12-07", 20, 15), endMs: at("2026-12-07", 20, 45)))

        var left = MealExtra()
        left.eaters = ["a", "kid"]
        #expect(week(plan, busy: ["b": [out]], extras: MealExtras(meals: [(day.ref.id, left)]))[0].conflicts.isEmpty)
    }

    @Test func aMemberWithNoSpansIsFreeAndALeftoverHasNoCook() {
        var plan = PlanFixtures.plan(dinners: [("2026-12-07", "Dal"), ("2026-12-08", "Dal")])
        plan.days[1].meals[0].leftover = "2026-12-07"
        let days = week(plan)
        #expect(days[0].conflicts.isEmpty)
        #expect(days[1].cook == nil && days[1].prep == nil && days[1].conflicts.isEmpty)
        #expect(DinnerSchedule.blocks(days[1]).allSatisfy { $0.kind == .eat })
    }

    @Test func dinnerTimeHoldsAcrossTheClockChange() {
        var plan = PlanFixtures.plan(dinners: [("2026-03-29", "Dal")])
        plan.weekStart = "2026-03-23"
        let day = week(plan)[0]
        #expect(day.eating[0].block.startMs == at("2026-03-29", 19))
        #expect(DinnerSchedule.clock(day.prep!.startMs, zone: london) == "18:30")
    }

    @Test func blocksArePrepForTheCookAndEatingForEachEater() {
        let day = week(PlanFixtures.plan(dinners: [("2026-12-07", "Dal")]))[0]
        let blocks = DinnerSchedule.blocks(day)
        #expect(blocks.map(\.kind) == [.prep, .eat, .eat, .eat])
        #expect(blocks.map(\.who) == ["a", "a", "b", "kid"])
    }

    @Test func calendarSyncMovesItsOwnEventsAndNeverAddsASecond() {
        func block(_ meal: String, _ kind: MealBlock.Kind, _ start: Int64, plan: String = "p") -> CalendarBlock {
            CalendarBlock(link: RecipeLink(householdID: "h", planID: plan, mealID: meal, kind: kind), title: "Dal", startMs: start, endMs: start + 10)
        }
        let found = [
            CalendarSync.Found(eventID: "e1", block: block("m1", .prep, 100)),
            CalendarSync.Found(eventID: "e2", block: block("m1", .eat, 200)),
            CalendarSync.Found(eventID: "e3", block: block("gone", .eat, 300)),
            CalendarSync.Found(eventID: "e4", block: block("m1", .eat, 200, plan: "other")),
        ]
        let steps = CalendarSync.steps(want: [block("m1", .prep, 150), block("m1", .eat, 200), block("m2", .eat, 400)], found: found, planID: "p")
        #expect(steps == [.update(eventID: "e1", block("m1", .prep, 150)), .add(block("m2", .eat, 400)), .delete(eventID: "e3")])
        #expect(CalendarSync.steps(want: [block("m1", .prep, 150)], found: [.init(eventID: "e1", block: block("m1", .prep, 150))], planID: "p").isEmpty)
    }

    @Test func portionsComeFromEachAdultsAimAndEachChildsAge() throws {
        let big = try #require(
            MealTargets.read(
                .object(JSONObject(["proteinLowG": .int(100), "proteinAimLowG": .int(140), "proteinAimHighG": .int(160), "fatLowG": .int(50), "fatHighG": .int(90), "meals": .int(3)]))))
        let grams = Portions.grams(dishGrams: 1200, servings: 3, adults: ["a": big, "b": nil], childMonths: ["kid": 70, "baby": 10])
        #expect(grams.map(\.who) == ["a", "b", "baby", "kid"])
        #expect(grams.map(\.grams) == [570, 400, 100, 200])
        #expect(Portions.grams(dishGrams: 0, servings: 3, adults: ["a": nil], childMonths: [:]).isEmpty)
    }
}
