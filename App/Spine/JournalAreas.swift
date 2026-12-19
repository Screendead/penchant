import Engine
import Foundation
import Store

/// An area a person adds to the app; its place joins the bar.
enum Area: String, Hashable, Sendable { case training, food }

extension JournalModel {
    /// `trainingProfiles/{uid}`; nil for a person who has not set training up.
    var trainingProfile: TrainingProfile? {
        records[.trainingProfiles]?.first?.opened.flatMap { TrainingProfile.read($0, zone: timeZone) }
    }

    /// `coachState/{uid}` as last heard: saved foods, the coach's weeks, the ledger and medals. A blank state for a
    /// person without one.
    var coachState: CoachState {
        records[.coachState]?.first?.opened.map { CoachState.read(.object($0)) } ?? CoachState()
    }

    /// `appState/{uid}` as last heard: the intake answers and the areas chosen for the bar. A blank state for a
    /// person without one.
    var appState: AppState {
        records[.appState]?.first?.opened.map { AppState.read(.object($0)) } ?? AppState()
    }

    /// The window's meals, oldest first.
    var meals: [(id: String, meal: Meal)] {
        (records[.meals] ?? []).compactMap { r in r.opened.flatMap { Meal.read(.object($0)) }.map { (r.id, $0) } }
    }

    func foodDay(_ day: DayKey) -> FoodDay { FoodDay.of(meals.map(\.meal), day: day) }

    /// The areas whose places show in the bar. Training: a training profile exists. Food: chosen (first run,
    /// Settings or the coach) and never dropped for not logging; before any choice, `foodInUse`.
    var chosen: Set<Area> {
        var out: Set<Area> = []
        if trainingProfile != nil { out.insert(.training) }
        if appState.areas.map({ $0.contains(Area.food.rawValue) }) ?? foodInUse { out.insert(.food) }
        return out
    }

    /// The rule before areas were chosen: a meal in the window or a saved food.
    var foodInUse: Bool { !(records[.meals] ?? []).isEmpty || !coachState.foods.isEmpty }
}
