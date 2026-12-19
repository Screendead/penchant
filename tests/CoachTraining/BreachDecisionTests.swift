import CoachPhone
import Store
import XCTest

@testable import Penchant

final class BreachDecisionTests: XCTestCase {
    /// The server and the frozen app refuse a `decide` by the cases in `functions/coach_talk_fixture.json`; the
    /// phone reads the breach turn's decision by the same ones.
    func testDecideIsReadAsTheSharedFixtureSays() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
        let data = try Data(contentsOf: root.appending(path: "functions/coach_talk_fixture.json"))
        let fixture = try JSONDecoder().decode(WireValue.self, from: data)
        guard case .array(let cases)? = fixture["cases"] else { return XCTFail("no cases") }
        var checked = 0
        for c in cases {
            guard case .array(let actions)? = c["reply"]?["actions"], case .array(let expect)? = c["actions"] else {
                continue
            }
            let breach = c["context"]?["live"]?["breach"]?["kind"]?.string.flatMap(BreachKind.init(rawValue:))
            for (action, want) in zip(actions, expect) where action["type"]?.string == "decide" {
                guard case .object(var input) = action else { continue }
                input["type"] = nil
                let expected = want.string
                // One decide per reply is `read`'s rule, not this check's; `needs_update` is the frozen gate for an
                // app older than train2, which this build never is.
                guard expected != "one_decide", expected != "needs_update" else { continue }
                XCTAssertEqual(
                    BreachDecision.refusal(.object(input), breach: breach), expected, "\(c["name"]?.string ?? "")")
                checked += 1
            }
        }
        XCTAssertGreaterThanOrEqual(checked, 9)
    }

    func testOneDecideAndOnlyThisSessionsChanges() {
        let ask = BreachAsk(kind: .hrHigh, step: 0, value: 172, bpm: 172, ref: "2026-12-09/1", spec: nil)
        let decide = ProposedAction(
            tool: "session.decide", input: .object(["verdict": .string("ease"), "why": .string("Load down.")]))
        let here = ProposedAction(
            tool: "session.adjustDose", input: .object(["session": .string("2026-12-09/1"), "kg": .number(7.5)]))
        let other = ProposedAction(
            tool: "session.adjustDose", input: .object(["session": .string("2026-12-11/1"), "sets": .number(2)]))
        let read = BreachDecision.read(Reply(text: "", actions: [decide, here, other]), ask: ask)
        XCTAssertEqual(read?.verdict, .ease)
        XCTAssertEqual(read?.changes, [here])
        XCTAssertNil(BreachDecision.read(Reply(text: "", actions: [decide, decide]), ask: ask))
        XCTAssertNil(BreachDecision.read(Reply(text: "", actions: []), ask: ask))
    }
}
