import Foundation
import Testing
import Engine
import Store

// The status line's wording rules (`today-and-needs.md` section 1; Jack's copy rules, `themes-and-design.md` 4a).

private let wednesday = key("2026-05-20")
private let noon = time(wednesday, 12)
private let created = time(wednesday.adding(days: -70), 9)

private let vapes = needsHabit("vape", "Vape", created: created, label: "vapes", singular: "vape")
private let coffee = needsHabit("coffee", "Coffee", created: created)

/// `prior[k]` uses on the Wednesday k + 1 weeks back and `today` uses today, all in the morning.
private func uses(_ id: String, prior: [Int], today: Int) -> [HabitUse] {
    var out: [HabitUse] = []
    for (k, n) in prior.enumerated() {
        for i in 0..<n { out.append(needsUse(id, time(wednesday.adding(days: -7 * (k + 1)), 9, i))) }
    }
    for i in 0..<today { out.append(needsUse(id, time(wednesday, 9, i))) }
    return out
}

private func line(_ habits: [NeedsHabit], _ uses: [HabitUse], now: Date = noon, sessions: [SessionFact] = [])
    -> String {
    Needs.needs(NeedsInput(habits: habits, uses: uses, sessions: sessions), state: NeedState(), now: now,
                dayModel: needsModel).statusLine
}

@Test func countsWithTheUsualByNowOnlyWhenTheyDiffer() {
    let four = [Int](repeating: 4, count: 8)
    #expect(line([vapes], uses("vape", prior: four, today: 3)) == "3 vapes. Usually 4 by now.")
    #expect(line([vapes], uses("vape", prior: four, today: 4)) == "4 vapes.")
    #expect(line([vapes], uses("vape", prior: four, today: 1)) == "1 vape. Usually 4 by now.")
    #expect(line([vapes], uses("vape", prior: [3, 3, 3, 3, 4, 4, 4, 4], today: 3)) == "3 vapes. Usually 3.5 by now.")
    // Under 4 such days there is no usual by now, so no comparison.
    #expect(line([vapes], uses("vape", prior: [4, 4, 4], today: 3)) == "3 vapes.")
}

@Test func theHabitFurthestFromItsUsualLeads() {
    let both = uses("vape", prior: [Int](repeating: 4, count: 8), today: 3)
        + uses("coffee", prior: [Int](repeating: 3, count: 8), today: 1)
    #expect(line([vapes, coffee], both) == "Coffee: 1. Usually 3 by now.")
    // When none differs, the one logged last.
    let level = uses("vape", prior: [Int](repeating: 2, count: 8), today: 2)
        + [needsUse("coffee", time(wednesday, 11))]
    #expect(line([vapes, coffee], level) == "Coffee: 1.")
}

@Test func countsTheCalendarDayAsTodaysRowsDo() {
    let wine = needsHabit("wine", "Wine", created: created, label: "glasses", singular: "glass")
    #expect(line([wine], [needsUse("wine", time(wednesday, 1))], now: time(wednesday, 7)) == "1 glass of Wine.")
    #expect(line([wine], [needsUse("wine", time(wednesday.adding(days: -1), 23))], now: time(wednesday, 7))
        == "Nothing logged yet.")
}

@Test func thePlansOwnExamples() {
    let wine = needsHabit("wine", "Wine", created: created, label: "glasses", singular: "glass")
    let input = NeedsInput(habits: [wine], uses: uses("wine", prior: [Int](repeating: 1, count: 8), today: 2),
                           checkIns: CheckInFacts(moments: [CheckInMoment(id: "p", at: time(wednesday, 15))]))
    #expect(Needs.needs(input, state: NeedState(), now: noon, dayModel: needsModel).statusLine
        == "2 glasses of Wine. Usually 1 by now. Check-in before 21:00.")
    #expect(line([vapes], uses("vape", prior: [Int](repeating: 4, count: 8), today: 3))
        == "3 vapes. Usually 4 by now.")
    // The shown number picks the singular.
    #expect(line([wine], [needsUse("wine", time(wednesday, 9), 1.04)]) == "1 glass of Wine.")
    let drinks = NeedsHabit(info: HabitInfo(id: "beer", createdAt: created, archived: false), name: "Beer",
                            unit: .drink)
    #expect(line([drinks], [needsUse("beer", time(wednesday, 9), 2)]) == "2 drinks of Beer.")
}

@Test func aSessionDoneTodayLeads() {
    let done = SessionFact(id: "s", title: "run", minutes: 30, day: wednesday, at: time(wednesday, 7),
                           doneAt: time(wednesday, 7, 30), feedbackSaved: true)
    #expect(line([vapes], uses("vape", prior: [], today: 3), sessions: [done]) == "Session done.")
}

@Test func theLineNeverComparesWithoutNumbersOrPraises() throws {
    let banned = ["on your usual", "above usual", "below usual", "than usual", "your usual", "usual.", "!",
                  "great", "well done", "nice", "good", "keep it up"]
    let usually = try Regex(#"Usually [0-9]+(\.[0-9])? by now\."#)
    let histories: [[Int]] = [[], [4, 4, 4], [Int](repeating: 4, count: 8), [3, 3, 3, 3, 4, 4, 4, 4], [0, 0, 1, 1, 9, 9, 2, 2]]
    let laterSession = SessionFact(id: "s", title: "run", minutes: 30, day: wednesday, at: time(wednesday, 18))
    var lines: [String] = []
    for prior in histories {
        for today in 0...6 {
            for sessions in [[], [laterSession]] {
                lines.append(line([vapes, coffee], uses("vape", prior: prior, today: today)
                    + uses("coffee", prior: prior.reversed(), today: 6 - today), sessions: sessions))
            }
        }
    }
    let fixtures = [day1Input().0, day10Input(), day100Input()]
    let nows = [day1Input().1, time(day10Today, 7), time(day100, 7)]
    var titles: [String] = []
    for (input, now) in zip(fixtures, nows) {
        let r = Needs.needs(input, state: NeedState(), now: now, dayModel: needsModel)
        lines.append(r.statusLine)
        titles += r.needs.map(\.title)
    }
    for text in lines + titles {
        let lower = text.lowercased()
        for phrase in banned { #expect(!lower.contains(phrase), "\(text)") }
        // Every mention of a usual is the full sentence with its number.
        let mentions = lower.components(separatedBy: "usual").count - 1
        #expect(mentions == text.matches(of: usually).count, "\(text)")
    }
}
