import Foundation

/// Why starting, joining or leaving a household did not happen. The raw values are master's refusal strings.
public enum HouseholdRefusal: String, Error, Equatable, Sendable {
    case alreadyInHousehold = "already_in_household"
    case inviteGone = "invite_gone"
    case inviteExpired = "invite_expired"
    case wrongCode = "wrong_code"
    /// The household's record names another key than the invite held: this phone has already left it again.
    case keyMismatch = "key_mismatch"
    case refused
    case failed
    case offline
}

/// An invite as the pairing page shows it.
public struct ShownInvite: Equatable, Sendable {
    /// 15 minutes while shown as a QR, 23 h 50 min once sent as text; the server allows 24 hours by its own clock.
    public static let shownFor: TimeInterval = 15 * 60
    public static let sentFor: TimeInterval = (23 * 60 + 50) * 60

    public var invite: HouseholdInvite
    public var expiresAt: Date

    public init(invite: HouseholdInvite, expiresAt: Date) {
        self.invite = invite
        self.expiresAt = expiresAt
    }
}

/// Starting, pairing, joining and leaving: the household protocol byte for byte as master's `HouseholdService`
/// follows it (one batch for create; one batch for join that adds the member, writes their wrap and deletes the
/// invite; ids of 24 characters with their padding). Each hands over or drops a key, so each is reached only from
/// its own page: no action and no coach tool calls these.
public protocol HouseholdDoor: Sendable {
    func create() async throws(HouseholdRefusal) -> HouseholdOpened
    /// A fresh single-use invite; `sent` picks the longer life.
    func invite(to household: HouseholdOpened, sent: Bool) async throws(HouseholdRefusal) -> ShownInvite
    func cancel(_ invite: ShownInvite, in household: HouseholdOpened) async
    /// Compares the record's `keyID` after joining and leaves again when it differs.
    func join(with invite: HouseholdInvite) async throws(HouseholdRefusal) -> HouseholdOpened
    /// Brings the member's own kitchen, children and food settings in once (`broughtIn`): no doubles, and an item
    /// used up in the household never returns.
    func bringIn(to household: HouseholdOpened) async throws(HouseholdRefusal)
    /// Copies the kitchen, plans and children to the member's own account; the documents written.
    func copyOut(of household: HouseholdOpened) async throws(HouseholdRefusal) -> Int
    /// Removes this member, their wrap and their summary. Takes the household's id, not its key: a member whose
    /// phone cannot open the key leaves all the same, and the step that forgets what they brought in is skipped.
    func leave(hid: String, opened: HouseholdOpened?) async throws(HouseholdRefusal)
    /// The one member left moves every shelf to a household under a fresh key (`HouseholdIDs.moved`), then leaves
    /// the old one. Safe to run again after a quit.
    func moveToFreshKey(from household: HouseholdOpened) async throws(HouseholdRefusal) -> HouseholdOpened
    /// The household to pass to `moveToFreshKey`, or nil when none is owed (`HouseholdOpen.needsMove` on master):
    /// a move cut short (the one it moved from, opened), or a household someone joined and has since left (itself).
    func owedMove(in household: HouseholdOpened) async -> HouseholdOpened?
}

extension HouseholdBroughtIn {
    /// `settings/broughtIn`'s id among the household's settings.
    public static let doc = "broughtIn"
    public static let kept = 16

    /// `adding`: the newest 16, a member listed twice kept where first listed.
    public func adding(_ uid: String) -> HouseholdBroughtIn {
        let all = members + [uid]
        var out = [String]()
        for m in all.suffix(Self.kept) where !out.contains(m) { out.append(m) }
        return HouseholdBroughtIn(members: out)
    }

    /// `forgetBroughtIn`'s change: `uid` taken off, so a rejoin brings in what they added in between.
    public func removing(_ uid: String) -> HouseholdBroughtIn { HouseholdBroughtIn(members: members.filter { $0 != uid }) }

    /// `onlyOf`: those still among `uids`, in the order listed.
    public func onlyOf(_ uids: [String]) -> HouseholdBroughtIn { HouseholdBroughtIn(members: members.filter(uids.contains)) }
}

extension KitchenItem {
    /// `kitchenItemKey`: what makes a member's item the same as one the household holds when it is brought in.
    public var bringInKey: String {
        let n = sameName(name)
        let single = n.utf16.count > 3 && n.hasSuffix("s") && !n.hasSuffix("ss") ? String(n.dropLast()) : n
        return "\(single)|\(unit?.rawValue ?? "")"
    }
}

extension HouseholdSummary {
    /// The contract level this member's phone writes at, in a key the frozen app ignores. Nil: the frozen app.
    public var level: Int64? {
        get { rest["level"]?.int }
        set { rest = replacing(rest, "level", newValue.map(JSONValue.int)) }
    }

    /// The fourth share switch, "Calendar: evening busy times": off unless this is true.
    public var sharesEvenings: Bool {
        get { rest["evenings"] == .bool(true) }
        set { rest = replacing(rest, "evenings", newValue ? .bool(true) : nil) }
    }

    private func replacing(_ o: JSONObject, _ key: String, _ value: JSONValue?) -> JSONObject {
        var entries = o.entries.filter { $0.key != key }.map { ($0.key, $0.value) }
        if let value { entries.append((key, value)) }
        return JSONObject(entries: entries)
    }
}

/// Whether no member of a household runs the frozen app, so a milk-ladder step may act. A member with no summary,
/// or one whose summary has no `level`, is on the frozen app. It does not let a shelf be written in a newer shape:
/// that waits for the level itself to rise.
public enum SchemaGate {
    public static func passed(members: [String], summaries: [String: HouseholdSummary]) -> Bool {
        !members.isEmpty && members.allSatisfy { summaries[$0]?.level != nil }
    }
}
