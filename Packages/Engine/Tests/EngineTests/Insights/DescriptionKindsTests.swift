import Foundation
import Testing
import Engine
import Store

// The descriptions that name another habit, a mood word or a saved food.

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

/// Wine on Fridays, Saturdays and Sundays, with coffee on Fridays, Saturdays and Mondays.
private func weekends() -> JournalDays {
    let since = insightsWhen(insightsToday.adding(days: -120), 7)
    func uses(_ habit: String, _ weekdays: Set<Int>) -> [HabitUse] {
        (0..<120).map { insightsToday.adding(days: -$0) }.filter { weekdays.contains($0.weekdayIndex) }
            .map { HabitUse(habitID: habit, at: insightsWhen($0, 20), measure: 1) }
    }
    return JournalDays(
        dayModel: insightsZone, habits: ["wine", "coffee"].map { HabitInfo(id: $0, createdAt: since, archived: false) },
        uses: uses("wine", [4, 5, 6]) + uses("coffee", [4, 5, 0]))
}

private func count(_ weekdays: Set<Int>) -> Int { last90.filter { weekdays.contains($0.weekdayIndex) }.count }

@Test func anotherHabitIsNamedOnlyWithItsNameAndAboveTheFloor() {
    let journal = weekends()
    let unnamed = InsightsInput(today: insightsToday, journal: journal)
    #expect(!unnamed.descriptions("wine").contains { if case .withHabit = $0.kind { true } else { false } })
    let named = InsightsInput(today: insightsToday, journal: journal, habitNames: ["coffee": "Coffee", "wine": "Wine"])
    let made = named.descriptions("wine").first { $0.kind == .withHabit("coffee") }
    let both = count([4, 5]), wine = count([4, 5, 6])
    #expect(made?.text == "On \(both) of the \(wine) days with an entry, Coffee was logged as well. Last 90 days.")
    #expect(made?.sliceEntries == both && made?.entries == wine)
    // Wine every day leaves no other days to set beside it.
    let daily = InsightsInput(today: insightsToday, journal: twoHabits(), habitNames: ["coffee": "Coffee"])
    #expect(!daily.descriptions("wine").contains { $0.kind == .withHabit("coffee") })
}

@Test func aMoodWordComparesOnlyDaysWithAMoodLogged() {
    let journal = insightsJournal()
    func mood(_ day: DayKey, _ word: String) -> MoodMoment {
        MoodMoment(at: insightsWhen(day, 21), words: [word])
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
    let journal = weekends()
    let saturdays = last90.filter { $0.weekdayIndex == 5 }
    let pizza = saturdays.map { MealMoment(at: insightsWhen($0, 19), kinds: ["Pizza"]) }
    let input = InsightsInput(today: insightsToday, journal: journal, meals: pizza)
    let made = input.descriptions("wine").first { $0.kind == .mealKind("pizza") }
    #expect(made?.text == "On \(saturdays.count) of the \(count([4, 5, 6])) days with an entry, you logged Pizza. Last 90 days.")
    let own = saturdays.map { MealMoment(at: insightsWhen($0, 19), countsAs: "wine", kinds: ["Red wine"]) }
    let circular = InsightsInput(today: insightsToday, journal: journal, meals: own)
    #expect(!circular.descriptions("wine").contains { if case .mealKind = $0.kind { true } else { false } })
}

@Test func eachNamedKindKeepsItsLargestTwo() {
    let journal = weekends()
    let meals = last90.filter { [4, 5].contains($0.weekdayIndex) }.flatMap { day in
        ["Toast", "Eggs", "Beans"].map { MealMoment(at: insightsWhen(day, 8), kinds: [$0]) }
    }
    let kinds = InsightsInput(today: insightsToday, journal: journal, meals: meals).descriptions("wine")
        .filter { if case .mealKind = $0.kind { true } else { false } }
    #expect(kinds.count == Description.mostPerKind)
}

@Test func theNewWordsSayNoCause() {
    let named = InsightsInput(
        today: insightsToday, journal: twoHabits(),
        moods: last90.map { MoodMoment(at: insightsWhen($0, 21), words: [$0.weekdayIndex == 4 ? "tired" : "calm"]) },
        meals: last90.map { MealMoment(at: insightsWhen($0, 19), kinds: ["Pizza"]) }, habitNames: ["coffee": "Coffee"])
    let texts = named.descriptions("wine").map(\.text)
    #expect(texts.count >= 3)
    for text in texts {
        for banned in Description.banned { #expect(!" \(text.lowercased()) ".contains(" \(banned) "), "\(text)") }
    }
}

@Test func theKeptReportKeepsTheNewKinds() throws {
    let kinds: [Description.Kind] = [.withHabit("coffee"), .moodWord("tired"), .mealKind("pizza")]
    let described = kinds.map { Description(habitID: "wine", kind: $0, sliceEntries: 12, entries: 40, text: "t") }
    let report = InsightsReport(asOf: insightsToday, descriptions: described)
    #expect(KeptReport.decode(try #require(KeptReport.encode(report))) == report)
}
