import Foundation
import Store
import Testing

@testable import Engine

/// The words that refuse a child's meal are `functions/coach/children.js`'s: the coach fixture's `childFood` holds
/// both to them, as `test/train_child_food_test.dart` does on master.
@Suite struct ChildFoodTests {
    static let lists: JSONObject = {
        let data = try! Data(contentsOf: MilkLadderTests.root.appendingPathComponent("functions/coach_talk_fixture.json"))
        return try! JSON.decode(data).object!["childFood"]!.object!
    }()

    static func words(_ key: String) -> [String] { lists[key]!.array!.map { $0.string! } }

    static func rules(_ key: String) -> [[String]] {
        lists[key]!.array!.flatMap { r in ["words", "before", "after"].map { k in r.object![k]!.array!.map { $0.string! } } }
    }

    static func child(_ allergy: String, born: String = "2025-11-01", soya: Bool? = nil) -> Dependent {
        var o = JSONObject([
            "v": .int(1), "name": .string("Sam"), "born": .string(born), "eats": .bool(true), "nameToCoach": .bool(false),
            "at": .int(1), "allergies": .array([.object(JSONObject(["name": .string(allergy), "kind": .string("ige")]))]),
        ])
        if let soya { o["soya"] = .bool(soya) }
        return Dependent.read(.object(o))!
    }

    static let today = DayKey(parsing: "2026-12-20")!

    @Test func theListsAreTheServers() {
        #expect(ChildFood.milk == Self.words("milk"))
        #expect(ChildFood.soya == Self.words("soya"))
        #expect(ChildFood.egg == Self.words("egg"))
        #expect(ChildFood.nut == Self.words("nut"))
        #expect(ChildFood.peanut == Self.words("peanut"))
        #expect(ChildFood.sesame == Self.words("sesame"))
        #expect(ChildFood.plant == Self.words("plant"))
        #expect(ChildFood.milkAfter == Self.words("after"))
        #expect(ChildFood.unverified == Self.words("unverified"))
        #expect(ChildFood.freeFrom == Self.words("freeFrom"))
        #expect(ChildFood.synonyms == Self.lists["synonyms"]!.object!.entries.reduce(into: [:]) { $0[$1.0] = $1.1.string! })
        #expect(ChildFood.underFive.flatMap { [$0.words, $0.before, $0.after] } == Self.rules("underFive"))
        #expect(ChildFood.underSixteen.flatMap { [$0.words, $0.before, $0.after] } == Self.rules("underSixteen"))
    }

    @Test func plantVersionsPassByNameAndEveryAnimalMilkIsRefused() {
        let kid = Self.child("milk", born: "2025-11-01", soya: false)
        func code(_ name: String) -> String? { ChildFood.refusal(name, child: kid, today: Self.today)?.code }
        for ok in [
            "Coconut milk", "Cocoa butter", "Butter beans", "Butternut squash", "Cream of tartar", "Dairy-free cheese",
            "Ground almonds", "Lemon juice", "Sugar snap peas",
        ] {
            #expect(code(ok) == nil, "\(ok)")
        }
        for no in ["Lactose-free milk", "Goat's milk", "Goat\u{2019}s milk", "Buttered toast", "Crème fraîche", "Parmesan", "Soya yoghurt"] {
            #expect(code(no) == "child_allergen", "\(no)")
        }
        #expect(code("Whole almonds") == "child_food")
        #expect(code("Rice drink") == "child_food")
        #expect(code("Naan") == "child_unverified")
        for compound in ["Cheesecake", "Milkshake", "Buttercream", "Shortbread"] {
            #expect(code(compound) == "child_allergen", "\(compound)")
        }
        #expect(code("Flatbread") == "child_unverified")
        func refused(_ allergy: String, _ food: String) -> String? {
            ChildFood.refusal(food, child: Self.child(allergy, born: "2020-12-01"), today: Self.today)?.code
        }
        #expect(refused("dairy", "Butter") == "child_allergen")
        #expect(refused("eggs", "Egg noodles") == "child_allergen")
        #expect(refused("soy", "Tofu") == "child_allergen")
        #expect(refused("peanuts", "Peanut butter") == "child_allergen")
        #expect(refused("nuts", "Ground almonds") == "child_allergen")
        #expect(refused("nuts", "Nutmeg") == nil)
        #expect(ChildFood.milkWord(in: "Oat milk") == nil)
        #expect(ChildFood.milkWord(in: "Greek yoghurt") == "yoghurt")
    }

    @Test func theAgeRulesTurnOffAtFiveAndSixteen() {
        func code(_ food: String, born: String) -> String? {
            ChildFood.refusal(food, child: Self.child("sesame", born: born), today: Self.today)?.code
        }
        #expect(code("Honey toast", born: "2021-12-21") == "child_food")
        #expect(code("Honey toast", born: "2021-12-20") == nil)
        #expect(code("Grilled swordfish", born: "2010-12-21") == "child_food")
        #expect(code("Grilled swordfish", born: "2010-12-20") == nil)
        #expect(code("Dairy-free naan", born: "2024-01-01") == nil)
    }

    @Test func aCheckedNameIsNotUnverified() throws {
        var o = Self.child("milk", born: "2020-01-01").json
        o["checked"] = .array([.string("Seeded bread")])
        let kid = try #require(Dependent.read(.object(o)))
        #expect(ChildFood.refusal("seeded  BREAD", child: kid, today: Self.today) == nil)
        #expect(ChildFood.refusal("Brown bread", child: kid, today: Self.today)?.code == "child_unverified")
    }
}
