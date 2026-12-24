import Foundation
import Store

/// One exercise the plan can serve with the person's kit: what the plan and session actions check a session
/// against, and what a swap offers.
public struct MenuExercise: Equatable, Sendable {
    public let id: String
    public let name: String
    /// Exercises of one class stand in for each other: the variants of one table exercise, the cardio moves, or the
    /// mobility moves.
    public let variantClass: String
    public let strength: Bool
    public let perSide: Bool
}

/// The cardio moves, as `variantForFigure` names them.
private let cardioMoves: [(id: String, name: String)] = [
    ("walk", "Walk"), ("brisk-walk", "Brisk walk"), ("run", "Run"), ("cycle", "Ride"), ("row-erg", "Row"),
    ("elliptical", "Cross-trainer"), ("stairs", "Stairs"),
]

/// The mobility moves whose name is not their id's words.
private let moveNames = [
    "mobility": "Breathe and stretch", "warm-up": "Warm-up", "breathe": "Breathe slowly", "march": "March on the spot", "worlds-greatest-stretch": "World\u{2019}s greatest stretch",
    "childs-pose": "Child\u{2019}s pose", "down-dog": "Downward dog", "hip-flexor-stretch": "Kneeling hip-flexor stretch",
]

/// The name of an exercise or a move by its menu id, whatever kit it takes.
public func menuName(_ id: String) -> String? {
    cardioMoves.first { $0.id == id }?.name ?? tableVariant(id)?.0.name ?? mobilityName(id)
}

private func mobilityName(_ id: String) -> String? {
    guard PlayerSteps.mobility.contains(id) else { return nil }
    return moveNames[id] ?? id.prefix(1).uppercased() + id.dropFirst().replacing("-", with: " ")
}

/// The menu item `id`, or nil when the menu has no such exercise or `kit` cannot do it.
public func menuExercise(_ id: String, kit: Set<Equipment>) -> MenuExercise? {
    if let c = cardioMoves.first(where: { $0.id == id }) {
        return MenuExercise(id: c.id, name: c.name, variantClass: "cardio", strength: false, perSide: false)
    }
    if let name = mobilityName(id) {
        return MenuExercise(id: id, name: name, variantClass: "mobility", strength: false, perSide: false)
    }
    guard let (v, e) = tableVariant(id), v.needs.isSubset(of: kit) else { return nil }
    return MenuExercise(
        id: v.id, name: v.name, variantClass: e.variants[0].id, strength: true, perSide: v.perSide ?? e.perSide)
}

/// The exercises that stand in for `id` with `kit`, itself left out.
public func menuAlternatives(_ id: String, kit: Set<Equipment>) -> [MenuExercise] {
    guard let (_, e) = tableVariant(id) else { return [] }
    return e.variants.compactMap { menuExercise($0.id, kit: kit) }.filter { $0.id != id }
}

/// Every exercise and move the menu can hold, whatever the kit: what the coach's server is told a plan may name.
public struct MenuEntry: Equatable, Sendable {
    public let exercise: MenuExercise
    public let needs: Set<Equipment>
    public let load: LoadKind?
}

public func wholeMenu() -> [MenuEntry] {
    let all = Set(Equipment.allCases)
    let moves = (cardioMoves.map(\.id) + PlayerSteps.mobility).compactMap { menuExercise($0, kit: all) }
        .map { MenuEntry(exercise: $0, needs: [], load: nil) }
    return moves + tableVariants().compactMap { v in
        menuExercise(v.id, kit: all).map { MenuEntry(exercise: $0, needs: v.needs, load: v.load) }
    }
}
