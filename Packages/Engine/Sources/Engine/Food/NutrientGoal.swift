import Foundation
import Store

/// A day's range for one nutrient, in its own unit: `low` alone is an amount to reach, `high` alone the most to have.
public struct NutrientGoal: Equatable, Sendable {
    public var nutrient: Nutrient
    public var low: Double?
    public var high: Double?
    /// Worked out from a formula or a stand-in weight, not given.
    public var rough: Bool

    public init(_ nutrient: Nutrient, low: Double? = nil, high: Double? = nil, rough: Bool = false) {
        self.nutrient = nutrient
        self.low = low
        self.high = high
        self.rough = rough
    }

    public enum Standing: Equatable, Sendable { case under, met, over }

    public func standing(_ value: Double) -> Standing {
        if let high, value > high { return .over }
        if let low, value < low { return .under }
        return .met
    }

    static func all(
        _ a: FoodAnswers, goal: NutritionGoal, protein: ProteinAim, fat: ClosedRange<Int>, extraKcal: Int, planKcal: Int?
    ) -> [NutrientGoal] {
        var out = [NutrientGoal(.proteinG, low: Double(protein.low), high: Double(protein.high), rough: protein.rough)]
        if let kcal = planKcal {
            out.append(NutrientGoal(.kcal, low: Double(kcal), high: Double(kcal)))
        } else if let range = energy(a, goal: goal, extraKcal: extraKcal) {
            out.append(NutrientGoal(.kcal, low: range.lowerBound, high: range.upperBound, rough: true))
        }
        out.append(NutrientGoal(.fatG, low: Double(fat.lowerBound), high: Double(fat.upperBound), rough: protein.rough))
        // UK advice for adults (PHE 2016; docs/fitness/evidence.md 6.4).
        out.append(NutrientGoal(.fibreG, low: 30))
        out.append(NutrientGoal(.saltG, high: 6))
        if a.trimester != nil || a.feeds { out.append(NutrientGoal(.caffeineMg, high: 200)) }
        return out
    }

    /// What the guide's energy line comes to in kcal: the resting figure (Mifflin-St Jeor) times an activity level of
    /// 1.40 to 1.55, a desk job with a few sessions a week to daily training (evidence.md 6.1 and 6.5); a tenth more
    /// to gain; to lose, less by the goal's rate, 500 kcal a day being about 0.5 kg a week. Nil in pregnancy and until
    /// weight, height and age are known. Never under the resting figure.
    static func energy(_ a: FoodAnswers, goal: NutritionGoal, extraKcal: Int) -> ClosedRange<Double>? {
        guard a.trimester == nil, let kg = a.bodyKg, kg > 0, let cm = a.heightCm, cm > 0, let age = a.ageYears, age > 0 else {
            return nil
        }
        let sex: Double = switch a.male { case true?: 5; case false?: -161; case nil: -78 }
        let resting = 10 * kg + 6.25 * cm - 5 * Double(age) + sex
        let burnt = (resting * 1.40)...(resting * 1.55)
        let middle = (burnt.lowerBound + burnt.upperBound) / 2
        let range: ClosedRange<Double>
        switch goal {
        case .keep: range = burnt
        case .gain: range = (burnt.lowerBound * 1.1)...(burnt.upperBound * 1.1)
        case .lose, .loseSlowly:
            if a.feeds, a.babyWeeks.map({ $0 < 6 }) ?? false {
                range = burnt
            } else {
                let most = a.feeds ? 0.5 : (goal == .lose ? 0.01 : 0.007) * kg
                let least = min(a.feeds ? 0.25 : 0.005 * kg, most)
                range = (middle - most * 1000)...(middle - least * 1000)
            }
        }
        func fifty(_ x: Double) -> Double { (max(x, resting) + Double(extraKcal)) / 50 }
        let low = fifty(range.lowerBound).rounded() * 50, high = fifty(range.upperBound).rounded() * 50
        return low...max(low, high)
    }
}
