import Foundation
import Store
import Testing

@testable import Engine

@Suite struct DinnerScheduleTests {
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
}
