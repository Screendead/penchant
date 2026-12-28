import Actions
import Engine
import Foundation
import Kit
import Observation
import Store

/// The born-sealed collections as last heard, each observed on its own: a new mood redraws nothing that reads meals.
@MainActor final class RecordShelves {
    @MainActor @Observable fileprivate final class Shelf {
        var rows: [SealedRecord]?
    }

    private let shelves = Dictionary(uniqueKeysWithValues: StoreCollection.allCases.map { ($0, Shelf()) })

    /// Nil until the collection is first heard.
    subscript(collection: StoreCollection) -> [SealedRecord]? { shelves[collection]?.rows }

    /// The collections heard so far.
    var keys: [StoreCollection] { StoreCollection.allCases.filter { self[$0] != nil } }

    /// Rows that say what the last ones said (a write settling on the server) redraw nothing.
    func hear(_ collection: StoreCollection, _ rows: [SealedRecord]) {
        guard let shelf = shelves[collection] else { return }
        if let had = shelf.rows,
            had.elementsEqual(rows, by: { $0.document == $1.document && $0.locked == $1.locked })
        { return }
        shelf.rows = rows
    }
}

/// The live window's entries by the ways screens ask for them.
struct EntryIndex {
    private(set) var byDay: [DayKey: [Entry]] = [:]
    private(set) var counts: [DayKey: [String: Double]] = [:]
    /// The habits logged on each late day (`DayModel.lateDay`).
    private(set) var lateLogged: [DayKey: Set<String>] = [:]
    private(set) var places: [String: Int] = [:]
    let uses: [HabitUse]

    init(_ entries: [Entry], days: DayModel) {
        uses = entries.map(HabitUse.init(entry:))
        places.reserveCapacity(entries.count)
        // Entries come oldest first, so the day is looked up only when a midnight has passed.
        var day = DayKey(year: 1970, month: 1, day: 1)!
        var from = Date.distantFuture, to = Date.distantPast
        for (i, entry) in entries.enumerated() {
            let use = uses[i]
            if use.at < from || use.at >= to {
                day = days.day(containing: use.at)
                from = days.start(of: day)
                to = days.start(of: day.adding(days: 1))
            }
            places[entry.id] = i
            byDay[day, default: []].append(entry)
            counts[day, default: [:]][entry.viceID, default: 0] += use.measure
            lateLogged[days.lateDay(of: use.at), default: []].insert(entry.viceID)
        }
    }
}

/// Everything screens read from the journal that is worked out, not stored: each made once when its inputs change.
@MainActor final class JournalDerived {
    let index: Derived<EntryIndex>
    /// Each habit's middle entry, where it has enough to have one (functions/summary.js `typicalQuantity`).
    let typical: Derived<[String: Double]>
    let habitPlaces: Derived<[String: Int]>
    /// The middle of each habit's entries in the window, so one unusual entry does not move it.
    let usualEntry: Derived<[String: Double]>
    let beads: Derived<Memo<DayKey, [DialBead]>>

    let urges: Derived<[Urge]>
    let moods: Derived<[Mood]>
    let weighIns: Derived<[(id: String, weighIn: WeighIn)]>
    let sessionLogs: Derived<[SessionLog]>
    let dayStates: Derived<[DayState]>
    /// Every meal of the window, a tap said to have had no food among them.
    let everyMeal: Derived<[(id: String, meal: Meal)]>
    let meals: Derived<[(id: String, meal: Meal)]>
    /// What each entry was, by the item that names it.
    let entryFood: Derived<[String: EntryItem]>
    /// When each saved food was last had, by `CoachState.Food.key`.
    let lastHad: Derived<[String: LastHad]>
    let foodDays: Derived<Memo<DayKey, FoodDay>>
    let trainingProfile: Derived<TrainingProfile?>
    let coachState: Derived<CoachState>
    let appState: Derived<AppState>
    let chosen: Derived<Set<Area>>

    /// The window's day model counting calendar days, for the line and the Needs, and evenings, for the strip.
    let calendarDays: Derived<JournalDays>
    let eveningDays: Derived<JournalDays>
    let figureHabits: Derived<[FigureHabit]>
    let windowBook: Derived<Memo<MassUnits, FigureBook>>

    let health: Derived<HealthDaily?>
    let readiness: Derived<Readiness>
    let schedule: Derived<Memo<Int, [ScheduledSession]>>
    let headline: Derived<PlanHeadline?>
    let ledgerStatus: Derived<[SessionRef: EntryStatus]>

    let kitchen: Derived<[KitchenEntry]>
    let mealPlans: Derived<[Shelved<MealPlan>]>
    let children: Derived<[Shelved<Dependent>]>
    let tonight: Derived<Tonight?>
    let shoppingList: Derived<ShoppingList>

    let needs: Derived<NeedsResult>
    let waiting: Derived<[WaitingItem]>
    let dayLine: Derived<String>
    let stripComparison: Derived<StripLine?>

    init(_ journal: JournalModel) {
        unowned let j = journal
        let clock = j.clock
        let endOfDay = { @MainActor (now: Date) in j.days.start(of: j.days.day(containing: now).adding(days: 1)) }

        index = Derived { EntryIndex(j.entries, days: j.days) }
        typical = Derived {
            Dictionary(grouping: j.derived.index.value.uses.filter { $0.measure > 0 }, by: \.habitID).filter { $0.value.count >= 5 }.mapValues { uses in
                let sorted = uses.map(\.measure).sorted(), mid = sorted.count / 2
                return sorted.count.isMultiple(of: 2) ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
            }
        }
        habitPlaces = Derived {
            Dictionary(j.habits.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        }
        usualEntry = Derived {
            Dictionary(grouping: j.entries, by: \.viceID).compactMapValues { entries in
                let sorted = entries.map(j.amount(of:)).filter { $0 > 0 }.sorted()
                guard !sorted.isEmpty else { return nil }
                let mid = sorted.count / 2
                return sorted.count % 2 == 1 ? sorted[mid] : (sorted[mid - 1] + sorted[mid]) / 2
            }
        }
        beads = Derived {
            _ = (j.derived.usualEntry.value, j.derived.index.value, j.derived.habitPlaces.value, j.pending)
            return Memo { j.makeBeads(on: $0) }
        }

        urges = Derived { (j.records[.urges] ?? []).compactMap(\.urge) }
        // A prompt nobody answered is kept as one for the patterns, and is no mood.
        moods = Derived {
            (j.records[.moods] ?? []).compactMap(\.mood).filter { if case .miss? = $0.content { false } else { true } }
        }
        weighIns = Derived {
            let from = j.days.start(of: j.windowStart)
            let rows = j.weighInsBeforeWindow.filter { $0.createdAt.date < from } + (j.records[.weighIns] ?? [])
            return rows.compactMap { r in r.weighIn.map { (r.id, $0) } }
        }
        sessionLogs = Derived { (j.records[.trainingSessions] ?? []).compactMap(\.sessionLog) }
        dayStates = Derived { (j.records[.dayStates] ?? []).compactMap(\.dayState) }
        everyMeal = Derived {
            (j.records[.meals] ?? []).compactMap { r in r.opened.flatMap { Meal.read(.object($0)) }.map { (r.id, $0) } }
        }
        meals = Derived { j.derived.everyMeal.value.filter { !$0.meal.settled } }
        entryFood = Derived {
            var out: [String: EntryItem] = [:]
            for (id, meal) in j.derived.everyMeal.value {
                for (n, item) in meal.items.enumerated() {
                    for c in item.counts ?? [] where out[c.entry] == nil { out[c.entry] = EntryItem(mealID: id, index: n, item: item) }
                }
            }
            return out
        }
        lastHad = Derived {
            var out: [String: LastHad] = [:]
            for (_, meal) in j.meals {
                for item in meal.items where item.saved { out[CoachState.Food.key(item.name)] = LastHad(at: meal.atMs, amount: item.amount, unit: item.unit) }
            }
            return out
        }
        foodDays = Derived {
            let meals = j.meals.map(\.meal)
            return Memo { FoodDay.of(meals, day: $0) }
        }
        trainingProfile = Derived {
            j.records[.trainingProfiles]?.first?.opened.flatMap { TrainingProfile.read($0, zone: j.timeZone) }
        }
        coachState = Derived { j.records[.coachState]?.first?.opened.map { CoachState.read(.object($0)) } ?? CoachState() }
        appState = Derived { j.records[.appState]?.first?.opened.map { AppState.read(.object($0)) } ?? AppState() }
        chosen = Derived { j.makeChosen() }

        calendarDays = Derived {
            JournalDays(dayModel: j.days, habits: j.habits.map(HabitInfo.init(habit:)), uses: j.derived.index.value.uses)
        }
        eveningDays = Derived {
            JournalDays(
                dayModel: j.days, habits: j.habits.map(HabitInfo.init(habit:)), uses: j.derived.index.value.uses,
                counting: .evening)
        }
        figureHabits = Derived { j.habits.map(FigureHabit.init(habit:)) }
        windowBook = Derived(clock: clock) { now in
            let days = j.derived.eveningDays.value, habits = j.derived.figureHabits.value, today = j.today
            let moods = j.records[.moods] ?? [], weights = j.records[.weighIns] ?? []
            let books = Memo { units in
                FigureBook(
                    days: days, habits: habits, today: today, moods: j.moodDays(moods), weights: j.weightDays(weights, units: units))
            }
            return (books, endOfDay(now))
        }

        health = Derived(clock: clock) { now in
            let daily = j.readHealth()
            // The file cannot be opened while the phone is locked, so a failed read is never held for long.
            return (daily, daily == nil ? now.addingTimeInterval(60) : .distantFuture)
        }
        readiness = Derived(clock: clock) { now in
            (j.makeReadiness(), j.derived.health.value == nil ? now.addingTimeInterval(60) : endOfDay(now))
        }
        schedule = Derived(clock: clock) { now in
            _ = j.minute
            let profile = j.trainingProfile, state = j.coachState, logs = j.sessionLogs, days = j.days
            let readiness = profile == nil ? .unknown : j.readiness
            let memo = Memo { (count: Int) in
                profile.map {
                    upcoming(
                        profile: $0, logs: logs, readiness: readiness, now: now, count: count, days: days,
                        authored: state.weeks, coachRuns: state.runsPlan)
                } ?? []
            }
            return (memo, JournalModel.nextMinute(after: now))
        }
        headline = Derived(clock: clock) { now in
            _ = j.minute
            let made = j.trainingProfile.flatMap {
                planHeadline(profile: $0, state: j.coachState, logs: j.sessionLogs, now: now, days: j.days)
            }
            return (made, JournalModel.nextMinute(after: now))
        }
        ledgerStatus = Derived {
            let state = j.coachState, days = j.days, today = j.today, from = j.windowStart.text
            let live = j.sessionLogs, ids = Set(live.map(\.id))
            let logs = (j.logsBeforeWindow ?? []).filter { !ids.contains($0.id) } + live
            let index = LogIndex(logs.map { logFact($0, days: days, today: today) } + creditFacts(state, days: days))
            let read = j.logsBeforeWindow != nil
            return Dictionary(
                state.ledger.filter { read || $0.ref.day >= from }.map { ($0.ref, entryStatus($0, index)) },
                uniquingKeysWith: { _, b in b })
        }

        kitchen = Derived { j.makeKitchen() }
        mealPlans = Derived(clock: clock) { now in (j.makeMealPlans(), endOfDay(now)) }
        children = Derived { j.makeChildren() }
        tonight = Derived(clock: clock) { now in
            (
                Tonight.of(
                    plans: j.mealPlans.map { ($0.id, $0.value) }, kitchen: j.kitchen, log: j.meals, uid: j.uid, today: j.today),
                endOfDay(now)
            )
        }
        shoppingList = Derived(clock: clock) { now in (j.makeShoppingList(), endOfDay(now)) }

        waiting = Derived(clock: clock) { now in (j.makeWaiting(), endOfDay(now)) }
        needs = Derived(clock: clock) { now in
            _ = j.minute
            let input = j.needsInput()
            let made = Needs.needs(
                input, state: j.needState, now: now, dayModel: j.days, pages: JournalModel.builtKinds,
                counted: j.derived.calendarDays.value)
            // A check-in opens, and "Still there?" falls due, part way through a minute.
            return (made, min(JournalModel.nextMinute(after: now), input.nextEdge(after: now) ?? .distantFuture))
        }
        dayLine = Derived(clock: clock) { now in
            _ = j.minute
            if j.inSession { return ("Training now.", JournalModel.nextMinute(after: now)) }
            let line = StatusLine.make(
                habits: j.habits.map(NeedsHabit.init(habit:)), days: j.derived.calendarDays.value,
                sessionDoneToday: TrainingNeeds.doneToday(j), next: TrainingNeeds.next(j), now: now)
            return (line, JournalModel.nextMinute(after: now))
        }
        stripComparison = Derived(clock: clock) { now in (StripLine.compare(j), endOfDay(now)) }
    }
}
