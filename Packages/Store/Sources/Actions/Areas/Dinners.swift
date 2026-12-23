import Foundation
import Store

extension ActionArea {
    /// `dinner.setTime`, `dinners.save`, `household.eveningSpans`: the dinner time, the week's schedule and this
    /// member's shared evenings. Each is the person's own tap on a page.
    static var dinners: ActionArea {
        ActionArea(
            actions: [DinnerSetTime.self, DinnersSave.self, EveningSpansShare.self],
            what: [
                (DinnerSetTime.id, "The dinner time"), (DinnersSave.id, "Who cooks and when"),
                (EveningSpansShare.id, "Your busy evenings"),
            ])
    }
}

enum DinnerShelves {
    /// Reads, builds and applies once more on a conflict. A household's change needs the server and is never queued:
    /// offline `ShelfError.notReached` reaches the page, which says nothing was saved.
    static func commit(
        _ action: ActionID, in journal: Journal, _ make: (any FoodShelves) async throws -> [ShelfChange]
    ) async throws {
        let shelves = try await journal.foodShelves()
        for attempt in 0..<2 {
            let changes = try await make(shelves)
            guard !changes.isEmpty else { return }
            do {
                try await shelves.apply(changes, action: action.rawValue)
                return
            } catch ShelfError.conflict where attempt == 0 {
                continue
            }
        }
        throw PlanRefusal(code: .changed)
    }

    static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .shape: "That isn't a dinner time."
        case .gone: "That week's plan is gone."
        case .changed: "The plan changed on the other phone. Open it again."
        case .locked: "A newer version of Penchant wrote this. Update Penchant to change it."
        default: TrainingWords.common(code)
        }
    }
}

/// `dinner.setTime`: the one dinner time. A household's on its `settings/dinner` shelf, a person alone's in their
/// app state.
public enum DinnerSetTime: Action {
    public struct Input: Codable, Sendable, Equatable {
        /// Minutes after midnight.
        public var minute: Int
        public init(minute: Int) { self.minute = minute }
    }

    public static let id = ActionID("dinner.setTime")
    public static let policy = ApplyPolicy.now(undo: 0)
    public static let entryPoints: [EntryPoint] = [.route("food.dinners"), .route("food.settings"), .route("household"), .coach]
    public static let schema = Schema.object(properties: [("minute", .integer(minimum: 0, maximum: 1439))], required: ["minute"])
    public static let codes: [RefusalCode] = [.shape, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard (0..<1440).contains(i.minute) else { return [.shape] }
        if try await journal.foodShelves().home.shared { return [] }
        return try await journal.appState()?.state.writable == false ? [.locked] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        let shelves = try await journal.foodShelves()
        guard case .household = shelves.home else {
            try await AppStateEdit.write(
                { $0["dinnerMinute"] = .int(Int64(i.minute)) }, action: id, in: journal, ctx: ctx, sealer: sealer)
            return Change(writes: [], refs: [RecordRef(.appState, ctx.person)], undo: nil)
        }
        try await DinnerShelves.commit(id, in: journal) { shelves in
            let doc = try await shelves.doc(.dinner, id: "dinner")
            var settings = doc.flatMap { DinnerSettings.read(.object($0.body)) } ?? DinnerSettings(minute: i.minute)
            settings.minute = i.minute
            return [.put(.dinner, id: "dinner", body: settings.json, basedOn: doc?.rev, createdAtMs: ms(ctx.now))]
        }
        return Change(writes: [], refs: [], undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        String(format: "Dinner at %02d:%02d.", i.minute / 60, i.minute % 60)
    }

    public static func words(_ code: RefusalCode) -> String? { DinnerShelves.words(code) }
}

/// `dinners.save`: the week as "The week" scheduled it. The cook goes in the plan meal's own `cook` field, where
/// the frozen app's Tonight reads it (households only: a personal plan has no cook); prep, eaters, saved portions,
/// each block and each portion go in the plan's `MealExtras`. One transaction in a household.
public enum DinnersSave: Action {
    public struct Block: Codable, Sendable, Equatable {
        public var kind: String
        public var who: String
        public var start: Int64
        public var end: Int64
        public init(kind: MealBlock.Kind, who: String, start: Int64, end: Int64) {
            self.kind = kind.rawValue
            self.who = who
            self.start = start
            self.end = end
        }
    }

    public struct Portion: Codable, Sendable, Equatable {
        public var who: String
        public var grams: Double
        public init(who: String, grams: Double) {
            self.who = who
            self.grams = grams
        }
    }

    public struct Meal: Codable, Sendable, Equatable {
        public var mealId: String
        public var cook: String?
        public var prepStart: String?
        public var prepMinutes: Int?
        public var eaters: [String]
        public var saved: [String]
        public var blocks: [Block]
        /// Empty keeps the portions already stored.
        public var portions: [Portion]
        public init(
            mealId: String, cook: String?, prepStart: String?, prepMinutes: Int?, eaters: [String], saved: [String], blocks: [Block],
            portions: [Portion] = []
        ) {
            self.mealId = mealId
            self.cook = cook
            self.prepStart = prepStart
            self.prepMinutes = prepMinutes
            self.eaters = eaters
            self.saved = saved
            self.blocks = blocks
            self.portions = portions
        }
    }

    public struct Input: Codable, Sendable, Equatable {
        public var planId: String
        public var meals: [Meal]
        public init(planId: String, meals: [Meal]) {
            self.planId = planId
            self.meals = meals
        }
    }

    public static let id = ActionID("dinners.save")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.route("food.dinners")]
    static let id40 = Schema.string(minUTF16: 1, maxUTF16: 128)
    public static let schema = Schema.object(
        properties: [
            ("planId", id40),
            (
                "meals",
                .array(
                    items: .object(
                        properties: [
                            ("mealId", id40), ("cook", .nullable(id40)), ("prepStart", .nullable(.string(pattern: "^[0-2][0-9]:[0-5][0-9]$"))),
                            ("prepMinutes", .nullable(.integer(minimum: 1, maximum: Int64(PlanBounds.maxMinutes)))),
                            ("eaters", .array(items: id40, maxItems: 8)), ("saved", .array(items: id40, maxItems: 2)),
                            (
                                "blocks",
                                .array(
                                    items: .object(
                                        properties: [
                                            ("kind", .string(values: ["prep", "eat"])), ("who", id40), ("start", .integer(minimum: 0)),
                                            ("end", .integer(minimum: 0)),
                                        ], required: ["kind", "who", "start", "end"]), maxItems: 16)
                            ),
                            (
                                "portions",
                                .array(
                                    items: .object(
                                        properties: [("who", id40), ("grams", .number(exclusiveMinimum: 0, maximum: 5000))],
                                        required: ["who", "grams"]), maxItems: 8)
                            ),
                        ], required: ["mealId", "eaters", "saved", "blocks", "portions"]), maxItems: 21)
            ),
        ], required: ["planId", "meals"])
    public static let codes: [RefusalCode] = [.shape, .gone, .changed, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        let shelves = try await journal.foodShelves()
        guard let doc = try await shelves.doc(.mealPlans, id: i.planId), let plan = MealPlan.read(.object(doc.body)) else { return [.gone] }
        let ids = Set(PlannedMealRef.all(in: plan).map(\.ref.id))
        return i.meals.allSatisfy({ ids.contains($0.mealId) && $0.blocks.allSatisfy { $0.start < $0.end } }) ? [] : [.shape]
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await DinnerShelves.commit(id, in: journal) { shelves in
            guard let planDoc = try await shelves.doc(.mealPlans, id: i.planId), let plan = MealPlan.read(.object(planDoc.body)) else {
                throw PlanRefusal(code: .gone)
            }
            let extrasDoc = try await shelves.doc(.mealExtras, id: i.planId)
            var extras = extrasDoc.flatMap { MealExtras.read(.object($0.body)) } ?? MealExtras()
            var body = planDoc.body
            for m in i.meals {
                guard let found = PlannedMealRef.find(m.mealId, in: plan) else { continue }
                if shelves.home.shared, let cook = m.cook, found.meal.leftover == nil {
                    body = settingCook(body, ref: found.ref, cook: cook)
                }
                var extra = extras[m.mealId] ?? MealExtra()
                extra.prepStart = m.prepStart
                extra.prepMinutes = m.prepMinutes
                extra.eaters = m.eaters
                extra.saved = m.saved
                extra.blocks = m.blocks.compactMap { b in
                    MealBlock.Kind(rawValue: b.kind).map { MealBlock(kind: $0, who: b.who, startMs: b.start, endMs: b.end) }
                }
                if !m.portions.isEmpty { extra.portions = m.portions.map { ($0.who, $0.grams) } }
                if let at = extras.meals.firstIndex(where: { $0.id == m.mealId }) {
                    extras.meals[at].extra = extra
                } else {
                    extras.meals.append((m.mealId, extra))
                }
            }
            var changes: [ShelfChange] = []
            if body != planDoc.body {
                changes.append(.put(.mealPlans, id: i.planId, body: body, basedOn: planDoc.rev, createdAtMs: ms(ctx.now)))
            }
            changes.append(.put(.mealExtras, id: i.planId, body: extras.json, basedOn: extrasDoc?.rev, createdAtMs: ms(ctx.now)))
            return changes
        }
        return Change(writes: [], refs: [], undo: nil)
    }

    /// The plan's stored body with one cooked meal's `cook` set to `[cook]`, every other key as it was: the frozen
    /// app refuses a key it does not know, and a key this build does not know must survive.
    static func settingCook(_ body: JSONObject, ref: PlannedMealRef, cook: String) -> JSONObject {
        guard let days = body["days"]?.array else { return body }
        var done = false
        let next = days.map { dayValue -> JSONValue in
            guard !done, var day = dayValue.object, day["day"]?.string == ref.day, let meals = day["meals"]?.array else { return dayValue }
            day["meals"] = .array(
                meals.map { mealValue in
                    guard !done, var meal = mealValue.object, meal["slot"]?.string == ref.slot.rawValue, meal["leftover"] == nil,
                        let name = meal["name"]?.string, sameName(name) == sameName(ref.name)
                    else { return mealValue }
                    done = true
                    meal["cook"] = .array([.string(cook)])
                    return .object(meal)
                })
            return .object(day)
        }
        var out = body
        out["days"] = .array(next)
        return out
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String { "Saved." }

    public static func words(_ code: RefusalCode) -> String? { DinnerShelves.words(code) }
}

/// `household.eveningSpans`: this member's busy evenings for the household, start and end only, written whole while
/// their fourth share switch is on; `spans` nil deletes them.
public enum EveningSpansShare: Action {
    public struct Span: Codable, Sendable, Equatable {
        public var start: Int64
        public var end: Int64
        public init(_ span: BusySpan) {
            start = span.startMs
            end = span.endMs
        }
    }

    public struct Input: Codable, Sendable, Equatable {
        public var spans: [Span]?
        public init(spans: [BusySpan]?) { self.spans = spans?.map(Span.init) }
    }

    public static let id = ActionID("household.eveningSpans")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.route("household.share")]
    public static let schema = Schema.object(
        properties: [
            (
                "spans",
                .nullable(
                    .array(
                        items: .object(
                            properties: [("start", .integer(minimum: 0)), ("end", .integer(minimum: 0))], required: ["start", "end"]),
                        maxItems: EveningSpans.maxSpans))
            )
        ], required: [])
    public static let codes: [RefusalCode] = [.shape, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        (i.spans ?? []).allSatisfy { $0.start < $0.end } ? [] : [.shape]
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await DinnerShelves.commit(id, in: journal) { shelves in
            guard shelves.home.shared else { return [] }
            let doc = try await shelves.doc(.eveningSpans, id: ctx.person)
            guard let spans = i.spans else {
                return doc.map { [.delete(.eveningSpans, id: ctx.person, basedOn: $0.rev)] } ?? []
            }
            let next = EveningSpans(atMs: ms(ctx.now), spans: spans.map { BusySpan(startMs: $0.start, endMs: $0.end) })
            if let doc, EveningSpans.read(.object(doc.body))?.spans == next.spans { return [] }
            return [.put(.eveningSpans, id: ctx.person, body: next.json, basedOn: doc?.rev, createdAtMs: ms(ctx.now))]
        }
        return Change(writes: [], refs: [], undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String { "Shared." }

    public static func words(_ code: RefusalCode) -> String? { DinnerShelves.words(code) }
}

private func ms(_ d: Date) -> Int64 { Int64((d.timeIntervalSince1970 * 1000).rounded()) }
