import Foundation

// SplitMix64. Swift's Hasher is seeded per process, so seeds come from FNV-1a
// over a stable key instead: the same persona, day and stream always draw the
// same numbers.
struct Rng {
  private var state: UInt64

  init(_ key: String) {
    var h: UInt64 = 0xcbf2_9ce4_8422_2325
    for byte in key.utf8 {
      h ^= UInt64(byte)
      h = h &* 0x100_0000_01b3
    }
    state = h
  }

  mutating func next() -> UInt64 {
    state = state &+ 0x9e37_79b9_7f4a_7c15
    var z = state
    z = (z ^ (z >> 30)) &* 0xbf58_476d_1ce4_e5b9
    z = (z ^ (z >> 27)) &* 0x94d0_49bb_1331_11eb
    return z ^ (z >> 31)
  }

  mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
  mutating func range(_ lo: Double, _ hi: Double) -> Double { lo + (hi - lo) * unit() }
  mutating func int(_ lo: Int, _ hi: Int) -> Int { lo + Int(next() % UInt64(hi - lo + 1)) }
  mutating func chance(_ p: Double) -> Bool { unit() < p }
  mutating func normal(_ mean: Double, _ sd: Double) -> Double {
    let u1 = max(unit(), 1e-12)
    let u2 = unit()
    return mean + sd * sqrt(-2 * log(u1)) * cos(2 * .pi * u2)
  }
  mutating func pick<T>(_ items: [T]) -> T { items[int(0, items.count - 1)] }
}
