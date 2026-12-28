import Actions
import Engine
import Foundation
import Kit
import Store
import SwiftUI

/// What a tap of "I had this" did to the kitchen, filled from inside the action.
private final class KitchenAnswer: @unchecked Sendable {
    private let lock = NSLock()
    private var takes: KitchenTake.RecipeTakes?
    private var items: [String: KitchenItem] = [:]
    private var written: Bool?

    func take(_ t: KitchenTake.RecipeTakes, from kitchen: [KitchenEntry]) {
        lock.withLock {
            takes = t
            items = Dictionary(kitchen.map { ($0.id, $0.item) }, uniquingKeysWith: { a, _ in a })
        }
    }

    func answer(_ on: Bool) { lock.withLock { written = on } }

    var value: (takes: KitchenTake.RecipeTakes?, items: [String: KitchenItem], written: Bool?) { lock.withLock { (takes, items, written) } }
}

extension JournalModel {
    /// "I had this": the person's own portion logged now, the recipe taken out of the kitchen and the meal marked
    /// cooked. The Undo bar says what was logged, what the kitchen gave and what was short, with Undo and Change.
    @discardableResult
    func hadPlanned(_ ref: PlannedMealRef, planID: String) async -> Bool {
        guard let plan = mealPlan(id: planID)?.value, let meal = PlannedMealRef.find(ref.id, in: plan)?.meal else { return false }
        let answer = KitchenAnswer()
        var ctx = context(via: .sheet)
        ctx.recipeTakes = { meal, kitchen, maxItems in
            let entries = kitchen.map { KitchenEntry(id: $0.id, item: $0.item, createdAtMs: $0.createdAtMs) }
            let takes = KitchenTake.recipeTakes(meal, kitchen: entries, maxItems: maxItems)
            answer.take(takes, from: entries)
            return takes.uses.map { ($0.id, $0.amount) }
        }
        ctx.kitchenAnswered = { answer.answer($0) }
        guard let receipt = try? await runner.run(MealPlanHad.self, .init(planID: planID, mealID: ref.id), ctx: ctx, confirmed: true) else {
            return false
        }
        guard receipt.outcome == .applied else {
            show(UndoOffer(id: receipt.id, words: receipt.words, token: nil, refused: true))
            return false
        }
        refreshWhole(receipt.refs)
        let got = answer.value
        let words = [
            HadWords.portion(meal, in: plan, uid: uid, journal: self),
            HadWords.kitchen(meal, takes: got.takes, items: got.items, written: got.written, shared: shelfHome.shared, locale: locale),
        ].compactMap { $0 }.joined(separator: " ")
        show(
            UndoOffer(
                id: receipt.id, words: "Had \(meal.name).", token: receipt.undo, refused: false, detail: words.isEmpty ? nil : words,
                steps: receipt.refs.first { $0.collection == .meals }.map { [.changeMeal($0.id)] } ?? []))
        return true
    }
}

enum HadWords {
    /// "Had at 19:10", from the meal's own time where it has one.
    @MainActor static func had(_ meal: Meal, _ journal: JournalModel) -> String {
        "Had at \(meal.time ?? journal.timeWords(Date(timeIntervalSince1970: Double(meal.atMs) / 1000)))"
    }

    /// "1½ servings, ~620 kcal, ~42 g protein."
    @MainActor static func portion(_ meal: PlannedMeal, in plan: MealPlan, uid: String, journal: JournalModel) -> String? {
        guard let n = meal.servings(for: uid), let per = plan.cookedOf(meal)?.per else { return nil }
        return "\(servings(n)), \(estimate(per.kcal * n, journal)) kcal, \(estimate(per.proteinG * n, journal)) g protein."
    }

    /// The coach's figures are its estimate, so each starts with the mark.
    @MainActor static func estimate(_ v: Double, _ journal: JournalModel) -> String { "~\(journal.number(v.rounded()))" }

    static func servings(_ n: Double) -> String { "\(quarters(n)) \(n > 1 ? "servings" : "serving")" }

    /// Servings as a cook reads them: "¼", "1½".
    static func quarters(_ servings: Double) -> String {
        let n = Int((servings * 4).rounded()), whole = n / 4
        let part = ["", "¼", "½", "¾"][n % 4]
        return whole == 0 ? (part.isEmpty ? "0" : part) : "\(whole)\(part)"
    }

    static let alreadyCooked = "Already marked cooked, so your kitchen stays as it is."

    /// What the kitchen gave, what was short and what wasn't there; nil for leftovers, which take nothing.
    static func kitchen(
        _ meal: PlannedMeal, takes: KitchenTake.RecipeTakes?, items: [String: KitchenItem], written: Bool?, shared: Bool, locale: Locale
    ) -> String? {
        if meal.leftover != nil { return nil }
        if written == false {
            return shared
                ? "Your shared kitchen could not be reached, so nothing was taken out."
                : "Your kitchen was not changed."
        }
        guard written == true, let takes else { return alreadyCooked }
        var out: [String] = []
        let took = takes.uses.compactMap { use -> String? in
            guard let item = items[use.id], let unit = item.unit else { return nil }
            return "\(item.name), \(amountWords(use.amount, .of(unit), locale: locale))"
        }
        if !took.isEmpty { out.append("Took from your kitchen: \(fit(took, max: 100, join: "; ")).") }
        for g in takes.gaps where g.kind == .short {
            out.append(
                "Not enough \(g.name): took all \(amountWords(g.have, g.measure, locale: locale)) of the "
                    + "\(amountWords(g.need, g.measure, locale: locale)) it needs.")
        }
        func names(_ kind: KitchenTake.GapKind) -> String? {
            let n = takes.gaps.filter { $0.kind == kind }.map(\.name)
            return n.isEmpty ? nil : fit(n, max: 80)
        }
        if let n = names(.missing) { out.append("Not in your kitchen: \(n).") }
        if let n = names(.kept) { out.append("Left as they are, with no amount to take from: \(n).") }
        return out.isEmpty ? nil : out.joined(separator: " ")
    }

    /// As many of `names` as fit in `max` characters, and how many more.
    static func fit(_ names: [String], max: Int, join: String = ", ") -> String {
        var shown: [String] = [], length = 0
        for n in names {
            if !shown.isEmpty, length + n.count + join.count > max { break }
            shown.append(n)
            length += n.count + join.count
        }
        let more = names.count - shown.count
        return shown.joined(separator: join) + (more > 0 ? " and \(more) more" : "")
    }
}

/// "I had this" on one of today's planned meals the person has a portion of; once logged, when it was had.
struct HadThis: View {
    let plan: MealPlan
    let planID: String
    let ref: PlannedMealRef
    let meal: PlannedMeal
    /// The page's one main button, or a small one in a row.
    var large = false
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look
    @State private var busy = false

    /// Something of it to show, so a row without either takes no room.
    @MainActor static func shows(_ meal: PlannedMeal, in plan: MealPlan, day: String, journal: JournalModel) -> Bool {
        day == journal.today.text
            && (meal.had(on: journal.today, in: journal.meals) != nil || (meal.servings(for: journal.uid) != nil && plan.cookedOf(meal)?.per != nil))
    }

    var body: some View {
        if Self.shows(meal, in: plan, day: ref.day, journal: journal) {
            if let had = meal.had(on: journal.today, in: journal.meals) {
                Label(HadWords.had(had.meal, journal), systemImage: "checkmark").labelStyle(.titleAndIcon).type(TypeScale.label)
            } else if large {
                PrimaryButton("I had this", action: log).disabled(busy)
            } else {
                Pill("I had this", filled: false, action: log).disabled(busy).accessibilityLabel("I had \(meal.name)")
            }
        }
    }

    private func log() {
        busy = true
        Task {
            await journal.hadPlanned(ref, planID: planID)
            busy = false
        }
    }
}
