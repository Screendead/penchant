import CryptoKit
import Foundation

/// Why an envelope did not open. Every case reads as locked: never data, never written back.
public enum SealFailure: String, Error, Equatable, Sendable {
    /// Too short to hold a version, nonce and tag.
    case malformed
    /// A version this build cannot read; refused before decrypting.
    case unknownVersion
    /// A wrong key, a changed byte, or other associated data. AES-GCM cannot tell these apart.
    case notAuthentic
    /// Opened, but the padded plaintext inside is not well formed.
    case badPlaintext
}

public enum SealRefusal: Error, Equatable {
    /// More JSON than the largest field bucket holds (4094 bytes).
    case tooLargeForField(Int)
    case wrongKeyLength(Int)
}

/// `version(1) | nonce(12) | ciphertext | tag(16)`, AES-GCM, the Flutter app's envelope. The key is 32 bytes
/// for the journal and household keys, 16 for the recovery key and invite codes.
public struct Sealer: Sendable {
    public static let version: UInt8 = 1
    public static let nonceLength = 12
    public static let tagLength = 16
    public static let overhead = 1 + nonceLength + tagLength
    public static let fieldBuckets = [64, 256, 1024, 4096]
    public static let smallestFileBucket = 4096

    let key: SymmetricKey

    public init(key: Data) throws(SealRefusal) {
        guard key.count == 16 || key.count == 32 else { throw .wrongKeyLength(key.count) }
        self.key = SymmetricKey(data: key)
    }

    // MARK: Envelope

    public func seal(_ plaintext: Data, context: String) -> Data {
        seal(plaintext, aad: Data(context.utf8), nonce: AES.GCM.Nonce())
    }

    /// Only tests choose the nonce, to reproduce a recorded envelope.
    func seal(_ plaintext: Data, aad: Data, nonce: AES.GCM.Nonce) -> Data {
        // A 12-byte nonce always gives `combined`, and a valid key never fails to seal.
        let box = try! AES.GCM.seal(plaintext, using: key, nonce: nonce, authenticating: aad)
        return Data([Self.version]) + box.combined!
    }

    public func open(_ envelope: Data, context: String) throws(SealFailure) -> Data {
        try open(envelope, aad: Data(context.utf8))
    }

    func open(_ envelope: Data, aad: Data) throws(SealFailure) -> Data {
        let bytes = Data(envelope)
        guard bytes.count >= Self.overhead else { throw .malformed }
        guard bytes[bytes.startIndex] == Self.version else { throw .unknownVersion }
        do {
            let box = try AES.GCM.SealedBox(combined: bytes.dropFirst())
            return try AES.GCM.open(box, using: key, authenticating: aad)
        } catch {
            throw .notAuthentic
        }
    }

    // MARK: Fields

    /// A document's sealed fields as JSON with a 2-byte length, zero-padded to the smallest bucket of 64, 256,
    /// 1024 or 4096 that holds it.
    public func sealFields(_ fields: JSONObject, context: String, minimumBucket: Int = 64) throws(SealRefusal) -> Data {
        try sealFields(json: JSON.encode(fields), context: context, minimumBucket: minimumBucket)
    }

    public func sealFields(json: Data, context: String, minimumBucket: Int = 64) throws(SealRefusal) -> Data {
        seal(try Self.pad(json, bucket: Self.bucketFor(json.count, minimum: minimumBucket)), context: context)
    }

    public func openFields(_ envelope: Data, context: String) throws(SealFailure) -> JSONObject {
        let json = try Self.unpad(open(envelope, context: context))
        guard let object = (try? JSON.decode(json))?.object else { throw .badPlaintext }
        return object
    }

    public static func bucketFor(_ jsonLength: Int, minimum: Int = 64) throws(SealRefusal) -> Int {
        guard let b = fieldBuckets.first(where: { $0 >= minimum && jsonLength + 2 <= $0 }) else {
            throw .tooLargeForField(jsonLength)
        }
        return b
    }

    public static func pad(_ bytes: Data, bucket: Int) throws(SealRefusal) -> Data {
        guard bytes.count + 2 <= bucket else { throw .tooLargeForField(bytes.count) }
        var out = Data(count: bucket)
        out[0] = UInt8(bytes.count >> 8)
        out[1] = UInt8(bytes.count & 0xFF)
        out.replaceSubrange(2..<2 + bytes.count, with: bytes)
        return out
    }

    public static func unpad(_ padded: Data) throws(SealFailure) -> Data {
        let p = Data(padded)
        guard p.count >= 2 else { throw .badPlaintext }
        let length = Int(p[0]) << 8 | Int(p[1])
        guard length + 2 <= p.count else { throw .badPlaintext }
        return p.subdata(in: 2..<2 + length)
    }

    // MARK: Files

    /// A whole file's bytes with a 4-byte big-endian length, zero-padded to a power of two of at least 4096.
    public func sealFile(_ bytes: Data, context: String) -> Data {
        seal(Self.padFile(bytes), context: context)
    }

    public func openFile(_ envelope: Data, context: String) throws(SealFailure) -> Data {
        try Self.unpadFile(open(envelope, context: context))
    }

    public static func fileBucket(_ length: Int) -> Int {
        var bucket = smallestFileBucket
        while bucket < length + 4 { bucket *= 2 }
        return bucket
    }

    public static func padFile(_ bytes: Data) -> Data {
        precondition(bytes.count <= 0x7FFF_FFFF - 4, "too many bytes for one file")
        var out = Data(count: fileBucket(bytes.count))
        let n = UInt32(bytes.count)
        out[0] = UInt8(n >> 24)
        out[1] = UInt8(n >> 16 & 0xFF)
        out[2] = UInt8(n >> 8 & 0xFF)
        out[3] = UInt8(n & 0xFF)
        out.replaceSubrange(4..<4 + bytes.count, with: bytes)
        return out
    }

    public static func unpadFile(_ padded: Data) throws(SealFailure) -> Data {
        let p = Data(padded)
        guard p.count >= 4 else { throw .badPlaintext }
        let length = Int(p[0]) << 24 | Int(p[1]) << 16 | Int(p[2]) << 8 | Int(p[3])
        guard length + 4 <= p.count else { throw .badPlaintext }
        return p.subdata(in: 4..<4 + length)
    }
}
