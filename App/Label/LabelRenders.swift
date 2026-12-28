import Actions
import SwiftUI

enum LabelRenders {
    static let rioja = LabelFields(
        abv: 13.5, volumeMl: 750, name: "Rioja Reserva")

    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("label-0") { journal in LabelFlow(target: .log(day: journal.day)) },
            RenderCase("label-1") { journal in LabelFlow(target: .log(day: journal.day), start: .result, fields: rioja) },
            RenderCase("label-1-neon", theme: .neon) { journal in
                LabelFlow(target: .log(day: journal.day), start: .result, fields: rioja)
            },
            RenderCase("label-1-terminal", theme: .terminal) { journal in
                LabelFlow(target: .log(day: journal.day), start: .result, fields: rioja)
            },
            RenderCase("label-nothing") { journal in
                LabelFlow(target: .log(day: journal.day), start: .result, fields: LabelFields())
            },
            RenderCase("label-ask") { journal in
                LabelFlow(target: .meal(day: journal.day), start: .result, fields: LabelFields(), unread: TalkRenders.samplePhoto)
            },
            // No habit is certain: the choice is on the page.
            RenderCase("label-which", prepare: { await TodayRenders.keep(9, $0) }) { journal in
                LabelFlow(
                    target: .log(day: journal.day), start: .result,
                    fields: LabelFields(caffeineMg: 160, name: "Howler Energy Zero"))
            },
            RenderCase("label-size", prepare: { await TodayRenders.keep(9, $0) }) { journal in
                LabelFlow(target: .log(day: journal.day), start: .result, fields: LabelFields(per100: ["kcal": 3, "caffeineMg": 30]))
            },
            RenderCase("label-habit-strength") { journal in HabitEditFlow(habitID: id("Wine", journal)) },
            RenderCase("label-habit-strength-set", prepare: wineStrength) { journal in
                HabitEditFlow(habitID: id("Wine", journal))
            },
            RenderCase("label-habit-strength-read") { journal in
                LabelFlow(target: .habitStrength(habitID: id("Wine", journal)), back: {}, start: .result, fields: rioja)
            },
            RenderCase("label-amount") { journal in LogHabitFlow(habitID: id("Wine", journal), day: journal.day) },
            RenderCase("label-amount-used") { journal in
                LogHabitFlow(habitID: id("Wine", journal), day: journal.day, read: LabelResult(fields: rioja))
            },
            RenderCase("label-amount-read") { journal in
                LabelFlow(
                    target: .amount(habitID: id("Wine", journal), day: journal.day), back: {}, start: .result,
                    fields: rioja)
            },
        ]
    }

    @MainActor private static func wineStrength(_ journal: JournalModel) async {
        var input = HabitEdit.Input(habitId: id("Wine", journal))
        input.strength = .set(StrengthInput(unit: "ukUnit", servingMl: 175, abv: 13.5))
        await journal.run(HabitEdit.self, input, confirmed: true)
        journal.dismissOffer()
    }

    @MainActor private static func id(_ name: String, _ journal: JournalModel) -> String {
        journal.habits.first { $0.name == name }?.id ?? ""
    }
}
