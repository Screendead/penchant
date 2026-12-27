import Actions
import CoachPhone
import Engine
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

    /// A set far over its range in a running session: held, asked about, and what the coach changes is what comes next.
    @MainActor func testTheCoachChangesTheRunningSession() async throws {
        let journal = await PreviewJournal.model(.switchBuild)
        await journal.run(TrainingSetProfile.self, .init(equipment: [.dumbbells]), confirmed: true)
        await journal.run(TrainingSetLoads.self, .init(dumbbells: [16, 20, 24], pairs: true), confirmed: true)
        await journal.run(
            SessionAdd.self, .init(day: journal.today.text, activity: "goblet-squat-db"), confirmed: true)
        for _ in 0..<40 where journal.scheduled().first?.plan.kind != .strength { try await Task.sleep(for: .milliseconds(50)) }
        let planned = try XCTUnwrap(journal.scheduled().first { $0.plan.kind == .strength })
        let ref = try XCTUnwrap(planned.ref)

        let transport = ScriptedCoachTransport(scripts: [
            .talk: { _ in
                [.done(TurnDone(reply: Reply(text: "Too light.", actions: [
                    ProposedAction(tool: "session.decide", input: .object(["verdict": .string("push"), "why": .string("Too light. 24 kg next.")])),
                    ProposedAction(tool: "session.adjustDose", input: .object(["session": .string(ref), "step": .number(1), "kg": .number(24)])),
                ]), ability: .talk))]
            }
        ])
        let coach = CoachCenter(journal: journal, transport: transport, consent: DeviceConsentStore(uid: "t", defaults: nil))
        coach.consent.enable()
        let context = PhoneTierContext(journal: journal, settings: SettingsModel(uid: "t", defaults: nil), navigator: Navigator())
        coach.session = SessionCoach(context: context, coach: coach)
        let host = SessionHost()
        host.coach = coach.session
        host.attach(journal, workouts: PreviewWorkouts(), watch: PreviewWatchWorkouts(), notifier: PreviewNotifier())
        try host.start(planned.plan, ref: SessionRef.parse(.string(ref)), from: .phone)
        for _ in 0..<40 where host.run?.coach == .closed { try await Task.sleep(for: .milliseconds(50)) }
        for _ in 0..<6 where host.run?.phase != .waiting { host.apply(.next) }
        for _ in 0..<3 where host.run?.breach == nil { host.apply(.setDone(SetLog(step: 1, reps: 40, kg: 16))) }
        host.apply(.keepNumber)
        XCTAssertEqual(host.run?.breach?.asking, true)
        for _ in 0..<60 where host.run?.breach?.asking == true { try await Task.sleep(for: .milliseconds(50)) }

        XCTAssertEqual(host.run?.breach?.why, "Too light. 24 kg next.")
        XCTAssertEqual(host.run?.breach?.stage, .verdict)
        host.apply(.act)
        XCTAssertNil(host.run?.breach)
        XCTAssertEqual(host.run?.plan.groups.first?.blocks.first?.kg, 24)
        XCTAssertEqual(host.run?.sets.count, 1)
        XCTAssertEqual(transport.requests.first?.trigger, .breach)
        await host.end(save: false)
    }

    /// The plan changed by talk while its session runs: the change lands in the steps still ahead, and the sets done stay.
    @MainActor func testAChangeToThePlanReachesTheRunningSession() async throws {
        let journal = await PreviewJournal.model(.switchBuild)
        await journal.run(TrainingSetProfile.self, .init(equipment: [.dumbbells]), confirmed: true)
        await journal.run(SessionAdd.self, .init(day: journal.today.text, activity: "goblet-squat-db"), confirmed: true)
        for _ in 0..<40 where journal.scheduled().first?.plan.kind != .strength { try await Task.sleep(for: .milliseconds(50)) }
        let planned = try XCTUnwrap(journal.scheduled().first { $0.plan.kind == .strength }), ref = try XCTUnwrap(planned.ref)
        let host = SessionHost()
        host.attach(journal, workouts: PreviewWorkouts(), watch: PreviewWatchWorkouts(), notifier: PreviewNotifier())
        host.prepare(planned)
        XCTAssertNil(host.run, "the page alone starts nothing")
        try host.start(try XCTUnwrap(host.ready), from: .phone)
        for _ in 0..<6 where host.run?.phase != .waiting { host.apply(.next) }
        host.apply(.fill(at: try XCTUnwrap(host.run?.step), SetLog(step: 1, reps: 11, kg: 16)))
        host.apply(.setDone(try XCTUnwrap(host.run.flatMap { $0.draft($0.step) })))
        let sets = { host.run?.steps.count { $0.kind == .set } ?? 0 }, was = sets()
        XCTAssertNotNil(journal.live?())
        let slot = Int64(try XCTUnwrap(host.run?.sets.first?.step))
        let receipt = await journal.run(SessionAdjustDose.self, .init(session: ref, step: slot, sets: 6), confirmed: true)
        XCTAssertEqual(receipt?.outcome, .applied)
        for _ in 0..<60 where sets() == was { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertGreaterThan(sets(), was)
        XCTAssertEqual(host.run?.sets.first?.reps, 11)
        await host.end(save: false)
    }

    /// A session owed from last week, done today: it is owed no longer, and the log counts against the day it was owed.
    @MainActor func testMakingUpASessionClearsIt() async throws {
        let journal = await PreviewJournal.model(.switchBuild)
        await ProgressRenders.seed(journal)
        for _ in 0..<40 where journal.owedFirst == nil { try await Task.sleep(for: .milliseconds(50)) }
        let ref = try XCTUnwrap(journal.owedFirst), owed = try XCTUnwrap(journal.closedSession(ref))
        let id = await journal.logDone(owed.plan, day: owed.day, ref: nil, makesUp: ref, .done)
        XCTAssertNotNil(id)
        for _ in 0..<40 where journal.owedFirst == ref { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertNotEqual(journal.owedFirst, ref)
        XCTAssertEqual(journal.closedSession(ref)?.status, .madeUp)
        XCTAssertTrue(journal.rimMarks(on: journal.today).contains { $0.id == "session-\(id ?? "")" }, "it shows on the day it was done")
        XCTAssertFalse(journal.rimMarks(on: owed.day).contains { $0.id == "session-\(id ?? "")" })
    }
}
