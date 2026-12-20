import Actions
import Engine
import Store
import SwiftUI

enum BodyRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("weight-page", seed: .threeHabits, prepare: { await weighIns($0, tape: true) }) { journal in
                WeightScreen(healthDays: healthDays(journal))
            },
            RenderCase("weight-page-weigh-ins-only", seed: .threeHabits, prepare: { await weighIns($0, tape: false) }) { _ in
                WeightScreen(healthDays: [])
            },
            RenderCase("weight-page-empty", seed: .threeHabits) { _ in WeightScreen(healthDays: []) },
            RenderCase("when-you-eat", seed: .threeHabits, prepare: { await meals($0, days: 34) }) { _ in WhenYouEatScreen() },
            RenderCase("when-you-eat-few-days", seed: .threeHabits, prepare: { await meals($0, days: 6) }) { _ in
                WhenYouEatScreen()
            },
            RenderCase("need-weigh-in", seed: .threeHabits, prepare: { journal in
                let at = journal.clock().addingTimeInterval(-7 * 86_400)
                await journal.run(WeightLog.self, .init(value: 82.4, unit: .kilograms, at: at))
                journal.dismissOffer()
            }) { _ in
                WeighInPage(done: {})
            },
        ]
    }

    /// Fourteen weeks of weigh-ins drifting down; the newest with the tape. The intake gives a sex and height so the
    /// Navy estimate shows.
    @MainActor private static func weighIns(_ journal: JournalModel, tape: Bool) async {
        let now = journal.clock()
        for week in stride(from: 13, through: 0, by: -1) {
            let kg = 84.6 - Double(13 - week) * 0.22 + [0.4, -0.3, 0.1, 0.6, -0.2][week % 5]
            let at = now.addingTimeInterval(-Double(week * 7 + 1) * 86_400)
            let measured = tape && week == 0
            await journal.run(
                WeightLog.self,
                .init(
                    value: (kg * 10).rounded() / 10, unit: .kilograms, waistCm: measured ? 88 : nil,
                    neckCm: measured ? 38.5 : nil, at: at))
        }
        if tape {
            await FoodAnswersSaving.save(choices: [FoodAnswers.Intake.sex: FoodAnswers.Intake.male], heightCm: 181, journal: journal)
        }
        journal.dismissOffer()
        try? await Task.sleep(for: .milliseconds(200))
    }

    /// Health's daily body mass from another scale, on days between the weigh-ins.
    @MainActor private static func healthDays(_ journal: JournalModel) -> [(day: DayKey, kg: Double)] {
        let agos: [Int] = [4, 11, 18, 25, 39, 53, 67, 81]
        return agos.map { (ago: Int) -> (day: DayKey, kg: Double) in
            let drift: Double = Double(81 - ago) * 0.03
            let wobble: Double = ago % 3 == 0 ? 0.5 : -0.2
            return (day: journal.today.adding(days: -ago), kg: 84.1 - drift + wobble)
        }
    }

    /// Breakfast, lunch and dinner each day, later at weekends, with some after 22:00 and one after midnight.
    @MainActor private static func meals(_ journal: JournalModel, days: Int) async {
        for ago in stride(from: days, through: 1, by: -1) where ago % 9 != 4 {
            let day = journal.today.adding(days: -ago)
            let weekend = day.weekdayIndex >= 5 ? 75 : 0
            let wobble = (ago * 37 + 11) % 31 - 15
            var times = [7 * 60 + 35 + weekend + wobble, 12 * 60 + 50 + wobble, 19 * 60 + 10 + weekend - wobble]
            if ago % 7 == 2 { times.append(22 * 60 + 40) }
            if ago == 12 { times.append(24 * 60 + 35) }
            for minute in times {
                let onDay = minute >= 1440 ? day.adding(days: 1) : day
                let m = minute % 1440
                await journal.run(
                    MealLog.self,
                    .init(day: onDay.text, time: String(format: "%02d:%02d", m / 60, m % 60), text: "Meal", items: []))
            }
        }
        journal.dismissOffer()
        try? await Task.sleep(for: .milliseconds(200))
    }
}
