import Engine
import Store
import SwiftUI

enum LetterRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("letter-write", seed: .longHistory) { _ in LetterFlow(span: .thisYear) },
            RenderCase("letter-write-trimmed", seed: .longHistory) { _ in LetterFlow(span: .year, step: .confirm, budget: 30_000) },
            RenderCase("letter-everything", seed: .longHistory) { _ in LetterFlow(span: .threeMonths, step: .everything) },
            RenderCase("letter-working", seed: .longHistory) { _ in LetterFlow(span: .thisYear, step: .working) },
            RenderCase("letter", seed: .longHistory) { journal in
                LetterScreen(letterID: "sample").environment(withSample(journal))
            },
            RenderCase("letter-left-out", seed: .longHistory) { journal in
                LetterScreen(letterID: "sample", left: sampleLeft).environment(withSample(journal))
            },
            RenderCase("letter-failed", seed: .longHistory) { _ in
                LetterFlow(span: .thisYear, step: .failed(LetterWords.failure(.other)), failedLines: LeftOut.lines(sampleFailed))
            },
            RenderCase("letter-deleted") { _ in LetterScreen(letterID: "gone") },
        ] + LongRenders.cases
    }

    static let sampleLeft = [LeftOut(kind: "section", reason: "number:212"), LeftOut(kind: "toTest", reason: "quote")]
    static let sampleFailed = [
        LeftOut(kind: "section", reason: "number:9"), LeftOut(kind: "section", reason: "number:14"),
        LeftOut(kind: "section", reason: "term:willpower"),
    ]

    /// A letter with made-up words, as the server's checked sections arrive.
    @MainActor static func withSample(_ journal: JournalModel) -> PatternsModel {
        let model = PatternsModel(report: nil)
        let today = journal.today
        let ms = { (day: DayKey) in Int64(journal.days.start(of: day).timeIntervalSince1970 * 1000) }
        model.letters = [
            SavedLetter(
                id: "sample", writtenAtMs: ms(today), fromMs: ms(DayKey(year: today.year, month: 1, day: 1)!), toMs: ms(today),
                shortened: false, counts: LetterCounts(entries: 1412, entryNotes: 38, dayNotes: 12, followUps: 4, leftOut: 0),
                sections: [
                    (
                        "Mornings belonged to coffee",
                        "Coffee came first on 212 of your days, most often before 08:00. The weeks you wrote \"early start\" are the ones with three cups by nine."
                    ),
                    (
                        "Wine kept to the weekend",
                        "Wine shows up on 61 days, 44 of them a Friday or Saturday. In March you wrote \"quiet month\" and logged 4 glasses in all."
                    ),
                    (
                        "The vape thinned out",
                        "From 9 a day in January to 4 a day in November. Your notes stop mentioning it after the summer."
                    ),
                ],
                toTest: [("Coffee after 08:00 for a week", "Your early cups cluster on the days you wrote \"tired\".")],
                withheld: 1)
        ]
        return model
    }
}
