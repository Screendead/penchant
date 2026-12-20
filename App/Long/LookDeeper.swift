import CoachPhone
import Engine
import Foundation
import Observation
import Store

// The deeper look (`coach-brain.md` 5.2 and 5.3): when `ask` hands a question on, the thread shows "This takes about
// 30 seconds" with Go, a time confirm and not a consent. Go runs `look` on `coachLong`: up to six rounds of queries
// the phone runs on its own database, then a checked account labelled "a reading, not a finding", with the rows it
// rests on drawn by the phone.

/// The looks running now, by the block that offered them, so the offer card can draw its working lines and Stop.
@MainActor @Observable final class LookRuns {
    static let shared = LookRuns()
    private(set) var running: [String: LongTurn] = [:]

    func start(_ blockID: String) -> LongTurn? {
        guard running[blockID] == nil else { return nil }
        let turn = LongTurn(.look)
        running[blockID] = turn
        return turn
    }

    func end(_ blockID: String) { running[blockID] = nil }
}

extension ConversationModel {
    /// Go on the look's offer. The reply replaces the offer: the reading, then its tables, or a failure in its words.
    func lookDeeper(question: String, messageID: String, offerID: String, context: PhoneTierContext) async {
        guard let coach, let turn = LookRuns.shared.start(offerID) else { return }
        // The phone tier's offer is made before its message exists; the person's message is the one it answers.
        var messageID = messageID
        if messageID.isEmpty {
            let offer = messages.first { m in m.blocks.contains { $0.id == offerID } }
            messageID = offer?.answers ?? ""
        }
        defer { LookRuns.shared.end(offerID) }
        let gate = await coach.gate(needs: [.habits])
        if let words = LongGate.words(gate) {
            replace(offerID, with: .notice(words))
            return
        }
        let tools = HandlerTools { @MainActor [context] call, areas, _ in await LookTools.run(call, areas: areas, context: context) }
        guard let outcome = await turn.run(coach: coach, context: context, trigger: .escalate, text: question, tools: tools) else { return }
        guard outcome.reason == .ok, let reading = LookReply(outcome.reply) else {
            replace(offerID, with: .gate(.failed(outcome.reason, messageID: messageID)))
            return
        }
        replace(offerID, with: .pattern(.reading(headline: reading.headline, body: reading.body)))
        let rows = outcome.reply.map { Reply(text: "", blocks: $0.blocks.filter { $0.type == "table" }) }
        let tables = QuickQuestions().blocks(rows, context: context)
        guard !tables.isEmpty else { return }
        append(.coach, tables, answeredBy: .claude(.look), read: outcome.read, answers: messageID)
    }
}

/// `run_queries` for the look: the server needs the cells, cut on the phone to 50 rows and 20 columns, each as text.
/// The whole table stays here, so the reply's tables are drawn from what the phone counted.
enum LookTools {
    static let rows = 50
    static let columns = 20

    @MainActor static func run(_ call: ToolCall, areas: Set<CoachArea>, context: PhoneTierContext) async -> ToolResult {
        guard call.tool == "run_queries" else { return ToolResult(id: call.id, tool: call.tool, refused: "unknown_tool") }
        guard let list = call.input["queries"]?.array, !list.isEmpty else {
            return ToolResult(id: call.id, tool: call.tool, refused: "bad_input")
        }
        let session = AskSession.shared
        guard let db = await session.database(context.journal) else {
            return ToolResult(id: call.id, tool: call.tool, refused: "no_database")
        }
        var results: [WireValue] = []
        var read: Set<CoachArea> = []
        for query in list.prefix(AskSession.queriesPerCall) {
            let id = query["id"]?.string ?? ""
            guard !id.isEmpty, let sql = query["sql"]?.string else {
                results.append(.object(["id": .string(id), "refused": .string("bad_input")]))
                continue
            }
            let run = await db.run(sql, areas: areas)
            read.formUnion(run.areas)
            guard let table = run.table else {
                session.forget(id)
                results.append(.object(["id": .string(id), "refused": .string(run.refused ?? "syntax")]))
                continue
            }
            session.keep(table, as: id)
            let cut: [WireValue] = table.rows.prefix(rows).map { row in WireValue.array(row.prefix(columns).map(cell)) }
            let more = table.more || table.rows.count > rows || table.columns.count > columns
            results.append(
                .object([
                    "id": .string(id), "columns": .array(table.columns.prefix(columns).map { .string($0) }),
                    "rows": .array(cut), "more": .bool(more),
                ]))
        }
        return ToolResult(
            id: call.id, tool: call.tool, output: .object(["results": .array(results)]),
            areas: CoachArea.allCases.filter(read.contains))
    }

    static func cell(_ c: QueryCell) -> WireValue {
        switch c {
        case .null: .null
        case .int(let i): .string(String(i))
        case .real(let d): .string(LetterPayload.figure(d))
        case .text(let s): .string(s)
        }
    }
}
