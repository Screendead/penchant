import Foundation
import Store

extension ActionArea {
    /// What a member shares with their household. Starting, joining and leaving hand over or drop a key, so they
    /// are the household door's, never actions.
    static var household: ActionArea {
        ActionArea(actions: [HouseholdSetShares.self], what: [(HouseholdSetShares.id, "What you share")])
    }
}

/// `household.setShares`: the four switches of "What you share" and the name the other member sees, agreed to at the
/// current words. The frozen app's
/// three live on the training profile, where it reads them (`householdShareOff`, `householdShareSeen`); a person with
/// no profile keeps them in the app state. The fourth, evening busy times, is the app state's either way.
public enum HouseholdSetShares: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var shares: [String]
        public var evenings: Bool
        /// Nil leaves the name as it is; blank takes it off.
        public var name: String?
        public init(shares: [HouseholdShare], evenings: Bool, name: String? = nil) {
            self.shares = shares.map(\.rawValue)
            self.evenings = evenings
            self.name = name
        }
    }

    public static let id = ActionID("household.setShares")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.route("household.share"), .route("household.start")]
    public static let schema = Schema.object(
        properties: [
            ("shares", .array(items: .string(values: HouseholdShare.allCases.map(\.rawValue)), maxItems: 3)),
            ("evenings", .boolean), ("name", .string(maxUTF16: TrainingProfile.householdNameMax)),
        ],
        required: ["shares", "evenings"])
    public static let codes: [RefusalCode] = [.shape, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard i.shares.allSatisfy({ HouseholdShare(rawValue: $0) != nil }) else { return [.shape] }
        if try await journal.record(.trainingProfiles, id: ctx.person)?.locked == true { return [.locked] }
        return try await journal.appState()?.state.writable == false ? [.locked] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        let name = i.name?.trimmingCharacters(in: .whitespacesAndNewlines)
        let shares = HouseholdShare.allCases.filter { i.shares.contains($0.rawValue) }
        var writes: [DocumentWrite] = []
        var refs = [RecordRef(.appState, ctx.person)]
        let record = try await journal.record(.trainingProfiles, id: ctx.person)
        let profile = record?.opened.flatMap { TrainingProfile.read($0, zone: ctx.timeZone) }
        if let profile {
            var next = profile
            next.householdShares = shares
            if let name { next.householdName = name.isEmpty ? nil : name }
            next.householdShareSeen = max(profile.householdShareSeen, HouseholdSummary.shareWords)
            var o = next.json
            for (k, v) in profile.rest where o[k] == nil { o[k] = v }
            writes.append(try Writes.updateRecord(.trainingProfiles, id: ctx.person, content: o, sealer: sealer))
            refs.append(RecordRef(.trainingProfiles, ctx.person))
        }
        try await AppStateEdit.write(
            { doc in
                var h = doc["household"]?.object ?? JSONObject()
                h["evenings"] = .bool(i.evenings)
                if profile == nil {
                    if let name { h["name"] = name.isEmpty ? nil : .string(name) }
                    h["shares"] = .array(shares.map { .string($0.rawValue) })
                    h["seen"] = .int(max(AppState.read(.object(doc)).householdShareSeen, HouseholdSummary.shareWords))
                }
                doc["household"] = .object(h)
            }, action: id, in: journal, ctx: ctx, sealer: sealer)
        return Change(writes: writes, refs: refs, undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String { "Saved." }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .shape: "That isn't something you can share."
        case .locked: "A newer version of Penchant wrote this. Update Penchant to change it."
        case .long: "That's too much to save."
        case .amount: "That can't be saved as it is."
        default: nil
        }
    }
}
