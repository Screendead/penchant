import Foundation
import Testing
import Engine
import Store

// The descriptions that name another habit, a mood word or a saved food, hiding one a finding already says, and
// "New" lasting until the card is seen.

/// `insightsJournal` with coffee on every other day.
private func twoHabits() -> JournalDays {
    let wine = insightsJournal()
    var uses = wine.uses
    for n in stride(from: 0, to: 120, by: 2) {
        uses.append(HabitUse(habitID: "coffee", at: insightsWhen(insightsToday.adding(days: -n), 8), measure: 1))
    }
    let coffee = HabitInfo(id: "coffee", createdAt: insightsWhen(insightsToday.adding(days: -120), 7), archived: false)
    return JournalDays(dayModel: insightsZone, habits: wine.habits + [coffee], uses: uses)
}

private let last90 = (0..<90).map { insightsToday.adding(days: -$0) }

@Test func anotherHabitIsNamedOnlyWithItsNameAndAboveTheFloor() {
    let journal = twoHabits()
    let unnamed = InsightsInput(today: insightsToday, journal: journal)
    #expect(!unnamed.descriptions("wine").contains { if case .withHabit = $0.kind { true } else { false } })
    let named = InsightsInput(today: insightsToday, journal: journal, habitNames: ["coffee": "Coffee", "wine": "Wine"])
    let made = named.descriptions("wine").first { $0.kind == .withHabit("coffee") }
    #expect(made?.text == "On 45 of the 90 days with an entry, Coffee was logged as well. Last 90 days.")
    #expect(made?.sliceEntries == 45 && made?.entries == 90)
}

@Test func aMoodWordComparesOnlyDaysWithAMoodLogged() {
    let journal = insightsJournal()
    func mood(_ day: DayKey, _ word: String) -> MoodMoment {
        MoodMoment(at: insightsWhen(day, 21), pleasantness: 0, energy: 0, source: .selfLogged, words: [word])
    }
    // Fridays (two glasses) tired, Mondays (one) calm; the other days hold no mood and count on neither side.
    let moods = last90.filter { $0.weekdayIndex == 4 }.map { mood($0, "tired") }
        + last90.filter { $0.weekdayIndex == 0 }.map { mood($0, "calm") }
    let input = InsightsInput(today: insightsToday, journal: journal, moods: moods)
    let tired = input.descriptions("wine").first { $0.kind == .moodWord("tired") }
    #expect(tired?.text == "On days you logged tired: 2 a day. Other days with a mood: 1 a day. Last 90 days.")
    let few = InsightsInput(today: insightsToday, journal: journal, moods: Array(moods.prefix(9)))
    #expect(!few.descriptions("wine").contains { $0.kind == .moodWord("tired") })
}

@Test func aSavedFoodIsCountedOnTheHabitsDaysAndNeverAsTheHabitItself() {
    let journal = insightsJournal()
    let saturdays = last90.filter { $0.weekdayIndex == 5 }
    let pizza = saturdays.map { MealMoment(at: insightsWhen($0, 19), kinds: ["Pizza"]) }
    let input = InsightsInput(today: insightsToday, journal: journal, meals: pizza)
    let made = input.descriptions("wine").first { $0.kind == .mealKind("pizza") }
    #expect(made?.text == "On \(saturdays.count) of the 90 days with an entry, you logged Pizza. Last 90 days.")
    let own = saturdays.map { MealMoment(at: insightsWhen($0, 19), countsAs: "wine", kinds: ["Red wine"]) }
    let circular = InsightsInput(today: insightsToday, journal: journal, meals: own)
    #expect(!circular.descriptions("wine").contains { if case .mealKind = $0.kind { true } else { false } })
}

@Test func eachNamedKindKeepsItsLargestTwo() {
    let journal = insightsJournal()
    let meals = last90.flatMap { day in
        ["Toast", "Eggs", "Beans"].map { MealMoment(at: insightsWhen(day, 8), kinds: [$0]) }
    }
    let kinds = InsightsInput(today: insightsToday, journal: journal, meals: meals).descriptions("wine")
        .filter { if case .mealKind = $0.kind { true } else { false } }
    #expect(kinds.count == Description.mostPerKind)
}

@Test func theNewWordsSayNoCause() {
    let named = InsightsInput(
        today: insightsToday, journal: twoHabits(),
        moods: last90.map { MoodMoment(at: insightsWhen($0, 21), pleasantness: 0, energy: 0, source: .selfLogged,
                                       words: [$0.weekdayIndex == 4 ? "tired" : "calm"]) },
        meals: last90.map { MealMoment(at: insightsWhen($0, 19), kinds: ["Pizza"]) }, habitNames: ["coffee": "Coffee"])
    let texts = named.descriptions("wine").map(\.text)
    #expect(texts.count >= 3)
    for text in texts {
        for banned in PatternWords.banned { #expect(!" \(text.lowercased()) ".contains(" \(banned) "), "\(text)") }
    }
}

private func shown(_ source: LinkNode, _ target: LinkNode, lag: LagWindow?) -> Pattern {
    let link = Link(
        source: source, target: target, lag: lag, directed: true, effect: 0.4, interval: 0.1...0.7, falseSignRate: 0.02,
        grade: .consistent, failed: [], rows: 120, heldFixed: .basics)
    return Pattern(id: "p", link: link, isNew: false)
}

@Test func aDescriptionAFindingAlreadySaysIsHidden() {
    let tuesdays = last90.filter { $0.weekdayIndex == 1 }
    let input = InsightsInput(
        today: insightsToday, journal: twoHabits(), sessions: tuesdays.map { SessionMoment(day: $0, state: .done) },
        habitNames: ["coffee": "Coffee"])
    let all = input.descriptions("wine")
    #expect(all.contains { $0.kind == .sessionDays } && all.contains { $0.kind == .withHabit("coffee") })

    let training = InsightsEngine.unrepeated(all, shown: [shown(.training, .habit("wine"), lag: .sameDay)])
    #expect(!training.contains { $0.kind == .sessionDays } && training.count == all.count - 1)
    let coffee = InsightsEngine.unrepeated(all, shown: [shown(.habit("wine"), .habit("coffee"), lag: nil)])
    #expect(!coffee.contains { $0.kind == .withHabit("coffee") })
    // Another slice, or another habit, says something else.
    #expect(InsightsEngine.unrepeated(all, shown: [shown(.training, .habit("wine"), lag: .previousDay)]) == all)
    #expect(InsightsEngine.unrepeated(all, shown: [shown(.training, .habit("coffee"), lag: .sameDay)]) == all)
}

@Test func aFindingStaysNewUntilItsCardIsSeen() {
    let link = shown(.load, .habit("wine"), lag: .sameDay).link
    let first = InsightsReport(asOf: insightsToday, patterns: [Pattern(id: "a", link: link, isNew: false)])
    // No kept report: a first run calls nothing new.
    #expect(!InsightsEngine.isNew("a", previous: nil, seen: []))
    // Not in the kept report: new.
    #expect(InsightsEngine.isNew("b", previous: first, seen: []))
    // New in the kept report and no card shown: still new, run after run.
    let second = InsightsReport(asOf: insightsToday, patterns: [Pattern(id: "b", link: link, isNew: true)])
    #expect(InsightsEngine.isNew("b", previous: second, seen: []))
    let third = InsightsReport(asOf: insightsToday, patterns: [Pattern(id: "b", link: link, isNew: InsightsEngine.isNew("b", previous: second, seen: []))])
    #expect(InsightsEngine.isNew("b", previous: third, seen: []))
    // Seen once: no longer new.
    #expect(!InsightsEngine.isNew("b", previous: third, seen: ["b"]))
    // Shown before and never new: stays old.
    #expect(!InsightsEngine.isNew("a", previous: first, seen: []))
}

@Test func theKeptReportKeepsTheNewKinds() throws {
    let kinds: [Description.Kind] = [.withHabit("coffee"), .moodWord("tired"), .mealKind("pizza")]
    let described = kinds.map { Description(habitID: "wine", kind: $0, sliceEntries: 12, entries: 40, text: "t") }
    let report = InsightsReport(asOf: insightsToday, descriptions: described)
    #expect(KeptReport.decode(try #require(KeptReport.encode(report))) == report)
}
