import Foundation
import Store

extension HouseholdSummary {
    /// `currentSummary` (lib/household/household_summary_providers.dart): this member's summary as the frozen app
    /// works it out. The guide reads the newest weigh-in, else the profile's weight, never an intake weight answer,
    /// and no strength day. Keys the frozen app does not know are kept from `had`.
    public static func current(
        profile: TrainingProfile, intake: CoachState.Intake, weighIns: [WeighIn], plans: [MealPlan], uid: String, now: Date,
        calendar: Calendar, had: HouseholdSummary?
    ) -> HouseholdSummary {
        var answers = FoodAnswers.of(
            intake, weighIns: [], profileKg: nil, birthYear: Int(profile.birthYear), now: now, calendar: calendar)
        answers.bodyKg = weighIns.max { $0.atMs < $1.atMs }?.kg ?? profile.bodyKg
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
            profile: profile, intake: intake, targets: targets, dairyFree: answers.dairyFree, day: dayText(now, calendar),
            kcal: planKcal(plans, uid: uid), uses: recentUses([], had?.uses ?? [], nowMs: nowMs))
        next.rest = had?.rest ?? JSONObject()
        return next
    }

    /// What this phone should write, or nil: no profile, as in the frozen app; nothing new against what is stored;
    /// or the same as it last sent, so when the Flutter Mac on this account puts back its own reading (it reads the
    /// answers in `coachState` only) the two do not rewrite each other. The answers are this app's (`appState`) over
    /// the frozen app's, id by id; plans count from `plansFrom`, last week's Monday.
    public static func toSend(
        profile: TrainingProfile?, coachIntake: CoachState.Intake, appIntake: CoachState.Intake, weighIns: [WeighIn],
        plans: [MealPlan], plansFrom: String, uid: String, now: Date, calendar: Calendar, had: HouseholdSummary?,
        sent: HouseholdSummary?
    ) -> HouseholdSummary? {
        guard let profile else { return nil }
        var intake = coachIntake
        for (id, answer) in appIntake.answers {
            if let i = intake.answers.firstIndex(where: { $0.id == id }) {
                intake.answers[i].answer = answer
            } else {
                intake.answers.append((id, answer))
            }
        }
        let next = current(
            profile: profile, intake: intake, weighIns: weighIns, plans: plans.filter { $0.weekStart >= plansFrom }, uid: uid,
            now: now, calendar: calendar, had: had)
        if let had, had.sameAs(next) { return nil }
        if let sent, sent.sameAs(next) { return nil }
        return next
    }

    static func dayText(_ date: Date, _ calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return DayKey(year: c.year ?? 1970, month: c.month ?? 1, day: c.day ?? 1)?.text ?? "1970-01-01"
    }
}
