import Foundation
import Store

extension NutrientGoal {
    /// A day of a vitamin or mineral to reach, for an adult: the UK reference intake (PHE 2016), else the EU's label
    /// value (EU 2011), figure for figure the table of docs/fitness/evidence.md 6.4. With no sex said, the higher of
    /// the two. Nil where neither source gives one.
    public static func reference(_ n: Nutrient, for a: FoodAnswers) -> NutrientGoal? {
        let age = a.ageYears ?? 19
        func by(_ male: Double, _ female: Double) -> Double {
            switch a.male { case true?: male; case false?: female; case nil: max(male, female) }
        }
        let amount: Double? =
            switch n {
            case .vitAUg: by(700, 600)
            case .vitCMg: 40
            case .vitDUg: 10
            case .vitEMg: 12
            case .vitKUg: 75
            case .b1Mg: by(age >= 65 ? 0.9 : 1.0, age >= 75 ? 0.7 : 0.8)
            case .b2Mg: by(1.3, 1.1)
            case .b3Mg: age >= 75 ? by(15.1, 12.1) : age >= 65 ? by(15.5, 12.6) : by(16.5, 13.2)
            case .b5Mg: 6
            case .b6Mg: by(1.4, 1.2)
            case .b7Ug: 50
            case .folateUg: 200
            case .b12Ug: 1.5
            case .calciumMg: a.dairyFree ? 1250 : 700
            case .ironMg: age >= 51 ? 8.7 : by(8.7, 14.8)
            case .magnesiumMg: by(300, 270)
            case .phosphorusMg: 550
            case .potassiumMg: 3500
            case .zincMg: by(9.5, 7)
            case .copperMg: 1.2
            case .manganeseMg: 2
            case .seleniumUg: by(75, 60)
            case .iodineUg: a.dairyFree ? 200 : 140
            case .chlorideMg: 2500
            default: nil
            }
        return amount.map { NutrientGoal(n, low: $0) }
    }
}
