import Kit
import SwiftUI

/// Every mark the app draws itself.
enum AppGlyph: String, CaseIterable, Sendable {
    case today, history, training, food, coach, settings, log, mic, camera, send, back, close, add
    case pause, play, skip, previous, down, help, heart
}

/// One glyph in the theme's own drawing, `size` points square, in the foreground style. `on` is the selected
/// drawing. Decorative: the control holding it carries the label.
struct AppIcon: View {
    let glyph: AppGlyph
    let on: Bool
    let size: CGFloat
    @Environment(\.look) private var look

    init(_ glyph: AppGlyph, on: Bool = false, size: CGFloat = Sizes.tabIcon) {
        self.glyph = glyph
        self.on = on
        self.size = size
    }

    var body: some View {
        Group {
            switch look.theme.id {
            case Theme.neon.id: neonIcon(glyph, on: on, size: size, look: look)
            case Theme.terminal.id: terminalIcon(glyph, on: on, size: size, look: look)
            default: PaperIcon(glyph: glyph, on: on, size: size)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

extension View {
    /// Gives Kit's own controls (Back, the Log button) the theme's glyphs.
    func appGlyphs() -> some View {
        environment(\.kitGlyph) { glyph, size in
            switch glyph {
            case .back: AnyView(AppIcon(.back, size: size))
            case .log: AnyView(AppIcon(.log, size: size))
            }
        }
    }
}

/// One stroke or shape of a glyph, in a 24-unit box.
struct IconLayer {
    enum Ink {
        case stroke
        case fill
        /// Removes what is under it: the hands cut from a filled dial.
        case cut
    }

    let path: Path
    let ink: Ink

    static func stroke(_ path: Path) -> IconLayer { IconLayer(path: path, ink: .stroke) }
    static func fill(_ path: Path) -> IconLayer { IconLayer(path: path, ink: .fill) }
    static func cut(_ path: Path) -> IconLayer { IconLayer(path: path, ink: .cut) }
}

/// Draws layers from a 24-unit box at `size` points: round caps and joins, `weight` points wide at any size.
struct IconCanvas: View {
    let layers: [IconLayer]
    let size: CGFloat
    let weight: CGFloat

    static let box: CGFloat = 24

    var body: some View {
        Canvas { context, canvas in
            let scale = canvas.width / Self.box
            let line = StrokeStyle(lineWidth: weight, lineCap: .round, lineJoin: .round)
            let fit = CGAffineTransform(scaleX: scale, y: scale)
            context.drawLayer { layer in
                for part in layers {
                    let path = part.path.applying(fit)
                    switch part.ink {
                    case .stroke: layer.stroke(path, with: .foreground, style: line)
                    case .fill:
                        layer.fill(path, with: .foreground)
                        layer.stroke(path, with: .foreground, style: line)
                    case .cut:
                        var hole = layer
                        hole.blendMode = .destinationOut
                        hole.stroke(path, with: .color(.black), style: line)
                    }
                }
            }
        }
        .frame(width: size, height: size)
    }
}

/// Paper's set: 1.75 pt round strokes; the selected drawing fills its body and cuts the detail out of it.
struct PaperIcon: View {
    let glyph: AppGlyph
    let on: Bool
    let size: CGFloat

    static let weight: CGFloat = 1.75

    var body: some View {
        IconCanvas(layers: Self.layers(glyph, on: on), size: size, weight: Self.weight)
    }

    static func layers(_ glyph: AppGlyph, on: Bool) -> [IconLayer] {
        switch glyph {
        case .today:
            let face = Path(ellipseIn: CGRect(x: 3.5, y: 3.5, width: 17, height: 17))
            let hands = lines([(12, 7.5), (12, 12), (15.4, 14)])
            return on ? [.fill(face), .cut(hands)] : [.stroke(face), .stroke(hands)]
        case .history:
            let floor = lines([(3.5, 20), (20.5, 20)])
            if on {
                let bars: [(CGFloat, CGFloat)] = [(5, 11.5), (10.5, 5), (16, 8.5)]
                return [.stroke(floor)]
                    + bars.map { x, y in
                        .fill(Path(roundedRect: CGRect(x: x, y: y, width: 3, height: 17 - y), cornerRadius: 0.75))
                    }
            }
            return [.stroke(floor), .stroke(lines([(6.5, 16.5), (6.5, 12)])), .stroke(lines([(12, 16.5), (12, 5.5)])),
                .stroke(lines([(17.5, 16.5), (17.5, 9)]))]
        case .training:
            let bar = lines([(8.5, 12), (15.5, 12)])
            let ends = [lines([(2.5, 10), (2.5, 14)]), lines([(21.5, 10), (21.5, 14)])]
            let plates = [CGRect(x: 4.75, y: 6.5, width: 3.5, height: 11), CGRect(x: 15.75, y: 6.5, width: 3.5, height: 11)]
                .map { Path(roundedRect: $0, cornerRadius: 1.5) }
            return [.stroke(bar)] + ends.map { .stroke($0) } + plates.map { on ? .fill($0) : .stroke($0) }
        case .food:
            var bowl = Path()
            bowl.move(to: CGPoint(x: 3.5, y: 11))
            bowl.addLine(to: CGPoint(x: 20.5, y: 11))
            bowl.addArc(center: CGPoint(x: 12, y: 11), radius: 8.5, startAngle: .zero, endAngle: .degrees(180), clockwise: false)
            bowl.closeSubpath()
            let steam = [9.0, 15.0].map { x in
                var s = Path()
                s.move(to: CGPoint(x: x, y: 2.75))
                s.addCurve(
                    to: CGPoint(x: x, y: 7.25), control1: CGPoint(x: x + 1.6, y: 4.25), control2: CGPoint(x: x - 1.6, y: 5.75))
                return s
            }
            return [on ? .fill(bowl) : .stroke(bowl)] + steam.map { .stroke($0) }
        case .coach:
            var bubble = Path()
            bubble.move(to: CGPoint(x: 8, y: 4.5))
            bubble.addLine(to: CGPoint(x: 16, y: 4.5))
            bubble.addArc(tangent1End: CGPoint(x: 20.5, y: 4.5), tangent2End: CGPoint(x: 20.5, y: 9), radius: 4.5)
            bubble.addLine(to: CGPoint(x: 20.5, y: 12))
            bubble.addArc(tangent1End: CGPoint(x: 20.5, y: 16.5), tangent2End: CGPoint(x: 16, y: 16.5), radius: 4.5)
            bubble.addLine(to: CGPoint(x: 10.5, y: 16.5))
            bubble.addLine(to: CGPoint(x: 6, y: 20.25))
            bubble.addLine(to: CGPoint(x: 6, y: 16))
            bubble.addArc(tangent1End: CGPoint(x: 3.5, y: 14.5), tangent2End: CGPoint(x: 3.5, y: 12), radius: 3.5)
            bubble.addLine(to: CGPoint(x: 3.5, y: 9))
            bubble.addArc(tangent1End: CGPoint(x: 3.5, y: 4.5), tangent2End: CGPoint(x: 8, y: 4.5), radius: 4.5)
            bubble.closeSubpath()
            return [on ? .fill(bubble) : .stroke(bubble)]
        case .settings:
            let hub = Path(ellipseIn: CGRect(x: 9, y: 9, width: 6, height: 6))
            return on ? [.fill(gear), .cut(hub)] : [.stroke(gear), .stroke(hub)]
        case .log:
            return [.stroke(lines([(12, 4.5), (12, 19.5)])), .stroke(lines([(4.5, 12), (19.5, 12)]))]
        case .pause:
            return [.fill(Path(CGRect(x: 7, y: 5.5, width: 2.6, height: 13))), .fill(Path(CGRect(x: 14.4, y: 5.5, width: 2.6, height: 13)))]
        case .play:
            var mark = lines([(8, 5), (18.5, 12), (8, 19)])
            mark.closeSubpath()
            return [.fill(mark)]
        case .skip:
            var mark = lines([(6, 6), (14.5, 12), (6, 18)])
            mark.closeSubpath()
            return [.fill(mark), .stroke(lines([(18, 6), (18, 18)]))]
        case .previous:
            var mark = lines([(18, 6), (9.5, 12), (18, 18)])
            mark.closeSubpath()
            return [.fill(mark), .stroke(lines([(6, 6), (6, 18)]))]
        case .down: return [.stroke(lines([(5.5, 9), (12, 15.5), (18.5, 9)]))]
        case .help:
            var hook = Path()
            hook.addArc(center: CGPoint(x: 12, y: 8.5), radius: 3.7, startAngle: .degrees(180), endAngle: .degrees(60), clockwise: false)
            hook.addLine(to: CGPoint(x: 12, y: 14))
            return [.stroke(hook), .fill(Path(ellipseIn: CGRect(x: 11.4, y: 17.6, width: 1.2, height: 1.2)))]
        case .heart:
            var mark = Path()
            mark.move(to: CGPoint(x: 12, y: 19.5))
            mark.addCurve(to: CGPoint(x: 12, y: 7.6), control1: CGPoint(x: 0.5, y: 11.5), control2: CGPoint(x: 6.5, y: 2))
            mark.addCurve(to: CGPoint(x: 12, y: 19.5), control1: CGPoint(x: 17.5, y: 2), control2: CGPoint(x: 23.5, y: 11.5))
            return [on ? .fill(mark) : .stroke(mark)]
        case .add:
            return [.stroke(lines([(12, 6.5), (12, 17.5)])), .stroke(lines([(6.5, 12), (17.5, 12)]))]
        case .mic:
            let capsule = Path(roundedRect: CGRect(x: 9, y: 2.75, width: 6, height: 11.5), cornerRadius: 3)
            var cradle = Path()
            cradle.addArc(center: CGPoint(x: 12, y: 11), radius: 6.5, startAngle: .zero, endAngle: .degrees(180), clockwise: false)
            return [on ? .fill(capsule) : .stroke(capsule), .stroke(cradle), .stroke(lines([(12, 17.5), (12, 21)]))]
        case .camera:
            let lens = Path(ellipseIn: CGRect(x: 8.5, y: 9.25, width: 7, height: 7))
            return on ? [.fill(camera), .cut(lens)] : [.stroke(camera), .stroke(lens)]
        case .send:
            return [.stroke(lines([(12, 19.5), (12, 5)])), .stroke(lines([(6, 11), (12, 5), (18, 11)]))]
        case .back:
            return [.stroke(lines([(14.5, 5), (7.5, 12), (14.5, 19)]))]
        case .close:
            return [.stroke(lines([(6, 6), (18, 18)])), .stroke(lines([(18, 6), (6, 18)]))]
        }
    }

    static func lines(_ points: [(CGFloat, CGFloat)]) -> Path {
        var path = Path()
        path.addLines(points.map { CGPoint(x: $0.0, y: $0.1) })
        return path
    }

    /// A body with the finder's hump over the lens.
    static let camera: Path = {
        var path = Path()
        let corners: [(CGFloat, CGFloat)] = [(15, 4.5), (16.5, 7), (21, 7), (21, 19), (3, 19), (3, 7), (7.5, 7), (9, 4.5)]
        path.move(to: CGPoint(x: 12, y: 4.5))
        for (i, c) in corners.enumerated() {
            let next = corners[(i + 1) % corners.count]
            path.addArc(
                tangent1End: CGPoint(x: c.0, y: c.1), tangent2End: CGPoint(x: next.0, y: next.1), radius: (2...5).contains(i) ? 2 : 0.75)
        }
        path.closeSubpath()
        return path
    }()

    /// Eight teeth round a centre at (12, 12).
    static let gear: Path = {
        var path = Path()
        let centre = CGPoint(x: 12, y: 12)
        for tooth in 0..<8 {
            let a = Double(tooth) * 45
            for (radius, offset) in [(6.75, -13.0), (9.0, -8.0), (9.0, 8.0), (6.75, 13.0)] {
                let angle = Angle.degrees(a + offset).radians
                let point = CGPoint(x: centre.x + radius * cos(angle), y: centre.y + radius * sin(angle))
                if path.isEmpty { path.move(to: point) } else { path.addLine(to: point) }
            }
        }
        path.closeSubpath()
        return path
    }()
}
