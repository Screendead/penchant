import Kit
import SwiftUI

/// Terminal's drawing of each glyph: an 11-cell bitmap in the foreground style, each cell a whole number of device
/// pixels. Selected, it is cut out of a 13-cell block: inverse video.
@MainActor @ViewBuilder func terminalIcon(_ glyph: AppGlyph, on: Bool, size: CGFloat, look: Look) -> some View {
    TerminalIcon(bitmap: TerminalGlyphs.bitmap(glyph), on: on, size: size)
}

private struct TerminalIcon: View {
    let bitmap: TermBitmap
    let on: Bool
    let size: CGFloat

    var body: some View {
        Canvas { context, canvas in
            let scale = context.environment.displayScale
            // Paper inks 17 of its 24 units, so the glyphs are one optical size across themes.
            let cell = TermBitmap.cell(bitmap.side, spanning: canvas.width * 17 / 24, scale: scale)
            let glyph = bitmap.path(cell: cell, centredIn: canvas, scale: scale)
            guard on else {
                context.fill(glyph, with: .foreground)
                return
            }
            let block = TermBitmap.block(bitmap.side + 2, cell: cell, centredIn: canvas, scale: scale)
            context.drawLayer { layer in
                layer.fill(Path(block), with: .foreground)
                layer.blendMode = .destinationOut
                layer.fill(glyph, with: .color(.black))
            }
        }
        .frame(width: size, height: size)
    }
}

enum TerminalGlyphs {
    static func bitmap(_ glyph: AppGlyph) -> TermBitmap {
        switch glyph {
        case .today: today
        case .history: history
        case .training: training
        case .food: food
        case .coach: coach
        case .settings: settings
        case .log: .plus
        case .mic: mic
        case .camera: camera
        case .send: send
        case .back: back
        case .close: close
        case .add: add
        case .pause: pause
        case .play: play
        case .skip: skip
        case .previous: previous
        case .down: down
        case .help: help
        case .heart: heart
        }
    }

    static let pause = TermBitmap([
        "...........",
        ".###...###.",
        ".###...###.",
        ".###...###.",
        ".###...###.",
        ".###...###.",
        ".###...###.",
        ".###...###.",
        ".###...###.",
        ".###...###.",
        "...........",
    ])

    static let play = TermBitmap([
        "...........",
        "..##.......",
        "..####.....",
        "..######...",
        "..########.",
        "..#########",
        "..########.",
        "..######...",
        "..####.....",
        "..##.......",
        "...........",
    ])

    static let skip = TermBitmap([
        "...........",
        "##......##.",
        "####....##.",
        "######..##.",
        "########.#.",
        "##########.",
        "########.#.",
        "######..##.",
        "####....##.",
        "##......##.",
        "...........",
    ])

    static let previous = TermBitmap([
        "...........",
        ".##......##",
        ".##....####",
        ".##..######",
        ".##.#######",
        ".##########",
        ".##.#######",
        ".##..######",
        ".##....####",
        ".##......##",
        "...........",
    ])

    static let down = TermBitmap([
        "...........",
        "...........",
        "...........",
        "##.......##",
        ".##.....##.",
        "..##...##..",
        "...##.##...",
        "....###....",
        ".....#.....",
        "...........",
        "...........",
    ])

    static let help = TermBitmap([
        "...#####...",
        "..##...##..",
        "..##...##..",
        ".......##..",
        "......##...",
        ".....##....",
        "....##.....",
        "....##.....",
        "...........",
        "....##.....",
        "....##.....",
    ])

    static let heart = TermBitmap([
        "...........",
        ".###...###.",
        "#####.#####",
        "###########",
        "###########",
        ".#########.",
        "..#######..",
        "...#####...",
        "....###....",
        ".....#.....",
        "...........",
    ])

    static let today = TermBitmap([
        "...#####...",
        "..#.....#..",
        ".#...#...#.",
        "#....#....#",
        "#....#....#",
        "#....###..#",
        "#.........#",
        "#.........#",
        ".#.......#.",
        "..#.....#..",
        "...#####...",
    ])

    static let history = TermBitmap([
        "....###....",
        "....###....",
        "....###.###",
        "....###.###",
        "###.###.###",
        "###.###.###",
        "###.###.###",
        "###.###.###",
        "###.###.###",
        "...........",
        "###########",
    ])

    static let training = TermBitmap([
        "...........",
        ".##.....##.",
        ".##.....##.",
        "###.....###",
        "###.....###",
        "###########",
        "###.....###",
        "###.....###",
        ".##.....##.",
        ".##.....##.",
        "...........",
    ])

    static let food = TermBitmap([
        "...#...#...",
        "....#...#..",
        "...#...#...",
        "...........",
        "###########",
        "###########",
        ".#########.",
        ".#########.",
        "..#######..",
        "...#####...",
        "...........",
    ])

    static let coach = TermBitmap([
        ".#########.",
        "#.........#",
        "#.........#",
        "#.........#",
        "#.........#",
        "#.........#",
        "#.........#",
        ".##...####.",
        "..#..#.....",
        "..#.#......",
        "..##.......",
    ])

    static let settings = TermBitmap([
        "....###....",
        ".##.###.##.",
        ".#########.",
        "..#######..",
        "####...####",
        "####...####",
        "####...####",
        "..#######..",
        ".#########.",
        ".##.###.##.",
        "....###....",
    ])

    static let mic = TermBitmap([
        "....###....",
        "...#####...",
        "...#####...",
        "...#####...",
        "...#####...",
        ".#.#####.#.",
        ".#..###..#.",
        ".#.......#.",
        "..#.....#..",
        "...#####...",
        ".....#.....",
    ])

    static let camera = TermBitmap([
        "...........",
        "...#####...",
        "...#...#...",
        "####...####",
        "#...###...#",
        "#..#...#..#",
        "#..#...#..#",
        "#..#...#..#",
        "#...###...#",
        "###########",
        "...........",
    ])

    static let send = TermBitmap([
        ".....#.....",
        "....###....",
        "...#####...",
        "..##.#.##..",
        ".##..#..##.",
        ".#...#...#.",
        ".....#.....",
        ".....#.....",
        ".....#.....",
        ".....#.....",
        ".....#.....",
    ])

    static let back = TermBitmap([
        ".......##..",
        "......##...",
        ".....##....",
        "....##.....",
        "...##......",
        "..##.......",
        "...##......",
        "....##.....",
        ".....##....",
        "......##...",
        ".......##..",
    ])

    static let close = TermBitmap([
        "...........",
        ".#.......#.",
        ".##.....##.",
        "..##...##..",
        "...##.##...",
        "....###....",
        "...##.##...",
        "..##...##..",
        ".##.....##.",
        ".#.......#.",
        "...........",
    ])

    static let add = TermBitmap([
        "...........",
        "...........",
        ".....#.....",
        ".....#.....",
        ".....#.....",
        "..#######..",
        ".....#.....",
        ".....#.....",
        ".....#.....",
        "...........",
        "...........",
    ])
}
