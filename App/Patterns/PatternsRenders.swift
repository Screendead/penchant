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
            RenderCase("patterns-finding", seed: .longHistory, prepare: held) { journal in
                PatternsScreen().environment(seeded(journal, found: true))
            },
            RenderCase("habit-patterns", seed: .longHistory, prepare: held) { journal in
                HabitScreen(habitID: wine(journal)).environment(seeded(journal))
            },
            RenderCase("habit-patterns-finding", seed: .longHistory, prepare: held) { journal in
                HabitScreen(habitID: wine(journal)).environment(seeded(journal, found: true))
            },
        ] + stripCases
    }

    /// Today with each M6 strip line, drawn as the engine words it.
    @MainActor static var stripCases: [RenderCase] {
        let lines: [(String, @MainActor (JournalModel) -> StripLine)] = [
            ("pattern", { journal in
                StripLine(words: "New: " + PatternWords.sentence(finding(wine(journal))) { journal.habit($0)?.name ?? "" },
                          label: nil, opens: .patterns(habitID: wine(journal)))
            }),
            ("week", { journal in StripLine(words: "Your week is ready", label: nil, opens: .week(journal.today.monday)) }),
            ("year", { journal in
                StripLine(words: "Your \(journal.today.year) is ready", label: nil, opens: .year(journal.today.year))
            }),
            ("waiting", { _ in
                StripLine(words: ModelProgress(unit: .days, needs: LinkModel.showsFromDays, has: 41).line, label: nil,
                          opens: .patterns(habitID: nil))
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

    /// The report has already run this hour, so a render draws the seeded one.
    @MainActor static func held(_ journal: JournalModel) async { journal.reportUpkeep.ranAt = journal.clock() }

    @MainActor static func wine(_ journal: JournalModel) -> String {
        (journal.activeHabits.first { $0.name == "Wine" } ?? journal.activeHabits.first)?.id ?? ""
    }

    /// The report over the journal's window; with `found`, a seeded finding, a "not clear yet" line and the
    /// calendar card, as the page shows them once the model passes.
    @MainActor static func report(_ journal: JournalModel, found: Bool = false) -> InsightsReport {
        let made = InsightsEngine.report(PatternsModel().input(journal))
        guard found else { return made }
        let other = journal.activeHabits.first { $0.id != wine(journal) }
        let near = PatternLink(
            source: .load, target: .habit(other?.id ?? ""), lag: .sameDay, directed: true, effect: 0.3, interval: -0.1...0.7,
            falseSignRate: 0.31, grade: nil, failed: [.interval, .weeks], rows: 64, heldFixed: .basics)
        var unclear: [String: NotClear] = [:]
        if let other { unclear[other.id] = NotClear(habitID: other.id, link: near) }
        return InsightsReport(
            asOf: made.asOf, patterns: [Pattern(id: "seeded", link: finding(wine(journal)), isNew: true)], notClear: unclear,
            descriptions: made.descriptions, changes: made.changes,
            unavailable: [Unavailable(node: .load, source: .calendar, reason: .notConnected)], modelDays: made.modelDays)
    }

    /// A seeded finding about one habit, for renders only.
    static func finding(_ habitID: String) -> PatternLink {
        PatternLink(
            source: .habit(habitID), target: .sleepAmount, lag: .previousDay, directed: true, effect: -25,
            interval: -38 ... -12, falseSignRate: 0.03, grade: .consistent, failed: [], rows: 214, heldFixed: .basics)
    }

    /// A model holding the report and two marked dates, one of them about Wine.
    @MainActor static func seeded(_ journal: JournalModel, found: Bool = false) -> PatternsModel {
        let today = journal.today
        return PatternsModel(
            report: report(journal, found: found),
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
