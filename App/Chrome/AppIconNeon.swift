import Kit
import SwiftUI

/// Neon's drawing of each glyph: one glass tube. A place rests dim cyan and burns pink when selected; an action is
/// lit cyan. The marks that sit on a filled disc (Log, Send) are plain strokes in the foreground style, since a tube
/// would be lost on its own colour. The glow falls outside `size` and takes no room.
@MainActor @ViewBuilder func neonIcon(_ glyph: AppGlyph, on: Bool, size: CGFloat, look: Look) -> some View {
    switch glyph {
    case .log, .send:
        IconCanvas(layers: PaperIcon.layers(glyph, on: false), size: size, weight: NeonGlyphs.solid)
    default:
        NeonTube(
            NeonGlyphs.Outline(run: NeonGlyphs.run(glyph)), ink: on ? .pink : .cyan,
            width: NeonGlyphs.tube * size / NeonGlyphs.box, power: NeonParts.capped(NeonGlyphs.power(glyph, on: on), look),
            spread: NeonGlyphs.spread, glow: .blurred, rounded: true
        )
        .frame(width: size, height: size)
    }
}

enum NeonGlyphs {
    static let box: CGFloat = 24
    /// Tube width in the box's units.
    static let tube: CGFloat = 1.4
    static let solid: CGFloat = 2.25
    static let spread = 0.3

    static func power(_ glyph: AppGlyph, on: Bool) -> Double {
        switch glyph {
        case .today, .history, .training, .food, .coach: on ? 1 : 0.5
        default: 0.85
        }
    }

    /// A glyph's tubes in the 24-unit box, scaled to the frame.
    struct Outline: Shape {
        let run: Path

        func path(in rect: CGRect) -> Path {
            let scale = min(rect.width, rect.height) / NeonGlyphs.box
            return run.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY).scaledBy(x: scale, y: scale))
        }
    }

    /// Paper's resting strokes bent as tubes, but History: one tube round the skyline of its three bars.
    @MainActor static func run(_ glyph: AppGlyph) -> Path {
        if glyph == .history {
            var skyline = PaperIcon.lines([(3.5, 20), (3.5, 12.5), (9, 12.5), (9, 4.5), (15, 4.5), (15, 9), (20.5, 9), (20.5, 20)])
            skyline.closeSubpath()
            return skyline
        }
        var run = Path()
        for layer in PaperIcon.layers(glyph, on: false) { run.addPath(layer.path) }
        return run
    }
}
