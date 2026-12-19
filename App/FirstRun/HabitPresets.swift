import Actions
import Store

/// A habit offered on "Add your habits".
struct HabitPreset: Identifiable, Hashable {
    let name: String
    let input: HabitCreate.Input

    var id: String { name }

    static func == (a: HabitPreset, b: HabitPreset) -> Bool { a.name == b.name }
    func hash(into hasher: inout Hasher) { hasher.combine(name) }

    private init(_ name: String, _ unit: HabitUnit, _ category: HabitCategory, _ plural: String? = nil, _ singular: String? = nil) {
        self.name = name
        input = HabitCreate.Input(
            name: name, unit: unit.rawValue, unitLabel: plural, unitSingular: singular, category: category.rawValue)
    }

    /// Six, so the list and "Something else" fit one window at the default text size. Labels name the thing
    /// counted ("3 vapes", "2 glasses"), as the prototype's rows and day line do.
    static let all: [HabitPreset] = [
        HabitPreset("Coffee", .drink, .caffeine, "cups", "cup"),
        HabitPreset("Wine", .drink, .alcohol, "glasses", "glass"),
        HabitPreset("Vape", .puff, .nicotine, "vapes", "vape"),
        HabitPreset("Cigarettes", .item, .nicotine, "cigarettes", "cigarette"),
        HabitPreset("Cannabis", .time, .cannabis),
        HabitPreset("Sweets", .item, .food, "sweets", "sweet"),
    ]
}
