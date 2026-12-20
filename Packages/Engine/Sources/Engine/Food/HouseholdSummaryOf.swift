import Foundation
import Store

/// What a member lets the household see: the frozen app's three switches, the words version agreed to and the
/// name, from the training profile when there is one (where the frozen app reads them) else from the app state; and
/// the fourth switch, evening busy times, which only this app has.
public struct HouseholdSharing: Equatable, Sendable {
    public var shares: [HouseholdShare]
    public var seen: Int64
    public var name: String?
    public var evenings: Bool

    public init(shares: [HouseholdShare], seen: Int64, name: String?, evenings: Bool) {
        self.shares = shares
        self.seen = seen
        self.name = name
        self.evenings = evenings
    }

    public static func of(profile: TrainingProfile?, app: AppState, evenings: Bool) -> HouseholdSharing {
        if let profile {
            return HouseholdSharing(
                shares: profile.householdShares, seen: profile.householdShareSeen, name: profile.householdName, evenings: evenings)
        }
        return HouseholdSharing(shares: app.householdShares, seen: app.householdShareSeen, name: app.householdName, evenings: evenings)
    }

    /// `HouseholdSummary.of` reads only a profile's three household fields, so a person with no profile is handed
    /// one that holds just those.
    var carrier: TrainingProfile? {
        var o = JSONObject(["startedOn": .string("2000-01-03"), "birthYear": .int(2000)])
        if let name { o["householdName"] = .string(name) }
        o["householdShareOff"] = .array(HouseholdShare.allCases.filter { !shares.contains($0) }.map { .string($0.rawValue) })
        o["householdShareSeen"] = .int(seen)
        return TrainingProfile.read(o)
    }
}

extension HouseholdSummary {
    /// The contract level this build writes at.
    public static let swiftLevel: Int64 = 1

    /// `currentSummary` (lib/household/household_summary_providers.dart): this member's summary as the frozen app
    /// works it out. The guide reads the newest weigh-in, else the profile's weight, never an intake weight answer,
    /// and no strength day. Keys the frozen app does not know are kept from `had`; then this build's own: `level`
    /// (a higher one kept) and `evenings` by the fourth switch.
    public static func current(
        profile: TrainingProfile?, sharing: HouseholdSharing, intake: CoachState.Intake, weighIns: [WeighIn], plans: [MealPlan],
        uid: String, now: Date, calendar: Calendar, had: HouseholdSummary?
    ) -> HouseholdSummary? {
        guard let carrier = profile ?? sharing.carrier else { return nil }
        var answers = FoodAnswers.of(
            intake, weighIns: [], profileKg: nil, birthYear: profile.map { Int($0.birthYear) }, now: now, calendar: calendar)
        answers.bodyKg = weighIns.max { $0.atMs < $1.atMs }?.kg ?? profile?.bodyKg
        let guide = MealGuide.of(answers)
        let meals = intake.answers.first { $0.id == FoodAnswers.Intake.meals }.flatMap { a -> Int64? in
            guard !a.answer.skipped, let n = a.answer.number?.number, n >= 1, n <= 8 else { return nil }
            return Int64(n.rounded())
        }
        let targets = MealTargets(
            floor: Int64(guide.aim.floor), aimLow: Int64(guide.aim.low), aimHigh: Int64(guide.aim.high),
            fatLow: Int64(guide.fatLow), fatHigh: Int64(guide.fatHigh), meals: meals)
        let nowMs = Int64((now.timeIntervalSince1970 * 1000).rounded(.down))
        var next = HouseholdSummary.of(
            profile: carrier, intake: intake, targets: targets, dairyFree: answers.dairyFree, day: dayText(now, calendar),
            kcal: planKcal(plans, uid: uid), uses: recentUses([], had?.uses ?? [], nowMs: nowMs))
        next.rest = had?.rest ?? JSONObject()
        next.level = max(had?.level ?? 0, swiftLevel)
        next.sharesEvenings = sharing.evenings
        return next
    }

    /// For a person with a profile, the fourth switch as `had` holds it.
    public static func current(
        profile: TrainingProfile, intake: CoachState.Intake, weighIns: [WeighIn], plans: [MealPlan], uid: String, now: Date,
        calendar: Calendar, had: HouseholdSummary?
    ) -> HouseholdSummary {
        let sharing = HouseholdSharing.of(profile: profile, app: AppState(), evenings: had?.sharesEvenings ?? false)
        return current(
            profile: profile, sharing: sharing, intake: intake, weighIns: weighIns, plans: plans, uid: uid, now: now,
            calendar: calendar, had: had)!
    }

    /// What this phone should write, or nil: nothing new against what is stored, or the same as it last sent, so
    /// when the Flutter Mac on this account puts back its own reading (it reads the answers in `coachState` only, and
    /// drops `level` and `evenings`) the two do not rewrite each other. Compared whole, this build's keys included,
    /// `at` aside. The answers are this app's (`appState`) over the frozen app's, id by id; plans count from
    /// `plansFrom`, last week's Monday.
    public static func toSend(
        profile: TrainingProfile?, sharing: HouseholdSharing, coachIntake: CoachState.Intake, appIntake: CoachState.Intake,
        weighIns: [WeighIn], plans: [MealPlan], plansFrom: String, uid: String, now: Date, calendar: Calendar,
        had: HouseholdSummary?, sent: HouseholdSummary?
    ) -> HouseholdSummary? {
        var intake = coachIntake
        for (id, answer) in appIntake.answers {
            if let i = intake.answers.firstIndex(where: { $0.id == id }) {
                intake.answers[i].answer = answer
            } else {
                intake.answers.append((id, answer))
            }
        }
        guard
            let next = current(
                profile: profile, sharing: sharing, intake: intake, weighIns: weighIns,
                plans: plans.filter { $0.weekStart >= plansFrom }, uid: uid, now: now, calendar: calendar, had: had)
        else { return nil }
        if let had, had.saysSame(next) { return nil }
        if let sent, sent.saysSame(next) { return nil }
        return next
    }

    /// `sameAs` over everything sealed, so a change of `level` or `evenings` alone is a change.
    func saysSame(_ other: HouseholdSummary) -> Bool {
        var a = stored
        var b = other.stored
        a["at"] = nil
        b["at"] = nil
        return JSON.encode(.object(a)) == JSON.encode(.object(b))
    }

    static func dayText(_ date: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return DayKey(year: c.year ?? 1970, month: c.month ?? 1, day: c.day ?? 1)?.text ?? "1970-01-01"
    }
}
