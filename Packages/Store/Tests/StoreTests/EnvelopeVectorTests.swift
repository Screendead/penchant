import CryptoKit
import Foundation
import Testing

@testable import Store

func failureOf(_ body: () throws(SealFailure) -> Void) -> SealFailure? {
    do { try body() } catch { return error }
    return nil
}

@Suite struct EnvelopeVectors {
    @Test func fieldEnvelopes() throws {
        for c in try Fixtures.cases("01-field-envelope.json") {
            guard case .int(let jsonLength)? = c["jsonLength"] else { continue }
            if c["result"]?.string == "ArgumentError" {
                #expect(throws: SealRefusal.tooLargeForField(Int(jsonLength))) {
                    try Sealer.bucketFor(Int(jsonLength))
                }
                continue
            }
            let e = try EnvelopeCase(c)
            try e.check()
            let json = try c.bytes("jsonB64")
            #expect(json.count == Int(jsonLength))
            #expect(try Sealer.bucketFor(json.count) == Int(c["bucket"]?.int ?? -1), "\(e.name): bucket")
            #expect(try Sealer.pad(json, bucket: Sealer.bucketFor(json.count)) == e.padded, "\(e.name): padding")
            #expect(try Sealer.unpad(e.padded) == json, "\(e.name): unpad")
            let fields = try e.openFields()
            #expect(JSON.encode(fields) == json, "\(e.name): JSON written back byte for byte")
        }
    }

    @Test func fileEnvelopes() throws {
        for c in try Fixtures.cases("02-file-envelope.json") {
            let e = try EnvelopeCase(c)
            try e.check()
            let payload = try c.bytes("payloadB64")
            #expect(payload.count == Int(c["payloadLength"]?.int ?? -1))
            #expect(payload == Data((0..<payload.count).map { UInt8($0 % 256) }), "\(e.name): byte i is i mod 256")
            #expect(Sealer.padFile(payload) == e.padded, "\(e.name): padding")
            #expect(try e.openFile() == payload, "\(e.name): opened payload")
        }
    }

    @Test func refusals() throws {
        let cases = try Fixtures.cases("03-refusals.json")
        let good = try EnvelopeCase(try #require(cases.first { $0.name == "good" }))
        try good.check()
        for c in cases where c.name != "good" {
            let expected = try #require(SealFailure(rawValue: c.text("failure")), "\(c.name): failure name")
            let sealer = try Sealer(key: c.bytes("keyB64"))
            let context = try c.text("context")
            var envelope = good.envelope
            switch c.name {
            case "too-short": envelope = envelope.prefix(28)
            case "version-2": envelope[0] = 2
            case "nonce-flip": envelope[1] ^= 1
            case "ciphertext-flip": envelope[13] ^= 1
            case "tag-flip": envelope[envelope.count - 1] ^= 1
            case "wrong-context", "wrong-key": break
            case "non-object", "field-prefix-past-bucket", "file-prefix-past-bucket":
                let e = try EnvelopeCase(c)
                try e.check()
                envelope = e.envelope
            default:
                Issue.record("unknown refusal case \(c.name)")
            }
            let failure =
                c.name == "file-prefix-past-bucket"
                ? failureOf { () throws(SealFailure) in _ = try sealer.openFile(envelope, context: context) }
                : failureOf { () throws(SealFailure) in _ = try sealer.openFields(envelope, context: context) }
            #expect(failure == expected, "\(c.name)")
        }
    }

    @Test func contexts() throws {
        let uid = "source-uid"
        let hid = "household-1"
        for c in try Fixtures.cases("04-contexts.json") {
            let e = try EnvelopeCase(c)
            try e.check()
            let built: String? =
                switch e.name {
                case "personal-field": SealContext.document("vices", "vice-1")
                case "personal-file": SealContext.document("mealPlans", "plan-1")
                case "personal-ticks": SealContext.ticks(ofPath: SealContext.document("mealPlans", "plan-1"))
                case "household-shelf": SealContext.householdDocument(hid: hid, shelf: "kitchenItems", id: "i1")
                case "household-ticks":
                    SealContext.ticks(ofPath: SealContext.householdDocument(hid: hid, shelf: "mealPlans", id: "2026-01-05"))
                case "household-summary": SealContext.householdSummary(hid: hid, uid: uid)
                case "journal-key-wrap": SealContext.journalKeyWrap(uid: uid)
                case "household-key-wrap": SealContext.householdKeyWrap(hid: hid, uid: uid)
                case "invite-sealed-key":
                    SealContext.invite(hid: hid, inviteID: try HouseholdInvite(code: e.key).inviteID)
                case let n where n.hasPrefix("device-file-"):
                    SealContext.deviceFile(uid: uid, name: String(n.dropFirst("device-file-".count)))
                default: nil
                }
            #expect(built == e.context, "\(e.name): context built from its parts")
            if c["payloadB64"] != nil { #expect(try e.openFile() == c.bytes("payloadB64"), "\(e.name): payload") }
            if c["jsonB64"] != nil { #expect(JSON.encode(try e.openFields()) == (try c.bytes("jsonB64")), "\(e.name)") }
        }
        // Counted in UTF-16 units, as Dart's String.length.
        #expect(SealContext.deviceFile(uid: "é🌙", name: "letters") == "device-file/v1/3:é🌙/letters")
    }

    @Test func numbersInsideEnvelopes() throws {
        for c in try Fixtures.cases("10-envelope-numbers.json") {
            let e = try EnvelopeCase(c)
            try e.check()
            let fields = try e.openFields()
            // Written back as Dart's jsonEncode writes the value it read: 1e2 comes back as 100.0.
            let rewritten = e.name == "number-1e2" ? Data(#"{"quantity":100.0}"#.utf8) : try c.bytes("jsonB64")
            #expect(JSON.encode(fields) == rewritten, "\(e.name): written back")
            let quantity = try #require(fields["quantity"])
            switch try c.text("dartType") {
            case "int": #expect(quantity == .int(3), "\(e.name)")
            case "double": #expect(quantity == c["value"].flatMap(\.number).map(JSONValue.double), "\(e.name)")
            default: Issue.record("unknown Dart type in \(e.name)")
            }
        }
    }

    @Test func dartDoubleText() {
        let cases: [(Double, String)] = [
            (3, "3.0"), (1.5, "1.5"), (100, "100.0"), (0.1, "0.1"), (72.5, "72.5"), (-2, "-2.0"),
            (1e21, "1e+21"), (1e20, "100000000000000000000.0"), (1e-6, "0.000001"), (1e-7, "1e-7"),
            (1.5e-7, "1.5e-7"), (123456789.125, "123456789.125"), (0, "0.0"),
        ]
        for (d, text) in cases { #expect(JSON.dartDouble(d) == text, "\(d)") }
    }
}

@Suite struct KeyVectors {
    @Test func keyIDs() throws {
        for c in try Fixtures.cases("05-key-ids.json") {
            let id = try c.text("id")
            switch c.name {
            case "journal-key-id": #expect(try JournalKey(c.bytes("keyB64")).keyID == id)
            case "household-key-id": #expect(try HouseholdKey(c.bytes("keyB64")).keyID == id)
            case "invite-id": #expect(try HouseholdInvite(code: c.bytes("codeB64")).inviteID == id)
            case "moved-household-id":
                #expect(HouseholdIDs.moved(journalKey: try JournalKey(c.bytes("keyB64")), oldHid: try c.text("oldHid")) == id)
            case "copied-household-doc-id":
                #expect(HouseholdIDs.copied(shelf: try c.text("shelf"), id: try c.text("docId")) == id)
            case "brought-in-doc-id":
                #expect(
                    HouseholdIDs.broughtIn(uid: try c.text("uid"), shelf: try c.text("shelf"), sourceID: try c.text("sourceId")) == id)
            default: Issue.record("unknown key id case \(c.name)")
            }
        }
    }

    @Test func wraps() throws {
        for c in try Fixtures.cases("06-wraps.json") {
            let failure = c["failure"]?.string.flatMap(SealFailure.init(rawValue:))
            switch c.name {
            case "journal-under-recovery", "journal-wrap-31-bytes":
                let recovery = try RecoveryKey(c.bytes("recoveryKeyB64"))
                let wrapped = try c.bytes("wrappedB64")
                let uid = try c.text("uid")
                if let failure {
                    #expect(throws: failure) { try JournalKey.unwrap(wrapped, recoveryKey: recovery, uid: uid) }
                    continue
                }
                #expect(wrapped.count == 61)
                let key = try JournalKey.unwrap(wrapped, recoveryKey: recovery, uid: uid)
                #expect(key.bytes == (try c.bytes("journalKeyB64")))
                let other = try #require(SealFailure(rawValue: c.text("otherUidFailure")))
                #expect(throws: other) { try JournalKey.unwrap(wrapped, recoveryKey: recovery, uid: c.text("otherUid")) }
                let again = recovery.sealer.seal(
                    key.bytes, aad: Data(SealContext.journalKeyWrap(uid: uid).utf8),
                    nonce: try AES.GCM.Nonce(data: wrapped.subdata(in: 1..<13)))
                #expect(again == wrapped)
            case "household-under-journal", "household-wrap-31-bytes":
                let journal = try JournalKey(c.bytes("journalKeyB64"))
                let wrapped = try c.bytes("wrappedB64")
                let (hid, uid) = (try c.text("hid"), try c.text("uid"))
                if let failure {
                    #expect(throws: failure) { try HouseholdKey.unwrap(wrapped, journalKey: journal, hid: hid, uid: uid) }
                    continue
                }
                #expect(wrapped.count == HouseholdKey.wrappedLength)
                let key = try HouseholdKey.unwrap(wrapped, journalKey: journal, hid: hid, uid: uid)
                #expect(key.bytes == (try c.bytes("householdKeyB64")))
                let other = try #require(SealFailure(rawValue: c.text("otherUidFailure")))
                #expect(throws: other) { try HouseholdKey.unwrap(wrapped, journalKey: journal, hid: hid, uid: c.text("otherUid")) }
                let again = journal.sealer.seal(
                    key.bytes, aad: Data(SealContext.householdKeyWrap(hid: hid, uid: uid).utf8),
                    nonce: try AES.GCM.Nonce(data: wrapped.subdata(in: 1..<13)))
                #expect(again == wrapped)
            case "invite-sealed-key":
                let invite = try HouseholdInvite(code: c.bytes("codeB64"))
                #expect(invite.inviteID == (try c.text("inviteId")))
                let sealed = try c.bytes("sealedB64")
                let hid = try c.text("hid")
                #expect(sealed.count == HouseholdKey.wrappedLength)
                let key = try invite.open(sealed, hid: hid)
                #expect(key.bytes == (try c.bytes("householdKeyB64")))
                let other = try #require(SealFailure(rawValue: c.text("otherHidFailure")))
                #expect(throws: other) { try invite.open(sealed, hid: c.text("otherHid")) }
                let again = invite.sealer.seal(
                    key.bytes, aad: Data(SealContext.invite(hid: hid, inviteID: invite.inviteID).utf8),
                    nonce: try AES.GCM.Nonce(data: sealed.subdata(in: 1..<13)))
                #expect(again == sealed)
            default: Issue.record("unknown wrap case \(c.name)")
            }
        }
    }

    @Test func recoveryKeyText() throws {
        for c in try Fixtures.cases("07-recovery-key-text.json") {
            if c.name.hasPrefix("format-") {
                let key = try c.bytes("keyB64")
                let text = try c.text("text")
                #expect(RecoveryKeyText.format(key) == text, "\(c.name)")
                #expect(RecoveryKeyText.parse(text) == .ok(key), "\(c.name) parses back")
                continue
            }
            if c.name == "household-qr" {
                let invite = try HouseholdInvite(code: c.bytes("codeB64"))
                #expect(invite.qrPayload == (try c.text("qrPayload")))
                #expect(HouseholdInvite.parse(invite.qrPayload) == invite)
                #expect(HouseholdInvite.parse(invite.text) == invite)
                #expect(HouseholdInvite.parse(HouseholdInvite.qrPrefix + "garbage") == nil)
                continue
            }
            let parsed = RecoveryKeyText.parse(try c.text("input"))
            let expected: RecoveryKeyParse =
                switch try c.text("result") {
                case "ok": .ok(try c.bytes("keyB64"))
                case "typo": .typo(position: c["position"]?.int.map(Int.init))
                case "badCharacter":
                    .badCharacter(position: Int(try #require(c["position"]?.int)), character: try c.text("character"))
                case "wrongLength": .wrongLength(Int(try #require(c["length"]?.int)))
                default: .typo(position: -1)
                }
            #expect(parsed == expected, "\(c.name)")
        }
    }

    @Test func restoreIDs() throws {
        for c in try Fixtures.cases("08-restore-ids.json") {
            let id = RestoreID.of(
                collection: try c.text("collection"), docID: try c.text("docId"), day: c["day"]?.string,
                sourceUid: try c.text("sourceUid"), destinationUid: try c.text("destinationUid"))
            #expect(id == (try c.text("id")), "\(c.name)")
        }
    }
}
