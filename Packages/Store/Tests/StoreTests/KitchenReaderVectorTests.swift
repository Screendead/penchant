import Foundation
import Testing

@testable import Store

/// Vectors 13, 18 and 22 for the dependent and meal plan readers, the money fields and the spend figures.
@Suite struct KitchenReaderVectors {
    static let london = TimeZone(identifier: "Europe/London")!

    static func check(_ file: String, _ reader: String, count: Int, _ read: (JSONValue) -> JSONObject?) throws {
        let cases = try Fixtures.cases(file).filter { $0["reader"]?.string == reader }
        #expect(cases.count == count, "\(reader): case count")
        for c in cases {
            let input = try JSON.decode(Data(try c.text("inputJson").utf8))
            let got = read(input)
            #expect((got.map(JSONValue.object) ?? .null) == c["parsed"], "\(c.name)")
        }
    }

    @Test func dependents() throws {
        try Self.check("18-reader-tolerance.json", "dependent", count: 103) { Dependent.read($0)?.json }
    }

    @Test func mealPlans() throws {
        try Self.check("18-reader-tolerance.json", "mealPlan", count: 133) { MealPlan.read($0)?.json }
    }

    @Test func mealPlanPrices() throws {
        try Self.check("22-money-fields.json", "mealPlanPrices", count: 144) { MealPlan.read($0)?.json }
    }

    @Test func foodSpend() throws {
        try Self.check("22-money-fields.json", "foodSpend", count: 69) { FoodSpend.read($0)?.json }
    }

    @Test func foodBudget() throws {
        try Self.check("22-money-fields.json", "foodBudget", count: 22) { FoodBudget.read($0)?.json }
    }

    /// The profile's own fields as `json` writes them, and the money fields read from `rest` as Dart reads them.
    @Test func trainingProfileMoney() throws {
        let cases = try Fixtures.cases("22-money-fields.json").filter { $0["reader"]?.string == "trainingProfileMoney" }
        #expect(cases.count == 9)
        for c in cases {
            let input = try #require(try JSON.decode(Data(try c.text("inputJson").utf8)).object)
            let parsed = try #require(c["parsed"]?.object)
            let p = try #require(TrainingProfile.read(input, zone: Self.london), "\(c.name)")
            var own = parsed
            own["buying"] = nil
            own["foodBudget"] = nil
            #expect(p.json == own, "\(c.name): profile")
            #expect(p.buying.map { JSONValue.string($0.rawValue) } == parsed["buying"], "\(c.name): buying")
            #expect(p.foodBudget.map { JSONValue.object($0.json) } == parsed["foodBudget"], "\(c.name): budget")
        }
    }

    @Test func spendFigures() throws {
        let cases = try Fixtures.cases("22-money-fields.json").filter { $0["reader"]?.string == "spendFigures" }
        #expect(cases.count == 4)
        let figures = SpendFigures(zone: Self.london)
        for c in cases {
            let shops = try #require(c["shops"]?.array).map { v in
                let o = v.object!
                return LoggedFoodSpend(
                    id: o["id"]!.string!,
                    entry: FoodSpend(
                        atMs: o["at"]!.int!, total: o["total"]!.number!, currency: o["currency"]!.string!, shop: nil,
                        note: nil, via: .typed))
            }
            let today = try #require(DayKey(parsing: String(try c.text("today").prefix(10))))
            let currency = SpendFigures.currency(shops, fallback: "GBP")
            #expect(.string(currency) == c["currency"], "\(c.name): currency")
            let weeks = figures.weeks(shops, today: today, currency: currency)
            let weeksJson = JSONValue.array(
                weeks.map {
                    .object(
                        JSONObject([
                            "weekStart": .string($0.weekStart.text), "total": .double($0.total), "shops": .int(Int64($0.shops)),
                        ]))
                })
            #expect(weeksJson == c["weeks"], "\(c.name): weeks")
            #expect(
                .int(Int64(figures.otherCurrencyShops(shops, today: today, currency: currency))) == c["otherCurrencyShops"],
                "\(c.name): other currency")
            let coach = figures.coachJson(shops, today: today, fallbackCurrency: "GBP")
            #expect((coach.map(JSONValue.object) ?? .null) == c["coach"], "\(c.name): coach")
            let withBudget = figures.coachJson(shops, today: today, fallbackCurrency: "GBP", budget: 123.45)
            #expect((withBudget.map(JSONValue.object) ?? .null) == c["coachWithBudget"], "\(c.name): coach with budget")
            #expect(
                .array(SpendFigures.newestFirst(shops).map { .string($0.id) }) == c["newestFirstIds"], "\(c.name): newest first")
        }
    }

    /// Vector 13's dependents and meal plans, personal and household: opened, read, and written back byte for byte.
    @Test func storedDocuments() throws {
        var seen = 0
        for c in try Fixtures.cases("13-more-stored-documents.json") where c["field"]?.string == "sealed" {
            let path = try c.text("path")
            let shelf = path.split(separator: "/").dropLast().last.map(String.init) ?? ""
            let read: (JSONValue) -> JSONObject?
            switch shelf {
            case "dependents": read = { Dependent.read($0)?.json }
            case "mealPlans": read = { MealPlan.read($0)?.json }
            default: continue
            }
            seen += 1
            let plaintext = try EnvelopeCase(c).openFile()
            let written = read(try JSON.decode(plaintext))
            #expect(written == c["parsed"]?.object, "\(c.name): parsed model")
            #expect(written.map(JSON.encode) == plaintext, "\(c.name): written back byte for byte")
        }
        #expect(seen == 4)
    }

    /// Branches no vector reaches, each from the Dart source: the milk ladder, the main milk, allergies.
    @Test func ladderAndMilkFromTheDart() throws {
        let base = #"{"v":1,"name":"A","born":"2024-05-01","eats":true,"nameToCoach":false,"at":5"#
        func read(_ extra: String) throws -> JSONObject? {
            Dependent.read(try JSON.decode(Data((base + extra + "}").utf8)))?.json
        }
        for (ladder, reads) in [
            (#"{"step":0}"#, true), (#"{"step":6}"#, true), (#"{"step":7}"#, false), (#"{"step":-1}"#, false),
            (#"{"step":2.0}"#, false), (#"{"step":2,"at":"2026-02-28","by":"dietitian"}"#, true),
            (#"{"step":2,"at":"2026-02-30"}"#, false), (#"{"step":2,"at":20260228}"#, false),
            (#"{"step":2,"at":null,"by":null}"#, true), (#"{"step":2,"by":"nurse"}"#, false), ("null", true),
        ] {
            #expect(try (read(",\"ladder\":" + ladder) != nil) == reads, "ladder \(ladder)")
        }
        #expect(
            try read(#","ladder":{"by":"parent","step":3,"at":"2026-01-05"}"#)?["ladder"]
                == .object(JSONObject(["step": .int(3), "at": .string("2026-01-05"), "by": .string("parent")])))
        for (milk, reads) in [
            (#"{"kind":"formula","formula":" Brand  X ","ml":1500}"#, true), (#"{"kind":"formula","ml":1501}"#, false),
            (#"{"kind":"cows","ml":0}"#, true), (#"{"kind":"cows","ml":-1}"#, false), (#"{"kind":"cows","ml":500.0}"#, false),
            (#"{"kind":"plant","plant":"rice"}"#, false), (#"{"kind":"plant","plant":"oat"}"#, true),
            (#"{"kind":"goat"}"#, false), (#"{"kind":"formula","formula":""}"#, false),
        ] {
            #expect(try (read(",\"mainMilk\":" + milk) != nil) == reads, "milk \(milk)")
        }
        #expect(
            try read(#","mainMilk":{"plant":"oat","ml":300,"formula":" Brand  X ","kind":"formula"}"#)?["mainMilk"]
                == .object(
                    JSONObject([
                        "kind": .string("formula"), "formula": .string("Brand X"), "ml": .int(300), "plant": .string("oat"),
                    ])))
        let allergy = try read(#","allergies":[{"name":"milk","kind":"non_ige","aliases":["dairy"]},{"name":"egg","kind":"ige","aliases":[]}]"#)
        #expect(
            allergy?["allergies"]
                == .array([
                    .object(JSONObject(["name": .string("milk"), "kind": .string("non_ige"), "aliases": .array([.string("dairy")])])),
                    .object(JSONObject(["name": .string("egg"), "kind": .string("ige")])),
                ]))
        #expect(try read(#","allergies":[{"name":"milk"}]"#) == nil, "kind is required")
        #expect(try read(#","allergies":[{"name":"milk","kind":"nonIge"}]"#) == nil, "kind's wire value")
        #expect(try read(#","allergies":[]"#)?["allergies"] == nil, "an empty list reads as none")
    }

    /// The stored household parts of a plan no vector reaches, each from the Dart source.
    @Test func householdPlanFromTheDart() throws {
        let cooked =
            #""slot":"dinner","name":"Soup","servings":2,"per":{"kcal":400,"proteinG":20,"carbG":50,"fatG":10,"fibreG":8},"minutes":30,"ingredients":[{"name":"lentils","amount":150,"unit":"g"}],"steps":["a","b","c"]"#
        func plan(_ meal: String, top: String = "") throws -> JSONObject? {
            let text = #"{"weekStart":"2026-11-02","kcal":2200,"days":[{"day":"2026-11-02","meals":["#
                + meal + #"]}],"at":7"# + top + "}"
            return MealPlan.read(try JSON.decode(Data(text.utf8)))?.json
        }
        let full = try #require(
            try plan(
                "{" + cooked
                    + #","cook":["uid-b","uid-a"],"portions":{"uid-b":1.5,"uid-a":0.25},"made":{"at":9,"by":"uid-a"},"children":{"kid-1":0.5}}"#,
                top: #","kcals":{"uid-b":2000,"uid-a":2500}"#))
        let meal = try #require(full["days"]?.array?.first?.object?["meals"]?.array?.first?.object)
        #expect(meal.keys == ["slot", "name", "servings", "per", "minutes", "ingredients", "steps", "cook", "portions", "made", "children"])
        #expect(meal["cook"] == .array([.string("uid-a"), .string("uid-b")]))
        #expect(meal["portions"] == .object(JSONObject(["uid-b": .double(1.5), "uid-a": .double(0.25)])))
        #expect(meal["per"]?.object?["kcal"] == .double(400))
        #expect(full["kcals"] == .object(JSONObject(["uid-b": .int(2000), "uid-a": .int(2500)])))
        #expect(full.keys == ["v", "weekStart", "kcal", "kcals", "days", "at"])

        let leftover = #""slot":"lunch","name":"Soup","leftover":"2026-11-02""#
        #expect(try plan("{" + leftover + "}") != nil)
        #expect(try plan("{" + leftover + #","cook":["uid-a"]}"#) == nil, "a leftover has no cook")
        #expect(try plan("{" + cooked + #","leftover":null}"#) == nil, "a cooked meal has no leftover key")
        #expect(try plan("{" + cooked + #","time":"07:30"}"#) != nil)
        #expect(try plan("{" + cooked + #","time":"24:00"}"#) == nil)
        #expect(try plan("{" + cooked + #","portions":{"uid-a":0.3}}"#) == nil, "portions in quarters")
        #expect(try plan("{" + cooked + #","portions":{}}"#) == nil)
        #expect(try plan("{" + cooked + #","children":{"kid-1":0}}"#) == nil, "a child's servings above 0")
        #expect(try plan("{" + cooked + #","children":{"kid-1":4.25}}"#) == nil)
        #expect(try plan("{" + cooked + #","children":{"kid-1":1},"childOnly":true}"#)?["days"] != nil)
        #expect(try plan("{" + cooked + #","childOnly":true}"#) == nil, "child-only needs children")
        #expect(try plan("{" + cooked + #","children":{"kid-1":1},"portions":{"uid-a":1},"childOnly":true}"#) == nil)
        #expect(try plan("{" + cooked + #","children":{"kid-1":1},"childOnly":false}"#) == nil)
        #expect(try plan("{" + cooked + #","made":{"at":9,"by":"uid-a","x":1}}"#) == nil)
        #expect(try plan("{" + cooked + #","cook":["a","b","c"]}"#) == nil)
        let twice = try plan("{" + cooked + #","cook":["uid-a","uid-a"]}"#)
        #expect(twice?["days"]?.array?.first?.object?["meals"]?.array?.first?.object?["cook"] == .array([.string("uid-a")]))
        #expect(try plan("{" + cooked + "}", top: #","kcals":{"a":2000,"b":2000,"c":2000}"#) == nil)
        #expect(try plan("{" + cooked + "}", top: #","currency":"GBP""#)?["currency"] == nil, "no prices, no currency")
        #expect(try plan("{" + cooked + "}", top: #","currency":"gbp""#) == nil, "a bad currency refuses even without prices")
    }
}
