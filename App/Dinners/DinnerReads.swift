import Actions
import Engine
import Foundation
import Store
import SwiftUI

/// What the dinner pages read beyond `JournalFood.swift`.
extension JournalModel {
    /// The household's dinner time, or a person alone's from their app state; nil until one is set.
    var dinnerTimeSet: Int? {
        shelfHome.shared ? dinnerMinute : appState.dinnerMinute
    }

    var dinnerTime: Int { dinnerTimeSet ?? DinnerSettings.defaultMinute }

    var tableMembers: [String] {
        if case .household(_, let members) = shelfHome { members } else { [uid] }
    }

    var eatingChildren: [Shelved<Dependent>] { children.filter(\.value.eats) }

    /// A member's busy evenings as their phone shared them; empty for one on the frozen app or with the switch off.
    func sharedEvenings(_ member: String) -> [BusySpan] {
        foodShelves?[.eveningSpans].first { $0.id == member }.flatMap { EveningSpans.read(.object($0.body)) }?.spans ?? []
    }

    /// From midnight on the plan's Monday to the next Monday's.
    func weekInterval(_ monday: DayKey) -> DateInterval {
        DateInterval(start: days.start(of: monday), end: days.start(of: monday.adding(days: 7)))
    }

    /// The week as "The week" shows it, with this phone's own busy times and the partner's shared evenings.
    func dinnerWeek(_ plan: Shelved<MealPlan>, own: [BusySpan], cooks: [String: String] = [:], saved: [String: Set<String>] = [:])
        -> [DinnerDay]
    {
        var value = plan.value
        for d in value.days.indices {
            for m in value.days[d].meals.indices {
                let id = PlannedMealRef(week: value.weekStart, day: value.days[d].day, slot: value.days[d].meals[m].slot, name: value.days[d].meals[m].name).id
                if let cook = cooks[id] { value.days[d].meals[m].cooks = [cook] }
            }
        }
        var extras = mealExtras(planID: plan.id) ?? MealExtras()
        for (id, who) in saved {
            var e = extras[id] ?? MealExtra()
            e.saved = who.sorted()
            if let i = extras.meals.firstIndex(where: { $0.id == id }) { extras.meals[i].extra = e } else { extras.meals.append((id, e)) }
        }
        var busy: [String: [BusySpan]] = [uid: own]
        for member in tableMembers where member != uid { busy[member] = sharedEvenings(member) }
        return DinnerSchedule.week(
            .init(
                plan: value, extras: extras, dinnerMinute: dinnerTime, members: tableMembers, children: eatingChildren.map(\.id), busy: busy,
                zone: timeZone))
    }

    /// Each eater's grams for a dish, from each member's shared targets and each child's age.
    func portions(of meal: PlannedMeal, extra: MealExtra?) -> [DinnersSave.Portion] {
        guard let grams = extra?.grams, let servings = meal.servings, servings > 0 else { return [] }
        var adults: [String: MealTargets?] = [:]
        for member in tableMembers { adults[member] = household?.summaries[member]?.targets?.targets }
        var months: [String: Int] = [:]
        for child in eatingChildren { months[child.id] = ageMonths(child.value.born) }
        return Portions.grams(dishGrams: grams, servings: Double(servings), adults: adults, childMonths: months)
            .map { DinnersSave.Portion(who: $0.who, grams: $0.grams) }
    }

    func ageMonths(_ born: String) -> Int {
        guard let b = DayKey(parsing: born) else { return 0 }
        let c = Calendar(identifier: .gregorian).dateComponents([.month], from: days.start(of: b), to: days.start(of: today))
        return max(0, c.month ?? 0)
    }

    /// Writes this member's busy evenings to the household while their fourth switch is on, and deletes them when it
    /// is off. Quiet: no Undo bar; a write that fails waits for the next open.
    func shareEvenings(_ calendar: any DinnerCalendar) async {
        guard case .household = shelfHome, foodShelves?.fromServer == true, let household, household.fromServer else { return }
        let on = household.summaries[uid]?.sharesEvenings == true
        let stored = foodShelves?[.eveningSpans].contains { $0.id == uid } == true
        var spans: [BusySpan]?
        if on, calendar.hasAccess {
            var out: [BusySpan] = []
            for offset in 0..<EveningSpans.days {
                let day = today.adding(days: offset)
                let from = days.start(of: day).addingTimeInterval(Double(EveningSpans.fromMinute) * 60)
                let to = days.start(of: day.adding(days: 1))
                let window = BusySpan(startMs: ms(from), endMs: ms(to))
                out += await calendar.busy(in: DateInterval(start: from, end: to)).map {
                    BusySpan(startMs: max($0.startMs, window.startMs), endMs: min($0.endMs, window.endMs))
                }
            }
            spans = Array(Set(out)).sorted { ($0.startMs, $0.endMs) < ($1.startMs, $1.endMs) }
        } else if on || !stored {
            return
        }
        _ = try? await runner.run(EveningSpansShare.self, .init(spans: spans), ctx: context(via: .sheet), confirmed: true)
    }

    private func ms(_ d: Date) -> Int64 { Int64((d.timeIntervalSince1970 * 1000).rounded()) }
}

extension View {
    /// Keeps this member's shared evenings in step with their calendar and their fourth share switch.
    @MainActor func keepsEveningSpans() -> some View { modifier(EveningSpansKeeper()) }
}

private struct EveningSpansKeeper: ViewModifier {
    @Environment(JournalModel.self) private var journal
    @Environment(\.dinnerCalendar) private var calendar

    func body(content: Content) -> some View {
        let on = journal.household?.summaries[journal.uid]?.sharesEvenings == true
        content.task(id: "\(on)-\(journal.today.text)-\(journal.foodShelves?.fromServer == true)") { await journal.shareEvenings(calendar) }
    }
}
