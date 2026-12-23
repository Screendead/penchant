import Foundation

/// SplitMix64: every made-up person is a function of its seed and a salt, the same on every machine.
public struct TruthRandom: Sendable {
    private var state: UInt64

    public init(seed: UInt64, salt: UInt64 = 0) {
        state = seed &* 0x9E37_79B9_7F4A_7C15 ^ (salt &+ 0xD1B5_4A32_D192_ED03) &* 0xBF58_476D_1CE4_E5B9
        _ = next()
        _ = next()
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    public mutating func nextDouble() -> Double { Double(next() >> 11) * 0x1p-53 }
    public mutating func nextInt(_ n: Int) -> Int { Int(nextDouble() * Double(n)) }
    public mutating func nextBool() -> Bool { next() & 1 == 1 }

    public mutating func normal() -> Double {
        let a = nextDouble(), b = nextDouble()
        return (-2 * log(1 - a)).squareRoot() * cos(2 * .pi * b)
    }

    public mutating func poisson(_ rate: Double) -> Int {
        let limit = exp(-rate)
        var product = nextDouble()
        var n = 0
        while product > limit {
            n += 1
            product *= nextDouble()
        }
        return n
    }
}
