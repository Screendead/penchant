import Foundation
import Store

extension ActionArea {
    /// `areas.set`: the areas whose places the person keeps in the bar, in `appState.areas`.
    static var chosenAreas: ActionArea {
        ActionArea(
            actions: [AreasSet.self, AreasFirstChoice.self],
            what: [(AreasSet.id, "A change to your bar"), (AreasFirstChoice.id, "Your bar")])
    }
}

/// `areas.set`: puts an area's place in the bar or takes it out. The first choice also records that the person has
/// chosen, so an area chosen off stays off.
public enum AreasSet: Action {
    /// Training is chosen by setting it up, so only Food is chosen here.
    public enum Area: String, Codable, Sendable, CaseIterable { case food }

    public struct Input: Codable, Sendable, Equatable {
        public var area: String
        public var on: Bool
        public init(area: Area, on: Bool) {
            self.area = area.rawValue
            self.on = on
        }
    }

    public static let id = ActionID("areas.set")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("firstRun"), .route("settings.tracking"), .coach]
    public static let schema = Schema.object(
        properties: [("area", .string(values: Area.allCases.map(\.rawValue))), ("on", .boolean)],
        required: ["area", "on"])
    public static let codes: [RefusalCode] = [.shape, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard Area(rawValue: i.area) != nil else { return [.shape] }
        return try await journal.appState()?.state.writable == false ? [.locked] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        let before = try await journal.appState()?.state.areas
        try await write(change: { areas in
            if i.on { areas.insert(i.area) } else { areas.remove(i.area) }
        }, in: journal, ctx: ctx, sealer: sealer)
        return Change(writes: [], refs: [RecordRef(.appState, ctx.person)], undo: [.restoreAreas(before.map { $0.sorted() })])
    }

    /// `areas` set to `change` applied to what is stored (nothing, before the first choice).
    static func write(change: (inout Set<String>) -> Void, in journal: Journal, ctx: ActionContext, sealer: Sealer)
        async throws
    {
        try await AppStateEdit.write(
            { doc in
                var areas = Set((doc["areas"]?.array ?? []).compactMap(\.string))
                change(&areas)
                doc["areas"] = AppState.areasJSON(areas)
            }, action: id, in: journal, ctx: ctx, sealer: sealer)
    }

    /// Undo: `areas` back as it was, or gone when the person had never chosen.
    static func restore(_ areas: [String]?, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws {
        try await AppStateEdit.write(
            { doc in doc["areas"] = areas.map { AppState.areasJSON(Set($0)) } }, action: UndoAction.id, in: journal,
            ctx: ctx, sealer: sealer)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        i.on ? "Food is in the bar." : "Food is out of the bar."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .shape: "That isn't a place for the bar."
        case .locked: "A newer version of Penchant wrote your bar. Update Penchant to change it."
        default: TrainingWords.common(code)
        }
    }
}

/// `areas.firstChoice`: for a person who never chose, the areas the bar showed before choosing existed, written as
/// their choice. Checked inside the rev-checked write, so a choice that lands first is never written over.
public enum AreasFirstChoice: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var food: Bool
        public init(food: Bool) { self.food = food }
    }

    public static let id = ActionID("areas.firstChoice")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.route("launch")]
    public static let schema = Schema.object(properties: [("food", .boolean)], required: ["food"])
    public static let codes: [RefusalCode] = [.shape, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await journal.appState()?.state.writable == false ? [.locked] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        try await AppStateEdit.write(
            { doc in doc["areas"] = AppState.areasJSON(i.food ? [AreasSet.Area.food.rawValue] : []) },
            when: { $0["areas"] == nil }, action: id, in: journal, ctx: ctx, sealer: sealer)
        return Change(writes: [], refs: [RecordRef(.appState, ctx.person)], undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String { "Saved." }

    public static func words(_ code: RefusalCode) -> String? { AreasSet.words(code) }
}
