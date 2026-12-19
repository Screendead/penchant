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

    /// The Flutter app's starter list with its units and the category its name guesses, so a preset made here
    /// reads the same there.
    static let all: [HabitPreset] = [
        HabitPreset("Coffee", .drink, .caffeine),
        HabitPreset("Alcohol", .drink, .alcohol),
        HabitPreset("Vape", .puff, .nicotine),
        HabitPreset("Cigarettes", .item, .nicotine),
        HabitPreset("Cannabis", .time, .cannabis),
        HabitPreset("Energy drinks", .drink, .caffeine),
        HabitPreset("Sweets", .item, .food),
        HabitPreset("Gambling", .time, .gambling),
    ]
}
