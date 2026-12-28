import Foundation
import Store

/// Six and a half weeks of made-up meals with their figures, a few days left empty and today only begun, for renders of
/// the food pages.
public enum FoodSeed {
    /// A made-up can kept from its label, 37 mg of caffeine per 100 ml, that one of `habitID` counts.
    public static func drink(_ runner: ActionRunner, ctx: ActionContext, habitID: String?) async throws {
        var o = JSONObject([
            "name": .string("Zorba Quill Mango"), "brand": .string("Zorba"), "unit": .string("ml"), "serving": .int(500), "pack": .int(500),
            "source": .string("label"), "at": .int(RecordRules.ms(ctx.now) - 9 * 86_400_000),
            "per100": .object(JSONObject([
                "kcal": .int(22), "proteinG": .int(0), "carbG": .double(5.2), "sugarG": .double(5.2), "fatG": .int(0), "caffeineMg": .int(37),
            ])),
        ])
        if let habitID {
            o["counts"] = .object(JSONObject([
                "size": .int(500), "habits": .array([.object(JSONObject(["habit": .string(habitID), "amount": .int(1)]))]),
            ]))
        }
        guard let food = CoachState.read(.object(JSONObject(["foods": .array([.object(o)])]))).foods.first else { return }
        try await FoodRules.commit(ActionID("seed"), in: runner.journal, ctx: ctx, sealer: runner.sealer) { $0.foods = FoodRules.with(food, in: $0.foods) }
    }

    private typealias Food = (name: String, kcal: Double, protein: Double, carb: Double, fat: Double, fibre: Double, sugar: Double, salt: Double)

    private static let breakfasts: [Food] = [
        ("Porridge and berries", 470, 27, 58, 9, 8, 14, 0.3), ("Skyr and granola", 420, 31, 49, 10, 6, 17, 0.4),
        ("Eggs on toast", 520, 34, 36, 22, 5, 4, 1.4),
    ]
    private static let lunches: [Food] = [
        ("Chicken wrap", 640, 49, 52, 19, 6, 6, 1.7), ("Lentil soup and bread", 510, 24, 74, 11, 14, 9, 1.9),
        ("Tuna rice bowl", 690, 52, 71, 16, 7, 8, 1.6), ("Leftovers", 640, 47, 60, 20, 8, 9, 1.5),
    ]
    private static let dinners: [Food] = [
        ("Chilli with rice", 760, 58, 82, 22, 13, 12, 1.8), ("Salmon traybake", 720, 57, 48, 32, 9, 10, 1.2),
        ("Mushroom risotto", 740, 21, 98, 25, 5, 6, 2.1), ("Roast chicken", 860, 66, 58, 34, 8, 9, 1.6),
    ]
    private static let snacks: [Food] = [
        ("Protein yoghurt", 160, 20, 12, 3, 0, 10, 0.2), ("Apple and peanut butter", 240, 7, 25, 14, 5, 19, 0.2), ("Protein bar", 210, 20, 18, 7, 5, 3, 0.4),
    ]

    public static func seed(_ runner: ActionRunner, uid: String, today: DayKey, start: (DayKey) -> Date) async {
        func meal(_ food: Food, _ day: DayKey, _ time: String, _ n: Int) async {
            let item: JSONValue = .object(JSONObject([
                "name": .string(food.name), "amount": .int(1), "unit": .string("serving"), "est": .bool(false),
                "nutrients": .object(JSONObject([
                    "kcal": .double(food.kcal), "proteinG": .double(food.protein), "carbG": .double(food.carb), "fatG": .double(food.fat),
                    "fibreG": .double(food.fibre), "sugarG": .double(food.sugar), "saltG": .double(food.salt),
                ])),
            ]))
            let at = start(day).addingTimeInterval(Double(Int(time.prefix(2))! * 60 + Int(time.suffix(2))!) * 60)
            let body = JSONObject([
                "v": .int(1), "day": .string(day.text), "time": .string(time), "text": .string(food.name), "items": .array([item]),
                "at": .int(Int64(at.timeIntervalSince1970 * 1000)),
            ])
            if let write = try? Writes.createRecord(
                .meals, id: "lived-\(n)-\(time.prefix(2))", ownerID: uid, createdAt: at, content: body, sealer: runner.sealer)
            {
                try? await runner.journal.apply(write, action: "seed")
            }
        }
        for back in 1...45 where back % 11 != 6 {
            let day = today.adding(days: -back)
            let late = back % 7 < 2
            await meal(breakfasts[back % 3], day, late ? "09:10" : "07:40", back)
            await meal(lunches[back % 4], day, "12:50", back)
            if back % 4 != 0 { await meal(snacks[back % 3], day, "16:20", back) }
            if back % 2 == 0 { await meal(snacks[2], day, "21:10", back) }
            await meal(dinners[(back * 3) % 4], day, late ? "20:15" : "19:05", back)
        }
        await meal(snacks[2], today, "09:05", 0)
        await meal(breakfasts[1], today, "07:35", 0)
    }
}
