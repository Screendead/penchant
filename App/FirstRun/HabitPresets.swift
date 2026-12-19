import Kit
import Store
import SwiftUI

import Actions

/// A habit offered on "Add your habits".
struct HabitPreset: Identifiable, Hashable {
    let name: String
    let input: HabitCreate.Input

    var id: String { name }

    static func == (a: HabitPreset, b: HabitPreset) -> Bool { a.name == b.name }
    func hash(into hasher: inout Hasher) { hasher.combine(name) }

    private init(_ name: String, _ unit: HabitUnit, _ category: HabitCategory) {
        self.name = name
        input = HabitCreate.Input(name: name, unit: unit.rawValue, category: category.rawValue)
    }

    /// Units as the Flutter app's starter list has them, and the category its name guesses there; six, so the
    /// list and "Something else" fit one window at the default text size.
    static let all: [HabitPreset] = [
        HabitPreset("Coffee", .drink, .caffeine),
        HabitPreset("Wine", .drink, .alcohol),
        HabitPreset("Vape", .puff, .nicotine),
        HabitPreset("Cigarettes", .item, .nicotine),
        HabitPreset("Cannabis", .time, .cannabis),
        HabitPreset("Sweets", .item, .food),
    ]
}
