import Engine
import Kit
import Store
import SwiftUI

/// Over Trends' chart: the range's total, average and peak, or how often it went over the habit's line, then what was
/// spent and what it came to in units.
struct TrendsStatsView: View {
    let stats: TrendsStats
    let line: HabitLine?
    /// A usual day in the figures' own measure.
    let usual: Double?
    let stepDays: Int

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            row([stats.total, average, line.flatMap(stats.over) ?? stats.peak], large: true)
            if !stats.spend.isEmpty { row(stats.spend, large: false) }
            if !stats.units.isEmpty { row(stats.units, large: false) }
        }
    }

    private var average: TrendsStats.Tile {
        guard let usual else { return stats.average }
        let words = Comparison.number(usual * Double(stepDays))
        return .init(
            label: stats.average.label, value: stats.average.value, unit: nil, detail: "\(stats.average.detail ?? ""), usually \(words)")
    }

    private func row(_ tiles: [TrendsStats.Tile], large: Bool) -> some View {
        AdaptiveRow(spacing: Space.s) {
            ForEach(tiles, id: \.label) { tile in
                VStack(alignment: .leading, spacing: 0) {
                    Text(tile.label).type(TypeScale.bodyS, .muted).fontWeight(.semibold)
                    HStack(alignment: .firstTextBaseline, spacing: Space.xxs) {
                        Text(tile.value).type(large ? TypeScale.displayL : TypeScale.displayM).contentTransition(.numericText())
                        if let unit = tile.unit { Text(unit).type(TypeScale.bodyS) }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    if let detail = tile.detail { Text(detail).type(TypeScale.bodyS, .muted).fixedSize(horizontal: false, vertical: true) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .accessibilityElement(children: .combine)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Shorter or longer, or no average at all.
struct AverageStepper: View {
    let selection: TrendsSelection
    let chart: ChartFigures
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look

    var body: some View {
        let window = chart.window, longest = UsageRange.longestWindow(bucketCount: chart.starts.count)
        HStack(spacing: Space.xs) {
            Text(window > 1 ? "Average over \(window) \(chart.stepDays == 1 ? "days" : "weeks")" : "No average line")
                .type(TypeScale.label).frame(maxWidth: .infinity, alignment: .leading)
                .contentTransition(.numericText())
            GlyphButton(says: "Shorter average", diameter: 34) { pick(min(window - 1, longest)) } mark: { Image(systemName: "minus") }
                .disabled(window <= 1)
            GlyphButton(says: "Longer average", diameter: 34) { pick(window + 1) } mark: { Image(systemName: "plus") }
                .disabled(window >= longest)
        }
        .buttonRepeatBehavior(.enabled)
    }

    private func pick(_ window: Int) {
        var next = selection
        next.window = max(1, window)
        withAnimation(look.change()) { navigator.trends = next }
    }
}

/// An average week: a row a weekday, Monday first, a cell an hour, darker the more it holds, and the day's own average
/// at its end.
struct WeekGrid: View {
    let week: WeekdayHours
    let ink: Color
    let number: (Double) -> String
    @Environment(\.look) private var look

    private static let cell: CGFloat = 18
    private static let gap: CGFloat = 2

    var body: some View {
        let rows = 7 * Self.cell + 6 * Self.gap
        HStack(alignment: .top, spacing: Space.xs) {
            column(MiniBars.weekdays, .muted, .center)
            VStack(spacing: Space.xxs) {
                cells.frame(height: rows)
                HStack(spacing: 0) {
                    ForEach(["00", "06", "12", "18"], id: \.self) {
                        Text($0).type(TypeScale.monoS, .muted).fixedSize().frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            column(week.days.map(number), .text, .trailing)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
    }

    private func column(_ words: [String], _ ink: Ink, _ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: Self.gap) {
            ForEach(words.indices, id: \.self) { Text(words[$0]).type(TypeScale.monoS, ink).fixedSize().frame(height: Self.cell) }
        }
    }

    private var cells: some View {
        let most = week.cells.joined().max() ?? 0
        let none = look.palette.line.color, corner = look.corner(2)
        return Canvas { context, box in
            let wide = (box.width - 23 * Self.gap) / 24
            for (day, hours) in week.cells.enumerated() {
                for (hour, v) in hours.enumerated() {
                    let cell = CGRect(
                        x: CGFloat(hour) * (wide + Self.gap), y: CGFloat(day) * (Self.cell + Self.gap), width: wide, height: Self.cell)
                    context.fill(Path(roundedRect: cell, cornerRadius: corner), with: .color(v <= 0 || most <= 0 ? none : ink.opacity(0.2 + 0.8 * v / most)))
                }
            }
        }
    }
}

/// What set it off, along the chart's own days or weeks: each bar the whole of that bucket's tagged entries, split by
/// area, most tagged darkest at the foot. A touch says what one holds.
struct CausesOverTime: View {
    let causes: TriggerShares
    let chart: ChartFigures
    let ink: Color
    let when: (Int) -> String
    @State private var picked: Int?
    @State private var width: CGFloat = 1
    @Environment(\.look) private var look

    private static let height: CGFloat = 120

    var body: some View {
        let count = causes.tagged.count, shown = min(picked ?? count - 1, count - 1)
        VStack(alignment: .leading, spacing: Space.s) {
            Text(words(shown)).type(TypeScale.body).lineLimit(2, reservesSpace: true)
            bars(shown)
                .frame(height: Self.height)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = max($0, 1) }
                .contentShape(Rectangle())
                .simultaneousGesture(DragGesture(minimumDistance: 10).onChanged { pick($0.location.x) })
                .onTapGesture { pick($0.x) }
            HStack {
                Text(when(0)).type(TypeScale.monoS, .muted)
                Spacer(minLength: Space.s)
                Text(when(count - 1)).type(TypeScale.monoS, .muted)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("What set it off over time")
        .accessibilityValue(words(shown))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: picked = min(count - 1, shown + 1)
            case .decrement: picked = max(0, shown - 1)
            @unknown default: break
            }
        }
    }

    private func pick(_ x: CGFloat) {
        picked = min(causes.tagged.count - 1, max(0, Int(x / width * CGFloat(causes.tagged.count))))
    }

    /// From the most tagged area, darkest, to the least.
    static func shade(_ i: Int, of count: Int) -> Double { count <= 1 ? 1 : 1 - 0.8 * Double(i) / Double(count - 1) }

    static func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }

    private func words(_ i: Int) -> String {
        guard causes.tagged.indices.contains(i), causes.tagged[i] > 0 else { return "\(when(i)) · none tagged" }
        let areas = causes.areas.indices.filter { causes.shares[i][$0] > 0 }
            .map { "\(TriggerShares.areaLabel(causes.areas[$0])) \(Self.percent(causes.shares[i][$0]))" }
        return "\(when(i)) · \(causes.tagged[i]) tagged: \(areas.joined(separator: ", "))"
    }

    private func bars(_ shown: Int) -> some View {
        let empty = look.palette.line.color, cursor = look.palette.outline.color
        return Canvas { context, box in
            let slot = box.width / CGFloat(max(causes.tagged.count, 1))
            let gap = slot > 6 ? max(1, slot * 0.2) : 0
            for (i, tagged) in causes.tagged.enumerated() {
                let left = CGFloat(i) * slot + gap / 2, wide = slot - gap
                guard tagged > 0 else {
                    context.fill(Path(CGRect(x: left, y: box.height - 2, width: wide, height: 2)), with: .color(empty))
                    continue
                }
                var foot = box.height
                for (a, share) in causes.shares[i].enumerated() where share > 0 {
                    let tall = box.height * share
                    context.fill(
                        Path(CGRect(x: left, y: foot - tall, width: wide, height: tall)),
                        with: .color(ink.opacity(Self.shade(a, of: causes.areas.count))))
                    foot -= tall
                }
            }
            let x = (CGFloat(shown) + 0.5) * slot
            context.stroke(Path { $0.move(to: CGPoint(x: x, y: 0)); $0.addLine(to: CGPoint(x: x, y: box.height)) }, with: .color(cursor), lineWidth: 1)
        }
    }
}

extension TrendsWords {
    static let weekdays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    /// The subject's own colour; a group takes its first habit's.
    @MainActor static func ink(_ selection: TrendsSelection, _ journal: JournalModel, _ look: Look) -> Color {
        let id = selection.subject.kind == .habit
            ? selection.subject.id : journal.activeHabits.first { $0.category.rawValue == selection.subject.id }?.id
        return id.map { look.habitInk(slot: journal.slot(of: $0)) } ?? look.chartLook.line
    }
}
