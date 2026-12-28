import Actions
import Engine
import Foundation
import Store

/// An area a person adds to the app; its place joins the bar.
enum Area: String, Hashable, Sendable { case training, food }

extension JournalModel {
    /// `trainingProfiles/{uid}`; nil for a person who has not set training up.
    var trainingProfile: TrainingProfile? { derived.trainingProfile.value }

    /// `coachState/{uid}` as last heard: saved foods, the coach's weeks, the ledger and medals. A blank state for a
    /// person without one.
    var coachState: CoachState { derived.coachState.value }

    /// `appState/{uid}` as last heard: the intake answers and the areas chosen for the bar. A blank state for a
    /// person without one.
    var appState: AppState { derived.appState.value }

    /// The window's meals, oldest first.
    var meals: [(id: String, meal: Meal)] { derived.meals.value }

    func foodDay(_ day: DayKey) -> FoodDay { derived.foodDays.value[day] }

    /// The areas whose places show in the bar. Training: a training profile exists, or first run chose it. Food: chosen
    /// (first run, Settings or the coach) and never dropped for not logging; before any choice, `foodInUse`.
    var chosen: Set<Area> { derived.chosen.value }

    /// As the Mood switch says, else unless first run left Mood out and nothing has been logged since.
    var tracksMood: Bool { moodSwitched ?? (picked?.contains(.mood) != false || !moods.isEmpty) }

    static func moodKey(_ uid: String) -> String { "mood.on.\(uid)" }

    func switchMood(_ on: Bool) {
        moodSwitched = on
        defaults?.set(on, forKey: Self.moodKey(uid))
    }

    func chosen(_ place: Place) -> Bool {
        switch place {
        case .today, .history: true
        case .training: chosen.contains(.training)
        case .food: chosen.contains(.food)
        }
    }

    func makeChosen() -> Set<Area> {
        var out: Set<Area> = []
        if trainingProfile != nil || picked?.contains(.training) == true { out.insert(.training) }
        if foodSwitched ?? storedFood { out.insert(.food) }
        return out
    }

    /// Food as the app state holds it.
    var storedFood: Bool { appState.areas.map { $0.contains(Area.food.rawValue) } ?? foodInUse }

    /// Puts Food in the bar or takes it out at once; a refused write puts it back, the refusal's words showing.
    func switchFood(_ on: Bool) async {
        foodSwitches += 1
        let mine = foodSwitches
        foodSwitched = on
        foodSwitchLanded = false
        let receipt = await run(AreasSet.self, .init(area: .food, on: on))
        guard mine == foodSwitches else { return }
        if receipt?.outcome == .applied && storedFood != on {
            foodSwitchLanded = true
        } else {
            foodSwitched = nil
        }
    }

    /// The app state heard again: the switch gives way once it agrees, or once the write has landed.
    func heardFoodSwitch() {
        guard let switched = foodSwitched, foodSwitchLanded || storedFood == switched else { return }
        foodSwitched = nil
        foodSwitchLanded = false
    }

    /// The rule before areas were chosen: a meal in the window or a saved food.
    var foodInUse: Bool { !(records[.meals] ?? []).isEmpty || !coachState.foods.isEmpty }
}
