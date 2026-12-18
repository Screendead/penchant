import CryptoKit
import Foundation
import Testing

@testable import Store

/// The known-answer vectors live once, at the repository's `fixtures/known-answers/`. SwiftPM resources cannot
/// sit outside the package, so the tests find them from this file's own path rather than copy them.
enum Fixtures {
    static let directory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // StoreTests
        .deletingLastPathComponent()  // Tests
        .deletingLastPathComponent()  // Store
        .deletingLastPathComponent()  // Packages
        .deletingLastPathComponent()  // repository
        .appendingPathComponent("fixtures/known-answers")

    static func cases(_ file: String) throws -> [JSONObject] {
        let data = try Data(contentsOf: directory.appendingPathComponent(file))
        let root = try #require(try JSON.decode(data).object)
        let cases = try #require(root["cases"]?.array).compactMap(\.object)
        #expect(!cases.isEmpty, "\(file) has no cases")
        return cases
    }
}

extension JSONObject {
    func text(_ key: String) throws -> String { try #require(self[key]?.string, "missing \(key)") }
    func bytes(_ key: String) throws -> Data { try #require(Data(base64Encoded: text(key)), "bad base64 in \(key)") }
    var name: String { self["name"]?.string ?? "?" }
}

/// One recorded envelope: opens to the recorded padded plaintext, and sealing that again with the recorded
/// nonce gives every byte back.
struct EnvelopeCase {
    let name: String
    let key: Data
    let context: String
    let padded: Data
    let nonce: Data
    let envelope: Data

    init(_ c: JSONObject) throws {
        name = c.name
        key = try c.bytes("keyB64")
        context = try c.text("context")
        padded = try c.bytes("paddedB64")
        nonce = try c.bytes("nonceB64")
        envelope = try c.bytes("envelopeB64")
        #expect(try c.bytes("aadB64") == Data(context.utf8), "\(name): aad is the context's UTF-8")
        if case .int(let n)? = c["envelopeLength"] { #expect(envelope.count == Int(n), "\(name): length") }
    }

    var sealer: Sealer { get throws { try Sealer(key: key) } }

    /// Opens, compares the plaintext, reseals with the recorded nonce and compares every byte.
    func check() throws {
        let s = try sealer
        #expect(envelope.subdata(in: 1..<13) == nonce, "\(name): nonce is bytes 1 to 12")
        let opened = try s.open(envelope, context: context)
        #expect(opened == padded, "\(name): opened plaintext")
        let again = s.seal(padded, aad: Data(context.utf8), nonce: try AES.GCM.Nonce(data: nonce))
        #expect(again == envelope, "\(name): resealed bytes")
    }

    func openFields() throws -> JSONObject { try sealer.openFields(envelope, context: context) }
    func openFile() throws -> Data { try sealer.openFile(envelope, context: context) }
}
