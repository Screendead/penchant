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

    static let all: [HabitPreset] = []
}
