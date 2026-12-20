import Foundation
import Store
import Testing

@testable import Engine

// The member's household summary from the inputs the frozen app reads (household_summary_providers.dart,
// `currentSummary`); no Dart vector pins it, so the figures are checked against the meal guide the summary takes them
// from and the shapes against household_summary.dart as read.

private let householdCalendar: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/London")!
    return c
}()

private func object(_ s: String) throws -> JSONObject { try #require(try JSON.decode(Data(s.utf8)).object) }

private func profile(shareSeen: Int = 1, off: String = "[]") throws -> TrainingProfile {
    try #require(TrainingProfile.read(try object(
        #"{"startedOn":"2026-01-05","birthYear":1990,"bodyKg":80,"householdName":"  Jack  ","householdShareSeen":\#(shareSeen),"householdShareOff":\#(off)}"#)))
}

private func intake(_ answers: String) throws -> CoachState.Intake {
    CoachState.read(.object(try object(#"{"intake":{"answers":{\#(answers)}}}"#))).intake
}

private let now = Date(timeIntervalSince1970: 1_797_000_000)  // 2026-12-11, 14:40 in London

@Test func theSummaryCarriesTheGuidesFiguresAndTheDietAnswersTheSwitchesAllow() throws {
    let i = try intake(
        #""goals.look":{"at":1,"choices":["Lose fat"]},"diet.meals":{"at":1,"number":3},"diet.way":{"at":1,"choices":["Vegetarian"]},"diet.avoid":{"at":1,"text":"no   mushrooms"},"diet.cook":{"at":1,"number":4},"diet.kit":{"at":1,"choices":["Oven","Hob"]},"body.weight":{"at":1,"number":95}"#)
    let weighIns = [WeighIn.read(try object(#"{"at":10,"kg":82}"#))!, WeighIn.read(try object(#"{"at":20,"kg":84}"#))!]
    let s = HouseholdSummary.current(
        profile: try profile(), intake: i, weighIns: weighIns, plans: [], uid: "me", now: now, calendar: householdCalendar, had: nil)

    var a = FoodAnswers.of(i, weighIns: [], now: now, calendar: householdCalendar)
    a.ageYears = 36
    a.bodyKg = 84
    let guide = MealGuide.of(a)
    #expect(s.targets?.targets == MealTargets(
        floor: Int64(guide.aim.floor), aimLow: Int64(guide.aim.low), aimHigh: Int64(guide.aim.high), fatLow: 42, fatHigh: 126,
        meals: 3), "the newest weigh-in, never the intake's weight answer")
    #expect(s.name == "Jack")
    #expect(s.at == "2026-12-11")
    #expect(s.words == 1)
    #expect(JSON.encode(.object(s.json)) == Data(
        #"{"v":1,"name":"Jack","diet":{"way":"Vegetarian","meals":3,"avoid":"no mushrooms"},"targets":{"proteinLowG":\#(guide.aim.floor),"proteinAimLowG":\#(guide.aim.low),"proteinAimHighG":\#(guide.aim.high),"fatLowG":42,"fatHighG":126,"meals":3},"cooking":{"share":4,"kit":["Oven","Hob"]},"words":1,"at":"2026-12-11"}"#.utf8))
}

@Test func nothingIsSharedBeforeTheWordsAreAgreedOrWithASwitchOff() throws {
    let i = try intake(#""diet.way":{"at":1,"choices":["Vegan"]}"#)
    let unseen = HouseholdSummary.current(
        profile: try profile(shareSeen: 0), intake: i, weighIns: [], plans: [], uid: "me", now: now, calendar: householdCalendar, had: nil)
    #expect(unseen.diet == nil && unseen.targets == nil && unseen.cooking == nil)
    let noTargets = HouseholdSummary.current(
        profile: try profile(off: #"["targets"]"#), intake: i, weighIns: [], plans: [], uid: "me", now: now, calendar: householdCalendar,
        had: nil)
    #expect(noTargets.diet?.way == "Vegan" && noTargets.targets == nil && noTargets.cooking != nil)
    #expect(noTargets.targets == nil)
    let fromProfile = HouseholdSummary.current(
        profile: try profile(), intake: i, weighIns: [], plans: [], uid: "me", now: now, calendar: householdCalendar, had: nil)
    #expect(fromProfile.targets?.targets.fatLowG == 40, "no weigh-in: the profile's 80 kg")
}

@Test func anUnchangedSummaryOnALaterDayIsTheSameAndKeepsWhatItDoesNotKnow() throws {
    let p = try profile()
    let i = try intake(#""diet.way":{"at":1,"choices":["Vegan"]}"#)
    let nowMs = Int64(now.timeIntervalSince1970 * 1000)
    var stored = HouseholdSummary.current(
        profile: p, intake: i, weighIns: [], plans: [], uid: "me", now: now, calendar: householdCalendar, had: nil
    ).json
    stored["uses"] = .array([.object(try object(#"{"item":"i1","name":"Oats","at":\#(nowMs - 3_600_000)}"#))])
    stored["level"] = .int(2)
    let had = try #require(HouseholdSummary.read(.object(stored)))
    #expect(had.uses.count == 1)
    let later = now.addingTimeInterval(3600 * 5)
    let next = HouseholdSummary.current(profile: p, intake: i, weighIns: [], plans: [], uid: "me", now: later, calendar: householdCalendar, had: had)
    #expect(next.sameAs(had))
    #expect(next.rest == had.rest)
    let twoDaysOn = HouseholdSummary.current(
        profile: p, intake: i, weighIns: [], plans: [], uid: "me", now: now.addingTimeInterval(49 * 3600), calendar: householdCalendar, had: had)
    #expect(twoDaysOn.uses.isEmpty && !twoDaysOn.sameAs(had))
}

@Test func thePhoneWritesOnlyWhatIsNewAndNeverFightsTheMacOverIt() throws {
    let p = try profile()
    let frozen = try intake(#""diet.way":{"at":1,"choices":["Vegan"]}"#)
    let none = CoachState.Intake()
    func send(_ app: CoachState.Intake, had: HouseholdSummary?, sent: HouseholdSummary? = nil, profile: TrainingProfile? = nil)
        -> HouseholdSummary?
    {
        HouseholdSummary.toSend(
            profile: profile ?? p, sharing: .of(profile: profile ?? p, app: AppState(), evenings: false), coachIntake: frozen, appIntake: app, weighIns: [], plans: [], plansFrom: "2026-11-30",
            uid: "me", now: now, calendar: householdCalendar, had: had, sent: sent)
    }
    let alone = HouseholdSummary.toSend(
        profile: nil, sharing: HouseholdSharing(shares: [.diet], seen: 1, name: "Sam", evenings: false), coachIntake: frozen,
        appIntake: none, weighIns: [], plans: [], plansFrom: "2026-11-30", uid: "me", now: now, calendar: householdCalendar,
        had: nil, sent: nil)
    #expect(alone?.diet?.way == "Vegan" && alone?.targets == nil && alone?.name == "Sam", "no profile: the app state's switches")

    let first = try #require(send(none, had: nil))
    #expect(first.diet?.way == "Vegan", "the frozen app's answers when this app has none")
    #expect(send(none, had: first) == nil, "the same as stored")

    let lose = try intake(#""goals.look":{"at":2,"choices":["Lose fat"]}"#)
    let changed = try #require(send(lose, had: first), "a goal changed on this phone")
    #expect(changed.targets?.targets != first.targets?.targets)
    #expect(changed.diet?.way == "Vegan")
    #expect(send(lose, had: first, sent: changed) == nil, "the Mac put its own back: not sent again")

    let day = #"{"day":"2026-12-07","meals":[{"slot":"dinner","name":"Lentil soup","servings":2,"per":{"kcal":420.0,"proteinG":22.0,"carbG":60.0,"fatG":8.0,"fibreG":12.0},"minutes":30,"ingredients":[{"name":"red lentils","amount":150.0,"unit":"g"},{"name":"stock","amount":800.0,"unit":"ml"}],"steps":["Rinse the lentils.","Simmer them in the stock for 25 minutes.","Blend half and stir it back in."]}]}"#
    func plan(_ week: String, _ kcal: Int) throws -> MealPlan {
        try #require(MealPlan.read(try JSON.decode(Data(
            #"{"v":1,"weekStart":"\#(week)","kcal":2000,"days":[\#(day)],"at":1,"kcals":{"me":\#(kcal)}}"#.utf8))))
    }
    let withPlans = HouseholdSummary.toSend(
        profile: p, sharing: .of(profile: p, app: AppState(), evenings: false), coachIntake: frozen, appIntake: none, weighIns: [], plans: [try plan("2026-11-23", 2600), try plan("2026-12-07", 2300)],
        plansFrom: "2026-11-30", uid: "me", now: now, calendar: householdCalendar, had: nil, sent: nil)
    #expect(withPlans?.targets?.kcal == 2300)
    let onlyOld = HouseholdSummary.toSend(
        profile: p, sharing: .of(profile: p, app: AppState(), evenings: false), coachIntake: frozen, appIntake: none, weighIns: [], plans: [try plan("2026-11-23", 2600)],
        plansFrom: "2026-11-30", uid: "me", now: now, calendar: householdCalendar, had: nil, sent: nil)
    #expect(onlyOld?.targets?.kcal == nil, "plans before last week's Monday do not count")
}

@Test func thisBuildsOwnKeysAreSentAndKept() throws {
    let p = try profile()
    let frozen = try intake(#""diet.way":{"at":1,"choices":["Vegan"]}"#)
    func send(evenings: Bool, had: HouseholdSummary?, sent: HouseholdSummary? = nil) -> HouseholdSummary? {
        HouseholdSummary.toSend(
            profile: p, sharing: .of(profile: p, app: AppState(), evenings: evenings), coachIntake: frozen,
            appIntake: CoachState.Intake(), weighIns: [], plans: [], plansFrom: "2026-11-30", uid: "me", now: now,
            calendar: householdCalendar, had: had, sent: sent)
    }
    let first = try #require(send(evenings: false, had: nil))
    #expect(first.level == 1 && !first.sharesEvenings)

    // The frozen app wrote this member's summary last: the same figures without `level`.
    var frozenWrote = first
    frozenWrote.rest = JSONObject()
    #expect(send(evenings: false, had: frozenWrote)?.level == 1, "a level-only change is sent")
    #expect(send(evenings: false, had: frozenWrote, sent: first) == nil, "but not again over the Mac's own write")

    let on = try #require(send(evenings: true, had: first), "the fourth switch alone is sent")
    #expect(on.sharesEvenings && on.level == 1)
    #expect(send(evenings: true, had: on) == nil)
    let read = try #require(HouseholdSummary.read(.object(on.stored)))
    #expect(read.rest == JSONObject(["level": .int(1), "evenings": .bool(true)]), "both survive the envelope")
    #expect(send(evenings: true, had: read) == nil, "and a resend keeps both")
}
