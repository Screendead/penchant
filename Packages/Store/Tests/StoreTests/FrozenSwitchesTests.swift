import Foundation
import Testing

@testable import Store

/// The frozen app's coach switches, turned off from this app's consent: written as `FirestoreCoachStore.update`
/// would write them, and read back by the frozen app's readers.
struct FrozenSwitchesTests {
    static let uid = "uid-1"
    static let sealer = try! Sealer(key: Data(repeating: 1, count: 32))
    static let other = try! Sealer(key: Data(repeating: 2, count: 32))

    /// As Dart's `toJson` writes a state with every switch on, plus a key this build does not read.
    static let stateJSON = """
        {"v":5,"rev":3,"runsPlan":true,"seesHabits":true,"habitsWords":2,"seesCalendar":true,"seesMood":true,\
        "moodWords":1,"nextMemory":4,"future":{"kept":true}}
        """

    static func stateDocument(_ json: String = stateJSON, rev: Int64 = 7, sealer: Sealer = sealer) -> StoredDocument {
        let envelope = sealer.sealFile(Data(json.utf8), context: SealContext.document("coachState", uid))
        return StoredDocument(
            id: uid,
            data: [
                ("createdAt", .timestamp(seconds: 1_793_000_000, nanoseconds: 0)), ("ownerID", .string(uid)),
                ("rev", .int(rev)), ("sealed", .bytes(envelope)),
            ])
    }

    static func written(_ fields: [(name: String, value: StoredValue)]?) throws -> (state: CoachState, json: String, rev: Int64?) {
        let f = try #require(fields)
        #expect(f.map(\.name) == ["sealed", "rev"], "the rules let an update change only these")
        let envelope = try #require(f.first { $0.name == "sealed" }?.value.bytes)
        let bytes = try sealer.openFile(envelope, context: SealContext.document("coachState", uid))
        let rev: Int64? = if case .int(let r)? = f.first(where: { $0.name == "rev" })?.value { r } else { nil }
        return (CoachState.decode(bytes), String(decoding: bytes, as: UTF8.self), rev)
    }

    @Test func uncheckingHabitsTurnsOffOnlyItsSwitchAtVersionSixAndTheNextRev() throws {
        let out = try Self.written(
            FrozenSwitches.coachStateUpdate(Self.stateDocument(), uid: Self.uid, off: [.habits], sealer: Self.sealer))
        #expect(out.rev == 8, "the document's rev, not the envelope's, plus one")
        #expect(out.state.rev == 8 && out.state.v == 6)
        #expect(!out.state.seesHabits && out.state.seesMood && out.state.seesCalendar && out.state.runsPlan)
        // The same bytes the ported frozen rewrite (pinned to Dart by vectors 13 and 18) writes for this change, from
        // the state as the frozen store reads it: the document's rev in place of the envelope's.
        let read = Self.stateJSON.replacingOccurrences(of: #""rev":3"#, with: #""rev":7"#)
        let expected = try CoachState.rewrite(Data(read.utf8)) { $0.seesHabits = false }
        #expect(out.json == String(decoding: expected, as: UTF8.self))
        #expect(out.json.contains(#""seesHabits":false"#))
    }

    @Test func findingsSharesTheHabitsSwitch() throws {
        let out = try Self.written(
            FrozenSwitches.coachStateUpdate(Self.stateDocument(), uid: Self.uid, off: [.findings], sealer: Self.sealer))
        #expect(!out.state.seesHabits && out.state.seesMood)
    }

    @Test func moodAndCalendarTogether() throws {
        let out = try Self.written(
            FrozenSwitches.coachStateUpdate(
                Self.stateDocument(), uid: Self.uid, off: [.mood, .calendar, .health], sealer: Self.sealer))
        #expect(out.state.seesHabits && !out.state.seesMood && !out.state.seesCalendar)
        #expect(!out.json.contains("seesMood") && !out.json.contains("seesCalendar"), "Dart writes these only when on")
    }

    @Test func nothingIsWrittenWhenTheSwitchIsAlreadyOffOrNoneIsAsked() throws {
        let offState = #"{"v":6,"rev":1,"seesHabits":false}"#
        #expect(
            try FrozenSwitches.coachStateUpdate(
                Self.stateDocument(offState), uid: Self.uid, off: [.habits, .mood, .calendar], sealer: Self.sealer) == nil)
        #expect(try FrozenSwitches.coachStateUpdate(Self.stateDocument(), uid: Self.uid, off: [.health], sealer: Self.sealer) == nil)
        #expect(try FrozenSwitches.coachStateUpdate(nil, uid: Self.uid, off: [.habits], sealer: Self.sealer) == nil)
    }

    @Test func aLockedOrLaterStateIsNeverWritten() {
        #expect(throws: FrozenSwitchesRefusal.locked) {
            try FrozenSwitches.coachStateUpdate(
                Self.stateDocument(sealer: Self.other), uid: Self.uid, off: [.habits], sealer: Self.sealer)
        }
        #expect(throws: FrozenSwitchesRefusal.readOnly) {
            try FrozenSwitches.coachStateUpdate(
                Self.stateDocument(#"{"v":7,"rev":2,"seesHabits":true}"#), uid: Self.uid, off: [.habits], sealer: Self.sealer)
        }
    }

    // MARK: The training profile

    /// `trainingProfileContent`'s keys and order, with Health's words agreed at 3 and a key this build does not read.
    static let profile = JSONObject([
        "gate": .string("normal"), "screenedAt": .int(1_793_000_000_000), "startedOn": .string("2026-11-02"),
        "birthYear": .int(1990), "trainAtMinute": .int(1080), "weekdays": .array([.int(1), .int(3), .int(5)]),
        "equipment": .array([]), "cardio": .string("walking"), "notify": .bool(true), "coachSeesHealth": .bool(true),
        "coachHealthSeen": .int(3), "future": .bool(true),
    ])

    static func profileDocument(_ content: JSONObject = profile, sealer: Sealer = sealer) throws -> StoredDocument {
        let envelope = try sealer.sealFields(content, context: SealContext.document("trainingProfiles", uid))
        return StoredDocument(
            id: uid,
            data: [
                ("createdAt", .timestamp(seconds: 1_793_000_000, nanoseconds: 0)), ("ownerID", .string(uid)),
                ("sealed", .bytes(envelope)),
            ])
    }

    @Test func uncheckingHealthSetsTheAgreedWordsToZeroAndKeepsTheRest() throws {
        let fields = try #require(
            try FrozenSwitches.trainingProfileUpdate(
                try Self.profileDocument(), uid: Self.uid, off: [.health], sealer: Self.sealer))
        #expect(fields.map(\.name) == ["sealed"], "the rules let an update change only the envelope")
        let envelope = try #require(fields[0].value.bytes)
        let opened = try Self.sealer.openFields(envelope, context: SealContext.document("trainingProfiles", Self.uid))
        var expected = Self.profile
        expected = JSONObject(entries: expected.filter { $0.key != "coachHealthSeen" }.map { ($0.key, $0.value) })
        #expect(opened == expected)
        let read = try #require(TrainingProfile.read(opened, zone: TimeZone(identifier: "Europe/London")!))
        #expect(read.coachHealthSeen == 0 && read.coachSeesHealth)
    }

    @Test func healthAlreadyAtZeroOrNotUncheckedWritesNothing() throws {
        var zero = Self.profile
        zero = JSONObject(entries: zero.filter { $0.key != "coachHealthSeen" }.map { ($0.key, $0.value) })
        #expect(
            try FrozenSwitches.trainingProfileUpdate(
                try Self.profileDocument(zero), uid: Self.uid, off: [.health], sealer: Self.sealer) == nil)
        #expect(
            try FrozenSwitches.trainingProfileUpdate(
                try Self.profileDocument(), uid: Self.uid, off: [.habits, .mood], sealer: Self.sealer) == nil)
        #expect(throws: FrozenSwitchesRefusal.locked) {
            try FrozenSwitches.trainingProfileUpdate(
                try Self.profileDocument(sealer: Self.other), uid: Self.uid, off: [.health], sealer: Self.sealer)
        }
    }
}
