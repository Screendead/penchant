import Actions
import Engine
import Foundation
import Store
import Testing

enum Vectors {
    static let london = DayModel(timeZone: TimeZone(identifier: "Europe/London")!)

    static func local(_ s: String) -> Date {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = london.timeZone
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.date(from: s)!
    }
}

@testable import CoachPhone

// One test per row of "Where the plan differs from the Dart" in fixtures/known-answers/README.md, then the grammar's
// own floor. No vector gives a sentence's reading, so these are the plan's rules.

enum Words {
    static let usual: [WordsHabit] = [
        WordsHabit(id: "coffee", name: "Coffee", unitLabel: "cups", unitSingular: "cup", createdAtMs: 1000, aliases: ["flat white"]),
        WordsHabit(id: "beer", name: "Beer", unitLabel: "pints", unitSingular: "pint", createdAtMs: 2000),
        WordsHabit(id: "cigs", name: "Cigarettes", unitLabel: "cigs", unitSingular: "cig", createdAtMs: 3000),
        WordsHabit(id: "wine", name: "Wine", unitLabel: "glasses", unitSingular: "glass", createdAtMs: 4000),
        WordsHabit(id: "vape", name: "Vape", unit: .puff, createdAtMs: 5000),
        WordsHabit(id: "gaming", name: "Gaming", unit: .hour, createdAtMs: 6000),
    ]
    /// Monday 16 November 2026, 21:30 in London.
    static let now = Vectors.local("2026-11-16T21:30:00")
    static let today = DayKey(year: 2026, month: 11, day: 16)!

    static func parser(_ habits: [WordsHabit] = usual, unusual: @escaping @Sendable (String, Double) -> Bool = { _, _ in false })
        -> WordsParser
    {
        WordsParser(habits: habits, model: Vectors.london, farAboveUsual: unusual)
    }

    static func handled(_ text: String, _ p: WordsParser = parser()) -> ([LogLine], Set<ConfirmReason>)? {
        if case .handled(let lines, let confirm) = p.parse(text, now: now) { return (lines, confirm) }
        return nil
    }

    static func at(_ s: String) -> Date { Vectors.local(s) }
}

// Today: no device parser; Claude reads every sentence. Plan: the phone reads it first, offline and free.
@Test func phoneTierReadsAWholeSentence() throws {
    let (lines, confirm) = try #require(Words.handled("2 coffees, 3 cigs"))
    #expect(lines.map(\.input) == [
        EntryLog.Input(habitId: "coffee", quantity: 2), EntryLog.Input(habitId: "cigs", quantity: 3),
    ])
    #expect(confirm.isEmpty)
}

/// What it was is kept as it was said, for the food of it; "a pint" alone does not say.
@Test func theWordsThatNamedAHabitAreKept() throws {
    #expect(try #require(Words.handled("a glass of wine, 2 pints, had two flat whites and coffee x2")).0.map(\.name)
        == ["wine", nil, "flat whites", "coffee"])
}

@Test func aCoupleIsTwoAndAFewThree() throws {
    #expect(try #require(Words.handled("a couple of coffees")).0.map(\.input.quantity) == [2])
    #expect(try #require(Words.handled("a few coffees")).0.map(\.input.quantity) == [3])
}

// Today: yesterday and today, or up to 7 picked days within 14. Plan: day words reach 14 days back in one sentence.
@Test func dayWordsReachFourteenDaysBack() throws {
    let (lines, confirm) = try #require(Words.handled("a pint 14 days ago at 8pm"))
    #expect(lines.first?.day == Words.today.adding(days: -14))
    #expect(lines.first?.input.at == Words.at("2026-11-02T20:00:00"))
    #expect(confirm == [.earlierDay])
    guard case .notRoutine(let hint) = Words.parser().parse("a pint 15 days ago", now: Words.now) else {
        Issue.record("15 days back was read")
        return
    }
    #expect(hint?.reason == .tooFarBack)
}

// Today: an unknown habit is dropped and counted; the coach refuses unknown_habit. Plan: "Add a habit: gum?", and
// the sentence goes on as notRoutine.
@Test func anUnknownHabitIsOfferedNotRefused() {
    guard case .notRoutine(let hint) = Words.parser().parse("2 gum", now: Words.now) else {
        Issue.record("gum was read")
        return
    }
    #expect(hint?.reason == .unknownHabit)
    #expect(hint?.addHabit == "gum")
}

// Today: Say it numbers same-named habits apart; the coach refuses same_name. Plan: two matches are clarify, with
// chips.
@Test func twoHabitsWithOneNameAsk() {
    let habits = Words.usual + [WordsHabit(id: "tea-a", name: "Tea", createdAtMs: 7000), WordsHabit(id: "tea-b", name: "tea", createdAtMs: 8000)]
    guard case .clarify(_, let chips) = Words.parser(habits).parse("a tea", now: Words.now) else {
        Issue.record("not asked")
        return
    }
    #expect(chips.map(\.habitId) == ["tea-a", "tea-b"])
}

// Today: amounts and times are not checked against the words. Plan: every amount and time in the result appears in
// the words.
@Test func everyAmountAndTimeMustBeInTheWords() throws {
    let p = Words.parser()
    let text = "2 coffees at 9am"
    let (lines, _) = try #require(Words.handled(text, p))
    #expect(lines.first?.input.at == Words.at("2026-11-16T09:00:00"))
    #expect(p.anchored(lines, in: text, now: Words.now))
    var invented = lines
    invented[0].input.quantity = 3
    #expect(!p.anchored(invented, in: text, now: Words.now))
    var wrongWords = lines
    wrongWords[0].amountWords = "3"
    wrongWords[0].input.quantity = 3
    #expect(!p.anchored(wrongWords, in: text, now: Words.now))
    var movedTime = lines
    movedTime[0].input.at = Words.at("2026-11-16T10:00:00")
    #expect(!p.anchored(movedTime, in: text, now: Words.now))
}

// Today: a hard cap of 10 (now) or 40 (days) entries. Plan: more than three, or an earlier day, takes the confirm
// card; nothing is dropped.
@Test func manyEntriesOrAnEarlierDayConfirmWithoutACap() throws {
    let many = Array(repeating: "a coffee", count: 12).joined(separator: ", ")
    let (lines, confirm) = try #require(Words.handled(many))
    #expect(lines.count == 12)
    #expect(confirm == [.manyEntries])
    let (three, none) = try #require(Words.handled("a coffee, a beer and a cig"))
    #expect(three.count == 3)
    #expect(none.isEmpty)
    let (_, earlier) = try #require(Words.handled("a pint yesterday at 8pm"))
    #expect(earlier == [.earlierDay])
}

// Today: over 1000 is refused, with no far-above-usual check. Plan: far above usual takes the confirm card.
@Test func farAboveUsualConfirmsInsteadOfRefusing() throws {
    let p = Words.parser(unusual: { id, amount in id == "vape" && amount > 200 })
    let (lines, confirm) = try #require(Words.handled("1500 puffs", p))
    #expect(lines.first?.input == EntryLog.Input(habitId: "vape", quantity: 1500))
    #expect(confirm == [.unusualAmount])
    let (_, usual) = try #require(Words.handled("50 puffs", p))
    #expect(usual.isEmpty)
}

// The grammar's floor (logging-and-inputs.md 6).

@Test func unitsTimesAndNamesAreRead() throws {
    let (a, _) = try #require(Words.handled("a pint at 6"))
    #expect(a.first?.input == EntryLog.Input(habitId: "beer", quantity: 1, at: Words.at("2026-11-16T18:00:00")))
    let (b, _) = try #require(Words.handled("half a pint of beer an hour ago"))
    #expect(b.first?.input == EntryLog.Input(habitId: "beer", quantity: 0.5, at: Words.at("2026-11-16T20:30:00")))
    let (c, _) = try #require(Words.handled("had two flat whites this morning"))
    #expect(c.first?.input == EntryLog.Input(habitId: "coffee", quantity: 2, at: Words.at("2026-11-16T09:00:00")))
    let (d, confirm) = try #require(Words.handled("2 glasses of wine last night"))
    #expect(d.first?.input == EntryLog.Input(habitId: "wine", quantity: 2, at: Words.at("2026-11-15T21:00:00")))
    #expect(confirm == [.earlierDay])
    let (e, _) = try #require(Words.handled("3 hours gaming on Saturday at 14:00"))
    #expect(e.first?.input == EntryLog.Input(habitId: "gaming", quantity: 3, at: Words.at("2026-11-14T14:00:00")))
}

@Test func aPartialReadIsKeptWithTheUnreadWords() {
    guard case .notRoutine(let hint?) = Words.parser().parse("2 coffees after the gym", now: Words.now) else {
        Issue.record("read whole or nothing kept")
        return
    }
    #expect(hint.read.map(\.input) == [EntryLog.Input(habitId: "coffee", quantity: 2)])
    #expect(hint.unread == ["after", "the", "gym"])
}

@Test func questionsBareNamesContainersAndFutureTimesAreNotRoutine() {
    for text in ["how many coffees this week?", "why do I smoke more on Fridays", "coffee", "a bottle of wine",
        "some beer", "a pint at 11pm"]
    {
        guard case .notRoutine = Words.parser().parse(text, now: Words.now) else {
            Issue.record("\(text) was taken as routine")
            continue
        }
    }
}

@Test func anHourWithoutAmOrPmOnAnEarlierDayAsks() {
    guard case .clarify(_, let chips) = Words.parser().parse("a pint yesterday at 6", now: Words.now) else {
        Issue.record("not asked")
        return
    }
    #expect(chips.map(\.label) == ["06:00", "18:00"])
}

@Test func aPluralNameIsReadSinglyAndCurlyApostrophesAreFillers() throws {
    let (lines, _) = try #require(Words.handled("I\u{2019}ve had a cigarette"))
    #expect(lines.map(\.input) == [EntryLog.Input(habitId: "cigs", quantity: 1)])
}

@Test func aPeriodWhoseHourHasNotComeIsNow() throws {
    let morning = Words.at("2026-11-16T08:00:00")
    guard case .handled(let lines, _) = Words.parser().parse("a coffee this morning", now: morning) else {
        Issue.record("not read")
        return
    }
    #expect(lines.first?.input.at == morning)
}
