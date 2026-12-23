import Engine
import Store
import SwiftUI

enum PatternsRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("patterns", seed: .longHistory, prepare: held) { journal in
                PatternsScreen().environment(seeded(journal))
            },
            RenderCase("patterns-habit", seed: .longHistory, prepare: held) { journal in
                PatternsScreen(habitID: wine(journal)).environment(seeded(journal))
            },
            RenderCase("patterns-remove", seed: .longHistory, prepare: held) { journal in
                PatternsScreen().environment(seeded(journal)).environment(\.removingMarker, "m1")
            },
            RenderCase("patterns-new-journal") { _ in PatternsScreen() },
            RenderCase("habit-patterns", seed: .longHistory, prepare: held) { journal in
                HabitScreen(habitID: wine(journal)).environment(seeded(journal))
            },
        ] + stripCases
            + First.cases("first-patterns", seed: .longHistory, prepare: held) { journal in
                PatternsScreen().environment(changing(journal))
            }
    }

    /// Today with each M6 strip line, drawn as the engine words it.
    @MainActor static var stripCases: [RenderCase] {
        let lines: [(String, @MainActor (JournalModel) -> StripLine)] = [
            ("week", { journal in StripLine(words: "Your week is ready", label: nil, opens: .week(journal.today.monday)) }),
            ("year", { journal in
                StripLine(words: "Your \(journal.today.year) is ready", label: nil, opens: .year(journal.today.year))
            }),
        ]
        let drawn = lines.map { name, line in
            RenderCase("today-strip-\(name)", seed: .longHistory, prepare: held) { journal in
                TodayScreen().environment(seeded(journal)).environment(\.stripLine, line(journal))
            }
        }
        // The line the journal itself chooses, with the week already opened.
        let chosen = RenderCase("today-strip-chosen", seed: .longHistory, prepare: held) { journal in
            TodayScreen().environment(opened(seeded(journal), journal))
        }
        return drawn + [chosen]
    }

    @MainActor static func opened(_ model: PatternsModel, _ journal: JournalModel) -> PatternsModel {
        if let week = model.lastWeekBuilt { model.opened(week: week, journal) }
        return model
    }

    /// The report has already run this hour, so a render draws the seeded one: made here over the whole seeded journal.
    @MainActor static func held(_ journal: JournalModel) async {
        journal.reportUpkeep.ranAt = journal.clock()
        whole = InsightsEngine.report(await PatternsModel().wholeInput(journal))
    }

    @MainActor private static var whole: InsightsReport?

    @MainActor static func wine(_ journal: JournalModel) -> String {
        (journal.activeHabits.first { $0.name == "Wine" } ?? journal.activeHabits.first)?.id ?? ""
    }

    /// `seeded` with the stretches a longer journal would show.
    @MainActor static func changing(_ journal: JournalModel) -> PatternsModel {
        let model = seeded(journal)
        let report = InsightsReport(
            asOf: journal.today, descriptions: model.report?.descriptions ?? [], changes: ChaptersRenders.chapters(journal))
        return PatternsModel(report: report, markers: model.markers, lastWeekBuilt: model.lastWeekBuilt)
    }

    /// A model holding the report and two marked dates, one of them about Wine.
    @MainActor static func seeded(_ journal: JournalModel) -> PatternsModel {
        let today = journal.today
        return PatternsModel(
            report: whole ?? InsightsEngine.report(PatternsModel().input(journal)),
            markers: [
                DateMarker(id: "m1", day: today.adding(days: -45), name: "New job"),
                DateMarker(id: "m2", day: today.adding(days: -80), name: "Moved house", habitID: wine(journal)),
            ],
            calls: [
                WeekCalls(week: today.monday.adding(days: -7), guesses: journal.activeHabits.prefix(1).map {
                    CallGuess(habitID: $0.id, low: 8, high: 10, madeOn: today.monday.adding(days: -7))
                })
            ],
            lastWeekBuilt: today.monday.adding(days: -7))
    }
}
