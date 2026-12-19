import AppIntents
import Foundation
import Wire

/// A habit as Siri, Shortcuts, widgets and controls know it, read from the App Group snapshot.
struct HabitEntity: AppEntity, Identifiable, Hashable {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Habit"
    static let defaultQuery = HabitQuery()

    let id: String
    let name: String
    let unitOne: String
    let unitOther: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }

    init(id: String, name: String, unitOne: String, unitOther: String) {
        self.id = id
        self.name = name
        self.unitOne = unitOne
        self.unitOther = unitOther
    }

    init(_ habit: WidgetSnapshot.Habit) {
        self.init(id: habit.id, name: habit.name, unitOne: habit.unitOne, unitOther: habit.unitOther)
    }

    /// The snapshot's habits, the 30-day top first.
    static func all(in files: SurfaceFiles = .appGroup) -> [HabitEntity] {
        guard let snapshot = files.snapshot() else { return [] }
        let byID = Dictionary(snapshot.habits.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let top = snapshot.top.compactMap { byID[$0] }
        let rest = snapshot.habits.filter { !snapshot.top.contains($0.id) }
        return (top + rest).map(HabitEntity.init)
    }
}

struct HabitQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [HabitEntity] {
        HabitEntity.all().filter { identifiers.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [HabitEntity] {
        HabitEntity.all().filter { $0.name.localizedCaseInsensitiveContains(string) }
    }

    func suggestedEntities() async throws -> [HabitEntity] { HabitEntity.all() }
}
