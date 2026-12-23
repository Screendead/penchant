import Engine
import Foundation
import Store

/// Trends' selection, kept per device across launches in the sealed device file `trends-selection`, so another
/// account on this phone never opens on it. Renders have no device files and always start fresh.
enum TrendsMemory {
    static let file = "trends-selection"

    /// The kept selection, with habits that are gone or archived dropped; nil when its subject is gone.
    @MainActor static func restore(_ journal: JournalModel) -> TrendsSelection? {
        guard var kept = journal.deviceFile(.trendsSelection)?.read(TrendsSelection.self) else { return nil }
        let active = Set(journal.activeHabits.map(\.id))
        switch kept.subject.kind {
        case .habit:
            guard let id = kept.subject.id, active.contains(id) else { return nil }
        case .category:
            guard journal.activeHabits.contains(where: { $0.category.rawValue == kept.subject.id }) else { return nil }
        case .mood, .weight:
            return nil
        }
        kept.compared = kept.compared.filter { active.contains($0) && $0 != kept.subject.id }
        return kept
    }

    @MainActor static func keep(_ selection: TrendsSelection, _ journal: JournalModel) {
        journal.deviceFile(.trendsSelection)?.write(selection)
    }
}

extension Navigator {
    /// What Trends and its pages draw: the chosen selection, else the first habit, else none. History chooses the
    /// most logged as it opens; reading that here would redraw every page of Trends at every entry.
    func trendsSelection(_ journal: JournalModel) -> TrendsSelection? {
        trends ?? journal.activeHabits.first.map { TrendsSelection(habit: $0.id) }
    }
}
