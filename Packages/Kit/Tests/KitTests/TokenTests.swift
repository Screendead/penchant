import Foundation
import SwiftUI
import Testing

@testable import Kit

private let kitRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent()
private let repoRoot = kitRoot.deletingLastPathComponent().deletingLastPathComponent()

#if os(macOS)
    @Test func generatedTokensAreCurrent() throws {
        let run = Process()
        run.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        run.arguments = ["python3", kitRoot.appending(path: "tools/generate-tokens.py").path, "--stdout"]
        let out = Pipe()
        run.standardOutput = out
        try run.run()
        let fresh = out.fileHandleForReading.readDataToEndOfFile()
        run.waitUntilExit()
        #expect(run.terminationStatus == 0)
        let committed = try Data(contentsOf: kitRoot.appending(path: "Sources/Kit/Tokens.swift"))
        #expect(
            fresh == committed,
            "Tokens.swift is stale: run Packages/Kit/tools/generate-tokens.py and commit the result")
    }
#endif

// WCAG 2.2 contrast as tools/contrast-check.py and master's test/contrast_test.dart compute it: layers composited
// source-over in gamma-encoded sRGB, scored at the worse of the exact and the 8-bit blend, unrounded.

/// A token at some opacity; the factor stays exact, as the checker's does, rather than rounding to a byte.
private struct Layer {
    let rgb: [Double], alpha: Double

    init(_ c: RGBA, factor: Double = 1) {
        rgb = [c.r, c.g, c.b].map(Double.init)
        alpha = c.alpha * factor
    }
}

private func flatten(_ layers: [Layer], rounded: Bool) -> [Double] {
    var out = layers.last!.rgb
    for layer in layers.dropLast().reversed() {
        out = (0..<3).map { layer.alpha * layer.rgb[$0] + (1 - layer.alpha) * out[$0] }
        if rounded { out = out.map { ($0 + 0.5).rounded(.down) } }
    }
    return out
}

private func luminance(_ rgb: [Double]) -> Double {
    func linear(_ c: Double) -> Double {
        let s = c / 255
        return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linear(rgb[0]) + 0.7152 * linear(rgb[1]) + 0.0722 * linear(rgb[2])
}

private func ratio(_ a: [Double], _ b: [Double]) -> Double {
    let la = luminance(a), lb = luminance(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
}

/// `fg` over `bg`, each topmost first; the bottom layer must be opaque.
private func contrast(_ fg: [Layer], _ bg: [Layer]) -> Double {
    [false, true].map { ratio(flatten(fg + bg, rounded: $0), flatten(bg, rounded: $0)) }.min()!
}

private func contrast(_ fg: RGBA, on bg: RGBA) -> Double { contrast([Layer(fg)], [Layer(bg)]) }

nonisolated(unsafe) private let layerPattern = /^(?:mix\((\w+),\s*([\d.]+)\)|(\w+)(?:@([\d.]+))?)$/

private func resolve(_ layer: String, _ palette: [String: RGBA]) throws -> Layer {
    let m = try #require(try layerPattern.wholeMatch(in: layer.trimmingCharacters(in: .whitespaces)))
    let name = String(m.output.1 ?? m.output.3!)
    let c = try #require(palette[name], "no token \(name)")
    let factor = m.output.1 != nil ? Double(m.output.2!)! / 100 : m.output.4.map { Double($0)! } ?? 1
    return Layer(c, factor: factor)
}

private struct Pair {
    let fg: [String], bg: [String], min: Double?, kind: String, themes: [String]?, perHabit: Bool, purpose: String
}

private func pairs() throws -> [Pair] {
    let url = repoRoot.appending(path: "docs/design-system/day-dial/project/contrast-pairs.json")
    let json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let raw = try #require(json["pairs"] as? [[String: Any]])
    func layers(_ side: Any?) -> [String] { (side as? String).map { [$0] } ?? (side as? [String] ?? []) }
    return raw.map {
        Pair(
            fg: layers($0["fg"]), bg: layers($0["bg"]), min: ($0["min"] as? NSNumber)?.doubleValue,
            kind: $0["kind"] as? String ?? "", themes: $0["themes"] as? [String],
            perHabit: $0["per_habit"] as? Bool ?? false, purpose: $0["purpose"] as? String ?? "")
    }
}

private struct Scheme: CustomTestStringConvertible, Sendable {
    let theme: Theme, brightness: Brightness
    var palette: Palette { theme.palette(brightness) }
    var train: TrainPalette { theme.trainPalette(brightness) }
    var testDescription: String { "\(theme.id) \(brightness.rawValue)" }
}

private let schemes = Theme.all.flatMap { t in t.brightnesses.map { Scheme(theme: t, brightness: $0) } }

@Test func contrastArithmeticMatchesTheChecker() throws {
    let palette = ["black": RGBA(0x000000FF), "white": RGBA(0xFFFFFFFF)]
    let grey = flatten([try resolve("black@0.5", palette), Layer(RGBA(0xFFFFFFFF))], rounded: true)
    #expect(grey == [128, 128, 128])
    #expect(abs(ratio([0, 0, 0], [255, 255, 255]) - 21) < 1e-9)
}

@Test func thePairFileListsPairs() throws {
    #expect(try pairs().count > 40)
}

@Test(arguments: schemes)
private func everyListedPairMeetsItsMinimum(_ scheme: Scheme) throws {
    let palette = scheme.palette.byName
    var failures: [String] = []
    for pair in try pairs() {
        if let themes = pair.themes, !themes.contains(scheme.brightness.rawValue) { continue }
        for n in pair.perHabit ? [1, 2, 3, 4, 5].map(Optional.some) : [nil] {
            func sub(_ side: [String]) throws -> [Layer] {
                try side.map { layer in
                    try resolve(n.map { layer.replacingOccurrences(of: "{n}", with: "\($0)") } ?? layer, palette)
                }
            }
            let fg = try sub(pair.fg), bg = try sub(pair.bg)
            try #require(bg.last!.alpha == 1, "\(pair.bg.last!) must be opaque")
            guard pair.kind != "decoration" else {
                if pair.min != nil { failures.append("\(pair.purpose): a decoration has no minimum") }
                continue
            }
            let r = contrast(fg, bg), min = try #require(pair.min)
            if r < min {
                failures.append("\(pair.fg) on \(pair.bg) n=\(n.map(String.init) ?? "-"): \(r) < \(min) (\(pair.purpose))")
            }
        }
    }
    #expect(failures.isEmpty, "\(failures.joined(separator: "\n"))")
}

/// Train's tones: the hue fills at 3:1 on bg and surface with onFill at 4.5:1 on it; the ink reads at 4.5:1 on bg,
/// surface, surface2 and its own wash.
@Test(arguments: schemes)
private func trainHuesMeetTheirFloors(_ scheme: Scheme) {
    let p = scheme.palette, t = scheme.train
    for (name, hue) in t.hues {
        for g in [p.bg, p.surface] { #expect(contrast(hue.fill, on: g) >= 3, "\(name) fill on \(g)") }
        #expect(contrast(t.onFill, on: hue.fill) >= 4.5, "onFill on \(name)")
        for g in [p.bg, p.surface, p.surface2, hue.wash] {
            #expect(contrast(hue.ink, on: g) >= 4.5, "\(name) ink on \(g)")
        }
    }
}

@Test func terminalInksMeetThePlansFloors() {
    let p = Theme.terminal.palette(.dark)
    let dim = contrast(TermInk.dim, on: p.bg)
    #expect(dim >= 4.5)
    #expect(abs(dim - 5.82) < 0.01)
    // Faint is for disabled controls only, which WCAG exempts; recorded so a change to it is seen.
    #expect(abs(contrast(TermInk.faint, on: p.bg) - 2.18) < 0.01)
    for (name, c) in TermAnsi.all where name != "black" {
        for g in [p.bg, p.surface, p.surface2] { #expect(contrast(c, on: g) >= 4.5, "\(name) on \(g)") }
    }
}

@Test func neonTubeOutlinesHoldThreeToOne() {
    let p = Theme.neon.palette(.dark)
    for (name, c) in [("pink", NeonInk.pink), ("cyan", NeonInk.cyan), ("outline", p.outline)] {
        for g in [p.bg, p.surface, p.surface2] { #expect(contrast(c, on: g) >= 3, "\(name) on \(g)") }
    }
}

@Test(arguments: schemes)
private func noRoleTakesAHabitColour(_ scheme: Scheme) {
    let habit = Set(scheme.palette.data)
    let roles = scheme.palette.roles.filter { habit.contains($0.value) }
    #expect(roles.isEmpty, "\(roles.keys.sorted())")
    let train = scheme.train.hues.flatMap { [$0.hue.fill, $0.hue.ink] }.filter(habit.contains)
    #expect(train.isEmpty)
}

@Test func habitHuesKeepTheirHueInEveryDarkTheme() {
    let paper = Theme.paper.palette(.dark).data
    for theme in Theme.all { #expect(theme.palette(.dark).data == paper, "\(theme.id)") }
}

@Test func squareThemesHaveNoCorners() {
    #expect(Theme.terminal.corner(Radius.card) == 0)
    #expect(Theme.terminal.corner(Radius.pill) == 0)
    #expect(Theme.paper.corner(Radius.card) == Radius.card)
    #expect(Theme.neon.corner(Radius.sheet) == Radius.sheet)
}

@Test func darkOnlyThemesOfferOneBrightness() {
    #expect(Theme.paper.brightnesses == [.light, .dark])
    #expect(Theme.terminal.brightnesses == [.dark])
    #expect(Theme.neon.brightnesses == [.dark])
    #expect(Theme.terminal.palette(.light) == Theme.terminal.palette(.dark))
}

@Test func anUnknownThemeIdOpensInPaper() {
    #expect(Theme.named("midwinter").id == "paper")
    #expect(Theme.named("neon").id == "neon")
    #expect(Theme.all.map(\.id) == ["paper", "terminal", "neon"])
}

@Test func terminalUsesThePrivateFaceOnlyWhenTheBuildCarriesIt() {
    let jacks = Theme.terminal.faces { $0 == "Comic Code Ligatures" }
    #expect(jacks.mono == "Comic Code Ligatures" && jacks.text == jacks.mono && jacks.display == jacks.mono)
    #expect(abs(jacks.scale - 600.0 / 620.0) < 1e-12)
    #expect(jacks.heaviest == 700 && jacks.upperCaseLabels)
    let ci = Theme.terminal.faces { _ in false }
    #expect(ci.mono == "Red Hat Mono" && ci.text == "Red Hat Mono" && ci.scale == 1)
    #expect(Theme.paper.faces { _ in true } == .redHat)
    #expect(Theme.neon.faces { _ in true }.text == "Red Hat Text")
}

@Test func typeScaleGrowsExceptTheDialsLabels() {
    #expect(TypeScale.displayXL.relativeTo == .largeTitle && TypeScale.displayXL.size == 34)
    #expect(TypeScale.monoS.relativeTo == .caption2 && TypeScale.monoS.grows)
    #expect(!TypeScale.dialNumeral.grows && !TypeScale.dialTime.grows)
}

@Test func reduceMotionIsOneShortFade() {
    #expect(Curves.travel.animation(milliseconds: Durations.beadTravel, reduceMotion: true) == .easeInOut(duration: 0.15))
    #expect(Curves.landing.animation(milliseconds: 0, reduceMotion: true) == .easeInOut(duration: 0.15))
    #expect(
        Curves.travel.animation(milliseconds: Durations.placeSwitch, reduceMotion: false)
            == .timingCurve(0.645, 0.045, 0.355, 1.0, duration: 0.24))
}
