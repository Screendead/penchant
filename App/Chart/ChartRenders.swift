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
                ]) { Shell() }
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
                ]) { Shell() }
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
                ]) { Shell() }
            },
            RenderCase("chart-empty", seed: .noEntries) { journal in
                Threaded([
                    .person("how much wine this month?"),
                    .claude(
                        "", blocks: [.chart(ChartSpec(series: [.init(.habit, id: id("Wine", journal))], rangeDays: 28))],
                        read: ReadLine(areas: [.habits])),
                ]) { Shell() }
            },
        ]
    }

    @MainActor private static func id(_ name: String, _ journal: JournalModel) -> String? {
        journal.habits.first { $0.name == name }?.id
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
