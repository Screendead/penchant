import Engine
import Kit
import SwiftUI

/// A small drawn tile that leads on: what it is, a picture of it, and what the picture says.
struct PlaceTile<Drawing: View>: View {
    let title: String
    let says: String?
    let spoken: String
    let slot: Int?
    let action: () -> Void
    let drawing: Drawing
    @Environment(\.look) private var look

    /// `spoken` replaces the drawing for VoiceOver.
    init(
        _ title: String, says: String? = nil, spoken: String? = nil, slot: Int? = nil, action: @escaping () -> Void,
        @ViewBuilder drawing: () -> Drawing
    ) {
        self.title = title
        self.says = says
        self.spoken = [title, spoken ?? says].compactMap { $0 }.joined(separator: ", ")
        self.slot = slot
        self.action = action
        self.drawing = drawing()
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Space.xs) {
                HStack(spacing: Space.xs) {
                    if let slot { HabitDot(slot: slot, diameter: 10) }
                    Text(title).type(TypeScale.bodyS, .muted).fontWeight(.semibold).lineLimit(2).multilineTextAlignment(.leading)
                }
                drawing
                if let says {
                    Text(says).type(TypeScale.label).lineLimit(2).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(Space.m - 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .frame(minHeight: Sizes.hitTarget)
            .card(.tile)
        }
        .buttonStyle(SkinPress(.card))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
    }
}

/// Two tiles side by side, one under the other at the accessibility sizes.
struct TilePair<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        AdaptiveRow(spacing: Space.xs) { content }.fixedSize(horizontal: false, vertical: true)
    }
}

/// The height every tile's drawing takes, so a row of them lines up.
enum SmallDrawing { static let height: CGFloat = 44 }

/// Bars in a row with no axis. A nil is a gap; a zero keeps a hairline. `lit` bars take the full ink.
struct MiniBars: View {
    let values: [Double?]
    var ink: Color?
    var lit: Set<Int>?
    var height: CGFloat = SmallDrawing.height
    /// Under each bar, as the weekday letters; empty draws none.
    var letters: [String] = []
    @Environment(\.look) private var look

    var body: some View {
        let top = max(values.compactMap { $0 }.max() ?? 0, .ulpOfOne)
        let full = ink ?? look.palette.text.color
        let gap: CGFloat = values.count > 16 ? 2 : values.count > 9 ? 3 : Space.xxs + 2
        VStack(spacing: Space.xxs) {
            Canvas { context, box in
                let wide = (box.width - gap * CGFloat(max(values.count - 1, 0))) / CGFloat(max(values.count, 1))
                for (i, v) in values.enumerated() {
                    guard let v else { continue }
                    let tall = max(2, box.height * CGFloat(v / top))
                    context.fill(
                        Path(
                            roundedRect: CGRect(x: CGFloat(i) * (wide + gap), y: box.height - tall, width: wide, height: tall),
                            cornerRadius: look.corner(min(3, gap, tall / 2))),
                        with: .color(v == 0 ? look.palette.line.color : full.opacity(lit?.contains(i) ?? true ? 1 : 0.3)))
                }
            }
            .frame(height: height)
            if !letters.isEmpty {
                HStack(spacing: gap) {
                    ForEach(letters.indices, id: \.self) { i in
                        Text(letters[i]).type(TypeScale.monoS, lit?.contains(i) ?? false ? .text : .muted)
                            .fixedSize().frame(maxWidth: .infinity)
                    }
                }
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
        }
        .accessibilityHidden(true)
    }

    static let weekdays = ["M", "T", "W", "T", "F", "S", "S"]
}

/// The 24 hours as bars over a line marked 00, 06, 12 and 18, the three in a row that hold the most lit.
struct HourStrip: View {
    let values: [Double]
    var ink: Color?
    var height: CGFloat = SmallDrawing.height

    var body: some View {
        VStack(spacing: Space.xxs) {
            MiniBars(values: values, ink: ink, lit: Description.hours(from: Figures.busiestStart(values)), height: height)
            HStack(spacing: 0) {
                ForEach(["00", "06", "12", "18"], id: \.self) {
                    Text($0).type(TypeScale.monoS, .muted).fixedSize().frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .accessibilityHidden(true)
    }
}

/// A line through evenly spaced values, its last point marked; it fills its own height from the least to the most.
struct MiniLine: View {
    let values: [Double]
    var ink: Color?
    var height: CGFloat = SmallDrawing.height
    @Environment(\.look) private var look

    var body: some View {
        let ink = ink ?? look.palette.text.color
        GeometryReader { box in
            let inset: CGFloat = 5
            let lo = values.min() ?? 0, hi = values.max() ?? 1
            let at: (Int) -> CGPoint = { i in
                let x = values.count < 2 ? 1 : CGFloat(i) / CGFloat(values.count - 1)
                let y = hi > lo ? (values[i] - lo) / (hi - lo) : 0.5
                return CGPoint(
                    x: inset + x * (box.size.width - 2 * inset), y: inset + (1 - y) * (box.size.height - 2 * inset))
            }
            Path { path in
                for i in values.indices { if i == 0 { path.move(to: at(i)) } else { path.addLine(to: at(i)) } }
            }
            .stroke(ink, style: StrokeStyle(lineWidth: look.chartLook.lineWidth, lineCap: .round, lineJoin: .round))
            if let last = values.indices.last {
                look.dot.fill(ink).frame(width: 8, height: 8).position(at(last))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// A row of marks, one a day: filled for done, a ring for to come, a dot for none.
struct DayMarks: View {
    enum Mark { case none, ahead, now, done, missed }
    let marks: [Mark]
    var letters = MiniBars.weekdays
    var today: Int?
    var training = false
    @Environment(\.look) private var look

    static let size: CGFloat = 26

    var body: some View {
        HStack(spacing: 0) {
            ForEach(marks.indices, id: \.self) { i in
                VStack(spacing: Space.xs) {
                    if i < letters.count { Text(letters[i]).type(TypeScale.bodyS, i == today ? .text : .muted) }
                    DayMark(mark: marks[i], training: training)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityHidden(true)
    }
}

struct DayMark: View {
    let mark: DayMarks.Mark
    var size = DayMarks.size
    /// In training's colours: done, today's and missed each their own.
    var training = false
    @Environment(\.look) private var look

    var body: some View {
        let shape = look.dot
        ZStack {
            switch mark {
            case .done: shape.fill(training ? look.train.leaf.fill.color : look.palette.accent.color)
            case .now: shape.stroke(training ? look.train.flare.fill.color : look.palette.accent.color, lineWidth: 2.5)
            case .ahead: shape.stroke(look.palette.outline.color, lineWidth: 1.5)
            case .missed: shape.stroke(training ? look.train.sun.fill.color : look.palette.outline.color, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
            case .none: shape.fill(look.palette.line.color).frame(width: 6, height: 6)
            }
        }
        .frame(width: size, height: size)
    }
}

/// A share of a whole as a bar; `mark` is a second share to set it against, as a tick.
struct ShareBar: View {
    let share: Double
    var mark: Double?
    var ink: Color?
    var height: CGFloat = Space.xs
    @Environment(\.look) private var look

    var body: some View {
        let ink = ink ?? look.palette.text.color
        Group {
            if let own = look.skin.meter(SkinMeter(share: share, mark: mark, ink: ink), look: look) { own } else { plain(ink) }
        }
        .accessibilityHidden(true)
    }

    private func plain(_ ink: Color) -> some View {
        GeometryReader { bar in
            let shape = RoundedRectangle(cornerRadius: look.corner(height / 2))
            ZStack(alignment: .leading) {
                shape.fill(look.palette.line.color)
                shape.fill(ink).frame(width: bar.size.width * min(max(share, 0), 1))
                if let mark {
                    Rectangle().fill(look.palette.outline.color).frame(width: 2, height: height + Space.xs)
                        .offset(x: bar.size.width * min(max(mark, 0), 1) - 1)
                }
            }
        }
        .frame(height: height)
    }
}
