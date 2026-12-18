import CryptoKit
import Foundation

public enum RecoveryKeyParse: Equatable, Sendable {
    case ok(Data)
    /// 1-based, counted after spaces and hyphens are dropped.
    case badCharacter(position: Int, character: String)
    case wrongLength(Int)
    /// 1-based; nil when no single substitution explains the mismatch.
    case typo(position: Int?)
}

/// A 128-bit key as 32 Crockford base32 characters in 8 groups of 4: 26 carry the key, the rest the first 4
/// bytes of its SHA-256, which is long enough to locate one mistyped character.
public enum RecoveryKeyText {
    public static let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
    public static let characters = 32
    public static let groupSize = 4

    public static func format(_ key: Data) -> String {
        precondition(key.count == RecoveryKey.length)
        let plain = encode(withChecksum(key))
        return stride(from: 0, to: characters, by: groupSize)
            .map { String(plain[$0..<$0 + groupSize]) }
            .joined(separator: "-")
    }

    /// Upper-cases, reads I and L as 1 and O as 0, and drops spaces, tabs, newlines and hyphens.
    public static func normalise(_ input: String) -> [Character] {
        var out = [Character]()
        for c in input.uppercased() {
            switch c {
            case " ", "-", "\t", "\n": continue
            case "I", "L": out.append("1")
            case "O": out.append("0")
            default: out.append(c)
            }
        }
        return out
    }

    public static func parse(_ input: String) -> RecoveryKeyParse {
        let plain = normalise(input)
        for (i, c) in plain.enumerated() where !alphabet.contains(c) {
            return .badCharacter(position: i + 1, character: String(c))
        }
        guard plain.count == characters else { return .wrongLength(plain.count) }
        if let key = verified(plain) { return .ok(key) }
        var suspects = [Int]()
        for i in 0..<characters where suspects.count < 2 {
            for c in alphabet where c != plain[i] {
                var candidate = plain
                candidate[i] = c
                if verified(candidate) != nil {
                    suspects.append(i + 1)
                    break
                }
            }
        }
        return .typo(position: suspects.count == 1 ? suspects[0] : nil)
    }

    public static func group(ofPosition position: Int) -> Int { (position - 1) / groupSize + 1 }

    static func verified(_ plain: [Character]) -> Data? {
        let bytes = decode(plain)
        let key = bytes.prefix(RecoveryKey.length)
        return withChecksum(key) == bytes ? Data(key) : nil
    }

    static func withChecksum(_ key: Data) -> Data {
        Data(key) + Data(SHA256.hash(data: key).prefix(4))
    }

    static func encode(_ bytes: Data) -> [Character] {
        var out = [Character]()
        var buffer = 0
        var bits = 0
        for byte in bytes {
            buffer = ((buffer << 8) | Int(byte)) & 0xFFF
            bits += 8
            while bits >= 5 {
                bits -= 5
                out.append(alphabet[(buffer >> bits) & 31])
            }
        }
        return out
    }

    static func decode(_ plain: [Character]) -> Data {
        var out = Data()
        var buffer = 0
        var bits = 0
        for c in plain {
            buffer = ((buffer << 5) | alphabet.firstIndex(of: c)!) & 0xFFF
            bits += 5
            if bits >= 8 {
                bits -= 8
                out.append(UInt8((buffer >> bits) & 0xFF))
            }
        }
        return out
    }
}
