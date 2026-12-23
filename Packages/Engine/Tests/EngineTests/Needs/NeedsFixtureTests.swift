import Foundation
import Testing
import Engine
import Store

// The three 07:00 screens of `today-and-needs.md` section 1, as the engine's fixtures.

let needsZone = TimeZone(identifier: "Europe/London")!
let needsModel = DayModel(timeZone: needsZone)

func key(_ text: String) -> DayKey { DayKey(parsing: text)! }

func time(_ d: DayKey, _ hour: Int, _ minute: Int = 0) -> Date {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = needsZone
    return c.date(from: DateComponents(year: d.year, month: d.month, day: d.day, hour: hour, minute: minute))!
}

func needsHabit(_ id: String, _ name: String, created: Date, label: String? = nil, singular: String? = nil,
           archived: Bool = false) -> NeedsHabit {
    NeedsHabit(info: HabitInfo(id: id, createdAt: created, archived: archived), name: name, unitLabel: label,
               unitSingular: singular)
}

func needsUse(_ id: String, _ when: Date, _ measure: Double = 1) -> HabitUse { HabitUse(habitID: id, at: when, measure: measure) }

func kinds(_ needs: [Need]) -> [NeedKind] { needs.map(\.kind) }

// MARK: Day 1

/// Signed up last night, chose habits only, picked Coffee and Wine, logged nothing.
func day1Input() -> (NeedsInput, Date) {
    let signUp = time(key("2026-03-09"), 21)
    let input = NeedsInput(habits: [needsHabit("coffee", "Coffee", created: signUp, label: "cups", singular: "cup"),
                                    needsHabit("wine", "Wine", created: signUp, label: "glasses", singular: "glass")],
                           uses: [])
    return (input, time(key("2026-03-10"), 7))
}

@Test func day1OpensOnTheFirstLogAlone() {
    let (input, now) = day1Input()
    let r = Needs.needs(input, state: NeedState(), now: now, dayModel: needsModel)
    #expect(kinds(r.needs) == [.logFirstOne])
    #expect(kinds(r.walkThrough) == [.logFirstOne])
    #expect(r.walkThrough[0].title == "Log your first one.")
    #expect(r.walkThrough[0].subjects == ["coffee", "wine"])
    #expect(r.walkThrough[0].answers.first?.label == "+1")
    #expect(r.cover == nil)
    #expect(r.statusLine == "Nothing logged yet.")
    #expect(r.opensAtLaunch(state: NeedState(), now: now))
}

// MARK: Day 10

let day10First = key("2026-03-10")
let day10Today = key("2026-03-19")

/// Habits and Training. Check-ins on since day 3. A session done yesterday evening with its feedback saved. Recovery
/// key not yet saved. Coffee every morning; wine twice a week, so yesterday holds no gap.
func day10Input(morningCheckAnswered: Bool = false, extraMoments: [CheckInMoment] = [],
                weighIn: WeighInFacts? = nil) -> NeedsInput {
    let created = time(key("2026-03-09"), 21)
    var uses: [HabitUse] = []
    for i in 0..<9 {
        let d = day10First.adding(days: i)
        uses.append(needsUse("coffee", time(d, 8)))
        if i % 4 == 1 { uses.append(needsUse("wine", time(d, 20))) }
    }
    var moments = (2..<9).map { i in
        CheckInMoment(id: "p\(i)", at: time(day10First.adding(days: i), 12), answered: true)
    }
    moments.append(CheckInMoment(id: "p9", at: time(day10Today, 10, 30)))
    moments += extraMoments
    return NeedsInput(
        habits: [needsHabit("coffee", "Coffee", created: created, label: "cups", singular: "cup"),
                 needsHabit("wine", "Wine", created: created, label: "glasses", singular: "glass")],
        uses: uses,
        sessions: [
            SessionFact(id: "s-yesterday", title: "easy run", minutes: 30, day: day10Today.adding(days: -1),
                        at: time(day10Today.adding(days: -1), 18), doneAt: time(day10Today.adding(days: -1), 18, 40),
                        feedbackSaved: true, morningCheckAnswered: morningCheckAnswered),
            SessionFact(id: "s-today", title: "intervals", minutes: 35, day: day10Today, at: time(day10Today, 18)),
        ],
        checkIns: CheckInFacts(moments: moments),
        weighIn: weighIn,
        account: AccountFacts())
}

@Test func day10HoldsTheMorningCheckThenTheKey() {
    let now = time(day10Today, 7)
    let r = Needs.needs(day10Input(), state: NeedState(), now: now, dayModel: needsModel)
    #expect(kinds(r.walkThrough) == [.nextMorningCheck, .saveRecoveryKey])
    #expect(r.cover == "2 things today")
    #expect(r.walkThrough[0].title == "How do you feel this morning?")
    #expect(r.walkThrough[0].answers.first?.label == "Fine")
    #expect(r.walkThrough[1].title == "Save your recovery key. It is the only way back in if you lose this phone.")
    #expect(r.walkThrough[1].answers.map(\.label) == ["Save it", "Later"])
    #expect(r.statusLine == "Nothing logged yet. Session at 18:00.")
    // The check-in window opens at 09:00; a session at 18:00 is the next line, not a page.
    #expect(!r.needs.contains { $0.kind == .checkIn || $0.kind == .todaysSession || $0.kind == .yesterdaysGaps })
}

@Test func day10SessionBecomesANeedAnHourBefore() {
    let r = Needs.needs(day10Input(), state: NeedState(), now: time(day10Today, 17), dayModel: needsModel)
    let session = r.needs.first { $0.kind == .todaysSession }
    #expect(session?.title == "Today: intervals, 35 min, 18:00")
    #expect(!r.nextUp.contains { $0.kind == .session })
    #expect(!r.statusLine.contains("Session at"))
    let before = Needs.needs(day10Input(), state: NeedState(), now: time(day10Today, 16, 59), dayModel: needsModel)
    #expect(!before.needs.contains { $0.kind == .todaysSession })
}

@Test func day10CheckInIsANeedOnlyInsideItsHour() {
    let input = day10Input()
    let inside = Needs.needs(input, state: NeedState(), now: time(day10Today, 11, 29), dayModel: needsModel)
    #expect(inside.walkThrough.first?.kind == .checkIn)
    #expect(inside.walkThrough.first?.expires == time(day10Today, 11, 30))
    let after = Needs.needs(input, state: NeedState(), now: time(day10Today, 11, 30), dayModel: needsModel)
    #expect(!after.needs.contains { $0.kind == .checkIn })
}

// MARK: Day 100

let day100 = key("2026-06-15")

/// A Monday. Habits, Training, Food. Coach consent given. Sunday was a heavy day. The key saved 40 days ago, no
/// backup yet. Call it's week is open.
func day100Input(heavyDay: Bool = true) -> NeedsInput {
    let first = day100.adding(days: -99)
    let created = time(first.adding(days: -1), 21)
    var uses: [HabitUse] = []
    for i in 0..<99 {
        let d = first.adding(days: i)
        uses.append(needsUse("coffee", time(d, 8)))
        if d.weekdayIndex >= 4 { uses.append(needsUse("wine", time(d, 20), d == day100.adding(days: -1) ? 5 : 2)) }
    }
    return NeedsInput(
        habits: [needsHabit("coffee", "Coffee", created: created, label: "cups", singular: "cup"),
                 needsHabit("wine", "Wine", created: created, label: "glasses", singular: "glass")],
        uses: uses,
        sessions: [SessionFact(id: "s100", title: "lower body", minutes: 40, day: day100, at: time(day100, 7, 30))],
        weighIn: WeighInFacts(weekdayIndex: 0, lastWeight: 82.4, weighedToday: false),
        dinnerToday: DinnerFact(id: "m1", name: "salmon traybake"),
        account: AccountFacts(consentGivenAt: created, emailVerified: true,
                              recoveryKeySavedAt: time(day100.adding(days: -40), 12)),
        models: ModelOutputs(heavyDayYesterday: heavyDay, callItOpen: true))
}

@Test func day100HoldsSessionWeighInAndBackup() {
    let now = time(day100, 7)
    #expect(day100.weekdayIndex == 0)
    let r = Needs.needs(day100Input(), state: NeedState(), now: now, dayModel: needsModel)
    #expect(kinds(r.walkThrough) == [.todaysSession, .weighIn, .saveBackup])
    #expect(r.walkThrough.map(\.title) == ["Today: lower body, 40 min, 07:30", "Weigh-in", "Save a backup"])
    #expect(r.walkThrough[1].answers.last?.label == "Skip this week")
    #expect(r.cover == "3 things today")
    // Call it's guess is due but opens from the strip's Monday card, not as a page.
    #expect(r.needs.contains { $0.kind == .guessThisWeek })
    #expect(r.more == 0)
    #expect(r.statusLine == "Nothing logged yet. Tonight: salmon traybake.")
    let tonight = Needs.needs(day100Input(), state: NeedState(), now: time(day100, 16), dayModel: needsModel)
    #expect(tonight.needs.contains { $0.kind == .tonight && $0.title == "Tonight: salmon traybake" })
}

@Test func cutFeaturesNeverRaiseANeed() {
    let now = time(day100, 7)
    let heavy = Needs.needs(day100Input(heavyDay: true), state: NeedState(), now: now, dayModel: needsModel)
    let calm = Needs.needs(day100Input(heavyDay: false), state: NeedState(), now: now, dayModel: needsModel)
    #expect(heavy == calm)
    let cut = ["experiment", "heavy", "different", "watchsession", "lastnight", "guest", "anythingtoadd"]
    for kind in NeedKind.allCases {
        #expect(!cut.contains { kind.rawValue.lowercased().contains($0) }, "\(kind)")
    }
}

// MARK: Order, cap and the re-open rule

@Test func closingNeedsAreNeverCutAndSetUpWaitsForRoom() {
    let now = time(day10Today, 10, 40)
    let input = day10Input(extraMoments: [CheckInMoment(id: "x", at: time(day10Today, 10, 0))],
                           weighIn: WeighInFacts(weekdayIndex: day10Today.weekdayIndex, lastWeight: nil,
                                                 weighedToday: false))
    var withUrge = input
    withUrge.urges = [UrgeFact(id: "u1", at: time(day10Today, 10, 0), followUpAccepted: true)]
    withUrge.account.refusedWrites = 2
    withUrge.account.oldestRefusedAt = time(day10Today.adding(days: -1), 20)
    let r = Needs.needs(withUrge, state: NeedState(), now: now, dayModel: needsModel)
    // Four Closing Needs all show; Today, Catch-up and Set-up wait.
    #expect(kinds(r.walkThrough) == [.checkIn, .checkIn, .stillThere, .nextMorningCheck])
    #expect(r.more == 2)
    #expect(kinds(r.needs).last == .saveRecoveryKey)
}

@Test func setUpComesNoSoonerThanTheDayAfterTheLastWasClosed() {
    let now = time(day10Today, 7)
    let closedToday = NeedState(setUpClosedAt: time(day10Today, 6, 50))
    let r = Needs.needs(day10Input(), state: closedToday, now: now, dayModel: needsModel)
    #expect(kinds(r.walkThrough) == [.nextMorningCheck])
    let closedYesterday = NeedState(setUpClosedAt: time(day10Today.adding(days: -1), 22))
    #expect(kinds(Needs.needs(day10Input(), state: closedYesterday, now: now, dayModel: needsModel).walkThrough)
        == [.nextMorningCheck, .saveRecoveryKey])
}

@Test func laterPutsTheKeyAwayForSevenDays() {
    let now = time(day10Today, 7)
    let key = Needs.needs(day10Input(), state: NeedState(), now: now, dayModel: needsModel)
        .needs.first { $0.kind == .saveRecoveryKey }!
    let state = NeedState(putAway: [key.id: now.addingTimeInterval(7 * 86400)])
    #expect(!Needs.needs(day10Input(), state: state, now: now.addingTimeInterval(86400), dayModel: needsModel)
        .needs.contains { $0.kind == .saveRecoveryKey })
    #expect(Needs.needs(day10Input(), state: state, now: now.addingTimeInterval(7 * 86400), dayModel: needsModel)
        .needs.contains { $0.kind == .saveRecoveryKey })
}

@Test func notNowReopensAfterTwoHoursOrANewClosingNeed() {
    let tapped = time(day10Today, 7)
    let first = Needs.needs(day10Input(), state: NeedState(), now: tapped, dayModel: needsModel)
    let closing = Set(first.walkThrough.filter { $0.tier == .closing }.map(\.id))
    let state = NeedState(notNow: NotNow(at: tapped, closing: closing))
    func opens(_ input: NeedsInput, _ now: Date) -> Bool {
        Needs.needs(input, state: state, now: now, dayModel: needsModel).opensAtLaunch(state: state, now: now)
    }
    #expect(!opens(day10Input(), tapped.addingTimeInterval(2 * 3600 - 60)))
    #expect(opens(day10Input(), tapped.addingTimeInterval(2 * 3600)))
    // A new Closing Need opens it early.
    let checkIn = day10Input(extraMoments: [CheckInMoment(id: "early", at: time(day10Today, 7, 20))])
    #expect(opens(checkIn, time(day10Today, 7, 30)))
    // A new Today Need does not.
    let weighIn = day10Input(weighIn: WeighInFacts(weekdayIndex: day10Today.weekdayIndex, lastWeight: 70,
                                                    weighedToday: false))
    #expect(!opens(weighIn, time(day10Today, 7, 30)))
    // A Need answered elsewhere leaves at once.
    let answered = Needs.needs(day10Input(morningCheckAnswered: true), state: state, now: time(day10Today, 7, 5),
                               dayModel: needsModel)
    #expect(!answered.needs.contains { $0.kind == .nextMorningCheck })
}

@Test func verifyEmailComesBeforeTheKeyAsTheOlderSetUp() {
    var input = day10Input()
    input.account = AccountFacts(consentGivenAt: time(key("2026-03-09"), 21), emailVerified: false)
    let r = Needs.needs(input, state: NeedState(), now: time(day10Today, 7), dayModel: needsModel)
    #expect(kinds(r.walkThrough) == [.nextMorningCheck, .verifyEmail])
    #expect(kinds(r.needs).suffix(2) == [.verifyEmail, .saveRecoveryKey])
}

@Test func emptyListNeverOpensTheWalkThrough() {
    var input = day100Input()
    input.sessions = []
    input.weighIn = nil
    input.account.lastBackupAt = time(day100.adding(days: -2), 12)
    let r = Needs.needs(input, state: NeedState(), now: time(day100, 7), dayModel: needsModel)
    #expect(r.walkThrough.isEmpty)
    #expect(!r.opensAtLaunch(state: NeedState(), now: time(day100, 7)))
}

// MARK: Yesterday's gaps and the late-night rule

@Test func gapsWaitForTheMorningAndALateDrinkFillsTheEveningBefore() {
    let thu = key("2026-04-16")
    let created = time(thu.adding(days: -20), 9)
    var uses: [HabitUse] = []
    for i in 2...10 { uses.append(needsUse("wine", time(thu.adding(days: -i), 20))) }
    let habits = [needsHabit("wine", "Wine", created: created, label: "glasses", singular: "glass")]
    // Wine every evening, none on Wednesday.
    let plain = NeedsInput(habits: habits, uses: uses)
    for hour in [1, 3] {
        let early = Needs.needs(plain, state: NeedState(), now: time(thu, hour), dayModel: needsModel)
        #expect(!early.needs.contains { $0.kind == .yesterdaysGaps })
    }
    // It leaves when Thursday ends.
    #expect(!Needs.needs(plain, state: NeedState(), now: time(thu.adding(days: 1), 0, 30), dayModel: needsModel)
        .needs.contains { $0.kind == .yesterdaysGaps && $0.id.day == thu })
    let morning = Needs.needs(plain, state: NeedState(), now: time(thu, 7), dayModel: needsModel)
    let gap = morning.needs.first { $0.kind == .yesterdaysGaps }
    #expect(gap?.subjects == ["wine"])
    #expect(gap?.id.day == thu)
    // A glass at 01:00 Thursday counts to Wednesday evening, so Wednesday has no gap.
    let late = NeedsInput(habits: habits, uses: uses + [needsUse("wine", time(thu, 1))])
    #expect(!Needs.needs(late, state: NeedState(), now: time(thu, 7), dayModel: needsModel)
        .needs.contains { $0.kind == .yesterdaysGaps })
    // A clean day is an answer.
    let clean = NeedsInput(habits: habits, uses: uses, cleanDays: [thu.adding(days: -1)])
    #expect(!Needs.needs(clean, state: NeedState(), now: time(thu, 7), dayModel: needsModel)
        .needs.contains { $0.kind == .yesterdaysGaps })
}

// MARK: The pages a surface can show, and the clock changes

@Test func aKindWithNoPageTakesNoPlaceInTheWalkThrough() {
    let now = time(day10Today, 18, 30)
    var input = day10Input(weighIn: WeighInFacts(weekdayIndex: day10Today.weekdayIndex, lastWeight: 80, weighedToday: false))
    input.checkIns = nil
    input.sessions += (0..<3).map {
        SessionFact(id: "past-\($0)", title: "run", minutes: 30, day: day10Today.adding(days: -1),
                    doneAt: now.addingTimeInterval(-24 * 3600), feedbackSaved: true)
    }
    let shown: Set<NeedKind> = [.todaysSession, .weighIn]
    let r = Needs.needs(input, state: NeedState(), now: now, dayModel: needsModel, pages: shown)
    #expect(kinds(r.walkThrough) == [.todaysSession, .weighIn])
    #expect(r.more == 0)
    #expect(r.needs.contains { $0.kind == .nextMorningCheck })
}

@Test(arguments: ["2026-03-29", "2026-10-25"]) func dinnerAndGapsKeepTheirClockTimeWhenTheClocksChange(_ day: String) {
    let day = key(day)
    let created = time(day.adding(days: -20), 9)
    var input = NeedsInput(
        habits: [needsHabit("wine", "Wine", created: created)],
        uses: (2...10).map { needsUse("wine", time(day.adding(days: -$0), 20)) },
        dinnerToday: DinnerFact(id: "d", name: "Soup"))
    input.account = AccountFacts()
    func at(_ hour: Int, _ minute: Int = 0) -> [NeedKind] {
        kinds(Needs.needs(input, state: NeedState(), now: time(day, hour, minute), dayModel: needsModel).needs)
    }
    #expect(!at(15, 59).contains(.tonight))
    #expect(at(16).contains(.tonight))
    #expect(!at(4, 59).contains(.yesterdaysGaps))
    #expect(at(5).contains(.yesterdaysGaps))
}
