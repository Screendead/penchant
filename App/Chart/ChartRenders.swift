import Actions
import CoachPhone
import Engine
import Kit
import Store
import SwiftUI

enum ChartRenders {
    @MainActor static var cases: [RenderCase] {
        let reply = { (name: String, theme: Theme?, time: TimeInterval) in
            RenderCase(name, theme: theme, time: time, prepare: seedDrinks) { journal in
                let spec = ChartSpec(series: [.init(.habit, id: id("Wine", journal))], rangeDays: 28)
                Threaded([
                    .person("am I drinking more than last month?"),
                    .claude(
                        journal.chartFigures(spec).comparison?.answer ?? "", blocks: [.chart(spec)],
                        read: ReadLine(areas: [.habits])),
                ]) { CoachShell() }
            }
        }
        return [
            reply("chart-reply", nil, 2.3),
            reply("chart-reply-terminal", .terminal, 2.3),
            reply("chart-reply-neon", .neon, 2.3),
            RenderCase("chart-hours", prepare: seedDrinks) { journal in
                Threaded([
                    .person("when do I drink?"),
                    .claude(
                        "", blocks: [.chart(ChartSpec(series: [.init(.habit, id: id("Wine", journal))], view: .hours))],
                        read: ReadLine(areas: [.habits])),
                ]) { CoachShell() }
            },
            RenderCase("chart-weekdays-compare", prepare: seedDrinks) { journal in
                Threaded([
                    .person("wine and coffee by weekday"),
                    .claude(
                        "",
                        blocks: [
                            .chart(
                                ChartSpec(
                                    series: [.init(.habit, id: id("Wine", journal))], rangeDays: 28, view: .weekdays,
                                    compare: .init(.habit, id: id("Coffee", journal))))
                        ],
                        read: ReadLine(areas: [.habits])),
                ]) { CoachShell() }
            },
            RenderCase("chart-previous", prepare: seedDrinks) { journal in
                let spec = ChartSpec(
                    series: [.init(.habit, id: id("Wine", journal))], rangeDays: 28, span: nil, comparePrevious: true)
                Threaded([
                    .person("wine against the four weeks before"),
                    .claude("", blocks: [.chart(spec)], read: ReadLine(areas: [.habits])),
                ]) { CoachShell() }
            },
            RenderCase("chart-drinks", prepare: seedBeerAndWine) { journal in
                let spec = ChartSpec(
                    series: [.init(.habit, id: id("Beer", journal)), .init(.habit, id: id("Wine", journal))],
                    span: .month, comparePrevious: true)
                Threaded([
                    .person("am I drinking more than last month?"),
                    .claude(
                        journal.chartFigures(spec).comparison?.answer ?? "", blocks: [.chart(spec)],
                        read: ReadLine(areas: [.habits])),
                ]) { CoachShell() }
            },
            RenderCase("chart-mixed-units", prepare: seedDrinks) { journal in
                let spec = ChartSpec(
                    series: [.init(.habit, id: id("Wine", journal)), .init(.habit, id: id("Coffee", journal))],
                    rangeDays: 28)
                Threaded([
                    .person("wine and coffee this month"),
                    .claude("", blocks: [.chart(spec)], read: ReadLine(areas: [.habits])),
                ]) { CoachShell() }
            },
            RenderCase("chart-mood", prepare: seedLevels) { journal in
                Threaded([
                    .person("how has my mood been?"),
                    .claude(
                        "", blocks: [.chart(ChartSpec(series: [.init(.mood)], rangeDays: 28))],
                        read: ReadLine(areas: [.mood])),
                ]) { CoachShell() }
            },
            RenderCase("chart-weight-wine", prepare: { journal in
                await seedDrinks(journal)
                await seedLevels(journal)
            }) { journal in
                Threaded([
                    .person("weight against wine"),
                    .claude(
                        "",
                        blocks: [
                            .chart(
                                ChartSpec(
                                    series: [.init(.weight)], rangeDays: 28,
                                    compare: .init(.habit, id: id("Wine", journal))))
                        ],
                        read: ReadLine(areas: [.training, .habits])),
                ]) { CoachShell() }
            },
            RenderCase("chart-empty", seed: .noEntries) { journal in
                Threaded([
                    .person("how much wine this month?"),
                    .claude(
                        "", blocks: [.chart(ChartSpec(series: [.init(.habit, id: id("Wine", journal))], rangeDays: 28))],
                        read: ReadLine(areas: [.habits])),
                ]) { CoachShell() }
            },
        ]
    }

    @MainActor private static func id(_ name: String, _ journal: JournalModel) -> String? {
        journal.habits.first { $0.name == name }?.id
    }

    /// A mood most days and a weigh-in every few mornings over the last four weeks, weight drifting down.
    @MainActor private static func seedLevels(_ journal: JournalModel) async {
        let ctx = journal.context(via: .sheet)
        let now = journal.clock()
        let families = ["joy", "flat", "love", "sadness", "joy", "surprise", "fear"]
        for back in 1...27 where back % 5 != 0 {
            let at = now.addingTimeInterval(-Double(back) * 86400 - 2 * 3600)
            _ = try? await journal.runner.run(
                MoodNew.self, .init(family: families[back % 7], at: at), ctx: ctx, confirmed: true)
        }
        for back in stride(from: 27, through: 1, by: -3) {
            let at = now.addingTimeInterval(-Double(back) * 86400 - 6 * 3600)
            let kg = 82 - Double(27 - back) * 0.08 + [0.3, -0.2, 0.1][back % 3]
            _ = try? await journal.runner.run(
                WeightLog.self, .init(value: kg, unit: .kilograms, at: at), ctx: ctx, confirmed: true)
        }
        for _ in 0..<40 where (journal.records[.weighIns] ?? []).count < 9 {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    /// The drinks above, Wine a drink counted in glasses, plus Beer counted in drinks, a glass on most weekend evenings.
    @MainActor private static func seedBeerAndWine(_ journal: JournalModel) async {
        await seedDrinks(journal)
        let ctx = journal.context(via: .sheet)
        if let wine = id("Wine", journal) {
            var edit = HabitEdit.Input(habitId: wine)
            edit.unit = "drink"
            _ = try? await journal.runner.run(HabitEdit.self, edit, ctx: ctx, confirmed: true)
        }
        _ = try? await journal.runner.run(
            HabitCreate.self, .init(name: "Beer", unit: "drink", unitLabel: "drinks", unitSingular: "drink",
                                    category: "alcohol"), ctx: ctx, confirmed: true)
        for _ in 0..<40 where id("Beer", journal) == nil { try? await Task.sleep(for: .milliseconds(50)) }
        guard let beer = id("Beer", journal) else { return }
        let now = journal.clock()
        let backs = (1...55).filter { $0 % 7 < 2 }
        let expected = journal.entries.count + backs.count
        for back in backs {
            _ = try? await journal.runner.run(
                EntryLog.self, .init(habitId: beer, quantity: 1, at: now.addingTimeInterval(-Double(back) * 86400 + 9 * 3600)),
                ctx: ctx, confirmed: true)
        }
        for _ in 0..<40 where journal.entries.count < expected { try? await Task.sleep(for: .milliseconds(50)) }
    }

    /// Wine most evenings over the last eight weeks, more in the last four, and a coffee each morning.
    @MainActor private static func seedDrinks(_ journal: JournalModel) async {
        guard let wine = id("Wine", journal), let coffee = id("Coffee", journal) else { return }
        let ctx = journal.context(via: .sheet)
        let now = journal.clock()
        var logs: [(String, Double, Date)] = []
        for back in 1...55 {
            let evening = now.addingTimeInterval(-Double(back) * 86400 + 10 * 3600)
            let glasses: Double = back <= 28 ? [2, 1, 3, 2, 0, 2, 3][back % 7] : [1, 0, 2, 1, 0, 1, 2][back % 7]
            if glasses > 0 { logs.append((wine, glasses, evening)) }
            logs.append((coffee, 1, now.addingTimeInterval(-Double(back) * 86400 - 1.5 * 3600)))
        }
        let expected = journal.entries.count + logs.count
        for (habit, quantity, at) in logs {
            _ = try? await journal.runner.run(
                EntryLog.self, .init(habitId: habit, quantity: quantity, at: at), ctx: ctx, confirmed: true)
        }
        for _ in 0..<40 where journal.entries.count < expected {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }
}
