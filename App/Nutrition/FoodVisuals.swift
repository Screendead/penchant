import Engine
import Kit
import Store
import SwiftUI

/// A day's protein and energy against the aim, as the Food pages draw and say them.
struct ProteinDay {
    let food: FoodDay
    let aim: ProteinAim

    var protein: Double? { food.totals[.proteinG] }

    /// "~46"; "0" before the day's first meal, and "–" once meals are logged and none gave a figure.
    var proteinWords: String {
        protein.map { "\(food.estimated.contains(.proteinG) ? "~" : "")\(Int($0.rounded()))" } ?? (food.meals.isEmpty ? "0" : "–")
    }

    var aimWords: String { "\(aim.rough ? "~" : "")\(aim.low)–\(aim.high) g" }

    var energyWords: String? {
        food.totals[.kcal].map { "\(food.estimated.contains(.kcal) ? "~" : "")\(Int($0.rounded())) kcal" }
    }

    /// Each meal's protein in the day's order; nil where no item gave one.
    var perMeal: [Double?] {
        food.meals.map { meal in
            let given = meal.items.compactMap { $0.nutrients.values[.proteinG] }
            return given.isEmpty ? nil : given.reduce(0, +)
        }
    }

    var spoken: String {
        protein == nil && !food.meals.isEmpty ? "Protein not known, aim \(aimWords)" : "Protein \(proteinWords) of \(aimWords)"
    }

    /// The aim over `meals` meals, rounded to five as the meal guide rounds it.
    func eachWords(over meals: Int) -> String {
        func five(_ grams: Int) -> Int { Int((Double(grams) / Double(meals) / 5).rounded()) * 5 }
        return "\(aim.rough ? "~" : "")\(five(aim.low))–\(five(aim.high)) g"
    }
}

/// The day's protein as a ring: the whole turn is the top of the aim, and a thin arc outside the ring brackets the
/// aim's range.
struct ProteinRing: View {
    let day: ProteinDay
    @Environment(\.look) private var look
    @Environment(\.dynamicTypeSize) private var size

    static let diameter: CGFloat = 176
    static let stroke: CGFloat = Space.s
    static let bracket: CGFloat = 2

    var body: some View {
        let full = Double(max(day.aim.high, 1))
        let share = min((day.protein ?? 0) / full, 1)
        let cap: CGLineCap = look.theme.square ? .butt : .round
        ZStack {
            Group {
                Circle().trim(from: Double(day.aim.low) / full, to: 1)
                    .stroke(look.palette.text.color, style: StrokeStyle(lineWidth: Self.bracket, lineCap: .butt))
                    .padding(Self.bracket / 2)
                Group {
                    Circle().stroke(look.palette.line.color, lineWidth: Self.stroke)
                    if share > 0 {
                        Circle().trim(from: 0, to: share)
                            .stroke(look.palette.text.color, style: StrokeStyle(lineWidth: Self.stroke, lineCap: cap))
                    }
                }
                .padding(Self.bracket + Space.xxs + Self.stroke / 2)
            }
            .rotationEffect(.degrees(-90))
            if !size.isAccessibilitySize {
                VStack(spacing: 0) {
                    Text(day.proteinWords)
                        .type(TypeScale.countXL, day.protein == nil && !day.food.meals.isEmpty ? .muted : .text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    Text("of \(day.aimWords)").type(TypeScale.bodyS, .muted).lineLimit(1)
                }
                .padding(.horizontal, Space.xxl)
            }
        }
        .frame(width: Self.diameter, height: Self.diameter)
        .changes(on: share)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(day.spoken)
    }
}

/// The day's protein on a line from nothing to past the aim: the filled length is what was eaten, cut at each meal,
/// the point its end, the outlined window the aim.
struct ProteinRangeBar: View {
    let day: ProteinDay
    @Environment(\.look) private var look

    static let track: CGFloat = Space.s
    static let window: CGFloat = Space.xxl
    static let point: CGFloat = Space.l

    var body: some View {
        let eaten = day.protein ?? 0
        let scale = max(Double(day.aim.high) * 1.2, eaten * 1.05, 1)
        VStack(spacing: Space.xxs) {
            GeometryReader { bar in
                let x: (Double) -> CGFloat = { bar.size.width * $0 / scale }
                let low = x(Double(day.aim.low))
                let band = x(Double(day.aim.high)) - low
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: look.corner(Self.track / 2))
                        .fill(look.palette.line.color)
                        .frame(height: Self.track)
                    RoundedRectangle(cornerRadius: look.corner(Self.track / 2))
                        .fill(look.palette.text.color)
                        .frame(width: x(eaten), height: Self.track)
                    ForEach(Array(cuts.enumerated()), id: \.offset) { _, at in
                        Rectangle().fill(look.palette.bg.color).frame(width: 2, height: Self.track).offset(x: x(at) - 1)
                    }
                    RoundedRectangle(cornerRadius: look.corner(Space.xs))
                        .strokeBorder(look.palette.outline.color, lineWidth: 1.5)
                        .frame(width: band, height: Self.window)
                        .overlay(alignment: .bottom) {
                            Text(day.aimWords).type(TypeScale.bodyS, .muted).fixedSize()
                                .alignmentGuide(.bottom) { $0[.top] - Space.xxs }
                        }
                        .offset(x: low)
                    if day.protein != nil {
                        Circle()
                            .fill(look.palette.text.color)
                            .overlay(Circle().strokeBorder(look.palette.bg.color, lineWidth: 2))
                            .frame(width: Self.point, height: Self.point)
                            .offset(x: min(max(x(eaten) - Self.point / 2, 0), bar.size.width - Self.point))
                    }
                }
                .frame(height: Self.window)
            }
            .frame(height: Self.window)
            // Holds the room the aim's figures take under the window.
            Text(day.aimWords).type(TypeScale.bodyS).hidden()
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .changes(on: eaten)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(day.spoken)
    }

    /// Where one meal's protein ends and the next begins.
    private var cuts: [Double] {
        var sum = 0.0
        return Array(day.perMeal.compactMap { $0 }.map { sum += $0; return sum }.dropLast())
    }
}

/// The aim split over the meals a day the person eats: a bar a meal, filled by today's meals in order.
struct MealSplit: View {
    let day: ProteinDay
    let meals: Int
    @Environment(\.look) private var look

    var body: some View {
        let each = Double(max(day.aim.high, 1)) / Double(max(meals, 1))
        let got = day.perMeal
        HStack(alignment: .top, spacing: Space.xs) {
            ForEach(0..<max(meals, got.count), id: \.self) { n in
                let eaten = n < got.count ? got[n] : nil
                VStack(spacing: Space.xxs) {
                    GeometryReader { bar in
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: look.corner(ProteinRangeBar.track / 2)).fill(look.palette.line.color)
                            RoundedRectangle(cornerRadius: look.corner(ProteinRangeBar.track / 2))
                                .fill(look.palette.text.color)
                                .frame(width: bar.size.width * min((eaten ?? 0) / each, 1))
                        }
                    }
                    .frame(height: ProteinRangeBar.track)
                    Text(n < got.count ? eaten.map { "\(Int($0.rounded())) g" } ?? "–" : " ").type(TypeScale.bodyS, .muted)
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(got))
    }

    private func spoken(_ got: [Double?]) -> String {
        let eaten = got.map { $0.map { "\(Int($0.rounded())) grams" } ?? "not known" }
        return (["\(day.eachWords(over: meals)) in each of \(meals) meals"] + (eaten.isEmpty ? [] : ["today " + eaten.joined(separator: ", ")]))
            .joined(separator: "; ")
    }
}

/// The day from midnight to midnight: a dot at each timed meal, a ring where a dinner is planned, a tick at now.
struct FoodDayStrip: View {
    let meals: [Meal]
    var planned: Int? = nil
    var now: Int? = nil
    @Environment(\.look) private var look

    static let dot: CGFloat = Space.s
    static let height: CGFloat = Space.l

    var body: some View {
        VStack(spacing: Space.xxs) {
            GeometryReader { strip in
                let x: (Int) -> CGFloat = { strip.size.width * CGFloat($0) / 1440 }
                let mid = Self.height / 2
                ZStack {
                    Rectangle().fill(look.palette.outline.color).frame(height: 1).position(x: strip.size.width / 2, y: mid)
                    ForEach([0, 360, 720, 1080, 1440], id: \.self) { minute in
                        Rectangle().fill(look.palette.outline.color).frame(width: 1, height: Space.xs).position(x: x(minute), y: mid)
                    }
                    if let now {
                        Rectangle().fill(look.palette.text.color).frame(width: 2, height: Self.height).position(x: x(now), y: mid)
                    }
                    if let planned {
                        Circle().fill(look.palette.bg.color)
                            .overlay(Circle().strokeBorder(look.palette.text.color, lineWidth: 2))
                            .frame(width: Self.dot, height: Self.dot)
                            .position(x: x(planned), y: mid)
                    }
                    ForEach(Array(minutes.enumerated()), id: \.offset) { _, minute in
                        Circle().fill(look.palette.text.color)
                            .overlay(Circle().strokeBorder(look.palette.bg.color, lineWidth: 1))
                            .frame(width: Self.dot, height: Self.dot)
                            .position(x: x(minute), y: mid)
                    }
                }
            }
            .frame(height: Self.height)
            ZStack {
                Text("12").frame(maxWidth: .infinity)
                HStack(spacing: 0) {
                    Text("06").frame(maxWidth: .infinity)
                    Text("18").frame(maxWidth: .infinity)
                }
            }
            .type(TypeScale.monoS, .muted)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    private var minutes: [Int] {
        meals.compactMap { meal in
            let parts = (meal.time ?? "").split(separator: ":").compactMap { Int($0) }
            return parts.count == 2 ? parts[0] * 60 + parts[1] : nil
        }
    }

    private var spoken: String {
        switch meals.count {
        case 0: "No meals yet"
        case 1: "1 meal: \(words(meals[0]))"
        case let n: "\(n) meals: " + meals.map(words).joined(separator: ", ")
        }
    }

    private func words(_ meal: Meal) -> String { [meal.text, meal.time].compactMap { $0 }.joined(separator: " ") }
}

/// A page's add action, at the top right of its header: never a row among the things it adds to.
struct FoodAddButton: View {
    let says: String
    let action: () -> Void
    @Environment(\.look) private var look

    init(_ says: String, action: @escaping () -> Void) {
        self.says = says
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            AppIcon(.add)
                .foregroundStyle(look.palette.text.color)
                .frame(width: Sizes.hitTarget, height: Sizes.hitTarget, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(says)
    }
}

/// One of a place's secondary rows: a plain title, a quiet value, a chevron, a hit target high.
struct FoodRow: View {
    let title: String
    let value: String?
    let action: () -> Void
    @Environment(\.look) private var look

    init(_ title: String, value: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.value = value
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.s) {
                AdaptiveRow(spacing: Space.xxs) {
                    Text(title).type(TypeScale.label).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if let value { Text(value).type(TypeScale.body, .muted).multilineTextAlignment(.leading) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(look.palette.muted.color)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, Space.xs)
            .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(SkinPress(.linkRow))
        .overlay(alignment: .bottom) { Rectangle().fill(look.palette.line.color).frame(height: 1) }
    }
}
