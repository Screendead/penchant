import Foundation
import Store

/// A habit's strength as the figures read it: what one serving is worth in the habit's strength unit.
public struct FigureStrength: Hashable, Sendable {
    public static let gramsPerUkUnit = 8.0

    public let unit: StrengthUnit
    public let servingMl: Double?
    public let abv: Double?
    public let drinkGrams: Double?
    public let caffeineMg: Double?

    public init(
        unit: StrengthUnit, servingMl: Double? = nil, abv: Double? = nil, drinkGrams: Double? = nil,
        caffeineMg: Double? = nil
    ) {
        self.unit = unit
        self.servingMl = servingMl
        self.abv = abv
        self.drinkGrams = drinkGrams
        self.caffeineMg = caffeineMg
    }

    public init(_ s: HabitStrength) {
        self.init(unit: s.unit, servingMl: s.servingMl, abv: s.abv, drinkGrams: s.drinkGrams, caffeineMg: s.caffeineMg)
    }

    /// One serving in the unit, an entry's own abv or caffeine winning over the habit's; nil without one.
    public func perServing(abv entryAbv: Double? = nil, caffeineMg entryMg: Double? = nil) -> Double? {
        if unit == .mg { return entryMg ?? caffeineMg }
        // Dart's order of operations, kept so the goldens match to the last bit.
        guard let strength = entryAbv ?? abv, let servingMl else { return nil }
        let ukUnits = strength * servingMl / 1000
        switch unit {
        case .grams: return ukUnits * Self.gramsPerUkUnit
        case .standardDrink:
            guard let drinkGrams else { return nil }
            return ukUnits * Self.gramsPerUkUnit / drinkGrams
        case .ukUnit, .mg: return ukUnits
        }
    }

    public func of(_ use: HabitUse) -> Double? {
        perServing(abv: use.abv, caffeineMg: use.caffeineMg).map { $0 * use.measure }
    }
}

public struct UnitTotals: Hashable, Sendable {
    public let totals: [Double]
    /// Uses in the range with no strength to count.
    public let without: Int
}

extension Figures {
    /// Each bucket's total in the strength's unit (Dart's `bucketUnits`).
    public func bucketUnits(_ range: UsageRange, _ uses: [HabitUse], _ strength: FigureStrength) -> UnitTotals {
        var totals = [Double](repeating: 0, count: range.bucketCount)
        var without = 0
        for use in uses {
            guard let bucket = range.bucket(of: dayModel.day(containing: use.at)) else { continue }
            if let units = strength.of(use) { totals[bucket] += units } else { without += 1 }
        }
        return UnitTotals(totals: totals, without: without)
    }
}
