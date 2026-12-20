import CryptoKit
import Foundation

/// Every associated-data string an envelope is bound to. Call sites never build one themselves.
public enum SealContext {
    /// A personal document's `sealed` field: `{collection}/{id}`.
    public static func document(_ collection: String, _ id: String) -> String { "\(collection)/\(id)" }

    /// A meal plan's `ticks` field: the plan's path plus `/ticks`, personal or household.
    public static func ticks(ofPath path: String) -> String { "\(path)/ticks" }

    public static func householdDocument(hid: String, shelf: String, id: String) -> String {
        "households/\(hid)/\(shelf)/\(id)"
    }

    public static func householdSummary(hid: String, uid: String) -> String { "households/\(hid)/summaries/\(uid)" }

    public static func journalKeyWrap(uid: String) -> String { "penchant:v1:journal-key-wrap:\(uid)" }

    public static func householdKeyWrap(hid: String, uid: String) -> String {
        "penchant:v1:household-key-wrap:\(hid):\(uid)"
    }

    public static func invite(hid: String, inviteID: String) -> String {
        "penchant:v1:household-invite:\(hid):\(inviteID)"
    }

    /// A sealed file on the device. The uid's length is counted in UTF-16 units, as Dart's `String.length`.
    public static func deviceFile(uid: String, name: String) -> String {
        "device-file/v1/\(uid.utf16.count):\(uid)/\(name)"
    }
}

/// SHA-256 over a label and bytes, first 16 bytes, base64url with padding: key ids and invite ids.
func labelledID(_ label: String, _ secret: Data) -> String {
    let digest = SHA256.hash(data: Data(label.utf8) + secret)
    return base64URL(Data(digest.prefix(16)))
}

func base64URL(_ data: Data) -> String {
    data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
}

/// The one random AES-256 key a journal is sealed with.
public struct JournalKey: Equatable, Sendable {
    public static let length = 32
    public let bytes: Data

    public init(_ bytes: Data) throws(SealRefusal) {
        guard bytes.count == Self.length else { throw .wrongKeyLength(bytes.count) }
        self.bytes = Data(bytes)
    }

    public static func generate() -> JournalKey {
        try! JournalKey(SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) })
    }

    public var sealer: Sealer { try! Sealer(key: bytes) }

    /// Stored on the server's key record. Not secret: SHA-256 is one-way and the key has 256 random bits.
    public var keyID: String { labelledID("penchant:v1:journal-key-id:", bytes) }

    /// This key under the recovery key, bound to the uid: 61 bytes.
    public func wrap(recoveryKey: RecoveryKey, uid: String) -> Data {
        recoveryKey.sealer.seal(bytes, context: SealContext.journalKeyWrap(uid: uid))
    }

    public static func unwrap(_ wrapped: Data, recoveryKey: RecoveryKey, uid: String) throws(SealFailure) -> JournalKey {
        let opened = try recoveryKey.sealer.open(wrapped, context: SealContext.journalKeyWrap(uid: uid))
        guard let key = try? JournalKey(opened) else { throw .badPlaintext }
        return key
    }
}

/// The 128-bit key the person holds as text. It opens the wrapped journal key.
public struct RecoveryKey: Equatable, Sendable {
    public static let length = 16
    public let bytes: Data

    public init(_ bytes: Data) throws(SealRefusal) {
        guard bytes.count == Self.length else { throw .wrongKeyLength(bytes.count) }
        self.bytes = Data(bytes)
    }

    public static func generate() -> RecoveryKey {
        try! RecoveryKey(SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) })
    }

    var sealer: Sealer { try! Sealer(key: bytes) }

    public var text: String { RecoveryKeyText.format(bytes) }
}

/// The one random AES-256 key a household's shared documents are sealed with.
public struct HouseholdKey: Equatable, Sendable {
    public static let length = 32
    /// A wrap or an invite's sealed key; the rules fix both at this size.
    public static let wrappedLength = Sealer.overhead + length
    public let bytes: Data

    public init(_ bytes: Data) throws(SealRefusal) {
        guard bytes.count == Self.length else { throw .wrongKeyLength(bytes.count) }
        self.bytes = Data(bytes)
    }

    public static func generate() -> HouseholdKey {
        try! HouseholdKey(SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) })
    }

    public var sealer: Sealer { try! Sealer(key: bytes) }

    public var keyID: String { labelledID("penchant:v1:household-key-id:", bytes) }

    /// This key under a member's journal key, for `households/{hid}/keys/{uid}`.
    public func wrap(for journalKey: JournalKey, hid: String, uid: String) -> Data {
        journalKey.sealer.seal(bytes, context: SealContext.householdKeyWrap(hid: hid, uid: uid))
    }

    public static func unwrap(_ wrapped: Data, journalKey: JournalKey, hid: String, uid: String) throws(SealFailure)
        -> HouseholdKey
    {
        try sized(journalKey.sealer.open(wrapped, context: SealContext.householdKeyWrap(hid: hid, uid: uid)))
    }

    static func sized(_ opened: Data) throws(SealFailure) -> HouseholdKey {
        guard let key = try? HouseholdKey(opened) else { throw .badPlaintext }
        return key
    }
}

/// A one-time 128-bit invite code, shown as a QR or as recovery-key text. The code alone yields the invite's
/// document id and opens the household key sealed inside it.
public struct HouseholdInvite: Equatable, Sendable {
    public static let qrPrefix = "penchant-household:v1:"
    public let code: Data

    public init(code: Data) throws(SealRefusal) {
        guard code.count == RecoveryKey.length else { throw .wrongKeyLength(code.count) }
        self.code = Data(code)
    }

    public static func generate() -> HouseholdInvite { try! HouseholdInvite(code: RecoveryKey.generate().bytes) }

    /// A scanned QR payload or a typed code; nil for anything that is not a whole, checksummed code.
    public static func parse(_ input: String) -> HouseholdInvite? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = trimmed.hasPrefix(qrPrefix) ? String(trimmed.dropFirst(qrPrefix.count)) : trimmed
        guard case .ok(let key) = RecoveryKeyText.parse(text) else { return nil }
        return try? HouseholdInvite(code: key)
    }

    public var text: String { RecoveryKeyText.format(code) }
    public var qrPayload: String { Self.qrPrefix + text }

    /// `householdInvites/{inviteID}`. One-way: the id does not reveal the code.
    public var inviteID: String { labelledID("penchant:v1:household-invite-id:", code) }

    var sealer: Sealer { try! Sealer(key: code) }

    public func seal(_ key: HouseholdKey, hid: String) -> Data {
        sealer.seal(key.bytes, context: SealContext.invite(hid: hid, inviteID: inviteID))
    }

    public func open(_ sealedKey: Data, hid: String) throws(SealFailure) -> HouseholdKey {
        try HouseholdKey.sized(sealer.open(sealedKey, context: SealContext.invite(hid: hid, inviteID: inviteID)))
    }
}

public enum HouseholdIDs {
    /// The fresh household `oldHid` moves to once one member remains, derived from that member's journal key.
    public static func moved(journalKey: JournalKey, oldHid: String) -> String {
        labelledID("penchant:v1:household-move-id:", journalKey.bytes + Data(oldHid.utf8))
    }

    /// The id in the member's own account of a household document copied out when they leave.
    public static func copied(shelf: String, id: String) -> String {
        labelledID("penchant:v1:household-copy-id:", Data("\(shelf)/\(id)".utf8))
    }

    /// The household id of a member's own document once it is brought in.
    public static func broughtIn(uid: String, shelf: String, sourceID: String) -> String {
        labelledID("penchant:v1:household-bring-in-id:", Data("\(uid)/\(shelf)/\(sourceID)".utf8))
    }
}

public enum RestoreID {
    /// A restored document's id: the same on every run of one backup into one account. A day note's, a training
    /// profile's, the coach state's and the app state's ids are fixed by the rules; a screen day's keeps its day and a
    /// week's calls its Monday.
    /// A household shelf passes `households/{shelf}` as its collection.
    public static func of(
        collection: String, docID: String, day: String? = nil, sourceUid: String, destinationUid: String
    ) -> String {
        if collection == "dayNotes" || collection == "dayStates" { return "\(destinationUid)_\(day ?? "null")" }
        if collection == "screenDays" || collection == "calls" {
            return "\(destinationUid)_\(docID.split(separator: "_").last ?? "null")"
        }
        if collection == "trainingProfiles" || collection == "coachState" || collection == "appState" {
            return destinationUid
        }
        let digest = Array(SHA256.hash(data: Data("penchant:v1:restore-id:\(sourceUid)\n\(collection)\n\(docID)\n\(destinationUid)".utf8)))
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
        return String(digest.prefix(20).map { alphabet[Int($0) % 62] })
    }
}
