import CoachPhone
import SwiftUI

/// Each case runs the real path on the seeded journal: the query through the on-device database, then the reply's
/// blocks drawn from the rows it kept. Only Claude's side (the SQL and the reply) is scripted.
enum QuestionsRenders {
    @MainActor static var cases: [RenderCase] {
        [
            asked(
                "questions-table", "how many vapes on Thursdays?",
                sql: """
                    SELECT e.day, sum(e.amount) AS vapes FROM entries e JOIN habits h ON h.n = e.habit
                    WHERE h.name = 'Vape' AND e.weekday = 4 GROUP BY e.day ORDER BY e.day DESC
                    """,
                reply: Reply(text: "4 most Thursdays.", blocks: [block("table", alt: "Vapes on each Thursday.")])),
            asked(
                "questions-chart", "coffee and vapes by weekday?", seed: .longHistory,
                sql: """
                    SELECT e.weekday, h.name, sum(e.amount) AS total FROM entries e JOIN habits h ON h.n = e.habit
                    WHERE h.name IN ('Coffee', 'Vape') GROUP BY e.weekday, h.name
                    """,
                reply: Reply(text: "", blocks: [block("chart", alt: "Coffee and vapes by weekday.")])),
            asked(
                "questions-stat", "how many coffees today?",
                sql: """
                    SELECT coalesce(sum(e.amount), 0) FROM entries e JOIN habits h ON h.n = e.habit
                    WHERE h.name = 'Coffee' AND e.day = (SELECT max(day) FROM days)
                    """,
                reply: Reply(text: "", blocks: [block("stat", alt: "Coffees today.", ["label": .string("coffees today")])])),
            asked(
                "questions-none", "any wine before 6am?",
                sql: """
                    SELECT e.at, e.amount FROM entries e JOIN habits h ON h.n = e.habit
                    WHERE h.name = 'Wine' AND e.hour < 6 ORDER BY e.at DESC
                    """,
                reply: Reply(text: "No.", blocks: [block("table", alt: "Wine before 6am.")])),
        ]
    }

    @MainActor private static var drawn: [String: [CoachBlock]] = [:]

    private static func block(_ type: String, alt: String, _ more: [String: WireValue] = [:]) -> WireBlock {
        WireBlock(type: type, id: "b1", alt: alt, fields: .object(more.merging(["query": .string("q1")]) { a, _ in a }))
    }

    @MainActor private static func asked(_ name: String, _ question: String, seed: PreviewJournal.Seed = .threeHabits, sql: String, reply: Reply) -> RenderCase {
        RenderCase(
            name, seed: seed,
            prepare: { journal in
                let context = PhoneTierContext(
                    journal: journal, settings: SettingsModel(uid: journal.uid, defaults: nil), navigator: Navigator())
                let ask = QuickQuestions()
                let call = ToolCall(
                    id: "t1", tool: "run_queries",
                    input: .object(["queries": .array([.object(["id": .string("q1"), "sql": .string(sql)])])]))
                _ = await ask.tool(call, areas: [.habits], context: context)
                drawn[name] = ask.blocks(reply, context: context)
            }
        ) { _ in
            Threaded([
                .person(question),
                ThreadLine(from: .coach, blocks: drawn[name] ?? [], read: ReadLine(areas: [.habits])),
            ]) { CoachShell() }
        }
    }
}
