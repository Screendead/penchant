import Foundation

/// The consent areas the frozen app's coach has its own switch for (`lib/train/coach/shares.dart`): Habits and
/// Findings share `seesHabits`, Health is the training profile's `coachHealthSeen`.
public struct FrozenShares: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let habits = FrozenShares(rawValue: 1 << 0)
    public static let mood = FrozenShares(rawValue: 1 << 1)
    public static let calendar = FrozenShares(rawValue: 1 << 2)
    public static let findings = FrozenShares(rawValue: 1 << 3)
    public static let health = FrozenShares(rawValue: 1 << 4)
}

public enum FrozenSwitchesRefusal: Error, Equatable, Sendable {
    /// The document is sealed under a key this device does not hold, or holds no envelope.
    case locked
    /// `coachState` was written by a later build.
    case readOnly
    case stateFull
}

/// Turns the frozen app's coach switches off when the matching areas are unticked in this app (coach-brain.md
/// section 9). Only ever off: nothing here can turn a switch on.
public enum FrozenSwitches {
    /// The fields to update `coachState/{uid}` with (`sealed`, `rev`), or nil when none of the `off` switches is on.
    /// `document` is the stored document as the transaction read it, nil when there is none.
    public static func coachStateUpdate(_ document: StoredDocument?, uid: String, off: FrozenShares, sealer: Sealer)
        throws(FrozenSwitchesRefusal) -> [(name: String, value: StoredValue)]?
    {
        guard let document, !off.isDisjoint(with: [.habits, .findings, .mood, .calendar]) else { return nil }
        let context = SealContext.document("coachState", uid)
        guard let envelope = document["sealed"]?.bytes, let bytes = try? sealer.openFile(envelope, context: context)
        else { throw .locked }
        var state = CoachState.decode(bytes)
        // The frozen store takes the document's `rev` over the one inside the envelope.
        if case .int(let rev)? = document["rev"] { state.rev = rev }
        let habits = !off.isDisjoint(with: [.habits, .findings]) && state.seesHabits
        let mood = off.contains(.mood) && state.seesMood
        let calendar = off.contains(.calendar) && state.seesCalendar
        guard habits || mood || calendar else { return nil }
        guard state.writable else { throw .readOnly }
        if habits { state.seesHabits = false }
        if mood { state.seesMood = false }
        if calendar { state.seesCalendar = false }
        state.rev += 1
        state.v = CoachState.version
        let json: Data
        do { json = try state.encode() } catch { throw .stateFull }
        return [("sealed", .bytes(sealer.sealFile(json, context: context))), ("rev", .int(state.rev))]
    }

    /// The `sealed` field to update `trainingProfiles/{uid}` with, or nil when Health is not in `off` or its agreed
    /// words are already 0. The content is edited as stored, so keys this build does not read survive.
    public static func trainingProfileUpdate(_ document: StoredDocument?, uid: String, off: FrozenShares, sealer: Sealer)
        throws(FrozenSwitchesRefusal) -> [(name: String, value: StoredValue)]?
    {
        guard let document, off.contains(.health) else { return nil }
        let context = SealContext.document("trainingProfiles", uid)
        guard let envelope = document["sealed"]?.bytes, var content = try? sealer.openFields(envelope, context: context)
        else { throw .locked }
        guard (CoachRead.int(content["coachHealthSeen"], 0, 100) ?? 0) > 0 else { return nil }
        // `trainingProfileContent` leaves the key out at 0.
        content = JSONObject(entries: content.filter { $0.key != "coachHealthSeen" }.map { ($0.key, $0.value) })
        do {
            return [("sealed", .bytes(try sealer.sealFields(content, context: context)))]
        } catch {
            throw .stateFull
        }
    }
}

/// `coachState/{uid}` and `trainingProfiles/{uid}`, read and written in one transaction.
public protocol FrozenSwitchStore: Sendable {
    /// Turns off the frozen app's switches for `off`. A document that is locked, written by a later build or too
    /// large throws and nothing is written.
    func turnOff(_ off: FrozenShares, uid: String, sealer: Sealer) async throws
}
