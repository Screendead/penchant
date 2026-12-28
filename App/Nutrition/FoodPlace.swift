import Actions
import Engine
import Kit
import Store
import SwiftUI

/// The Food place: today's protein as a ring with energy and caffeine beside it, the day's meals on its line, tonight's
/// dinner or Log a meal, then a small drawn tile for each thing behind it.
struct FoodScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let today = journal.today
        let food = journal.foodDay(today)
        let guide = journal.mealGuide
        let tonight = journal.foodShelves == nil ? nil : journal.tonight
        let dinner = tonight.flatMap { $0.waits ? $0 : nil }
        VStack(spacing: 0) {
            PlaceHeader("Food")
            ScrollView {
                VStack(alignment: .leading, spacing: Space.s) {
                    Button { navigator.open(.nutritionGoals) } label: {
                        FoodToday(food: food, guide: guide, day: today).padding(Space.l).frame(maxWidth: .infinity, alignment: .leading).card(.pane)
                    }
                    .buttonStyle(SkinPress(.card))
                    .accessibilityHint("Goals")
                    if guide.aim.rough { SecondButton("Add your weight") { navigator.start(.weight) } }
                    Button { navigator.open(.foodDay(today)) } label: {
                        FoodDayStrip(meals: food.meals, planned: dinner == nil ? nil : journal.dinnerTime, now: journal.days.clockMinutes(of: journal.clock()))
                            .frame(minHeight: Sizes.hitTarget)
                            .padding(.horizontal, Space.l)
                            .padding(.vertical, Space.s)
                            .card(.pane)
                    }
                    .buttonStyle(SkinPress(.card))
                    .accessibilityHint("The day")
                    actions(dinner)
                    tiles
                    RowCard { LinkRow("Food settings") { navigator.open(.foodSettings) } }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Space.gutter)
                .padding(.vertical, Space.m)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    @ViewBuilder private func actions(_ dinner: Tonight?) -> some View {
        let log = { navigator.start(.meal(day: journal.today)) }
        let label = { navigator.start(.label(.meal(day: journal.today))) }
        VStack(alignment: .leading, spacing: Space.s) {
            if let dinner {
                HStack(spacing: Space.s) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Tonight").type(TypeScale.bodyS, .muted).fontWeight(.semibold)
                        Text(dinner.meal.name).type(TypeScale.displayM).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    SecondaryPill("I had this", says: "I had \(dinner.meal.name)") { had(dinner) }.frame(maxWidth: 132)
                }
                .padding(.leading, Space.m - 2)
                .padding([.vertical, .trailing], Space.s)
                .card(.tile)
            }
            AdaptiveRow(spacing: Space.xs) {
                PrimaryButton("Log a meal", action: log)
                SecondaryPill("Read a label", says: "Read a label", action: label)
            }
        }
    }

    private var tiles: some View {
        VStack(spacing: Space.xs) {
            if journal.foodShelves != nil {
                MealWeekTile()
                TilePair {
                    ShoppingTile()
                    KitchenTile()
                }
            }
            TilePair {
                ProteinTile()
                WhenYouEatTile()
            }
            TilePair {
                WeightTile()
                PlaceTile("Saved foods", says: savedWords, action: { navigator.open(.foods) }) {
                    if !journal.coachState.foods.isEmpty { TileFigure(journal.coachState.foods.count) }
                }
            }
        }
    }

    private var savedWords: String {
        let names = journal.coachState.foods.prefix(3).map(\.name)
        return names.isEmpty ? "None yet" : names.joined(separator: ", ")
    }

    private func had(_ tonight: Tonight) {
        Task { await journal.hadPlanned(tonight.ref, planID: tonight.planID) }
    }
}

/// Protein as the ring, energy and caffeine beside it.
struct FoodToday: View {
    let food: FoodDay
    let guide: MealGuide
    let day: DayKey
    /// The day's caffeine where the journal no longer holds its entries.
    var caffeine: Double? = nil
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let protein = ProteinDay(food: food, aim: guide.aim)
        AdaptiveRow(spacing: Space.xl) {
            VStack(spacing: Space.s) {
                ProteinRing(day: protein)
                if let known = food.knownWords(.proteinG) { Text(known).type(TypeScale.bodyS, .muted) }
                if size.isAccessibilitySize {
                    Text("\(protein.proteinWords) of \(protein.aimWords) protein").type(TypeScale.rowTitle)
                }
            }
            VStack(alignment: .leading, spacing: Space.xl) {
                FoodStat(
                    name: "kcal", value: food.meals.isEmpty ? 0 : food.totals[.kcal], estimated: food.estimated.contains(.kcal),
                    known: food.knownWords(.kcal), goal: guide.goals.first { $0.nutrient == .kcal })
                let limit = guide.goals.first { $0.nutrient == .caffeineMg }
                if let caffeine { FoodStat(name: "mg caffeine", value: caffeine, estimated: false, goal: limit) } else { CaffeineStat(day: day, goal: limit) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Reads the day's entries, which the rest of the page does not: a log elsewhere redraws this alone.
private struct CaffeineStat: View {
    let day: DayKey
    let goal: NutrientGoal?
    @Environment(JournalModel.self) private var journal

    var body: some View {
        // Nil when nothing logged gives it: a coffee with no strength set is not 0 mg.
        WhileShown { journal.caffeineMg(on: day) } content: { mg in
            if let mg { FoodStat(name: "mg caffeine", value: mg, estimated: false, goal: goal) }
        }
    }
}

/// One of the day's figures, with its share of the goal under it where there is one.
private struct FoodStat: View {
    let name: String
    /// Nil: food was logged, and none of it says.
    let value: Double?
    let estimated: Bool
    var known: String? = nil
    let goal: NutrientGoal?
    @Environment(JournalModel.self) private var journal

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            HStack(alignment: .firstTextBaseline, spacing: Space.xxs) {
                if let value {
                    Text((estimated ? "~" : "") + journal.number(value.rounded())).type(TrainType.numeralM, value == 0 ? .muted : .text)
                        .lineLimit(1).minimumScaleFactor(0.7)
                } else {
                    Text("Not known").type(TypeScale.rowTitle)
                }
                if goal == nil { Text(name).type(TypeScale.bodyS, .muted) }
            }
            if let goal, let full = goal.high ?? goal.low {
                ShareBar(share: (value ?? 0) / full)
                Text("of \(GoalWords.range(goal, journal: journal)) \(name)").type(TypeScale.bodyS, .muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let known { Text(known).type(TypeScale.bodyS, .muted) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The week's planned meals as seven marks: some of it had, today, planned or none; then what is next.
private struct MealWeekTile: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let today = journal.today
        let plan = journal.mealPlan(weekOf: today)?.value
        let days = (0..<7).map { today.monday.adding(days: $0) }
        let planned = days.map { day in plan?.day(day)?.meals.filter { !$0.childOnly } ?? [] }
        let typed = days.map { $0 >= today ? journal.typedDinners.on($0, slot: MealSlot.dinner.rawValue)?.name : nil }
        let marks: [DayMarks.Mark] = days.indices.map { i in
            if planned[i].isEmpty, typed[i] == nil { return .none }
            if planned[i].contains(where: { $0.had(on: days[i], in: journal.meals) != nil }) { return .done }
            return days[i] == today ? .now : .ahead
        }
        PlaceTile(
            "Meals this week",
            says: next(planned[today.weekdayIndex], days, planned, typed) ?? (marks.allSatisfy { $0 == .none } ? "None planned" : nil),
            action: { navigator.open(.mealWeek) }
        ) {
            DayMarks(marks: marks, today: today.weekdayIndex).padding(.vertical, Space.xxs)
        }
    }

    /// "Lunch: Lentil soup" today, else "Thu: Overnight oats".
    private func next(_ now: [PlannedMeal], _ days: [DayKey], _ planned: [[PlannedMeal]], _ typed: [String?]) -> String? {
        let clock = journal.timeWords(journal.clock())
        let left = now.first { ($0.time ?? clock) >= clock && $0.had(on: journal.today, in: journal.meals) == nil }
        if let left { return "\(MealWeekWords.slot(left.slot)): \(left.name)" }
        for i in days.indices where days[i] > journal.today {
            if let name = planned[i].first?.name ?? typed[i] { return "\(MealWeekWords.weekdays[i]): \(name)" }
        }
        return nil
    }
}

private struct ShoppingTile: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let list = journal.shoppingList
        let left = list.buy.filter { !$0.ticked }.count
        let got = (list.buy + list.check).filter(\.ticked).count
        PlaceTile(
            "Shopping", says: left + got == 0 ? "Nothing to buy" : got == 0 ? "to buy" : "to buy, \(got) in the basket",
            spoken: "\(left) to buy", action: { navigator.open(.shopping) }
        ) {
            TileFigure(left)
            if left + got > 0 { ShareBar(share: Double(got) / Double(left + got)) }
        }
    }
}

private struct KitchenTile: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let kitchen = journal.kitchen
        let soon = KitchenTake.useFirst(kitchen, today: journal.today)
        PlaceTile(
            "Kitchen", says: soon.first.map { "Use first: \($0.item.name)" } ?? "in the kitchen",
            spoken: "\(kitchen.count) things" + (soon.first.map { ", use \($0.item.name) first" } ?? ""), action: { navigator.open(.kitchen) }
        ) {
            TileFigure(kitchen.count)
        }
    }
}

/// A count as a tile's picture.
struct TileFigure: View {
    let words: String

    init(_ count: Int) { words = "\(count)" }
    init(_ words: String) { self.words = words }

    var body: some View {
        Text(words).type(TrainType.numeralM).lineLimit(1).minimumScaleFactor(0.6)
    }
}

/// Protein over the last two weeks; opens the trends.
private struct ProteinTile: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let trend = FoodTrend(.proteinG, days: 14, today: journal.today) { journal.foodDay($0).totals[.proteinG] }
        PlaceTile(
            "Protein, 14 days", says: trend.average.map { "\(journal.number($0.rounded())) g a day" } ?? "No figures yet",
            action: { navigator.open(.foodTrends(Nutrient.proteinG.rawValue)) }
        ) {
            if trend.average != nil { MiniBars(values: trend.values, lit: [13]) }
        }
    }
}

private struct WhenYouEatTile: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    var body: some View {
        let meals = journal.meals.map(\.meal)
        let clock = EatingClock.of(meals, today: journal.today, zone: journal.timeZone)
        PlaceTile(
            "When you eat", says: clock.usual.map { "\(BodyWords.clock($0.first)) to \(BodyWords.clock($0.last))" } ?? (meals.isEmpty ? "No meals yet" : nil),
            action: { navigator.open(.whenYouEat) }
        ) {
            if !meals.isEmpty { HourStrip(values: hours(meals), height: SmallDrawing.height - Space.m) }
        }
    }

    private func hours(_ meals: [Meal]) -> [Double] {
        var out = [Double](repeating: 0, count: 24)
        for meal in meals { if let hour = meal.time.flatMap({ Int($0.prefix(2)) }), out.indices.contains(hour) { out[hour] += 1 } }
        return out
    }
}

private struct WeightTile: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(SettingsModel.self) private var settings

    var body: some View {
        let kg = journal.weighIns.map(\.weighIn).sorted { $0.atMs < $1.atMs }.suffix(16).map(\.kg)
        PlaceTile(
            "Weight", says: kg.last.map { BodyWords.mass($0, settings.units, journal) } ?? "No weigh-ins yet",
            action: { navigator.open(.weight) }
        ) {
            if kg.count > 1 { MiniLine(values: kg) }
        }
    }
}
