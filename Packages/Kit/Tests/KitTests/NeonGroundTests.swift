import Foundation
import Testing

@testable import Kit

private func luminance(_ c: RGBA) -> Double {
    func linear(_ v: UInt8) -> Double {
        let s = Double(v) / 255
        return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
}

private func ratio(_ ink: RGBA, overGround ground: Double) -> Double { (luminance(ink) + 0.05) / (ground + 0.05) }

@Test func neonTextReadsOverTheBrightestGround() {
    let p = Palette.neonDark
    for ink in [p.text, p.muted, p.danger, p.clearInk] {
        #expect(ratio(ink, overGround: NeonGround.ceiling) >= 4.5, "\(ink) over the night's fills")
    }
    #expect(ratio(p.text, overGround: NeonGround.hairlineCeiling) >= 4.5)
    #expect(ratio(p.muted, overGround: NeonGround.hairlineCeiling) >= 3)
}

@Test func neonMetalHoldsTheSameCeilings() throws {
    let metal = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "App/Themes/Neon.metal")
    let source = try String(contentsOf: metal, encoding: .utf8)
    #expect(source.contains("kCeiling = \(NeonGround.ceiling);"))
    #expect(source.contains("kHairlineCeiling = \(NeonGround.hairlineCeiling);"))
}
