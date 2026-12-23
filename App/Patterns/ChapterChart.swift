import Engine
import Kit
import Store
import SwiftUI

/// The steady stretches of one habit, sessions or weight as steps along the months, the marked dates standing on them
/// as flags: its level now, and what it was before.
struct ChapterChart: View {
    let series: String
    /// Oldest first, as the engine finds them.
    let chapters: [Chapter]
    let markers: [DateMarker]
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    static let height: CGFloat = 92

    private struct Step {
        let from: DayKey
        let to: DayKey
        let value: Double
    }

    var body: some View {
        let steps = steps
        if let first = steps.first, let last = steps.last {
            let ink = journal.habit(series).map { look.habitInk(slot: journal.slot(of: $0.id)) } ?? look.palette.text.color
            let values = steps.map(\.value)
            let floor = series == Chapters.weight ? (values.min() ?? 0) - 1 : 0
            let top = max((values.max() ?? 1) - floor, .ulpOfOne)
            let days = CGFloat(max(first.from.days(to: last.to), 1))
            VStack(alignment: .leading, spacing: Space.xs) {
                HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
                    if let habit = journal.habit(series) { HabitDot(slot: journal.slot(of: habit.id), diameter: 12) }
                    Text(name).type(TypeScale.rowTitle)
                    Spacer(minLength: Space.xs)
                    Text(change(steps)).type(TypeScale.label, .muted).multilineTextAlignment(.trailing)
                }
                GeometryReader { box in
                    let x: (DayKey) -> CGFloat = { box.size.width * CGFloat(first.from.days(to: $0)) / days }
                    let y: (Double) -> CGFloat = { box.size.height - 2 - (box.size.height - Space.xxl - Space.xxs) * CGFloat(($0 - floor) / top) }
                    ZStack(alignment: .topLeading) {
                        ForEach(steps.indices, id: \.self) { i in
                            let step = steps[i]
                            let end = i + 1 < steps.count ? x(steps[i + 1].from) : box.size.width
                            Rectangle().fill(ink.opacity(i == steps.count - 1 ? 0.3 : 0.14))
                                .frame(width: max(end - x(step.from) - 2, 1), height: box.size.height - y(step.value))
                                .overlay(alignment: .top) { Rectangle().fill(ink).frame(height: 2) }
                                .offset(x: x(step.from), y: y(step.value))
                        }
                        ForEach(Array(inside(first.from).enumerated()), id: \.element.id) { i, marker in
                            let at = x(marker.dayKey ?? first.from)
                            let row = CGFloat(i % 2) * Space.m
                            Rectangle().fill(look.palette.text.color).frame(width: 1.5, height: box.size.height - row).offset(x: at, y: row)
                        }
                        ForEach(Array(inside(first.from).enumerated()), id: \.element.id) { i, marker in
                            let at = x(marker.dayKey ?? first.from)
                            // Over the flags, and back from its own where it would leave the card.
                            Text(marker.name).type(TypeScale.bodyS).lineLimit(1).fixedSize()
                                .padding(.horizontal, 2)
                                .background(look.palette.surface.color)
                                .alignmentGuide(.leading) { at + $0.width + 4 > box.size.width ? $0.width + 3 - at : -at - 4 }
                                .offset(y: CGFloat(i % 2) * Space.m - 1)
                        }
                    }
                }
                .frame(height: Self.height)
                ZStack(alignment: .leading) {
                    HStack {
                        Text(ChapterWords.date(first.from, journal: journal))
                        Spacer()
                        Text("Now")
                    }
                    if steps.count > 1 {
                        GeometryReader { box in
                            Text(ChapterWords.date(last.from, journal: journal)).fixedSize()
                                .position(
                                    x: min(max(box.size.width * CGFloat(first.from.days(to: last.from)) / days, 70), box.size.width - 60),
                                    y: box.size.height / 2)
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .type(TypeScale.monoS, .muted)
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            .padding(Space.m)
            .card(.pane)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                (["\(name), \(change(steps))"] + inside(first.from).map { "\($0.name), \(ChapterWords.date($0.dayKey!, journal: journal))" })
                    .joined(separator: "; "))
        }
    }

    private var steps: [Step] {
        chapters.compactMap { c in c.levels.first { $0.series == series }.map { Step(from: c.start, to: c.end, value: $0.value) } }
    }

    private var name: String {
        series == Chapters.sessions ? "Training" : series == Chapters.weight ? "Weight" : journal.habit(series)?.name ?? ""
    }

    /// "2.1 to 1.3 a day".
    private func change(_ steps: [Step]) -> String {
        let unit = series == Chapters.weight ? " kg" : series == Chapters.sessions ? " a week" : " a day"
        let words = steps.suffix(2).map { journal.number(($0.value * 10).rounded() / 10) }
        return (words.count == 2 && words[0] == words[1] ? words[0] : words.joined(separator: " to ")) + unit
    }

    private func inside(_ from: DayKey) -> [DateMarker] {
        markers.filter { ($0.dayKey ?? from) > from }.sorted { $0.day < $1.day }
    }
}
