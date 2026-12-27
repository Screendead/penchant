import Kit
import SwiftUI

/// The line drawings over an empty place, on a grid 96 units square: moves, lines, curves and closes only.
struct EmptyArt: Sendable {
    let lines: [String]
    let details: [String]
    let wash: String

    static let plate = EmptyArt(
        lines: [
            "M 48 20 C 64.6 20 78 33.4 78 50 C 78 66.6 64.6 80 48 80 C 31.4 80 18 66.6 18 50 C 18 33.4 31.4 20 48 20 Z",
            "M 7 20 L 7 31 C 7 33.8 9.2 36 12 36 C 14.8 36 17 33.8 17 31 L 17 20",
            "M 12 20 L 12 80",
            "M 88 80 L 88 20 C 83 24 80 32 80 41 C 80 45 83 47 88 47",
        ],
        details: [
            "M 48 32 C 57.9 32 66 40.1 66 50 C 66 59.9 57.9 68 48 68 C 38.1 68 30 59.9 30 50 C 30 40.1 38.1 32 48 32 Z",
        ],
        wash: "M 48 20 C 64.6 20 78 33.4 78 50 C 78 66.6 64.6 80 48 80 C 31.4 80 18 66.6 18 50 C 18 33.4 31.4 20 48 20 Z")

    static let week = EmptyArt(
        lines: [
            "M 22 18 L 74 18 C 79.5 18 84 22.5 84 28 L 84 72 C 84 77.5 79.5 82 74 82 L 22 82 C 16.5 82 12 77.5 12 72 L 12 28 C 12 22.5 16.5 18 22 18 Z",
            "M 12 34 L 84 34",
            "M 32 11 L 32 24 M 64 11 L 64 24",
        ],
        details: [
            "M 18 47 L 30 47 C 30 50.3 27.3 53 24 53 C 20.7 53 18 50.3 18 47 Z",
            "M 34 47 L 46 47 C 46 50.3 43.3 53 40 53 C 36.7 53 34 50.3 34 47 Z",
            "M 50 47 L 62 47 C 62 50.3 59.3 53 56 53 C 52.7 53 50 50.3 50 47 Z",
            "M 66 47 L 78 47 C 78 50.3 75.3 53 72 53 C 68.7 53 66 50.3 66 47 Z",
            "M 26 63 L 38 63 C 38 66.3 35.3 69 32 69 C 28.7 69 26 66.3 26 63 Z",
            "M 42 63 L 54 63 C 54 66.3 51.3 69 48 69 C 44.7 69 42 66.3 42 63 Z",
            "M 58 63 L 70 63 C 70 66.3 67.3 69 64 69 C 60.7 69 58 66.3 58 63 Z",
        ],
        wash: "M 22 18 L 74 18 C 79.5 18 84 22.5 84 28 L 84 72 C 84 77.5 79.5 82 74 82 L 22 82 C 16.5 82 12 77.5 12 72 L 12 28 C 12 22.5 16.5 18 22 18 Z")

    static let shelf = EmptyArt(
        lines: [
            "M 8 46 L 88 46",
            "M 8 80 L 88 80",
            "M 20 27 L 34 27 C 35.7 27 37 28.3 37 30 L 37 43 C 37 44.7 35.7 46 34 46 L 20 46 C 18.3 46 17 44.7 17 43 L 17 30 C 17 28.3 18.3 27 20 27 Z",
            "M 45 34 L 55 34 C 56.7 34 58 35.3 58 37 L 58 43 C 58 44.7 56.7 46 55 46 L 45 46 C 43.3 46 42 44.7 42 43 L 42 37 C 42 35.3 43.3 34 45 34 Z",
            "M 68 46 L 76 46 C 77.1 46 78 45.1 78 44 L 78 33 C 78 29 74 28 74 24 L 74 18 L 70 18 L 70 24 C 70 28 66 29 66 33 L 66 44 C 66 45.1 66.9 46 68 46 Z",
            "M 18 68 L 42 68 C 42 74.6 36.6 80 30 80 C 23.4 80 18 74.6 18 68 Z",
            "M 58 57 L 68 57 C 69.1 57 70 57.9 70 59 L 70 80 L 56 80 L 56 59 C 56 57.9 56.9 57 58 57 Z",
        ],
        details: [
            "M 21 20 L 33 20 C 34.1 20 35 20.9 35 22 L 35 27 L 19 27 L 19 22 C 19 20.9 19.9 20 21 20 Z",
            "M 43 29 L 57 29",
            "M 59 64 L 67 64 M 59 73 L 67 73",
        ],
        wash: "M 18 68 L 42 68 C 42 74.6 36.6 80 30 80 C 23.4 80 18 74.6 18 68 Z M 20 27 L 34 27 C 35.7 27 37 28.3 37 30 L 37 43 C 37 44.7 35.7 46 34 46 L 20 46 C 18.3 46 17 44.7 17 43 L 17 30 C 17 28.3 18.3 27 20 27 Z")

    static let talk = EmptyArt(
        lines: [
            "M 24 14 L 72 14 C 78.6 14 84 19.4 84 26 L 84 54 C 84 60.6 78.6 66 72 66 L 42 66 L 28 79 L 28 66 L 24 66 C 17.4 66 12 60.6 12 54 L 12 26 C 12 19.4 17.4 14 24 14 Z",
        ],
        details: [
            "M 28 38 L 28 42 M 34 36 L 34 44 M 40 32 L 40 48 M 46 35 L 46 45 M 52 29 L 52 51 M 58 34 L 58 46 M 64 37 L 64 43 M 70 38 L 70 42",
        ],
        wash: "M 24 14 L 72 14 C 78.6 14 84 19.4 84 26 L 84 54 C 84 60.6 78.6 66 72 66 L 42 66 L 28 79 L 28 66 L 24 66 C 17.4 66 12 60.6 12 54 L 12 26 C 12 19.4 17.4 14 24 14 Z")

    static let basket = EmptyArt(
        lines: [
            "M 28 40 C 28 26 37 16 48 16 C 59 16 68 26 68 40",
            "M 10 40 L 86 40",
            "M 14 40 L 82 40 L 75 75 C 74.1 78.1 71.2 80.1 68 80 L 28 80 C 24.8 80.1 21.9 78.1 21 75 Z",
        ],
        details: [
            "M 36 50 L 36 70 M 48 50 L 48 70 M 60 50 L 60 70",
        ],
        wash: "M 14 40 L 82 40 L 75 75 C 74.1 78.1 71.2 80.1 68 80 L 28 80 C 24.8 80.1 21.9 78.1 21 75 Z")

    static let card = EmptyArt(
        lines: [
            "M 18 22 L 78 22 C 82.4 22 86 25.6 86 30 L 86 72 C 86 76.4 82.4 80 78 80 L 18 80 C 13.6 80 10 76.4 10 72 L 10 30 C 10 25.6 13.6 22 18 22 Z",
            "M 62 22 L 62 44 L 69 39 L 76 44 L 76 22",
        ],
        details: [
            "M 20 38 L 50 38 M 20 48 L 44 48 M 20 58 L 54 58 M 20 68 L 40 68",
        ],
        wash: "M 18 22 L 78 22 C 82.4 22 86 25.6 86 30 L 86 72 C 86 76.4 82.4 80 78 80 L 18 80 C 13.6 80 10 76.4 10 72 L 10 30 C 10 25.6 13.6 22 18 22 Z")

    static let child = EmptyArt(
        lines: [
            "M 10 60 L 46 60 C 46 69.9 37.9 78 28 78 C 18.1 78 10 69.9 10 60 Z",
            "M 23.3 18.5 C 21.5 19 20.4 21 20.4 23.7 C 20.3 26.4 21.4 29.4 23.2 31.5 C 25 33.5 27.1 34.3 28.8 33.5 C 30.6 33 31.7 31 31.7 28.3 C 31.8 25.6 30.7 22.6 28.9 20.5 C 27.1 18.5 25 17.7 23.3 18.5 Z",
            "M 58 42 L 82 42 L 79 78 C 79 80.2 77.2 82 75 82 L 65 82 C 62.8 82 61 80.2 61 78 Z",
            "M 57 42 C 57 35 62 31 70 31 C 78 31 83 35 83 42",
            "M 70 31 L 70 23",
        ],
        details: [
            "M 28.8 33.5 L 38 58",
            "M 58 54 L 55 54 C 52.8 54 51 55.8 51 58 L 51 64 C 51 66.2 52.8 68 55 68 L 59 68",
            "M 82 54 L 85 54 C 87.2 54 89 55.8 89 58 L 89 64 C 89 66.2 87.2 68 85 68 L 81 68",
        ],
        wash: "M 10 60 L 46 60 C 46 69.9 37.9 78 28 78 C 18.1 78 10 69.9 10 60 Z")

    static let scale = EmptyArt(
        lines: [
            "M 22 18 L 74 18 C 79.5 18 84 22.5 84 28 L 84 74 C 84 79.5 79.5 84 74 84 L 22 84 C 16.5 84 12 79.5 12 74 L 12 28 C 12 22.5 16.5 18 22 18 Z",
            "M 32 44 C 32 35.2 39.2 28 48 28 C 56.8 28 64 35.2 64 44 Z",
            "M 48 44 L 53 37",
        ],
        details: [
            "M 48 32 L 48 35 M 38 35 L 40 37.5 M 58 35 L 56 37.5",
            "M 34 56 C 37.3 56 40 59.6 40 64 C 40 68.4 37.3 72 34 72 C 30.7 72 28 68.4 28 64 C 28 59.6 30.7 56 34 56 Z M 62 56 C 65.3 56 68 59.6 68 64 C 68 68.4 65.3 72 62 72 C 58.7 72 56 68.4 56 64 C 56 59.6 58.7 56 62 56 Z",
        ],
        wash: "M 22 18 L 74 18 C 79.5 18 84 22.5 84 28 L 84 74 C 84 79.5 79.5 84 74 84 L 22 84 C 16.5 84 12 79.5 12 74 L 12 28 C 12 22.5 16.5 18 22 18 Z")

    static let house = EmptyArt(
        lines: [
            "M 12 44 L 48 14 L 84 44",
            "M 22 38 L 22 76 C 22 79.3 24.7 82 28 82 L 68 82 C 71.3 82 74 79.3 74 76 L 74 38",
        ],
        details: [
            "M 42 82 L 42 66 C 42 62.7 44.7 60 48 60 C 51.3 60 54 62.7 54 66 L 54 82",
            "M 28 50 L 36 50 L 36 58 L 28 58 Z M 60 50 L 68 50 L 68 58 L 60 58 Z",
        ],
        wash: "M 48 18 L 22 40 L 22 76 C 22 79.3 24.7 82 28 82 L 68 82 C 71.3 82 74 79.3 74 76 L 74 40 Z")

    static let dial = EmptyArt(
        lines: [
            "M 48 16 C 65.7 16 80 30.3 80 48 C 80 65.7 65.7 80 48 80 C 30.3 80 16 65.7 16 48 C 16 30.3 30.3 16 48 16 Z",
            "M 48 41 L 48 55 M 41 48 L 55 48",
        ],
        details: [
            "M 48 28 L 48 21 M 59 28.9 L 61.5 24.6 M 67.1 37 L 71.4 34.5 M 68 48 L 75 48 M 67.1 59 L 71.4 61.5 M 59 67.1 L 61.5 71.4 M 48 68 L 48 75 M 37 67.1 L 34.5 71.4 M 28.9 59 L 24.6 61.5 M 28 48 L 21 48 M 28.9 37 L 24.6 34.5 M 37 28.9 L 34.5 24.6",
        ],
        wash: "M 48 16 C 65.7 16 80 30.3 80 48 C 80 65.7 65.7 80 48 80 C 30.3 80 16 65.7 16 48 C 16 30.3 30.3 16 48 16 Z")

    static let clipboard = EmptyArt(
        lines: [
            "M 24 18 L 72 18 C 76.4 18 80 21.6 80 26 L 80 78 C 80 82.4 76.4 86 72 86 L 24 86 C 19.6 86 16 82.4 16 78 L 16 26 C 16 21.6 19.6 18 24 18 Z",
            "M 38 11 L 58 11 C 60.2 11 62 12.8 62 15 L 62 23 L 34 23 L 34 15 C 34 12.8 35.8 11 38 11 Z",
        ],
        details: [
            "M 28 40 L 31 40 M 38 40 L 66 40 M 28 54 L 31 54 M 38 54 L 60 54 M 28 68 L 31 68 M 38 68 L 64 68",
        ],
        wash: "M 24 18 L 72 18 C 76.4 18 80 21.6 80 26 L 80 78 C 80 82.4 76.4 86 72 86 L 24 86 C 19.6 86 16 82.4 16 78 L 16 26 C 16 21.6 19.6 18 24 18 Z")

    static let notebook = EmptyArt(
        lines: [
            "M 24 10 L 64 10 C 67.3 10 70 12.7 70 16 L 70 76 C 70 79.3 67.3 82 64 82 L 24 82 C 20.7 82 18 79.3 18 76 L 18 16 C 18 12.7 20.7 10 24 10 Z",
            "M 70 54 C 77.2 54 83 59.8 83 67 C 83 74.2 77.2 80 70 80 C 62.8 80 57 74.2 57 67 C 57 59.8 62.8 54 70 54 Z",
            "M 79.5 76.5 L 88 85",
        ],
        details: [
            "M 30 10 L 30 82",
            "M 38 28 L 60 28 M 38 38 L 60 38 M 38 48 L 52 48",
        ],
        wash: "M 24 10 L 64 10 C 67.3 10 70 12.7 70 16 L 70 76 C 70 79.3 67.3 82 64 82 L 24 82 C 20.7 82 18 79.3 18 76 L 18 16 C 18 12.7 20.7 10 24 10 Z")

    static let chart = EmptyArt(
        lines: [
            "M 12 14 L 12 76 C 12 78.2 13.8 80 16 80 L 86 80",
            "M 20 62 C 28 62 30 40 40 40 C 50 40 52 56 62 56 C 72 56 72 32 82 32",
        ],
        details: [
            "M 20 50 C 28 50 32 64 42 64 C 52 64 54 44 64 44 C 74 44 76 54 82 54",
        ],
        wash: "M 20 62 C 28 62 30 40 40 40 C 50 40 52 56 62 56 C 72 56 72 32 82 32 L 82 76 L 20 76 Z")

    static let bloom = EmptyArt(
        lines: [
            "M 48 33 C 57.5 31.6 57.5 16.8 48 6 C 38.5 16.8 38.5 31.6 48 33 Z",
            "M 61 55.5 C 57.4 64.4 70.3 71.8 84.4 69 C 79.8 55.4 66.9 47.9 61 55.5 Z",
            "M 35 55.5 C 29.1 47.9 16.2 55.4 11.6 69 C 25.7 71.8 38.6 64.4 35 55.5 Z",
            "M 48 42 C 51.3 42 54 44.7 54 48 C 54 51.3 51.3 54 48 54 C 44.7 54 42 51.3 42 48 C 42 44.7 44.7 42 48 42 Z",
        ],
        details: [
            "M 61 40.5 C 66.9 48.1 79.8 40.6 84.4 27 C 70.3 24.2 57.4 31.6 61 40.5 Z",
            "M 48 63 C 38.5 64.3 38.5 79.2 48 90 C 57.5 79.2 57.5 64.3 48 63 Z",
            "M 35 40.5 C 38.6 31.6 25.7 24.2 11.6 27 C 16.2 40.6 29.1 48.1 35 40.5 Z",
        ],
        wash: "M 48 16 C 65.7 16 80 30.3 80 48 C 80 65.7 65.7 80 48 80 C 30.3 80 16 65.7 16 48 C 16 30.3 30.3 16 48 16 Z")

    static let medal = EmptyArt(
        lines: [
            "M 34 12 L 46 42 M 62 12 L 50 42",
            "M 30 12 L 66 12",
            "M 48 40 C 59.6 40 69 49.4 69 61 C 69 72.6 59.6 82 48 82 C 36.4 82 27 72.6 27 61 C 27 49.4 36.4 40 48 40 Z",
        ],
        details: [
            "M 48 48 C 55.2 48 61 53.8 61 61 C 61 68.2 55.2 74 48 74 C 40.8 74 35 68.2 35 61 C 35 53.8 40.8 48 48 48 Z",
        ],
        wash: "M 48 40 C 59.6 40 69 49.4 69 61 C 69 72.6 59.6 82 48 82 C 36.4 82 27 72.6 27 61 C 27 49.4 36.4 40 48 40 Z")

    static let flag = EmptyArt(
        lines: [
            "M 8 82 L 88 82",
            "M 66 44 L 66 12",
            "M 66 12 L 86 12 L 80 19 L 86 26 L 66 26 Z",
        ],
        details: [
            "M 20 82 C 30 72 54 76 58 64 C 62 52 50 48 64 42",
        ],
        wash: "M 66 12 L 86 12 L 80 19 L 86 26 L 66 26 Z")

    static let photo = EmptyArt(
        lines: [
            "M 24 12 L 72 12 C 75.3 12 78 14.7 78 18 L 78 80 C 78 83.3 75.3 86 72 86 L 24 86 C 20.7 86 18 83.3 18 80 L 18 18 C 18 14.7 20.7 12 24 12 Z",
            "M 48 30 C 52.4 30 56 33.6 56 38 C 56 42.4 52.4 46 48 46 C 43.6 46 40 42.4 40 38 C 40 33.6 43.6 30 48 30 Z",
            "M 33 68 C 33 59 40 53 48 53 C 56 53 63 59 63 68",
        ],
        details: [
            "M 28 22 L 68 22 C 69.1 22 70 22.9 70 24 L 70 66 C 70 67.1 69.1 68 68 68 L 28 68 C 26.9 68 26 67.1 26 66 L 26 24 C 26 22.9 26.9 22 28 22 Z",
        ],
        wash: "M 28 22 L 68 22 C 69.1 22 70 22.9 70 24 L 70 66 C 70 67.1 69.1 68 68 68 L 28 68 C 26.9 68 26 67.1 26 66 L 26 24 C 26 22.9 26.9 22 28 22 Z")
}

extension Path {
    /// `M`, `L`, `C` and `Z` with absolute points.
    fileprivate init(art: String) {
        self.init()
        var points: [CGFloat] = []
        var command: Substring = ""
        func point(_ i: Int) -> CGPoint { CGPoint(x: points[i], y: points[i + 1]) }
        func flush(_ path: inout Path) {
            switch command {
            case "M": path.move(to: point(0))
            case "L": path.addLine(to: point(0))
            case "C": path.addCurve(to: point(4), control1: point(0), control2: point(2))
            case "Z": path.closeSubpath()
            default: break
            }
            points = []
        }
        for word in art.split(separator: " ") {
            if let number = Double(word) {
                points.append(number)
            } else {
                flush(&self)
                command = word
            }
        }
        flush(&self)
    }
}

/// A place with nothing in it yet: its drawing, what is missing, and the button that fills it.
struct EmptyPlace: View {
    let art: EmptyArt
    let words: String
    let action: (title: String, run: () -> Void)?
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var size

    init(_ words: String, art: EmptyArt, action: (title: String, run: () -> Void)? = nil) {
        self.words = words
        self.art = art
        self.action = action
    }

    var body: some View {
        // At large text the drawing gives the words the room.
        let side: CGFloat = size.isAccessibilitySize ? 84 : 128
        VStack(spacing: Space.l) {
            Canvas { context, box in
                context.scaleBy(x: box.width / 96, y: box.height / 96)
                var under = context
                under.translateBy(x: 3, y: 3)
                under.fill(Path(art: art.wash), with: .color(look.palette.accent.color.opacity(0.1)))
                let pen = StrokeStyle(
                    lineWidth: 2.25, lineCap: look.theme.square ? .square : .round, lineJoin: look.theme.square ? .miter : .round)
                for d in art.details { context.stroke(Path(art: d), with: .color(look.palette.muted.color), style: pen) }
                for d in art.lines { context.stroke(Path(art: d), with: .color(look.palette.text.color), style: pen) }
            }
            .frame(width: side, height: side)
            .accessibilityHidden(true)
            Text(words).type(TypeScale.displayM).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
            if let action { PrimaryButton(action.title, action: action.run).frame(maxWidth: 280) }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Space.xxl)
    }
}
